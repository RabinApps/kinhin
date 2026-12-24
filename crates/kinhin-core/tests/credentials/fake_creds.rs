//! A stand-in for `systemd-creds` that "seals" by writing `SEALED:` in front, so it runs anywhere.

use std::fs;
use std::path::Path;

use kinhin_core::os::{Os, SystemOs};

use super::Host;

pub(crate) const OPT_IN: (&str, &str) = ("KINHIN_TOKEN_SEAL", "systemd-creds");
/// Opens what `encrypt` made.
pub(crate) const DECRYPT: &str = r#"tail -c +8 "$source""#;
pub(crate) const ENCRYPT: &str = r#"(printf 'SEALED:'; cat) > "$target""#;
/// As the real one fails without root before systemd 256.
pub(crate) const NO_HOST_KEY: &str = "echo 'Failed to determine local credential key: Permission denied' >&2; exit 1";

/// Installs one that logs its arguments. `encrypt` and `decrypt` are shell code.
pub(crate) fn install(host: &Host, version: &str, encrypt: &str, decrypt: &str) {
    let script = format!(
        r#"#!/bin/sh
PATH=/usr/bin:/bin
echo "$*" >> '{log}'
for last; do source=$target; target=$last; done
case "$1" in
  --version) {version} ;;
  encrypt) {encrypt} ;;
  decrypt) {decrypt} ;;
esac
"#,
        log = host.root.path().join("calls.log").display()
    );
    let path = tool(host);
    fs::write(&path, script).unwrap();
    SystemOs.set_mode(Path::new(&path), 0o755).unwrap();
}

pub(crate) fn install_working(host: &Host) {
    install(host, "echo 'systemd 256 (256.1)'", ENCRYPT, DECRYPT);
}

pub(crate) fn remove(host: &Host) {
    fs::remove_file(tool(host)).unwrap();
}

/// The arguments of each call so far.
pub(crate) fn calls(host: &Host) -> Vec<String> {
    let log = fs::read_to_string(host.root.path().join("calls.log")).unwrap_or_default();
    log.lines().map(str::to_owned).collect()
}

fn tool(host: &Host) -> std::path::PathBuf {
    host.root.path().join("bin/systemd-creds")
}
