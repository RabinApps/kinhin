//! `OutsideRunnerSandboxTests`: what the profile says. Only a Mac can say what that does.

use kinhin_outside::layout::Layout;
use kinhin_outside::seatbelt::{LAUNCHER, environment, launcher_arguments, profile};

use crate::{RUNNER, instance, layout};

const PROGRAM: &str = "/opt/runner";

fn rules(text: &str, start: &str) -> String {
    let (_, rest) = text.split_once(start).unwrap();
    rest.split("\n(").next().unwrap().to_owned()
}

#[test]
fn the_runner_reaches_only_what_is_named() {
    let layout = layout();
    let text = profile(&layout, PROGRAM, RUNNER, 4321).unwrap();
    assert!(text.starts_with("(version 1)\n(deny default)\n"));
    let root = "/srv/with space/kinhin-1-ab";
    let work = layout.work();

    let writes = rules(&text, "(allow file-write* ");
    assert_eq!(
        writes,
        format!(
            r#"(subpath "{work}") (subpath "{}") (literal "/dev/null"))
; The helper hands these folders to a step's guest: none of them may turn into a link after it has looked."#,
            layout.temporary()
        )
    );
    let fixed = format!(r#"(deny file-write* (literal "{work}") (literal "{work}/{RUNNER}"))"#);
    assert!(text.contains(&fixed), "{text}");
    for share in ["build", "tmp"] {
        assert!(rules(&text, "(deny file-write-create ").contains(&format!(r#"(literal "{work}/{RUNNER}/{share}")"#)));
    }

    let reads = rules(&text, "(allow file-read* ");
    for own in [
        format!(r#"(subpath "{work}")"#),
        format!(r#"(subpath "{PROGRAM}")"#),
        format!(r#"(literal "{}")"#, layout.inside_marker()),
        format!(r#"(literal "{}")"#, layout.secret_arguments()),
    ] {
        assert!(reads.contains(&own), "{own}");
    }
    // Neither what tells it from other processes, its own profile, the credential of the start, nor this user's files.
    for other in [
        layout.outside_marker(),
        layout.profile(),
        layout.spec(),
        layout.state(),
        "/Users".to_owned(),
        "/Library/Keychains".to_owned(),
    ] {
        assert!(!text.contains(&format!("\"{other}\"")), "{other}");
    }
    assert!(!text.contains(&format!(r#"(subpath "{root}")"#)));

    // One port, the broker and the resolver.
    let out: Vec<_> = text.lines().filter(|line| line.contains("network")).collect();
    // By where it is, not by the link that leads there.
    let broker = format!("{root}/control/broker");
    let sockets =
        format!(r#"(allow network-outbound (literal "/private/var/run/mDNSResponder") (literal "{broker}"))"#);
    assert_eq!(
        out,
        [r#"(allow network-outbound (remote tcp "*:4321"))"#, sockets.as_str()]
    );

    let runs = rules(&text, "(allow process-exec\n");
    let java = format!(r#"(literal "{PROGRAM}/jdk/Contents/Home/bin/java")"#);
    assert!(runs.contains(&java) && runs.contains(&format!(r#"(subpath "{}")"#, layout.shims())));
    for tool in ["python3", "perl", "osascript", "curl", "open", "security"] {
        assert!(!runs.contains(tool), "{tool}");
    }
    // A lookup of a path asks about each folder on the way, by its name only.
    let above = rules(&text, "(allow file-read-metadata ");
    for folder in ["/", "/srv", "/srv/with space", root, layout.link()] {
        assert!(above.contains(&format!(r#"(literal "{folder}")"#)), "{folder}");
    }
}

/// `launchd` and Apple events would start something outside the sandbox.
#[test]
fn nothing_else_of_the_mac_is_allowed() {
    let text = profile(&layout(), PROGRAM, RUNNER, 1).unwrap();
    for right in [
        "mach-lookup",
        "appleevent-send",
        "network-inbound",
        "network-bind",
        "iokit",
        "ipc-posix",
    ] {
        assert!(!text.contains(right), "{right}");
    }
    let allowed = text.lines().filter(|line| line.starts_with("(allow"));
    assert_eq!(allowed.count(), 11);
}

#[test]
fn a_path_stays_one_word_or_is_refused() {
    let odd = Layout::new(instance(), r#"/srv/a"b\c"#, "/run").unwrap();
    let text = profile(&odd, PROGRAM, RUNNER, 1).unwrap();
    assert!(text.contains(r#"(subpath "/srv/a\"b\\c/"#), "{text}");
    for program in ["relative", "/a\nb", ""] {
        let refused = profile(&odd, program, RUNNER, 1).unwrap_err().to_string();
        let why = "a folder whose path cannot be written into a sandbox profile";
        assert_eq!(refused, format!("kinhin refuses this: {why}"));
    }
    // Wherever a bad one comes from.
    profile(&odd, PROGRAM, "a\nb", 1).unwrap_err();
}

#[test]
fn it_starts_java_with_little_else() {
    let layout = layout();
    assert_eq!(LAUNCHER, "/usr/bin/sandbox-exec");
    assert_eq!(
        launcher_arguments(&layout, PROGRAM, vec!["-version".to_owned()]),
        [
            "-f",
            "/srv/with space/kinhin-1-ab/runner.sb",
            "/opt/runner/jdk/Contents/Home/bin/java",
            "-version"
        ]
    );
    let link = layout.link();
    let expected = [
        ("HOME", format!("{link}/home")),
        ("LANG", "en_US.UTF-8".to_owned()),
        ("LOGNAME", "me".to_owned()),
        ("PATH", format!("{link}/shims:/usr/bin:/bin:/usr/sbin:/sbin")),
        ("TMPDIR", layout.linked_temporary()),
        ("USER", "me".to_owned()),
    ];
    assert_eq!(environment(&layout, "me"), expected);
}
