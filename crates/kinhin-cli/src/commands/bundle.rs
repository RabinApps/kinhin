//! `doctor --bundle`. `SupportBundle.swift`.

use std::path::PathBuf;

use kinhin_core::host;
use kinhin_core::os::SystemOs;
use kinhin_core::private_file::write_private_file;
use kinhin_domain::Redactor;
use kinhin_schema::Timestamp;

use super::{VERSION, newest_lines};
use crate::failure::{Failure, RUNTIME};
use crate::findings::findings;
use crate::output::Output;
use crate::process::Machine;

/// Enough for the failure, and small enough to attach.
const LOG_LINES: usize = 300;

/// Writes one text file for a bug report: the versions, what the doctor finds, the config and the end of the log. Only the
/// user can read it, and every part is masked again, because it is meant to be posted.
pub(super) async fn run(machine: Machine, file: Option<&PathBuf>, output: &mut Output) -> Result<u8, Failure> {
    let created = Timestamp::from(machine.clock.wall()).to_iso8601();
    let usual = || format!("kinhin-support-{}.txt", created.replace(':', "-")).into();
    let file = machine.working_directory.join(file.cloned().unwrap_or_else(usual));
    let redactor = machine.redactor()?;
    let log = newest_lines(&machine.paths(), LOG_LINES).join("\n");
    let (workshop, _) = machine.workshop()?;
    let config = std::fs::read(workshop.paths.config());
    let config = config.map_or("(no config file)".to_owned(), |text| {
        String::from_utf8_lossy(&text).into_owned()
    });
    let facts = host::facts();
    // One that breaks is a reason to write a report, not to have none.
    let doctor = workshop.doctor(false).await.ok();
    let doctor = doctor.map_or("(it broke)".to_owned(), |found| findings(&found, &facts));
    let system = facts.os_version;
    let system = format!("system {}.{}.{}", system.major, system.minor, system.patch);
    let log = if log.is_empty() {
        "(no log file yet)".to_owned()
    } else {
        log
    };
    let parts = [
        (
            "kinhin".to_owned(),
            format!("version {VERSION}\n{system}\ncreated {created}"),
        ),
        ("doctor".to_owned(), doctor),
        ("config.yaml".to_owned(), config),
        (format!("log (last {LOG_LINES} lines)"), log),
    ];
    let text = parts
        .map(|(name, text)| format!("===== {name} =====\n{text}"))
        .join("\n\n");
    let text = redactor.redact(&text) + "\n";
    let shown = file.display();
    write_private_file(&SystemOs, text.as_bytes(), &file)
        .map_err(|error| Failure::new(format!("could not write {shown}: {error}"), RUNTIME))?;
    output.print(&format!(
        "wrote {shown} — review it, then attach it to your issue (tokens are redacted)"
    ));
    Ok(0)
}
