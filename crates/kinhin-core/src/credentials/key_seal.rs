//! The key of the token file, sealed by `systemd-creds`, so that it is not in the clear next to the file. Ported from
//! `TokenKeySeal.swift`.
//!
//! From systemd 256 on the key is sealed for this user on this host (`--user`). An older one seals with the host's key,
//! which only root can read, so it fails for anyone else. The key travels over the tool's standard input and output,
//! never in an argument, which `ps` and the journal show. This protects a copied file or a backup, not from root.

use std::io::{Read, Write};
use std::os::fd::AsFd;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::thread;
use std::time::{Duration, Instant};

use base64::{Engine, engine::general_purpose::STANDARD};
use kinhin_domain::Secret;

use super::Settings;
use super::envelope::KeyMaterial;
use super::error::StoreError;
use super::key::register;
use crate::file_lock::{FileLock, IfHeld};
use crate::private_file::{PRIVATE_FILE_MODE, create_private_directory};

/// The name inside the sealed file, which `systemd-creds` checks, and of the credential that a unit can load.
pub(super) const CREDENTIAL_NAME: &str = "kinhin-token-key";
const FILE_NAME: &str = "token-key.cred";
/// The first systemd with `systemd-creds` at all.
const MINIMUM_VERSION: u32 = 250;
/// The first systemd with `systemd-creds --user`.
const USER_SCOPE_VERSION: u32 = 256;
/// How much is read of each output, in bytes. A pipe holds no more, so a tool that writes more never ends in time.
const MAX_OUTPUT: u64 = 64 * 1024;
/// How much of what the tool says goes into an error.
const MAX_MESSAGE: usize = 4 * 1024;

/// The sealed key next to the token file.
pub(super) struct KeySeal<'a> {
    settings: &'a Settings,
    path: PathBuf,
    /// Finds the tool on the `PATH` of the settings.
    launcher: &'a Path,
    timeout: Duration,
}

struct Finished {
    succeeded: bool,
    output: KeyMaterial,
    message: String,
}

impl<'a> KeySeal<'a> {
    pub(super) fn new(settings: &'a Settings) -> Self {
        Self {
            settings,
            path: settings.support.join(FILE_NAME),
            launcher: Path::new("/usr/bin/env"),
            timeout: Duration::from_secs(20),
        }
    }

    pub(super) fn path(&self) -> &Path {
        &self.path
    }

    pub(super) fn exists(&self) -> bool {
        self.settings.os.metadata(&self.path).is_ok()
    }

    /// The sealed key, made first when there is none. A lock keeps two processes from sealing two keys at once.
    pub(super) fn seal_if_needed(&self) -> Result<KeyMaterial, StoreError> {
        let os = self.settings.os.as_ref();
        create_private_directory(os, &self.settings.support)?;
        let _lock = FileLock::acquire(os, &self.path.with_added_extension("lock"), IfHeld::Wait)?;
        if self.exists() {
            return self.unseal();
        }
        let version = self
            .version()
            .ok_or_else(|| StoreError::Tool("systemd-creds is not available.".to_owned()))?;
        let key = random_key(self.settings)?;
        register(self.settings, &key);
        if let Err(error) = self.encrypt(version, &key) {
            // A half-written file would read as a corrupt key later. Mostly there is none.
            let _ = os.remove_file(&self.path);
            return Err(error);
        }
        os.set_mode(&self.path, PRIVATE_FILE_MODE)?;
        Ok(key)
    }

    /// Opens the sealed key.
    pub(super) fn unseal(&self) -> Result<KeyMaterial, StoreError> {
        let version = self.version().unwrap_or_default();
        let path = self.path.to_string_lossy();
        let finished = self.run(&arguments("decrypt", version, &path, "-"), None)?;
        if finished.succeeded && !finished.output.expose().is_empty() {
            Ok(finished.output)
        } else {
            Err(StoreError::Tool(format!(
                "systemd-creds decrypt failed for {path}: {}",
                finished.message
            )))
        }
    }

    fn encrypt(&self, version: u32, key: &KeyMaterial) -> Result<(), StoreError> {
        let path = self.path.to_string_lossy();
        let finished = self.run(&arguments("encrypt", version, "-", &path), Some(key))?;
        if finished.succeeded {
            Ok(())
        } else {
            Err(StoreError::Tool(format!(
                "systemd-creds encrypt failed: {}",
                finished.message
            )))
        }
    }

    /// The version of systemd, or `None` when it has no usable `systemd-creds`.
    fn version(&self) -> Option<u32> {
        // A tool that cannot even start is as good as none.
        let finished = self.run(&["--version".to_owned()], None).ok()?;
        let output = String::from_utf8_lossy(finished.output.expose()).into_owned();
        major_version(&output).filter(|major| finished.succeeded && *major >= MINIMUM_VERSION)
    }

    /// Runs the tool to its end, or stops it when it takes too long.
    fn run(&self, arguments: &[String], input: Option<&KeyMaterial>) -> Result<Finished, StoreError> {
        let mut child = Command::new(self.launcher)
            .arg("systemd-creds")
            .args(arguments)
            .env_clear()
            .envs(self.settings.environment.variables())
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .spawn()
            .map_err(StoreError::ToolNotStarted)?;
        let input = input.map(|input| input.expose().as_slice()).unwrap_or_default();
        // A key fits in the pipe, so this does not wait for the tool. It fails when the tool has ended without reading.
        let was_fed = child.stdin.take().map(|mut pipe| pipe.write_all(input).is_ok());
        let deadline = Instant::now() + self.timeout;
        let status = loop {
            match child.try_wait() {
                Ok(Some(status)) => break status,
                Ok(None) if Instant::now() < deadline => thread::sleep(Duration::from_millis(5)),
                _ => {
                    // Both fail only when it has just ended.
                    let _ = child.kill();
                    let _ = child.wait();
                    return Err(StoreError::TimedOut(self.timeout));
                }
            }
        };
        let message = written(child.stderr.take());
        Ok(Finished {
            succeeded: status.success() && was_fed == Some(true),
            output: Secret::new(written(child.stdout.take())),
            message: self.settings.redactor.excerpt(message.trim_ascii(), MAX_MESSAGE),
        })
    }
}

/// What a program that has ended wrote to `pipe`. A process it left behind can hold the pipe open, so this takes what is
/// there and does not wait for more.
fn written(pipe: Option<impl Read + AsFd>) -> Vec<u8> {
    let mut bytes = Vec::new();
    let _ = pipe.map(|pipe| {
        let _ = rustix::io::ioctl_fionbio(&pipe, true);
        // At the end of what is there it fails, and keeps what it read.
        pipe.take(MAX_OUTPUT).read_to_end(&mut bytes)
    });
    bytes
}

fn arguments(verb: &str, version: u32, from: &str, to: &str) -> Vec<String> {
    let scope = (version >= USER_SCOPE_VERSION).then_some("--user");
    let name = format!("--name={CREDENTIAL_NAME}");
    [verb, &name]
        .into_iter()
        .chain(scope)
        .chain([from, to])
        .map(str::to_owned)
        .collect()
}

/// `systemd 255 (255.4-1ubuntu8)`: the second word of the first line.
fn major_version(output: &str) -> Option<u32> {
    let line = output.lines().find(|line| !line.is_empty())?;
    line.split_whitespace().nth(1)?.parse().ok()
}

/// 256 random bits as base64 text.
pub(super) fn random_key(settings: &Settings) -> Result<KeyMaterial, StoreError> {
    let mut bytes = [0; 32];
    settings.os.random(&mut bytes)?;
    Ok(Secret::new(STANDARD.encode(bytes).into_bytes()))
}

#[cfg(test)]
mod tests {
    use std::fs;
    use std::io;
    use std::sync::Arc;

    use tempfile::{TempDir, tempdir};

    use super::*;
    use crate::clock::SystemClock;
    use crate::log::{Log, LogOptions};
    use crate::os::{Os, SystemOs};
    use crate::paths::Platform;
    use crate::redact::LogRedactor;

    /// Settings whose `systemd-creds` is the shell code `tool`.
    fn settings(tool: &str) -> (TempDir, Settings) {
        let root = tempdir().unwrap();
        let path = root.path().join("systemd-creds");
        fs::write(&path, format!("#!/bin/sh\n{tool}\n")).unwrap();
        SystemOs.set_mode(&path, 0o755).unwrap();
        let redactor = Arc::new(LogRedactor::new().unwrap());
        let clock = Arc::new(SystemClock::new());
        let (log, _) = Log::new(
            LogOptions::default(),
            Arc::clone(&redactor),
            clock,
            Box::new(io::sink()),
        );
        let settings = Settings {
            session: crate::credentials::SessionTokens::default(),
            os: Arc::new(SystemOs),
            log,
            redactor,
            platform: Platform::Linux,
            support: root.path().join("support"),
            environment: [("PATH", root.path())].into_iter().collect(),
        };
        (root, settings)
    }

    #[test]
    fn a_tool_that_hangs_is_stopped_in_time() {
        let (_root, settings) = settings("exec /bin/sleep 600");
        let seal = KeySeal {
            timeout: Duration::from_millis(50),
            ..KeySeal::new(&settings)
        };
        let started = Instant::now();
        let error = seal.unseal().unwrap_err();
        assert_eq!(format!("{error:?}"), "TimedOut(50ms)");
        let error = seal.encrypt(256, &Secret::new(b"key".to_vec())).unwrap_err();
        assert_eq!(format!("{error:?}"), "TimedOut(50ms)");
        assert!(started.elapsed() < Duration::from_mins(1));
    }

    #[test]
    fn a_process_that_the_tool_leaves_behind_does_not_hold_us_up() {
        // It ends with the test, which removes the script, or after 20 seconds.
        let (_root, settings) =
            settings(r#"printf key; n=0; while [ -e "$0" ] && [ $n -lt 200 ]; do n=$((n+1)); /bin/sleep 0.1; done &"#);
        let started = Instant::now();
        let key = KeySeal::new(&settings).unseal().unwrap();
        assert_eq!(key.expose(), b"key");
        assert!(started.elapsed() < Duration::from_secs(20));
    }

    #[test]
    fn a_host_that_cannot_start_programs_has_no_tool() {
        let (root, settings) = settings("");
        let missing = root.path().join("missing");
        let seal = KeySeal {
            launcher: &missing,
            ..KeySeal::new(&settings)
        };
        assert_eq!(seal.version(), None);
        let error = seal.unseal().unwrap_err();
        assert!(error.to_string().starts_with("systemd-creds could not be started: "));
    }
}
