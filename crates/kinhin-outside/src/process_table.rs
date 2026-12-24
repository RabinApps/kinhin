//! Which process is still the one that was started, from `/proc/<pid>/stat`. The system gives the number of a process
//! that ended to another one, so nothing is stopped of which number and start do not fit.

use serde::{Deserialize, Serialize};

/// One process for as long as it lives. The form is that of the Swift engine.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ProcessIdentity {
    /// Its number.
    pub pid: i32,
    /// On Linux the clock ticks between the start of the machine and that of the process. Only ever compared.
    pub start_seconds: u64,
    /// Always 0 on Linux.
    pub start_microseconds: u32,
}

/// What a line of `stat` says about a process.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct ProcessStat {
    /// The process.
    pub identity: ProcessIdentity,
    /// Its parent.
    pub parent: i32,
    /// The session it is in.
    pub session: i32,
}

impl ProcessStat {
    /// `None` for a process that has ended and only waits to be collected, and for a line that does not read so. The name
    /// in parentheses is the process's own to choose, spaces and parentheses included, so the fields are counted from the
    /// last `)`.
    #[must_use]
    pub fn parse(pid: i32, line: &str) -> Option<Self> {
        let (_, fields) = line.rsplit_once(')')?;
        let fields: Vec<_> = fields.split_whitespace().collect();
        let number = |index: usize| fields.get(index).and_then(|field| field.parse::<u64>().ok());
        let id = |index| number(index).and_then(|number| i32::try_from(number).ok());
        let is_live = |state: &&&str| !state.starts_with(['Z', 'X', 'x']);
        fields.first().filter(is_live)?;
        let ((parent, session), start_seconds) = id(1).zip(id(3)).zip(number(19))?;
        Some(Self {
            identity: ProcessIdentity {
                pid,
                start_seconds,
                start_microseconds: 0,
            },
            parent,
            session,
        })
    }

    /// Whether this is a child of `parent`, which was alive while both were read. A child does not start before it.
    #[must_use]
    pub const fn is_child_of(&self, parent: &ProcessIdentity) -> bool {
        self.parent == parent.pid && self.identity.start_seconds >= parent.start_seconds
    }
}
