//! `setup repair docker` on Linux. It needs root, so it shows every command and runs none without a yes.
//! `SetupRepairCommand+LinuxDocker.swift`.

use kinhin_daemon::{LinuxDockerPlan, LinuxDockerSteps, LinuxHost, ToolInstaller};
use tokio::task::spawn_blocking;

use crate::failure::{Failure, RUNTIME, USAGE};
use crate::output::Output;
use crate::process::{Machine, ToolHost};

pub(super) async fn repair(
    mut machine: Machine,
    installer: &ToolInstaller,
    yes: bool,
    output: &mut Output,
) -> Result<u8, Failure> {
    let host = LinuxHost {
        root: machine.tools.root.clone(),
        is_root: machine.tools.is_root,
        sudo_user: machine
            .variable("SUDO_USER")
            .map(|name| name.to_string_lossy().into_owned()),
    };
    let steps = match installer.plan_linux_docker(&host).await? {
        LinuxDockerPlan::Ready => {
            output.print("Docker is already installed, and you can use it");
            return Ok(0);
        }
        LinuxDockerPlan::Stop(why) => return Err(Failure::new(why, RUNTIME)),
        LinuxDockerPlan::Run(steps) => steps,
    };
    show(&steps, output);
    let is_interactive = machine.is_interactive && machine.shows_in_terminal;
    if !yes {
        if !is_interactive {
            let text = "nothing was changed: run this in a terminal to be asked, or add --yes to run the commands";
            return Err(Failure::new(text, USAGE));
        }
        output.print("Run these commands? [y/N]");
        let answer = machine.input().line().await.unwrap_or_default().to_lowercase();
        if !["y", "yes"].contains(&answer.as_str()) {
            output.print("nothing was changed");
            return Ok(0);
        }
    }
    for command in steps.commands {
        let tools = machine.tools.clone();
        let done = spawn_blocking(move || run(&tools, &command, is_interactive)).await;
        done.unwrap_or_else(|error| Err(Failure::new(error.to_string(), RUNTIME)))?;
    }
    output.print(&format!("\nDone. {}", steps.afterwards));
    Ok(0)
}

fn show(steps: &LinuxDockerSteps, output: &mut Output) {
    output.print(&format!("To {}, kinhin would run:\n", steps.title));
    for command in &steps.commands {
        output.print(&format!("  {}", command.join(" ")));
    }
    output.print("");
    for note in &steps.notes {
        output.print(note);
    }
}

/// Runs one command. Where nobody can type a password `sudo` fails instead of waiting for one.
fn run(tools: &ToolHost, command: &[String], is_interactive: bool) -> Result<(), Failure> {
    let failed = |why: String| Failure::new(format!("{} failed: {why}", command.join(" ")), RUNTIME);
    let (name, arguments) = command
        .split_first()
        .map_or(("", command), |(name, rest)| (name.as_str(), rest));
    let program = (tools.find)(name).ok_or_else(|| failed(format!("{name} was not found")))?;
    let mut line = vec![program.display().to_string()];
    if name == "sudo" && !is_interactive {
        line.push("-n".to_owned());
    }
    line.extend_from_slice(arguments);
    (tools.in_terminal)(&line).map_err(failed)
}
