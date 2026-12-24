//! The real machine: `TelemetryTLSTests` (what reads the file) and the file questions of `SandboxReadRules` in Swift.

use std::fs;
use std::path::Path;

use kinhin_config::{CaFileError, HostProbe, Machine};
use tempfile::{TempDir, tempdir};

/// Two unrelated certificates that sign themselves. Only their form is read, so it does not matter that they expire.
const FIRST_CA: &str = "\
-----BEGIN CERTIFICATE-----
MIIBizCCATGgAwIBAgIUDcpAW/eByB/JkkzLpfENQXmaWB4wCgYIKoZIzj0EAwIw
GzEZMBcGA1UEAwwQa2luaGluIHRlc3QgQ0EgMTAeFw0yNjEyMjQwMzE0NTRaFw0y
OTAzMDMwMzE0NTRaMBsxGTAXBgNVBAMMEGtpbmhpbiB0ZXN0IENBIDEwWTATBgcq
hkjOPQIBBggqhkjOPQMBBwNCAASuddWkMbyritgjpE9w942p9TdeMarusou0ZwWB
wjWE5P5FV5BetUgMGUJXKlGQhUvEkKv6rBAXEWKK94wHkqejo1MwUTAdBgNVHQ4E
FgQU0wPndgY4kCQN8fIFRylXA+QU3RAwHwYDVR0jBBgwFoAU0wPndgY4kCQN8fIF
RylXA+QU3RAwDwYDVR0TAQH/BAUwAwEB/zAKBggqhkjOPQQDAgNIADBFAiAIawhR
XSGGZUkvlkpanFHpsphXzN6VPq1MTkZiJEhv7gIhAPLmwXZQelJWuXRD14eIWL8B
f5qizWjoJ5LVNNTD3oT3
-----END CERTIFICATE-----
";
const SECOND_CA: &str = "\
-----BEGIN CERTIFICATE-----
MIIBizCCATGgAwIBAgIUDijd1CSlXXVrnUAFCaHZycd6Y/IwCgYIKoZIzj0EAwIw
GzEZMBcGA1UEAwwQa2luaGluIHRlc3QgQ0EgMjAeFw0yNjEyMjQwMzE0NTRaFw0y
OTAzMDMwMzE0NTRaMBsxGTAXBgNVBAMMEGtpbmhpbiB0ZXN0IENBIDIwWTATBgcq
hkjOPQIBBggqhkjOPQMBBwNCAATsuHwJ26ybhLxG5bYbXpmBQWKQ60VgALvnypTo
bWg0tueYs47Ixp692ekYeWA8OJrymHtnZ0x5MO4N3AM7svvDo1MwUTAdBgNVHQ4E
FgQUREkbepaTnkpTyP5S6HSaAJASWU0wHwYDVR0jBBgwFoAUREkbepaTnkpTyP5S
6HSaAJASWU0wDwYDVR0TAQH/BAUwAwEB/zAKBggqhkjOPQQDAgNIADBFAiEAoNNz
B32rAp0BrMumcwefmumSssM/aGGDP4ZjLUlcBSwCIBR/G41ojV1NUzk3m3El4bX5
tKwFUWmbxowdbpljdXF8
-----END CERTIFICATE-----
";

fn check(content: &[u8]) -> Result<(), CaFileError> {
    let folder = tempdir().unwrap();
    let path = folder.path().join("ca.pem");
    fs::write(&path, content).unwrap();
    Machine.check_ca_file(text(&path))
}

fn text(path: &Path) -> &str {
    path.to_str().unwrap()
}

/// A temporary folder, and its path without links: on a Mac it is below one.
fn folder() -> (TempDir, String) {
    let folder = tempdir().unwrap();
    let path = Machine.resolve_links(text(folder.path()));
    (folder, path)
}

// testParsesASingleCertificateAndABundle
#[test]
fn a_file_with_certificates_is_good() {
    let windows_lines = FIRST_CA.replace('\n', "\r\n");
    let bundle = format!("# comment\n{FIRST_CA}\n\nnoise between\n{SECOND_CA}\n");
    let with_key = format!("-----BEGIN PRIVATE KEY-----\nnot read\n-----END PRIVATE KEY-----\n{FIRST_CA}");
    let cut_off = format!("{FIRST_CA}-----BEGIN CERTIFICATE-----\nMIIB");
    for content in [FIRST_CA, &windows_lines, &bundle, &with_key, &cut_off] {
        check(content.as_bytes()).unwrap();
    }
    check(&[b"\xFF\xFE\n", FIRST_CA.as_bytes()].concat()).unwrap();
}

// testRejectsFilesWithoutAUsableCertificate
#[test]
fn a_file_without_a_certificate_is_refused() {
    for content in ["", "hello", "-----BEGIN CERTIFICATE-----\naGVsbG8=\n"] {
        let error = check(content.as_bytes()).unwrap_err();
        assert!(matches!(error, CaFileError::NoCertificates(_)), "{content:?}: {error}");
    }
}

// testRejectsFilesWithoutAUsableCertificate
#[test]
fn one_broken_certificate_spoils_the_file() {
    let block = |body: &str| format!("-----BEGIN CERTIFICATE-----\n{body}\n-----END CERTIFICATE-----\n");
    for content in [
        block("not base64 at all!!"),
        block("aGVsbG8="),
        block(""),
        format!("{FIRST_CA}{}", block("aGVsbG8=")),
    ] {
        let error = check(content.as_bytes()).unwrap_err();
        assert!(
            matches!(error, CaFileError::InvalidCertificate(_)),
            "{content:?}: {error}"
        );
    }
}

// testLoadReadsAFileAndNamesTheProblem
#[test]
fn a_file_that_cannot_be_read_is_named() {
    let folder = tempdir().unwrap();
    let missing = folder.path().join("missing.pem");

    let error = Machine.check_ca_file(text(&missing)).unwrap_err();

    let expected = format!("cannot read '{}': ", missing.display());
    assert!(error.to_string().starts_with(&expected), "{error}");
}

#[test]
fn a_time_zone_is_known_by_its_exact_name() {
    for (name, expected) in [
        ("Europe/London", true),
        ("America/Argentina/Buenos_Aires", true),
        ("UTC", true),
        ("Etc/GMT+5", true),
        ("europe/london", false),
        ("Europe/Atlantis", false),
        ("Europe", false),
        ("../Europe/London", false),
        ("/etc/localtime", false),
        ("CET-1CEST", false),
        ("", false),
    ] {
        assert_eq!(Machine.is_time_zone(name), expected, "{name:?}");
    }
}

#[test]
fn a_file_has_one_id_under_all_its_names() {
    let (_folder, root) = folder();
    let [file, same, other, inner] = ["file", "same", "other", "inner"].map(|name| format!("{root}/{name}"));
    fs::write(&file, "content").unwrap();
    fs::hard_link(&file, &same).unwrap();
    fs::write(&other, "content").unwrap();
    fs::create_dir(&inner).unwrap();

    let id = |path: &str| Machine.file_id(path);

    assert!(id(&file).is_some());
    assert_eq!(id(&file), id(&same));
    assert_ne!(id(&file), id(&other));
    assert!(id(&inner).is_some(), "a folder has one too");
    assert_ne!(id(&inner), id(&root));
    assert_eq!(id(&root), id(&format!("{inner}/..")));
    assert_eq!(id(&format!("{root}/missing")), None);
}

#[test]
fn what_does_not_exist_is_kept_as_it_is_written() {
    let (_folder, root) = folder();
    let separator = std::path::MAIN_SEPARATOR;
    let below = format!("{root}{separator}not{separator}there");

    assert_eq!(Machine.resolve_links(&root), root);
    assert_eq!(Machine.resolve_links(&below), below);
    assert_eq!(Machine.resolve_links("not-there/at all"), "not-there/at all");
    assert_eq!(Machine.resolve_links(""), "");
}

#[cfg(unix)]
#[test]
fn links_are_resolved_as_far_as_the_path_exists() {
    use std::os::unix::fs::symlink;

    let (_folder, root) = folder();
    fs::create_dir_all(format!("{root}/real/inner")).unwrap();
    symlink(format!("{root}/real"), format!("{root}/link")).unwrap();
    symlink("link/inner", format!("{root}/second")).unwrap();
    symlink("nowhere", format!("{root}/dangling")).unwrap();
    symlink("loop", format!("{root}/loop")).unwrap();

    for (path, expected) in [
        ("link", "real"),
        ("link/inner", "real/inner"),
        ("second", "real/inner"),
        ("link/new/file", "real/new/file"),
        ("dangling", "dangling"),
        ("loop/file", "loop/file"),
    ] {
        let resolved = Machine.resolve_links(&format!("{root}/{path}"));
        assert_eq!(resolved, format!("{root}/{expected}"), "{path}");
    }
    let id = |path: &str| Machine.file_id(&format!("{root}/{path}"));
    assert_eq!(id("second"), id("real/inner"));
    assert_eq!(id("dangling"), None);
}

#[test]
fn the_time_zones_can_all_be_configured() {
    let zones = Machine::time_zones();
    assert!(zones.is_sorted());
    for zone in ["Europe/Amsterdam", "America/New_York", "UTC"] {
        assert!(zones.iter().any(|name| name == zone), "{zone}");
    }
    assert!(!zones.iter().any(|name| name.starts_with("right/")));
    assert!(Machine.is_time_zone(&Machine::time_zone()));
}
