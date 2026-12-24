//! What a check has the shell of the task do, and what it prints about each tool.

use kinhin_config::{Task, TaskIsolation};
use kinhin_domain::HostOs;

use super::{CheckedTool, ToolState};
use crate::tasks::analyze::commands;
use crate::tasks::quoted;

/// The line before the first one of the task itself.
pub(super) const STARTED: &str = "KINHIN_CHECK run=started";
const TOOL: &str = "KINHIN_CHECK tool=";

/// Words that PowerShell reads as syntax and not as a program, besides those that `/bin/sh` has too.
const POWERSHELL_WORDS: [&str; 16] = [
    "param", "foreach", "return", "exit", "throw", "try", "catch", "finally", "switch", "trap", "break", "continue",
    "begin", "process", "end", "elseif",
];

/// The programs that `task` calls. All of them and not only those that kinhin can install: any can be what is missing.
pub(super) fn tools_of(task: &Task, host: HostOs) -> Vec<String> {
    let mut tools = commands(&task.run);
    if is_powershell(task, host) {
        tools.retain(|name| !POWERSHELL_WORDS.contains(&name.to_lowercase().as_str()));
    }
    tools
}

fn is_powershell(task: &Task, host: HostOs) -> bool {
    host == HostOs::Windows && task.isolation == TaskIsolation::None
}

/// Looks for each tool of `task`, and then does what the task does. What the task installs first is installed before
/// that: it would seem to be missing otherwise.
pub(super) fn script(task: &Task, host: HostOs) -> String {
    let (install, rest) = install_first(&task.run);
    let tools = tools_of(task, host).into_iter();
    if is_powershell(task, host) {
        let probes: String = tools.map(|tool| probe_in_powershell(&tool)).collect();
        // A program that writes to its standard error is no error, and what a version returned is not what the task did.
        return format!(
            "{install}$ErrorActionPreference = 'Continue'\n{probes}$ErrorActionPreference = 'Stop'\n\
             Remove-Variable -Name LASTEXITCODE -Scope Global -ErrorAction SilentlyContinue\n'{STARTED}'\n{rest}\n"
        );
    }
    let probes: String = tools.map(|tool| probe(&quoted(&tool))).collect();
    format!(
        "set +e\n{install}{probes}printf '{STARTED}\\n'\n{rest}\nKINHIN_CHECK_RUN_EXIT=$?\n\
         printf 'KINHIN_CHECK run=exit code=%s\\n' \"$KINHIN_CHECK_RUN_EXIT\"\nexit $KINHIN_CHECK_RUN_EXIT\n"
    )
}

/// `command -v` answers with the name alone for what the shell does itself. That has no version.
fn probe(tool: &str) -> String {
    format!(
        "KINHIN_TOOL=$(command -v {tool} 2>/dev/null)
if [ -z \"$KINHIN_TOOL\" ]; then
  printf '{TOOL}%s state=missing\\n' {tool}
elif [ \"$KINHIN_TOOL\" = {tool} ]; then
  printf '{TOOL}%s state=found\\n' {tool}
else
  printf '{TOOL}%s state=found version=%s\\n' {tool} \"$({tool} --version 2>&1 </dev/null | head -n 1)\"
fi
"
    )
}

/// The name of a tool has no letter that means anything in quotes.
fn probe_in_powershell(tool: &str) -> String {
    format!(
        "$KinhinTool = Get-Command -Name '{tool}' -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $KinhinTool) {{ '{TOOL}{tool} state=missing' }}
elseif ($KinhinTool.CommandType -ne 'Application') {{ '{TOOL}{tool} state=found' }}
else {{
  $KinhinVersion = try {{ & $KinhinTool --version 2>&1 | Select-Object -First 1 }} catch {{ '' }}
  \"{TOOL}{tool} state=found version=$KinhinVersion\"
}}
"
    )
}

/// The lines at the start that install tools, which the analysis of a folder writes, and the lines after them.
fn install_first(run: &str) -> (&str, &str) {
    let is_install = |line: &&str| line.starts_with("kinhin-toolchain install ") && !line.trim_end().ends_with('\\');
    let lines = run
        .split_inclusive('\n')
        .take_while(|line| line.ends_with('\n') && is_install(line));
    run.split_at_checked(lines.map(str::len).sum()).unwrap_or(("", run))
}

/// What a line says about a tool, if it is one of those.
pub(super) fn read_line(line: &str) -> Option<CheckedTool> {
    let (command, rest) = line.strip_prefix(TOOL)?.split_once(' ')?;
    let found = rest.strip_prefix("state=found");
    let version = found.and_then(|rest| rest.strip_prefix(" version=")).map(str::trim);
    let state = if found.is_some() {
        ToolState::Found
    } else {
        ToolState::Missing
    };
    Some(CheckedTool {
        command: command.to_owned(),
        state,
        version: version.filter(|version| !version.is_empty()).map(str::to_owned),
    })
}
