//! What a run may touch, for every system. `SandboxPolicyTests`, `SandboxReadRulesTests`, `SandboxLinuxTests` and
//! `SandboxHostilePolicyTests`.

use kinhin_config::{CaFileError, FileId, HostProbe, ReadRules, SandboxProfile};
use kinhin_domain::HostOs;
use kinhin_features::sandbox::{RunFolder, SandboxHost, SandboxPolicy, Wishes, settings, tool_roots};
use kinhin_features::tasks::SandboxProblem;

const PROFILES: [SandboxProfile; 3] = [SandboxProfile::Generic, SandboxProfile::Node, SandboxProfile::Xcode];

/// A disk with links only.
struct Links(&'static [(&'static str, &'static str)]);

impl HostProbe for Links {
    fn is_time_zone(&self, _: &str) -> bool {
        false
    }

    fn check_ca_file(&self, _: &str) -> Result<(), CaFileError> {
        Ok(())
    }

    fn file_id(&self, _: &str) -> Option<FileId> {
        None
    }

    fn resolve_links(&self, path: &str) -> String {
        let link = self.0.iter().find(|(link, _)| *link == path);
        link.map_or(path, |(_, target)| target).to_owned()
    }
}

fn mac() -> SandboxHost {
    SandboxHost {
        os: HostOs::MacOs,
        home: "/Users/me".to_owned(),
        support_directory: "/Users/me/support".to_owned(),
        darwin_temp: "/var/f/T".to_owned(),
        is_detached: false,
    }
}

fn linux() -> SandboxHost {
    SandboxHost {
        os: HostOs::Linux,
        home: "/var/lib/me".to_owned(),
        support_directory: "/var/lib/me/support".to_owned(),
        darwin_temp: String::new(),
        is_detached: false,
    }
}

fn owned(texts: &[&str]) -> Vec<String> {
    texts.iter().map(ToString::to_string).collect()
}

fn policy_on(host: &SandboxHost, profile: SandboxProfile, root: &str, wishes: Wishes) -> SandboxPolicy {
    let (work, _) = root.rsplit_once('/').unwrap();
    let wishes = Wishes {
        isolated_from: owned(&[work]),
        ..wishes
    };
    SandboxPolicy::new(profile, &RunFolder::new(root, "/tmp"), host, &wishes, &Links(&[]))
}

fn policy(profile: SandboxProfile, hosts: &[&str]) -> SandboxPolicy {
    let wishes = Wishes {
        hosts: owned(hosts),
        ..Wishes::default()
    };
    policy_on(&mac(), profile, "/work/run1", wishes)
}

/// Whether `path` is one of `roots` or below one.
fn is_covered(path: &str, roots: &[String]) -> bool {
    let is_below = |root: &String| {
        path.strip_prefix(root.as_str())
            .is_some_and(|rest| rest.starts_with('/'))
    };
    roots.iter().any(|root| root == path || is_below(root))
}

#[test]
fn generic_has_no_network_and_writes_only_its_own_folders() {
    let policy = policy(SandboxProfile::Generic, &[]);
    assert!(policy.hosts.is_empty());
    assert_eq!(
        policy.writable,
        ["/work/run1/work", "/work/run1/home", "/work/run1/tmp"]
    );
    assert_eq!(policy.unwritable, ["/tmp/claude", "/private/tmp/claude"]);
    assert_eq!(
        policy.unreadable,
        [
            "/Users",
            "/Volumes",
            "/private/tmp",
            "/private/var/tmp",
            "/private/var/folders",
            "/Users/me/.ssh",
            "/Users/me/Library/Keychains",
            "/private/tmp/claude",
            "/Users/me/support",
            "/work",
            "/work/.outside-marker",
        ]
    );
    assert_eq!(policy.readable, ["/work/run1", "/var/f/T/xcrun_db"]);
}

#[test]
fn node_adds_the_registry_and_no_folder() {
    let policy = policy(SandboxProfile::Node, &["example.com", "registry.npmjs.org"]);
    assert_eq!(policy.hosts, ["registry.npmjs.org", "example.com"]);
    assert_eq!(policy.writable, self::policy(SandboxProfile::Generic, &[]).writable);
}

#[test]
fn xcode_opens_the_shared_temporary_folder_and_no_cache_or_network() {
    let policy = policy(SandboxProfile::Xcode, &[]);
    assert!(policy.hosts.is_empty());
    let own = [
        "/work/run1/work",
        "/work/run1/home",
        "/work/run1/tmp",
        "/work/run1/dd",
        "/var/f/T",
    ];
    assert_eq!(policy.writable, own);
    assert!(is_covered("/var/f/T", &policy.readable));
    // What the user's own `git` runs is looked up there.
    for path in ["/var/f/T/xcrun_db", "/private/var/f/T/xcrun_db"] {
        assert!(policy.unwritable.contains(&path.to_owned()), "{path}");
    }
}

#[test]
fn a_run_without_launchd_gets_what_links_programs() {
    let of = |is_detached, darwin_temp: &str| {
        let host = SandboxHost {
            is_detached,
            darwin_temp: darwin_temp.to_owned(),
            ..mac()
        };
        policy_on(&host, SandboxProfile::Xcode, "/work/run1", Wishes::default())
    };
    let (attached, detached) = (of(false, "/Users/t"), of(true, ""));
    for path in [
        "/private/tmp/TemporaryDirectory.*",
        "/private/tmp/TemporaryDirectory.*/**/*",
    ] {
        let path = path.to_owned();
        assert!(detached.writable.contains(&path) && detached.readable.contains(&path));
        assert!(!attached.writable.contains(&path) && !attached.readable.contains(&path));
    }
    assert!(attached.unwritable.contains(&"/Users/t/xcrun_db".to_owned()));
    assert_eq!((attached.unwritable.len(), detached.unwritable.len()), (3, 2));
}

#[test]
fn on_linux_other_files_and_sockets_cannot_be_read() {
    let wishes = Wishes {
        reads: owned(&["~/site", "/var/lib/me/.ssh", "~", "/home/you", "/home"]),
        ..Wishes::default()
    };
    let policy = policy_on(&linux(), SandboxProfile::Generic, "/var/lib/me/support/work/r1", wishes);
    for path in [
        "/home",
        "/root",
        "/tmp",
        "/var/tmp",
        "/run",
        "/var/lib/me",
        "/var/lib/me/.ssh",
        "/var/lib/me/.gnupg",
        "/var/lib/me/support",
        "/var/lib/me/support/work",
    ] {
        assert!(policy.unreadable.contains(&path.to_owned()), "{path}");
    }
    assert!(policy.readable.contains(&"/var/lib/me/site".to_owned()));
    // Bubblewrap would mount a readable folder over the writable ones in it.
    for path in &policy.readable {
        assert!(
            !policy.writable.iter().any(|inner| is_covered(inner, &owned(&[path]))),
            "{path}"
        );
    }
    let refused = ["/var/lib/me/.ssh", "/var/lib/me", "/home/you", "/home"];
    assert_eq!(policy.refused_reads, refused);
    for path in refused {
        assert!(!policy.readable.contains(&path.to_owned()), "{path}");
    }
    let mut named = policy.unreadable.iter().chain(&policy.unwritable);
    assert!(!named.any(|path| path.starts_with("/private") || path == "/Users"));
    assert_eq!(policy.unwritable, ["/tmp/claude"]);
}

#[test]
fn secrets_and_other_runs_cannot_be_read_under_any_profile() {
    for profile in PROFILES {
        let policy = policy_on(&mac(), profile, "/Users/me/support/work/run-a", Wishes::default());
        for path in [
            "/Users/me/.ssh/id_ed25519",
            "/Users/me/.aws/credentials",
            "/Users/me/Library/Keychains/login.keychain-db",
            "/Users/me/support/config.yaml",
            "/Users/me/support/work/run-b/run.sh",
        ] {
            assert!(is_covered(path, &policy.unreadable), "{profile:?} {path}");
            assert!(!is_covered(path, &policy.readable), "{profile:?} {path}");
            assert!(!is_covered(path, &policy.writable), "{profile:?} {path}");
        }
    }
}

#[test]
fn a_run_cannot_change_its_own_settings_or_scripts() {
    let folder = RunFolder::new("/Users/me/support/work/run-a", "/tmp");
    for (host, profile) in PROFILES
        .map(|profile| (mac(), profile))
        .into_iter()
        .chain([(linux(), PROFILES[0])])
    {
        let writable = policy_on(&host, profile, folder.root(), Wishes::default()).writable;
        for path in [
            folder.root().to_owned(),
            folder.settings(),
            folder.script(),
            folder.check(),
            folder.shims(),
            folder.git_template(),
            folder.secrets(),
            folder.sockets().to_owned(),
        ] {
            assert!(!is_covered(&path, &writable), "{profile:?} {path}");
        }
    }
}

/// A known limit: see docs/security.md.
#[test]
fn only_xcode_shares_a_folder() {
    for profile in PROFILES {
        let writable = policy_on(&mac(), profile, "/Users/me/support/work/run-a", Wishes::default()).writable;
        let is_shared = is_covered("/var/f/T/planted", &writable);
        assert_eq!(is_shared, profile == SandboxProfile::Xcode);
        for path in [
            "/var/f/C/planted",
            "/Users/me/Library/org.swift.swiftpm/configuration/mirrors.json",
        ] {
            assert!(!is_covered(path, &writable), "{profile:?} {path}");
        }
    }
}

#[test]
fn the_settings_ask_for_no_more_than_they_have_to() {
    for profile in PROFILES {
        let settings = settings(&policy(profile, &["example.com"]), None).unwrap();
        let keys = |value: &serde_json::Value| -> Vec<String> { value.as_object().unwrap().keys().cloned().collect() };
        assert_eq!(keys(&settings), ["filesystem", "network"]);
        assert_eq!(keys(&settings["network"]), ["allowedDomains", "deniedDomains"]);
        let files = ["allowGitConfig", "allowRead", "allowWrite", "denyRead", "denyWrite"];
        assert_eq!(keys(&settings["filesystem"]), files);
        assert_eq!(settings["network"]["deniedDomains"], serde_json::json!([]));
        assert_eq!(settings["filesystem"]["allowGitConfig"], true);
    }
}

#[test]
fn inspecting_tls_and_bubblewrap_are_in_the_settings_only_when_wanted() {
    let wishes = Wishes {
        inspect_tls: true,
        ..Wishes::default()
    };
    let policy = policy_on(&linux(), SandboxProfile::Node, "/work/run1", wishes);
    let settings = settings(&policy, Some("/work/run1/bin/bwrap")).unwrap();
    assert_eq!(settings["bwrapPath"], "/work/run1/bin/bwrap");
    assert_eq!(settings["network"]["tlsTerminate"], serde_json::json!({}));
    assert_eq!(settings["network"]["requireHostMatch"], true);
    assert_eq!(settings["network"]["refuseOpaqueTunnels"], true);
}

#[test]
fn a_path_that_is_not_absolute_is_refused() {
    let mut policy = policy(SandboxProfile::Generic, &[]);
    policy.writable.push("~/x".to_owned());
    let path = "~/x".to_owned();
    assert_eq!(settings(&policy, None), Err(SandboxProblem::RelativePath { path }));
}

fn roots(program: &str, links: &'static [(&'static str, &'static str)]) -> Vec<String> {
    let rules = ReadRules {
        os: HostOs::MacOs,
        home: "/Users/me",
        support_directory: "/Users/me/support",
        probe: &Links(links),
    };
    tool_roots(&owned(&[program]), &rules)
}

#[test]
fn a_program_opens_where_it_is_installed_but_never_a_home_folder() {
    let prefix = [
        "/Users/me/.n/bin",
        "/Users/me/.n/lib",
        "/Users/me/.n/libexec",
        "/Users/me/.n/include",
    ];
    assert_eq!(roots("/Users/me/.n/bin/node", &[]), prefix);
    let homebrew = "/Users/me/.homebrew/Cellar/node/24/bin/node";
    assert_eq!(roots(homebrew, &[]), ["/Users/me/.homebrew"]);
    let package = [("/usr/local/bin/srt", "/usr/local/lib/node_modules/srt/dist/cli.js")];
    let package: &'static [_] = Box::leak(Box::new(package));
    assert_eq!(
        roots("/usr/local/bin/srt", package),
        [
            "/usr/local/bin",
            "/usr/local/lib",
            "/usr/local/libexec",
            "/usr/local/include",
            "/usr/local/lib/node_modules/srt/dist"
        ]
    );
    // `~/bin` opens and `~` does not, whatever its case.
    let in_home = roots("/Users/ME/bin/node", &[]);
    assert!(in_home.contains(&"/Users/ME/bin".to_owned()) && !in_home.contains(&"/Users/ME".to_owned()));
    assert!(roots("/Users/me/node", &[]).is_empty());
    assert!(roots("node", &[]).is_empty());
}
