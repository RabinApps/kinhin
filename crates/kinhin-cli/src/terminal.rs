//! The terminal a person types into. `SecretInput.swift`.

use std::any::Any;

/// What is typed does not show until this is dropped.
pub type Hidden = Box<dyn Any + Send>;

/// Hides what is typed into standard input. `None` when nothing can: it is no terminal, or this is Windows, where kinhin
/// cannot do it yet.
#[cfg(unix)]
pub(crate) fn hide_input() -> Option<Hidden> {
    unix::hide(rustix::stdio::stdin())
}

/// Hides what is typed into standard input. kinhin cannot do it on Windows yet.
#[cfg(windows)]
pub(crate) const fn hide_input() -> Option<Hidden> {
    None
}

#[cfg(unix)]
mod unix {
    use std::os::fd::AsFd;

    use rustix::termios::{LocalModes, OptionalActions, Termios, tcgetattr, tcsetattr};

    use super::Hidden;

    /// Puts the terminal back as it was.
    struct Restore<T: AsFd> {
        terminal: T,
        before: Termios,
    }

    impl<T: AsFd> Drop for Restore<T> {
        fn drop(&mut self) {
            // A terminal that is gone needs nothing.
            tcsetattr(&self.terminal, OptionalActions::Now, &self.before).ok();
        }
    }

    pub(super) fn hide<T: AsFd + Send + 'static>(terminal: T) -> Option<Hidden> {
        let before = tcgetattr(&terminal).ok()?;
        let mut silent = before.clone();
        silent.local_modes.remove(LocalModes::ECHO);
        let is_silent = tcsetattr(&terminal, OptionalActions::Now, &silent).is_ok();
        let restore: Hidden = Box::new(Restore { terminal, before });
        is_silent.then_some(restore)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The tests run without a terminal, or with one that they give back.
    #[test]
    fn a_test_has_nothing_to_hide() {
        drop(hide_input());
    }

    #[cfg(unix)]
    #[test]
    fn a_terminal_is_silent_until_it_is_given_back() {
        use std::fs::File;

        use rustix::pty::{OpenptFlags, grantpt, openpt, ptsname, unlockpt};
        use rustix::termios::{LocalModes, tcgetattr};

        let controller = openpt(OpenptFlags::RDWR | OpenptFlags::NOCTTY).unwrap();
        grantpt(&controller).unwrap();
        unlockpt(&controller).unwrap();
        let name = ptsname(&controller, Vec::new()).unwrap();
        let terminal = File::options()
            .read(true)
            .write(true)
            .open(name.to_str().unwrap())
            .unwrap();
        let shows = || tcgetattr(&terminal).unwrap().local_modes.contains(LocalModes::ECHO);
        assert!(shows());
        let hidden = unix::hide(terminal.try_clone().unwrap()).unwrap();
        assert!(!shows());
        drop(hidden);
        assert!(shows());
    }
}
