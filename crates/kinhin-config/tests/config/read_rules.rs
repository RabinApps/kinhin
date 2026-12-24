//! What `tasks[].allow_read` may name.

use kinhin_config::{ReadRules, expand_home};
use kinhin_domain::HostOs;

use crate::support::{Disk, load_with};

const WHOLE_HOME: &str = "it would open a whole home folder or more; name a folder inside it";
const OTHER_HOME: &str = "it is another user's home folder";
const KEYS: &str = "it holds or contains keys or kinhin's own files";

/// Why a sandboxed task on this machine may not read `path`, or `None` when it may.
fn refusal(path: &str, os: HostOs, disk: &Disk) -> Option<String> {
    let text = format!(
        "docker: {{image: i}}\ntasks: [{{name: t, run: x, isolation: shared, runtime: sandboxed, allow_read: \
         ['{path}']}}]"
    );
    let error = load_with(&text, os, disk).err()?.to_string();
    let prefix = format!("config: tasks[0].allow_read has '{path}': ");
    Some(error.strip_prefix(&prefix).expect(&error).to_owned())
}

fn assert_refusals(os: HostOs, disk: &Disk, cases: &[(&str, Option<&str>)]) {
    for (path, expected) in cases {
        assert_eq!(refusal(path, os, disk).as_deref(), *expected, "{path}");
    }
}

// Swift: SandboxReadRulesTests.testAllowReadRefusesHomeFoldersKeysAndKinhinsFiles, testAllowReadInTheConfig.
#[test]
fn homes_keys_and_kinhins_files_stay_closed() {
    assert_refusals(
        HostOs::MacOs,
        &Disk::default(),
        &[
            ("/", Some(WHOLE_HOME)),
            ("/Users", Some(WHOLE_HOME)),
            ("/users/ME", Some(WHOLE_HOME)),
            ("/Users/me", Some(WHOLE_HOME)),
            ("~", Some(WHOLE_HOME)),
            ("/Users/other", Some(OTHER_HOME)),
            ("/Users/me/.ssh", Some(KEYS)),
            ("~/.ssh", Some(KEYS)),
            ("/Users/me/.SSH/id_ed25519", Some(KEYS)),
            ("/Users/me/Library", Some(KEYS)),
            ("/Users/me/Library/Keychains", Some(KEYS)),
            ("/Users/me/Library/Application Support", Some(KEYS)),
            ("/Users/me/Library/Application Support/Kinhin", Some(KEYS)),
            ("/Users/me/Library/Application Support/Kinhin/state", Some(KEYS)),
            ("/Users/me/Projects", None),
            ("~/Projects", None),
            ("/Users/me/.cargo/bin", None),
            ("/Users/me/.ssh-tools", None),
            ("/Users/other/shared", None),
            ("/Volumes/Build/sdk", None),
            ("/home/other", None),
        ],
    );
}

// Not in the Swift tests: SandboxReadRules.refusal with `isMacOS: false`.
#[test]
fn linux_has_other_homes_and_keys() {
    assert_refusals(
        HostOs::Linux,
        &Disk::default(),
        &[
            ("/home", Some(WHOLE_HOME)),
            ("/home/me", Some(WHOLE_HOME)),
            ("/home/other", Some(OTHER_HOME)),
            ("~/.ssh/id", Some(KEYS)),
            ("~/.gnupg", Some(KEYS)),
            ("~/.local", Some(KEYS)),
            ("~/.local/share/kinhin/state", Some(KEYS)),
            ("~/Projects", None),
            ("/Users/other", None),
        ],
    );
}

// Swift: SandboxReadRulesTests.testOtherSpellingsOfARefusedFolderAreRefused.
#[test]
fn another_spelling_does_not_help() {
    assert_refusals(
        HostOs::MacOs,
        &Disk::default(),
        &[
            ("/System/Volumes", Some(WHOLE_HOME)),
            ("/System/Volumes/Data", Some(WHOLE_HOME)),
            ("/System/Volumes/Data/Users", Some(WHOLE_HOME)),
            ("/system/volumes/data/Users/me", Some(WHOLE_HOME)),
            ("/System/Volumes/Data/Users/me/.ssh", Some(KEYS)),
            ("//Users//me/.ssh", Some(KEYS)),
            ("/Users/me//.ssh/", Some(KEYS)),
            ("/Users/me/", Some(WHOLE_HOME)),
            ("/Users/me/.\u{17F}sh", Some(KEYS)),
            ("/User\u{17F}/me", Some(WHOLE_HOME)),
            ("/USERS/other", Some(OTHER_HOME)),
            ("/System", None),
            ("/System/Library", None),
            ("/System/Volumes/Data/Users/me/Projects", None),
            ("//opt//sdk", None),
        ],
    );
}

// Swift: SandboxReadRulesTests.testLinksAndFileIDsOfARefusedFolderAreRefused.
#[test]
fn another_name_on_the_disk_does_not_help() {
    let disk = Disk {
        files: &[
            ("/Users/me", 2),
            ("/Users/me/.ssh", 7),
            ("/.vol/1/2", 2),
            ("/.vol/1/7", 7),
            ("/.vol/1/9", 9),
        ],
        links: &[("/links/keys", "/Users/me/.ssh"), ("/links/home", "/Users/me")],
    };
    assert_refusals(
        HostOs::MacOs,
        &disk,
        &[
            ("/links/keys", Some(KEYS)),
            ("/links/keys/id", Some(KEYS)),
            ("/links/home", Some(WHOLE_HOME)),
            ("/links/home/.ssh", Some(KEYS)),
            // It is not there yet.
            ("/links/home/Library/Keychains", Some(KEYS)),
            ("/.vol/1/7", Some(KEYS)),
            ("/.vol/1/7/id", Some(KEYS)),
            ("/.vol/1/2", Some(WHOLE_HOME)),
            ("/.vol/1/2/.ssh", Some(KEYS)),
            ("/links/home/Projects", None),
            ("/.vol/1/2/Projects", None),
            ("/.vol/1/9", None),
        ],
    );
}

// The sandbox asks the same rules when a task runs.
#[test]
fn a_folder_holds_the_home_folder_whatever_its_case() {
    let disk = Disk::default();
    let rules = ReadRules {
        os: HostOs::MacOs,
        home: "/Users/me",
        support_directory: "/Users/me/support",
        probe: &disk,
    };
    for (path, holds_home) in [
        ("/", true),
        ("/users/ME/", true),
        ("/Users/me/bin", false),
        ("/Users/m", false),
    ] {
        assert_eq!(rules.holds_home(path), holds_home, "{path}");
    }
    assert_eq!(rules.keys(), ["/Users/me/.ssh", "/Users/me/Library/Keychains"]);
    assert_eq!(expand_home("~/bin", rules.home), "/Users/me/bin");
    assert_eq!(expand_home("~you/bin", rules.home), "~you/bin");
}
