//! `doctor`. `DoctorCommand.swift`.

use kinhin_core::host;
use kinhin_schema::rpc::DoctorReply;

use crate::arguments::Format;
use crate::failure::{Failure, NEEDS_ATTENTION};
use crate::findings::findings;
use crate::output::Output;
use crate::process::Machine;

/// Looks at everything itself, as Swift does, also when a daemon runs. Exits with 0 when a fleet can run, else with 1.
pub(super) async fn run(
    machine: Machine,
    format: Format,
    check_tokens: bool,
    output: &mut Output,
) -> Result<u8, Failure> {
    // Nobody writes the log: what is wrong is in the answer.
    let (workshop, _) = machine.workshop()?;
    let found = workshop.doctor(check_tokens).await;
    let show = |found: DoctorReply| {
        if format.quiet {
            // The exit code is the answer.
        } else if format.json {
            output.print_json(&found);
        } else {
            output.print(&findings(&found, &host::facts()));
        }
        exit_code(found.ready)
    };
    found.map(show).map_err(Failure::from)
}

const fn exit_code(is_ready: bool) -> u8 {
    if is_ready { 0 } else { NEEDS_ATTENTION }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// No test can count on a machine that has all that a fleet needs.
    #[test]
    fn a_machine_that_is_ready_exits_with_0() {
        assert_eq!([exit_code(true), exit_code(false)], [0, 1]);
    }
}
