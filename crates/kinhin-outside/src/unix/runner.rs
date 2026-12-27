//! Atlassian's runner as a child of the helper, in its sandbox. `OutsideRunnerJava.swift`.

use std::io::{self, Read, pipe};
use std::process::Stdio;
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::log::{Log, RotatingLogFile};
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{Redactor as _, Secret};
use kinhin_runtimes::ends_step;
use rustix::process::Signal;
use tokio::process::{Child, Command};
use tokio::task::JoinHandle;
use tokio::time::timeout;
use tokio_util::sync::CancellationToken;

use super::fifo;
use crate::Error;
use crate::layout::Layout;
use crate::linux::processes;
use crate::process_table::ProcessIdentity;

/// How long the runner has to tell Bitbucket that it ends.
const GRACE: Duration = Duration::from_secs(5);
/// How much of a line without an end is held back to mask it.
const HELD_BACK: usize = 64 * 1024;

/// The running sandbox.
pub struct Runner {
    child: Child,
    /// bubblewrap.
    identity: ProcessIdentity,
    log: JoinHandle<()>,
    /// Cancelled once the runner has logged the end of a step.
    step_over: CancellationToken,
}

impl Runner {
    /// Starts bubblewrap at `program` with `arguments`. The secret goes to Java through a FIFO,
    /// which it has to read in time; what the runner prints goes
    /// to `log`, masked.
    ///
    /// # Errors
    /// It does not start.
    pub fn start(
        layout: &Layout,
        program: &str,
        arguments: &[String],
        (secret, patience): (Secret<String>, Duration),
        (log, notes, redactor): (RotatingLogFile, Log, Arc<LogRedactor>),
    ) -> Result<Self, Error> {
        let path = layout.secret_arguments();
        let ready = fifo::make(&path).and_then(|()| pipe());
        let started = ready.and_then(|(reader, writer)| {
            let errors = writer.try_clone();
            errors.and_then(|errors| {
                // The writers go with this command, so the log ends with the last process that has them.
                let mut command = Command::new(program);
                command
                    .args(arguments)
                    .env_clear()
                    .current_dir(layout.home())
                    .kill_on_drop(true);
                command.stdin(Stdio::null()).stdout(writer).stderr(errors);
                command.spawn().and_then(|child| {
                    let pid = child.id().and_then(|pid| i32::try_from(pid).ok());
                    let found = pid.and_then(processes::read);
                    let found = found.ok_or(io::Error::other("bubblewrap ended at once"));
                    found.map(|found| (child, found.identity, reader))
                })
            })
        });
        let (child, identity, reader) = started?;
        let name = layout.instance().to_string();
        tokio::spawn(async move {
            if fifo::feed(&path, &secret, patience).await.is_err() {
                notes.warn(&name, "Java did not ask for its arguments");
                processes::send(&identity, Signal::KILL);
            }
        });
        let step_over = CancellationToken::new();
        let tell = step_over.clone();
        let log = tokio::task::spawn_blocking(move || write_log(reader, log, &redactor, &tell));
        Ok(Self {
            child,
            identity,
            log,
            step_over,
        })
    }

    /// bubblewrap, whose first child is the sandbox.
    #[must_use]
    pub const fn identity(&self) -> &ProcessIdentity {
        &self.identity
    }

    /// Cancelled once the runner has logged the end of a step, whose result Bitbucket has by then.
    #[must_use]
    pub fn step_over(&self) -> CancellationToken {
        self.step_over.clone()
    }

    /// Returns once the runner has ended by itself, with its exit status.
    pub async fn ended(&mut self) -> i32 {
        let status = self.child.wait().await;
        status.ok().and_then(|status| status.code()).unwrap_or(1)
    }

    /// Ends the runner: politely, so that it can tell Bitbucket, then not. `sandbox` is the first process in there. That
    /// one is bubblewrap's own: the kernel drops a TERM to it, and it passes none on. Java is its child. The sandbox ends
    /// with bubblewrap.
    pub async fn end(mut self, sandbox: Option<&ProcessIdentity>) {
        let first = sandbox.unwrap_or(&self.identity);
        for process in processes::children(first).iter().chain([first]) {
            processes::send(process, Signal::TERM);
        }
        if timeout(GRACE, self.child.wait()).await.is_err() {
            processes::send(&self.identity, Signal::KILL);
        }
        // Both are over once everything that has the pipe is.
        let _ = self.child.wait().await;
        let _ = timeout(GRACE, self.log).await;
    }
}

/// Masks what comes and keeps the newest of it. Cancels `step_over` at the line that ends a step. Blocks until the other
/// side is closed.
fn write_log(mut reader: impl Read, mut log: RotatingLogFile, redactor: &LogRedactor, step_over: &CancellationToken) {
    let mut pending = Vec::new();
    let mut piece = vec![0; HELD_BACK];
    let mut append = |text: &str| {
        // A full disk loses lines, not the runner.
        let _ = log.append(redactor.redact(text).as_bytes());
    };
    while let Ok(count @ 1..) = reader.read(&mut piece) {
        pending.extend(piece.iter().take(count));
        let whole = pending.iter().rposition(|byte| *byte == b'\n').map(|at| at + 1);
        let whole = whole.or_else(|| (pending.len() >= HELD_BACK).then_some(pending.len()));
        if let Some(whole) = whole {
            let rest = pending.split_off(whole);
            let text = String::from_utf8_lossy(&pending).into_owned();
            if text.lines().any(ends_step) {
                step_over.cancel();
            }
            // Not the start of a secret whose end is still to come.
            let (shown, held) = text.split_at(redactor.showable(&text));
            append(shown);
            pending = [held.as_bytes(), &rest].concat();
        }
    }
    append(&String::from_utf8_lossy(&pending));
}

#[cfg(test)]
mod tests {
    use std::fs;

    use kinhin_core::os::SystemOs;

    use super::*;

    /// Gives one piece for each read.
    struct Pieces(std::vec::IntoIter<Vec<u8>>);

    impl Read for Pieces {
        fn read(&mut self, buffer: &mut [u8]) -> io::Result<usize> {
            let piece = self.0.next().unwrap_or_default();
            buffer[..piece.len()].copy_from_slice(&piece);
            Ok(piece.len())
        }
    }

    #[test]
    fn a_secret_is_masked_wherever_the_output_is_cut() {
        let folder = tempfile::tempdir().unwrap();
        let path = folder.path().join("log");
        let log = RotatingLogFile::open(Arc::new(SystemOs), path.clone(), 1 << 20, 1).unwrap();
        let masks = LogRedactor::new().unwrap();
        masks.register_secret("the-secret-value");
        let filler = vec![b'x'; HELD_BACK - 9];
        let pieces = vec![
            b"one the-sec".to_vec(),
            b"ret-value two\nthe-".to_vec(),
            b"secret-value\n".to_vec(),
            filler,
            b" the-secret".to_vec(),
            b"-value end".to_vec(),
        ];
        let step_over = CancellationToken::new();
        write_log(Pieces(pieces.into_iter()), log, &masks, &step_over);
        assert!(!step_over.is_cancelled());
        let said = fs::read_to_string(path).unwrap();
        assert_eq!(said.matches("[REDACTED]").count(), 3);
        assert!(!said.contains("the-") && !said.contains("value"));
        assert!(said.starts_with("one [REDACTED] two\n") && said.ends_with(" end"));
    }
}
