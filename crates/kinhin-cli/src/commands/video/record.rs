//! `video record`. `VideoRecordCommand.swift`.
//!
//! macOS only gives a window without the pointer to `ScreenCaptureKit`, for which there is neither a safe crate nor a
//! command of the system. So a right command line is refused by name, and a wrong one as such.

use kinhin_core::paths::Platform;

use crate::arguments::RecordWindow;
use crate::failure::{Failure, RUNTIME, USAGE};
use crate::process::Machine;

pub(super) fn refuse(machine: &Machine, asked: &RecordWindow) -> Failure {
    // The positions would be written over the film.
    if asked.pointer.is_some() && asked.pointer == asked.out {
        return Failure::new("--pointer and --out must be different files", USAGE);
    }
    if machine.platform != Platform::MacOs {
        return Failure::new("kinhin video record is Mac only", USAGE);
    }
    Failure::new(
        "kinhin video record is not in this version of kinhin yet: it needs ScreenCaptureKit of macOS. Record the window \
         with the Screenshot app (Shift-Command-5) and put the file next to the video",
        RUNTIME,
    )
}
