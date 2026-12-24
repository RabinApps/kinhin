//! Hears that the process is asked to end.

use std::io;
use std::pin::Pin;
use std::task::{Context, Poll};

/// The requests to end this process: SIGTERM and SIGINT, or Ctrl-C on Windows. From [`listen`](Self::listen) on they no
/// longer kill it. As a future it is ready when the next one comes.
#[derive(Debug)]
pub struct EndRequests(platform::Signals);

impl EndRequests {
    /// Starts to listen.
    ///
    /// # Errors
    /// When the system does not let this process handle them.
    pub fn listen() -> io::Result<Self> {
        platform::listen().map(Self)
    }

    /// Starts to listen, also for the terminal being closed (SIGHUP). For a command that has something to put back when its
    /// user goes away, not for a daemon: `nohup` keeps one running by having it ignore exactly that.
    ///
    /// # Errors
    /// When the system does not let this process handle them.
    pub fn listen_in_terminal() -> io::Result<Self> {
        platform::listen_in_terminal().map(Self)
    }
}

impl Future for EndRequests {
    type Output = ();

    fn poll(mut self: Pin<&mut Self>, context: &mut Context<'_>) -> Poll<()> {
        self.0.poll(context)
    }
}

#[cfg(unix)]
mod platform {
    use std::io;
    use std::task::{Context, Poll};

    use tokio::signal::unix::{Signal, SignalKind, signal};

    #[derive(Debug)]
    pub(super) struct Signals(Vec<Signal>);

    pub(super) fn listen() -> io::Result<Signals> {
        on(&[SignalKind::terminate(), SignalKind::interrupt()])
    }

    pub(super) fn listen_in_terminal() -> io::Result<Signals> {
        on(&[SignalKind::terminate(), SignalKind::interrupt(), SignalKind::hangup()])
    }

    fn on(kinds: &[SignalKind]) -> io::Result<Signals> {
        kinds
            .iter()
            .copied()
            .map(signal)
            .collect::<io::Result<_>>()
            .map(Signals)
    }

    impl Signals {
        pub(super) fn poll(&mut self, context: &mut Context<'_>) -> Poll<()> {
            // Each has to be asked, so that each wakes the task.
            let signals = self.0.iter_mut();
            let asked = signals.filter_map(|signal| signal.poll_recv(context).is_ready().then_some(()));
            if asked.count() > 0 {
                Poll::Ready(())
            } else {
                Poll::Pending
            }
        }
    }

    #[cfg(test)]
    mod tests {
        use rustix::process::{Signal as Number, getpid, kill_process};

        use super::*;
        use crate::EndRequests;

        #[tokio::test]
        async fn each_signal_ends_the_wait_and_not_the_process() {
            let mut signals = EndRequests::listen().unwrap();
            for number in [Number::TERM, Number::INT] {
                kill_process(getpid(), number).unwrap();
                (&mut signals).await;
            }
        }

        #[tokio::test]
        async fn a_command_in_a_terminal_also_hears_that_it_closes() {
            let mut signals = EndRequests::listen_in_terminal().unwrap();
            for number in [Number::HUP, Number::TERM, Number::INT] {
                kill_process(getpid(), number).unwrap();
                (&mut signals).await;
            }
        }

        #[tokio::test]
        async fn a_signal_nobody_may_handle_is_refused() {
            let kill = SignalKind::from_raw(9);
            assert!(on(&[kill, SignalKind::interrupt()]).is_err());
            assert!(on(&[SignalKind::terminate(), kill]).is_err());
        }
    }
}

#[cfg(windows)]
mod platform {
    use std::io;
    use std::task::{Context, Poll};

    use tokio::signal::windows::{CtrlC, ctrl_c};

    #[derive(Debug)]
    pub(super) struct Signals(CtrlC);

    pub(super) fn listen() -> io::Result<Signals> {
        ctrl_c().map(Signals)
    }

    /// Windows ends the processes of a terminal that closes, and leaves them no time for anything.
    pub(super) fn listen_in_terminal() -> io::Result<Signals> {
        listen()
    }

    impl Signals {
        pub(super) fn poll(&mut self, context: &mut Context<'_>) -> Poll<()> {
            self.0.poll_recv(context).map(drop)
        }
    }

    #[cfg(test)]
    mod tests {
        use std::time::Duration;

        use crate::EndRequests;

        /// Nothing can press Ctrl-C for this process alone, so this only shows that it waits.
        #[tokio::test(start_paused = true)]
        async fn it_waits_for_ctrl_c() {
            for listen in [EndRequests::listen, EndRequests::listen_in_terminal] {
                let waited = tokio::time::timeout(Duration::from_secs(1), listen().unwrap()).await;
                assert!(waited.is_err());
            }
        }
    }
}
