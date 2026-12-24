//! `OutsideRunnerBubblewrapTests` and `OutsideRunnerLandlockTests`: what the sandbox shows the runner, over a made-up
//! machine, and the rules on top.

use std::io::Cursor;

use kinhin_outside::bubblewrap::{COMMANDS, Entry, HOSTNAME, HostFiles, Sandbox, Tools, etc_files};
use kinhin_outside::confinement::{CONFINE_ARGUMENT, Confinement};
use kinhin_outside::elf::interpreter;
use kinhin_outside::program::{LOGBACK, java_arguments};
use kinhin_outside::request::SHARE_NAMES;
use kinhin_outside::shims::{TOOLS, script};

use crate::{RUNNER, credential, layout};

const PROGRAM: &str = "/opt/kinhin agents/bitbucket-runner";
const LOADER: &str = "/lib/ld-linux-aarch64.so.1";
const PORT: u16 = 61_443;

/// A machine like Ubuntu, with `/bin` in `/usr/bin` and without `ps`. `lacks` is missing too.
#[derive(Default)]
struct Machine {
    lacks: &'static str,
    has_plain_time: bool,
}

impl HostFiles for Machine {
    fn entry(&self, path: &str) -> Entry {
        match path {
            "/usr/lib" | "/usr/share/zoneinfo" | "/etc/ssl/certs" => Entry::Directory,
            "/lib" => Entry::Link("usr/lib".to_owned()),
            "/etc/ld.so.cache" => Entry::File,
            "/etc/localtime" if self.has_plain_time => Entry::File,
            "/etc/localtime" => Entry::Link("/usr/share/zoneinfo/Europe/Zurich".to_owned()),
            _ => Entry::Missing,
        }
    }

    fn real_file(&self, path: &str) -> Option<String> {
        let name = path.rsplit('/').next().unwrap();
        // `cat` and `env` are only in the other folder.
        let is_there = !["ps", self.lacks].contains(&name) && !["/bin/cat", "/usr/bin/env"].contains(&path);
        let real = if name == "sh" { "dash" } else { name };
        is_there.then(|| format!("/usr/bin/{real}"))
    }

    fn interpreter(&self, _path: &str) -> Option<String> {
        Some(LOADER.to_owned())
    }
}

fn arguments_on(machine: &Machine, program: &str, java: Option<&[&str]>) -> Result<Vec<String>, String> {
    let layout = layout();
    let tools = Tools {
        bubblewrap: "/usr/bin/bwrap".to_owned(),
        socat: "/usr/bin/socat".to_owned(),
        cli: "/opt/kinhin/kinhin".to_owned(),
    };
    let sandbox = Sandbox {
        layout: &layout,
        program,
        runner_folder: RUNNER,
        tools: &tools,
        files: machine,
    };
    let arguments = match java {
        Some(java) => sandbox.runner_arguments(java.iter().map(|&word| word.to_owned()).collect(), PORT),
        None => sandbox.script_arguments("rm -rf \"$1\"/*", vec!["/a b".to_owned()]),
    };
    arguments.map_err(|error| error.to_string())
}

/// The options of bubblewrap, the rules, and the command after them.
fn split(arguments: &[String]) -> (Vec<String>, Confinement, Vec<String>) {
    let end = arguments.iter().position(|argument| argument == "--").unwrap();
    assert_eq!(arguments[end + 1..end + 3], ["/opt/kinhin/kinhin", CONFINE_ARGUMENT]);
    let (rules, command) = Confinement::parse(&arguments[end + 3..]).unwrap();
    (arguments[..end].to_vec(), rules, command)
}

/// What follows each `flag`, in order.
fn pairs<'a>(options: &'a [String], flag: &str) -> Vec<(&'a str, &'a str)> {
    let places = options.windows(3).filter(|words| words[0] == flag);
    places.map(|words| (words[1].as_str(), words[2].as_str())).collect()
}

#[test]
fn the_runner_is_alone_in_its_namespaces() {
    let (options, _, _) = split(&arguments_on(&Machine::default(), PROGRAM, Some(&["-version"])).unwrap());
    for flag in [
        "--unshare-user",
        "--unshare-pid",
        "--unshare-net",
        "--unshare-ipc",
        "--unshare-uts",
        "--unshare-cgroup-try",
        "--die-with-parent",
        "--new-session",
        "--clearenv",
    ] {
        assert!(options.iter().any(|option| option == flag), "{flag}");
    }
    assert!(!options.iter().any(|option| option == "--share-net"));
    assert_eq!(pairs(&options, "--cap-drop")[0].0, "ALL");
    // The root is empty, and read-only once everything is in it.
    let mounted: Vec<_> = pairs(&options, "--tmpfs").iter().map(|(place, _)| *place).collect();
    assert_eq!(mounted, ["/", "/usr/bin", "/bin"]);
    let home = layout().home();
    assert!(options.ends_with(&["--remount-ro", "/", "--chdir", &home].map(str::to_owned)));
}

#[test]
fn it_sees_only_what_java_needs() {
    let layout = layout();
    let (options, _, _) = split(&arguments_on(&Machine::default(), PROGRAM, Some(&[])).unwrap());
    let bound = pairs(&options, "--ro-bind");
    let (system, own): (Vec<_>, Vec<_>) = bound
        .into_iter()
        .partition(|(from, _)| from.starts_with("/usr") || from.starts_with("/etc"));
    let etc: Vec<_> = etc_files(0, 0, "").iter().map(|(name, _)| *name).collect();
    assert_eq!(etc, ["group", "hosts", "nsswitch.conf", "passwd"]);
    let mut expected: Vec<_> = etc
        .iter()
        .map(|name| (format!("{}/{name}", layout.sandbox_etc()), format!("/etc/{name}")))
        .collect();
    let same = [
        PROGRAM.to_owned(),
        layout.shims(),
        layout.home(),
        layout.logback(),
        "/opt/kinhin/kinhin".to_owned(),
        layout.control(),
    ];
    expected.extend(same.map(|path| (path.clone(), path)));
    let own: Vec<_> = own.iter().map(|&(from, to)| (from.to_owned(), to.to_owned())).collect();
    assert_eq!(own, expected);

    let folders: Vec<_> = system.iter().filter(|(_, to)| !to.contains("/bin/")).collect();
    assert_eq!(
        folders,
        [
            &("/usr/lib", "/usr/lib"),
            &("/usr/share/zoneinfo", "/usr/share/zoneinfo"),
            &("/etc/ld.so.cache", "/etc/ld.so.cache"),
            &("/etc/ssl/certs", "/etc/ssl/certs")
        ]
    );
    // Each allowed command that is there, as the file it is.
    let commands: Vec<_> = system.iter().filter(|(_, to)| to.contains("/bin/")).copied().collect();
    let allowed: Vec<_> = COMMANDS
        .into_iter()
        .filter(|name| *name != "/bin/ps")
        .chain(["/usr/bin/socat"])
        .collect();
    assert_eq!(commands.iter().map(|(_, to)| *to).collect::<Vec<_>>(), allowed);
    assert!(commands.contains(&("/usr/bin/dash", "/bin/sh")));
    assert_eq!(
        pairs(&options, "--symlink"),
        [
            ("usr/lib", "/lib"),
            ("/usr/share/zoneinfo/Europe/Zurich", "/etc/localtime"),
            (layout.root(), layout.link())
        ]
    );
    let machine = Machine {
        has_plain_time: true,
        ..Machine::default()
    };
    let (options, rules, _) = split(&arguments_on(&machine, PROGRAM, Some(&[])).unwrap());
    assert!(pairs(&options, "--ro-bind").contains(&("/etc/localtime", "/etc/localtime")));
    assert!(!rules.read.contains(&"/usr/share/zoneinfo".to_owned()));
}

/// `work`, the runner's folder and each share onto itself, in that order, so none can be renamed or replaced.
#[test]
fn the_shares_are_mounted_onto_themselves_after_work() {
    let layout = layout();
    let (options, _, _) = split(&arguments_on(&Machine::default(), PROGRAM, Some(&[])).unwrap());
    let runner = format!("{}/{RUNNER}", layout.work());
    let mut expected = vec![layout.work(), runner.clone()];
    expected.extend(SHARE_NAMES.map(|name| format!("{runner}/{name}")));
    expected.push(layout.temporary());
    let expected: Vec<_> = expected.iter().map(|path| (path.as_str(), path.as_str())).collect();
    assert_eq!(pairs(&options, "--bind"), expected);
    let last_read_only = options.iter().rposition(|option| option == "--ro-bind");
    assert!(options.iter().position(|option| option == "--bind") > last_read_only);
}

#[test]
fn landlock_runs_only_what_is_allowed_and_reads_no_proc() {
    let layout = layout();
    let (_, rules, command) = split(&arguments_on(&Machine::default(), PROGRAM, Some(&["-version"])).unwrap());
    let java = format!("{PROGRAM}/jdk");
    let mut execute: Vec<_> = COMMANDS
        .into_iter()
        .filter(|name| *name != "/bin/ps")
        .map(str::to_owned)
        .collect();
    execute.extend([
        "/usr/bin/socat".to_owned(),
        LOADER.to_owned(),
        java.clone(),
        layout.shims(),
    ]);
    assert_eq!(rules.execute, execute);
    assert_eq!(rules.write, [layout.work(), layout.temporary(), "/dev/null".to_owned()]);
    assert!(
        !rules
            .read
            .iter()
            .any(|path| path == "/" || path == layout.root() || path.starts_with("/proc"))
    );
    assert_eq!(rules.ports, [PORT]);
    let start = format!(
        "/usr/bin/socat TCP-LISTEN:61443,bind=127.0.0.1,fork,reuseaddr UNIX-CONNECT:{}/control/relay & exec '{java}/bin/java' \"$@\"",
        layout.link()
    );
    assert_eq!(command, ["/bin/sh", "-c", &start, "sh", "-version"]);

    // The clean-up between steps needs no network.
    let (options, rules, command) = split(&arguments_on(&Machine::default(), PROGRAM, None).unwrap());
    assert_eq!(command, ["/bin/bash", "-c", "rm -rf \"$1\"/*", "bash", "/a b"]);
    assert_eq!(rules.ports, Vec::<u16>::new());
    assert!(!rules.execute.contains(&"/usr/bin/socat".to_owned()));
    assert!(
        !pairs(&options, "--ro-bind")
            .iter()
            .any(|(_, to)| *to == "/usr/bin/socat")
    );
}

#[test]
fn a_machine_that_cannot_make_the_sandbox_is_refused() {
    for (lacks, java, why) in [
        ("sh", None, "a sandbox for the runner without /bin/sh"),
        ("bash", None, "a sandbox for the runner without /bin/bash"),
        ("socat", Some(&[][..]), "a sandbox for the runner without socat"),
    ] {
        let machine = Machine {
            lacks,
            ..Machine::default()
        };
        let refused = arguments_on(&machine, PROGRAM, java).unwrap_err();
        assert_eq!(refused, format!("kinhin refuses this: {why}"));
    }
    let machine = Machine {
        lacks: "socat",
        ..Machine::default()
    };
    arguments_on(&machine, PROGRAM, None).unwrap();
    let refused = arguments_on(&Machine::default(), "/pro\ngram", Some(&[])).unwrap_err();
    assert_eq!(
        refused,
        "kinhin refuses this: a folder whose path cannot be given to bubblewrap"
    );
}

/// The secret is in nothing that another process can read, and every connection goes through the relay.
#[test]
fn the_secret_is_in_no_argument_and_no_variable() {
    let layout = layout();
    let java = java_arguments(&layout, PROGRAM, &credential(), PORT);
    let words: Vec<_> = java.iter().map(String::as_str).collect();
    let all = arguments_on(&Machine::default(), PROGRAM, Some(&words)).unwrap();
    assert!(!all.iter().any(|argument| argument.contains("s3cr3t")));
    assert!(all.ends_with(&java));
    let link = layout.link();
    assert_eq!(java[0], format!("@{link}/control/arguments"));
    let runner = format!("-Dbitbucket.pipelines.runner.uuid={{{RUNNER}}}");
    let repository = format!("-Dbitbucket.pipelines.runner.repository.uuid={{{RUNNER}}}");
    for argument in [
        "-Dhttp.proxyHost=127.0.0.1",
        "-Dhttps.proxyHost=127.0.0.1",
        "-Dhttp.proxyPort=61443",
        "-Dhttps.proxyPort=61443",
        "-Dbitbucket.pipelines.runner.runtime=macos-tart",
        &runner,
        &repository,
    ] {
        assert!(words.contains(&argument), "{argument}");
    }
    assert!(java.ends_with(&["-jar".to_owned(), format!("{PROGRAM}/bin/runner.jar")]));

    let variables = pairs(&all, "--setenv");
    assert_eq!(
        variables,
        [
            ("HOME", format!("{link}/home").as_str()),
            ("LANG", "C.UTF-8"),
            ("LOGNAME", "kinhin"),
            ("PATH", &format!("{link}/shims:/usr/bin:/bin")),
            ("TMPDIR", &layout.linked_temporary()),
            ("USER", "kinhin"),
        ]
    );
    let mut whole = credential();
    whole.repository.clear();
    assert_eq!(java_arguments(&layout, PROGRAM, &whole, PORT).len(), java.len() - 1);
    // The forge reads the lines of the log by this form.
    assert!(LOGBACK.contains(r"[%date{ISO8601}]%replace([%X{buildLogName}]){'\[\]',''} %message%n%rootException"));
}

#[test]
fn the_sandbox_has_an_etc_of_its_own() {
    let files = etc_files(1001, 1002, "/r/home").map(|(_, text)| text);
    assert_eq!(files[0], "kinhin:x:1002:\n");
    assert!(files[1].starts_with(&format!("127.0.0.1\tlocalhost {HOSTNAME}\n")));
    assert_eq!(files[2], "passwd: files\ngroup: files\nhosts: files\n");
    assert_eq!(files[3], "kinhin:x:1001:1002::/r/home:/bin/sh\n");
}

#[test]
fn a_shim_hands_its_arguments_on() {
    let link = layout().link().to_owned();
    for tool in TOOLS {
        let expected = format!(
            "#!/bin/bash\nexec {link}/shims/relay __outside-runner-relay {link}/control/broker {tool} \"$@\"\n"
        );
        assert_eq!(script(tool, &layout()), expected);
    }
}

#[test]
fn the_rules_come_back_as_given() {
    let words = |words: &[&str]| words.iter().map(|&word| word.to_owned()).collect::<Vec<_>>();
    let rules = Confinement {
        execute: words(&["/bin/sh", "/a b/jdk"]),
        write: words(&["/w"]),
        read: words(&["/usr/lib", "/etc"]),
        ports: vec![PORT],
    };
    let command = words(&["/bin/sh", "-c", "exec \"$@\"", "sh", "--exec", "/x", "--"]);
    let all = [rules.arguments(), words(&["--"]), command.clone()].concat();
    assert_eq!(Confinement::parse(&all).unwrap(), (rules, command));
    for bad in [
        &[][..],
        &["/bin/true"],
        &["--"],
        &["--", "true"],
        &["--exec", "/x"],
        &["--exec"],
        &["--exec", "relative", "--", "/x"],
        &["--write", "relative", "--", "/x"],
        &["--exec", "/a\nb", "--", "/x"],
        &["--read", "/a\u{7F}", "--", "/x"],
        &["--tcp", "0", "--", "/x"],
        &["--tcp", "70000", "--", "/x"],
        &["--tcp", "http", "--", "/x"],
        &["--other", "/x", "--", "/x"],
        &["--exec", "--", "/x"],
        &["--", "/x", "a\0b"],
    ] {
        let refused = Confinement::parse(&words(bad)).unwrap_err().to_string();
        assert!(refused.ends_with(" for __outside-runner-exec"), "{bad:?}: {refused}");
    }
}

/// A 64-bit little-endian ELF header, one entry of `kind` and a `name`.
fn elf(kind: u8, name: &[u8]) -> Vec<u8> {
    let mut bytes = vec![0; 64 + 56];
    bytes[..7].copy_from_slice(b"\x7FELF\x02\x01\x01");
    bytes[32] = 64;
    bytes[54] = 56;
    bytes[56] = 1;
    bytes[64] = kind;
    bytes[64 + 8] = 120;
    bytes[64 + 32..64 + 34].copy_from_slice(&u16::try_from(name.len()).unwrap().to_le_bytes());
    bytes.extend(name);
    bytes
}

#[test]
fn a_program_names_its_loader() {
    let read = |bytes: Vec<u8>| interpreter(&mut Cursor::new(bytes));
    let name = b"/lib64/ld-linux-x86-64.so.2\0";
    assert_eq!(read(elf(3, name)).as_deref(), Some("/lib64/ld-linux-x86-64.so.2"));
    let mut cut = elf(3, name);
    cut.truncate(130);
    for other in [
        cut,
        elf(1, name),
        elf(3, b"relative\0"),
        elf(3, b"\xFF\xFF\0"),
        elf(3, b"/"),
        elf(3, &[b'/'; 5000]),
        b"#!/bin/sh\n".to_vec(),
        vec![0; 200],
    ] {
        assert_eq!(read(other), None);
    }
}
