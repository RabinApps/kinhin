//! The file a setup starts from.

use kinhin_config::{Edit, EntryList, Setting, edit, template};
use kinhin_domain::{HostArch, HostFacts, HostOs};

use crate::support::{host, read_on};

/// The multi-line string in a Swift file under `Sources/KinhinKit/Config`, as Swift reads it.
fn swift_text(source: &str) -> String {
    let source = source.replace('\r', "");
    let text = source.split("\"\"\"\n").nth(1).unwrap();
    let lines = text.lines().map(|line| line.strip_prefix("        ").unwrap_or(line));
    let mut lines: Vec<&str> = lines.collect();
    // The indentation of the closing quotes.
    assert_eq!(lines.pop(), Some(""));
    lines.join("\n") + "\n"
}

// `ConfigLoader.template`
#[test]
fn it_is_what_swift_writes() {
    let mac = swift_text(include_str!(
        "../../../../Sources/KinhinKit/Config/ConfigTemplate.swift"
    ));
    assert_eq!(template(&host(HostOs::MacOs)), mac);
    let linux = include_str!("../../../../Sources/KinhinKit/Config/ConfigTemplate+Linux.swift");
    let linux = swift_text(linux).replace("\\(platform.runnerLabel)", "arm64");
    assert_eq!(template(&host(HostOs::Linux)), linux);
}

#[test]
fn windows_has_a_text_of_its_own() {
    let intel = HostFacts {
        arch: HostArch::X86_64,
        ..host(HostOs::Windows)
    };
    let text = template(&intel);
    assert!(text.contains("# Windows hosts run jobs") && text.contains("%LOCALAPPDATA%"));
    assert!(text.contains(r#"labels: ["self-hosted", "linux", "x64"]"#) && !text.contains(['{', '\r']));
}

#[test]
fn it_loads_and_takes_an_account() {
    let account = Edit::Add {
        list: EntryList::Accounts,
        name: "github".to_owned(),
        values: [("forge", "github"), ("scope", "acme/api")]
            .map(|(key, value)| (key.to_owned(), Some(Setting::Text(value.to_owned()))))
            .to_vec(),
    };
    for os in [HostOs::MacOs, HostOs::Linux, HostOs::Windows] {
        let text = template(&host(os));
        assert!(read_on(&text, os).unwrap().accounts.is_empty());
        let edited = edit(&text, std::slice::from_ref(&account)).unwrap();
        assert_eq!(read_on(&edited, os).unwrap().accounts.len(), 1);
    }
}
