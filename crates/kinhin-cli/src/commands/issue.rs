//! `issue`. `IssueCommand.swift`.

use serde_json::json;

use super::browser::Browser;
use crate::failure::Failure;
use crate::output::Output;
use crate::process::Machine;

/// Where GitHub asks what the report is about. `SupportLinks.reportAnIssue`.
const PAGE: &str = "https://github.com/RabinApps/kinhin/issues/new/choose";

/// Opens the page, or only says where it is.
pub(super) async fn run(machine: Machine, print: bool, json: bool, output: &mut Output) -> Result<u8, Failure> {
    if json {
        output.print_json(&json!({"url": PAGE}));
    } else if print {
        output.print(PAGE);
    } else if Browser::new(&machine).open(PAGE).await {
        output.print(&format!("Opened {PAGE}"));
    } else {
        output.print(&format!("Could not open a browser. Submit an issue at:\n{PAGE}"));
    }
    Ok(0)
}
