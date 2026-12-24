//! What one sandboxed run may touch. `SandboxPolicy.swift` and the folders of `SandboxReadRules.swift`.

use kinhin_config::{HostProbe, ReadRules, SandboxProfile, expand_home};
use kinhin_domain::HostOs;

use super::{RunFolder, tool_roots};

/// The paths of a machine that its policies name, all absolute.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SandboxHost {
    /// Which folders are closed: those of a Mac, or those of Linux.
    pub os: HostOs,
    /// The home of the user, never that of the task.
    pub home: String,
    /// The folder with kinhin's own files.
    pub support_directory: String,
    /// The temporary folder that macOS has for each user, which all of their programs share. Empty on Linux.
    pub darwin_temp: String,
    /// The run has no connection to `launchd`, as that of a sandbox user.
    pub is_detached: bool,
}

impl SandboxHost {
    fn rules<'a>(&'a self, probe: &'a dyn HostProbe) -> ReadRules<'a> {
        ReadRules {
            os: self.os,
            home: &self.home,
            support_directory: &self.support_directory,
            probe,
        }
    }
}

/// What a task asks for on top of its profile.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Wishes {
    /// `network`: more hosts.
    pub hosts: Vec<String>,
    /// `allow_read`: more to read. What would open keys or a home folder is left out.
    pub reads: Vec<String>,
    /// `inspect_tls`.
    pub inspect_tls: bool,
    /// The programs that the run needs.
    pub programs: Vec<String>,
    /// Folders with other runs. It can only read its own part.
    pub isolated_from: Vec<String>,
}

/// What one run may touch. It reads what is not closed here, and writes and reaches only what is opened. Every path is
/// absolute.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SandboxPolicy {
    /// What it cannot read.
    pub unreadable: Vec<String>,
    /// What it reads after all, inside of that.
    pub readable: Vec<String>,
    /// What it can write.
    pub writable: Vec<String>,
    /// What it cannot write even so.
    pub unwritable: Vec<String>,
    /// The hosts it reaches. Without any it has no network.
    pub hosts: Vec<String>,
    /// The proxy looks into HTTPS and refuses a request that is meant for another host than it is sent to.
    pub inspects_tls: bool,
    /// The entries of `allow_read` that stay closed.
    pub refused_reads: Vec<String>,
}

/// Home folders, other disks, and the temporary folders that programs share.
const CLOSED_ON_A_MAC: [&str; 5] = [
    "/Users",
    "/Volumes",
    "/private/tmp",
    "/private/var/tmp",
    "/private/var/folders",
];

/// The same for Linux, and `/run`, with the sockets of other programs. A run has a `/dev` and a `/proc` of its own.
const CLOSED_ON_LINUX: [&str; 8] = ["/home", "/root", "/media", "/mnt", "/srv", "/tmp", "/var/tmp", "/run"];

/// Without `launchd` there is no temporary folder of the user, and what links Swift programs makes its own here. The
/// second entry is what is in it.
const DETACHED_LINKER: [&str; 2] = [
    "/private/tmp/TemporaryDirectory.*",
    "/private/tmp/TemporaryDirectory.*/**/*",
];

impl SandboxPolicy {
    /// The variables that a run gets of those of kinhin.
    pub const ENVIRONMENT: [&str; 4] = ["LANG", "LC_ALL", "LC_CTYPE", "TERM"];

    /// What no run on `host` can read, whoever started it.
    fn closed(host: &SandboxHost, keys: &[String]) -> Vec<String> {
        let owned = |folders: &[&str]| -> Vec<String> { folders.iter().map(ToString::to_string).collect() };
        // The keys are named again: a path in a folder that is opened stays closed only when it is.
        if host.os == HostOs::MacOs {
            [owned(&CLOSED_ON_A_MAC), keys.to_vec(), owned(&["/private/tmp/claude"])].concat()
        } else {
            // The home by its name too: on Linux it can be anywhere.
            [owned(&CLOSED_ON_LINUX), vec![host.home.clone()], keys.to_vec()].concat()
        }
    }

    /// The policy of `profile` for the run in `folder`.
    #[must_use]
    pub fn new(
        profile: SandboxProfile,
        folder: &RunFolder,
        host: &SandboxHost,
        wishes: &Wishes,
        probe: &dyn HostProbe,
    ) -> Self {
        let rules = host.rules(probe);
        let is_mac = host.os == HostOs::MacOs;
        let mut writable = vec![folder.work(), folder.home(), folder.temporary()];
        let mut hosts: Vec<String> = Vec::new();
        let mut shared: Vec<String> = Vec::new();
        // `srt` opens this for every command, so that runs could talk through it.
        let mut unwritable = vec!["/tmp/claude".to_owned()];
        if is_mac {
            unwritable.push("/private/tmp/claude".to_owned());
        }
        let has_temp = !host.darwin_temp.is_empty();
        // Where `git` and the other programs that Xcode stands in for look up what to run, for the user too.
        let tool_cache = format!("{}/xcrun_db", host.darwin_temp);
        match profile {
            SandboxProfile::Generic => {}
            SandboxProfile::Node => hosts.push("registry.npmjs.org".to_owned()),
            SandboxProfile::Xcode => {
                writable.push(folder.derived_data());
                // What links is started without the variables of the run, and `xcodebuild` writes here whatever `TMPDIR`
                // says.
                if has_temp {
                    shared.push(host.darwin_temp.clone());
                    unwritable.push(tool_cache.clone());
                    // `srt` does not follow the link `/var` for a path that does not exist yet.
                    if tool_cache.starts_with("/var/") {
                        unwritable.push(format!("/private{tool_cache}"));
                    }
                }
                if host.is_detached {
                    shared.extend(DETACHED_LINKER.map(str::to_owned));
                }
                writable.extend(shared.iter().cloned());
            }
        }
        for host in &wishes.hosts {
            if !hosts.contains(host) {
                hosts.push(host.clone());
            }
        }
        let reads = wishes.reads.iter().map(|path| expand_home(path, &host.home));
        let (reads, refused_reads): (Vec<_>, Vec<_>) = reads.partition(|path| rules.refusal(path).is_none());
        let own = if is_mac {
            vec![folder.root().to_owned()]
        } else {
            folder.read_only().to_vec()
        };
        // Without it the programs of Xcode complain at every call.
        let tool_cache = has_temp.then_some(tool_cache).into_iter().collect();
        Self {
            unreadable: [
                Self::closed(host, &rules.keys()),
                vec![host.support_directory.clone()],
                wishes.isolated_from.clone(),
                vec![folder.outside_marker()],
            ]
            .concat(),
            readable: [own, shared, tool_cache, tool_roots(&wishes.programs, &rules), reads].concat(),
            writable,
            unwritable,
            hosts,
            inspects_tls: wishes.inspect_tls,
            refused_reads,
        }
    }
}
