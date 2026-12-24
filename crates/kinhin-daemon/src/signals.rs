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
    pub(super) struct Signals {
        terminate: Signal,
        interrupt: Signal,
    }

    pub(super) fn listen() -> io::Result<Signals> {
        on([SignalKind::terminate(), SignalKind::interrupt()])
    }

    fn on([terminate, interrupt]: [SignalKind; 2]) -> io::Result<Signals> {
        Ok(Signals {
            terminate: signal(terminate)?,
            interrupt: signal(interrupt)?,
        })
    }

    impl Signals {
        pub(super) fn poll(&mut self, context: &mut Context<'_>) -> Poll<()> {
            let signals = [&mut self.terminate, &mut self.interrupt];
            // Each has to be asked, so that each wakes the task.
            let is_asked = signals.map(|signal| signal.poll_recv(context).is_ready());
            if is_asked.contains(&true) {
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
        async fn a_signal_nobody_may_handle_is_refused() {
            let kill = SignalKind::from_raw(9);
            assert!(on([kill, SignalKind::interrupt()]).is_err());
            assert!(on([SignalKind::terminate(), kill]).is_err());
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
            let signals = EndRequests::listen().unwrap();
            let waited = tokio::time::timeout(Duration::from_secs(1), signals).await;
            assert!(waited.is_err());
        }
    }
}
