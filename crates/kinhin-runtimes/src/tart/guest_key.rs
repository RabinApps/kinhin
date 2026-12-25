//! The SSH key with which kinhin gets into its VMs. `GuestSSHKey.swift`.
//!
//! The images on which others are based trust no key, and kinhin never sends a password. So the image that kinhin makes
//! gets this key, over Tart's guest agent, and every VM is a clone of that.

use std::path::{Path, PathBuf};
use std::time::Duration;

use kinhin_bootstrap::vm_image::trust_key_script;
use kinhin_core::private_file::create_private_directory;
use kinhin_core::state_file::read_bounded;
use kinhin_domain::{InstanceId, RuntimeError};
use tokio_util::sync::CancellationToken;

use super::TartRuntime;
use super::ssh::USER;
use crate::Error;
use crate::tool::Tool;

/// Never the one of a folder on `PATH`.
const KEYGEN: &str = "/usr/bin/ssh-keygen";
const TIMEOUT: Duration = Duration::from_secs(30);
/// How long the guest agent may take for the key.
const INSTALL: Duration = Duration::from_mins(1);
/// More than any public key has.
const MAX_BYTES: u64 = 16 * 1024;

/// The one line of a public key: its kind, the key, and one plain word as a comment.
fn public_key(text: &str) -> Option<String> {
    let line = text.trim();
    let mut words = line.split(' ');
    let is_kind = matches!(words.next(), Some("ssh-ed25519" | "ssh-rsa"));
    let is_key = |word: &str| {
        let is_digit = |byte: u8| byte.is_ascii_alphanumeric() || b"+/=".contains(&byte);
        !word.is_empty() && word.bytes().all(is_digit)
    };
    let is_comment = |word: &str| {
        let is_plain = |byte: u8| byte.is_ascii_alphanumeric() || b"._@-".contains(&byte);
        !word.is_empty() && word.bytes().all(is_plain)
    };
    let is_whole = is_kind && words.next().is_some_and(is_key) && words.next().is_none_or(is_comment);
    (is_whole && words.next().is_none()).then(|| line.to_owned())
}

impl TartRuntime {
    /// Lets the holder of the key `public` into the VM.
    pub(super) async fn trust_key(
        &self,
        id: &InstanceId,
        public: &str,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        let script = trust_key_script(USER, public);
        let command = ["exec", id.as_str(), "bash", "-c", &script];
        self.tart(command, INSTALL, cancel).await.map(drop)
    }

    /// The public half of the key that `ssh` gets here. Without one a new one is made; one that is there is never changed.
    pub(super) async fn guest_public_key(&self, cancel: &CancellationToken) -> Result<String, RuntimeError> {
        let keygen = Tool::new(PathBuf::from(KEYGEN), self.services.clone());
        if let Some(private) = self.guest_key() {
            let public = private.with_added_extension("pub");
            if self.host.files.metadata(&public).is_ok() {
                return self.read_public_key(&public);
            }
            let file = private.display().to_string();
            let told = keygen.command(["-y", "-f", &file], TIMEOUT);
            let told = keygen.run(&told, cancel).await?;
            let told = keygen.require(told, format!("reading the public key of {file}"))?;
            return checked(&told.stdout);
        }
        let folder = self.host.home.join(".tart/ssh");
        create_private_directory(&*self.host.files, &folder).map_err(|error| unusable(&error))?;
        let private = folder.join("id_ed25519");
        let file = private.display().to_string();
        // Without a passphrase: kinhin has to use it while nobody is there.
        let options = ["-q", "-t", "ed25519", "-N", "", "-C", "kinhin-guest", "-f", &file];
        let created = keygen.run(&keygen.command(options, TIMEOUT), cancel).await?;
        keygen.require(created, format!("making an SSH key in {}", folder.display()))?;
        let text = format!("created the guest SSH key {file}");
        self.services.log.info("image", &text);
        self.read_public_key(&private.with_added_extension("pub"))
    }

    fn read_public_key(&self, file: &Path) -> Result<String, RuntimeError> {
        let text = read_bounded(&*self.host.files, file, MAX_BYTES).map_err(|error| unusable(&error))?;
        checked(&String::from_utf8_lossy(&text))
    }
}

fn checked(text: &str) -> Result<String, RuntimeError> {
    let problem = "it is not a single ssh-ed25519 or ssh-rsa line";
    public_key(text).ok_or_else(|| Error::GuestKey(problem.to_owned()).into())
}

fn unusable(error: &kinhin_core::Error) -> RuntimeError {
    Error::GuestKey(error.to_string()).into()
}

#[cfg(test)]
mod tests {
    use super::*;

    // GuestSSHKeyTests.testValidationAcceptsOneKeyLineAndRejectsAnythingElse
    #[test]
    fn only_one_plain_line_is_a_key() {
        let key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIExample kinhin-guest";
        assert_eq!(public_key(&format!("{key}\n")).as_deref(), Some(key));
        assert_eq!(public_key("ssh-rsa AAAA+/==").as_deref(), Some("ssh-rsa AAAA+/=="));
        for bad in [
            "",
            "ssh-dss AAAA",
            "ssh-ed25519",
            "ssh-ed25519  kinhin",
            "ssh-ed25519 AAAA'; rm -rf / #",
            "ssh-ed25519 AAAA kinhin guest",
            "ssh-ed25519 AAAA it's",
            "ssh-ed25519 AAAA\nssh-ed25519 BBBB",
            "ssh-ed25519 AAAA kinhin\nssh-ed25519 BBBB",
        ] {
            assert_eq!(public_key(bad), None, "{bad}");
        }
    }
}
