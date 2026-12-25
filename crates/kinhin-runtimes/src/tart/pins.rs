//! The SSH host keys of the VMs. `GuestHostKeyPinning.swift`.
//!
//! Every VM is a clone of one image, so all of them would show the same key, and on a shared network a hostile VM could answer on
//! the address of another one and get its registration. So each VM makes a new key, tells it over Tart's guest agent,
//! and SSH accepts no other one. The key is in a file for each VM, so that it is still known when kinhin starts again. It is the
//! file of the Swift engine.

use std::collections::BTreeSet;
use std::io;
use std::path::PathBuf;
use std::sync::{Arc, Mutex, PoisonError};
use std::time::Duration;

use kinhin_core::os::{FileKind, Os};
use kinhin_core::private_file::{create_private_directory, require_trusted_owner, write_private_file};
use kinhin_core::state_file::read_bounded;
use kinhin_domain::{InstanceId, RuntimeError};
use tokio::time::Instant;
use tokio_util::sync::CancellationToken;

use super::TartRuntime;
use super::provision::pause;
use crate::Error;

/// Runs in the VM over the guest agent: new keys, and the public one is printed. On Linux `sshd` starts again; macOS starts
/// one for each connection.
const ROTATE: &str = "\
set -e
sudo rm -f /etc/ssh/ssh_host_*_key /etc/ssh/ssh_host_*_key.pub
sudo ssh-keygen -A >/dev/null 2>&1
sudo systemctl restart ssh >/dev/null 2>&1 || sudo systemctl restart sshd >/dev/null 2>&1 || true
cat /etc/ssh/ssh_host_ed25519_key.pub";
const ROTATE_TIMEOUT: Duration = Duration::from_mins(2);
/// How long the guest agent is asked. A VM can have its address long before the agent answers.
const WINDOW: Duration = Duration::from_secs(90);
const INTERVAL: Duration = Duration::from_secs(2);
/// More than any file of [`Pins`] has.
const MAX_BYTES: u64 = 4096;
/// Only the user of kinhin.
const OTHERS: u32 = 0o077;

/// The `ssh-ed25519 <base64>` in what the VM printed, without the comment.
fn host_key(output: &str) -> Option<String> {
    let key = |line: &str| {
        let mut words = line.split_whitespace();
        let (kind, key) = (words.next()?, words.next()?);
        let digits = key.trim_end_matches('=');
        let is_digit = |byte: u8| byte.is_ascii_alphanumeric() || matches!(byte, b'+' | b'/');
        let is_key = !digits.is_empty() && key.len() - digits.len() <= 2 && digits.bytes().all(is_digit);
        (kind == "ssh-ed25519" && is_key).then(|| format!("{kind} {key}"))
    };
    output.lines().rev().find_map(key)
}

/// The keys of the VMs, as files that `ssh` reads.
pub(super) struct Pins {
    files: Arc<dyn Os>,
    state: PathBuf,
    /// The VMs that nothing connects to without a pin. Kept when a VM is gone: a log that is still followed must not
    /// connect to who has its address then. No name is used twice.
    required: Mutex<BTreeSet<InstanceId>>,
}

impl Pins {
    pub(super) const fn new(files: Arc<dyn Os>, state: PathBuf) -> Self {
        Self {
            files,
            state,
            required: Mutex::new(BTreeSet::new()),
        }
    }

    fn file(&self, id: &InstanceId) -> PathBuf {
        self.state.join("known-hosts").join(format!("{id}.known_hosts"))
    }

    /// Where a connection without a verified key is noted, for the doctor.
    fn marker(&self) -> PathBuf {
        self.state.join("ssh-hostkey-unpinned")
    }

    pub(super) fn require(&self, id: &InstanceId) {
        let mut required = self.required.lock().unwrap_or_else(PoisonError::into_inner);
        required.insert(id.clone());
    }

    fn is_required(&self, id: &InstanceId) -> bool {
        let required = self.required.lock().unwrap_or_else(PoisonError::into_inner);
        required.contains(id)
    }

    /// The options of `ssh` about the key of the VM. Without a pin it takes any key, unless a pin is required.
    ///
    /// A file that is not as kinhin wrote it is an error also then: someone changed it, and an unverified connection is what
    /// that would be for.
    pub(super) fn options(&self, id: &InstanceId) -> Result<Vec<String>, Error> {
        let is_pinned = self.is_pinned(id).map_err(|error| Error::HostKey {
            instance: id.clone(),
            reason: format!("the stored key cannot be used: {error}"),
        })?;
        let options = if is_pinned {
            // `ssh` splits the value at spaces, which the support folder has, and fills in what follows a `%`.
            let file = self.file(id).display().to_string().replace('%', "%%");
            vec![
                "StrictHostKeyChecking=yes".to_owned(),
                format!("HostKeyAlias={id}"),
                format!("UserKnownHostsFile=\"{file}\""),
                "GlobalKnownHostsFile=/dev/null".to_owned(),
                "HostKeyAlgorithms=ssh-ed25519".to_owned(),
                "UpdateHostKeys=no".to_owned(),
            ]
        } else if self.is_required(id) {
            return Err(Error::HostKeyNotPinned(id.clone()));
        } else {
            vec![
                "StrictHostKeyChecking=no".to_owned(),
                "UserKnownHostsFile=/dev/null".to_owned(),
            ]
        };
        Ok(options)
    }

    /// Whether the key of the VM is known, also from an earlier kinhin.
    pub(super) fn is_pinned(&self, id: &InstanceId) -> Result<bool, kinhin_core::Error> {
        let file = self.file(id);
        let info = match self.files.symlink_metadata(&file) {
            Err(error) if error.kind() == io::ErrorKind::NotFound => return Ok(false),
            info => info?,
        };
        let is_own = info.owner == self.files.effective_user() && info.mode & OTHERS == 0;
        if info.kind != FileKind::Regular || !is_own {
            return Err(io::Error::other("not a private file of this user").into());
        }
        require_trusted_owner(&*self.files, &self.state.join("known-hosts"))?;
        let bytes = read_bounded(&*self.files, &file, MAX_BYTES)?;
        let text = String::from_utf8_lossy(&bytes);
        let key = text.split_once(' ').and_then(|(_, key)| host_key(key));
        if key.is_none_or(|key| text != line(id, &key)) {
            return Err(io::Error::other("not a line that kinhin wrote").into());
        }
        Ok(true)
    }

    fn pin(&self, id: &InstanceId, key: &str) -> Result<(), kinhin_core::Error> {
        create_private_directory(&*self.files, &self.state.join("known-hosts"))?;
        write_private_file(&*self.files, line(id, key).as_bytes(), &self.file(id))
    }

    pub(super) fn forget(&self, id: &InstanceId) -> io::Result<()> {
        self.remove(&self.file(id))
    }

    fn remove(&self, file: &std::path::Path) -> io::Result<()> {
        match self.files.remove_file(file) {
            Err(error) if error.kind() == io::ErrorKind::NotFound => Ok(()),
            result => result,
        }
    }

    fn mark(&self, id: &InstanceId, reason: &str) -> Result<(), kinhin_core::Error> {
        let note = format!("{id}: {reason}\n");
        create_private_directory(&*self.files, &self.state)
            .and_then(|()| write_private_file(&*self.files, note.as_bytes(), &self.marker()))
    }
}

fn line(id: &InstanceId, key: &str) -> String {
    format!("{id} {key}\n")
}

impl TartRuntime {
    /// Gives the VM a host key of its own and pins it. The guest agent starts after the VM has an address, so it is asked
    /// for a while.
    ///
    /// When it never answers, a strict VM is not used, and any other one without verifying it, as in Swift. One that was
    /// pinned before stays so: `ssh` still refuses any other key.
    pub(super) async fn pin_host_key(
        &self,
        id: &InstanceId,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        let log = &self.services.log;
        let until = Instant::now() + timeout.min(WINDOW);
        let reason = loop {
            let reason = match self.new_host_key(id, cancel).await {
                Ok(()) => return Ok(()),
                Err(RuntimeError::Cancelled) => return Err(RuntimeError::Cancelled),
                Err(error) => error.to_string(),
            };
            if self.pins.is_pinned(id).unwrap_or(false) {
                let text = format!("could not renew the guest's SSH host key ({reason}); keeping the pinned one");
                log.info(id.as_str(), &text);
                return Ok(());
            }
            if Instant::now() >= until {
                break reason;
            }
            pause(INTERVAL, cancel).await?;
        };
        if self.pins.is_required(id) {
            let reason = format!(
                "{reason}; isolation: strict never connects without host key verification. Re-run `kinhin image \
                 prepare` to refresh the image's guest agent"
            );
            let instance = id.clone();
            return Err(Error::HostKey { instance, reason }.into());
        }
        // Of every VM: how often this happens tells a slow guest agent from a broken image.
        let text = format!(
            "could not pin the guest's SSH host key ({reason}); connecting without host key verification. A hostile VM \
             on a shared network could impersonate this one: tart_softnet: true keeps the VMs apart (docs/security.md)"
        );
        log.warn(id.as_str(), &text);
        if let Err(error) = self.pins.mark(id, &reason) {
            log.warn("ssh", &format!("recording the unpinned host key failed: {error}"));
        }
        Ok(())
    }

    async fn new_host_key(&self, id: &InstanceId, cancel: &CancellationToken) -> Result<(), RuntimeError> {
        let script = ["exec", id.as_str(), "bash", "-c", ROTATE];
        let answer = self.tart(script, ROTATE_TIMEOUT, cancel).await?;
        let key = host_key(&answer.stdout).ok_or_else(|| Error::HostKey {
            instance: id.clone(),
            reason: "the guest returned no ssh-ed25519 host key".to_owned(),
        })?;
        self.pins.pin(id, &key)?;
        // The newest connection is a verified one.
        if let Err(error) = self.pins.remove(&self.pins.marker()) {
            let text = format!("clearing the unpinned-host-key marker failed: {error}");
            self.services.log.warn("ssh", &text);
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    // GuestHostKeyPinningTests
    #[test]
    fn only_a_well_formed_ed25519_key_is_taken() {
        for (output, key) in [
            ("ssh-ed25519 AAAA+/09= root@vm\n", Some("ssh-ed25519 AAAA+/09=")),
            ("a banner\n  ssh-ed25519 AAAA\nssh-rsa BBBB\n", Some("ssh-ed25519 AAAA")),
            ("ssh-ed25519 AAAA\nssh-ed25519 BBBB==\n", Some("ssh-ed25519 BBBB==")),
            ("ssh-ed25519 AAAA===", None),
            ("ssh-ed25519 ==", None),
            ("ssh-ed25519 AA'AA", None),
            ("ssh-ed25519 AA=AA", None),
            ("ssh-rsa AAAA", None),
            ("ssh-ed25519", None),
            ("\n", None),
        ] {
            assert_eq!(host_key(output).as_deref(), key, "{output}");
        }
    }
}
