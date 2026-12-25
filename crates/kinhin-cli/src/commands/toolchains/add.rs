//! `toolchains add`. `ToolchainsCommand.add`

use kinhin_daemon::{AddError, AddedTools, Client, ImageOutcome, Workshop};
use tokio_util::sync::CancellationToken;

use crate::commands::image::until_ended;
use crate::failure::{CANCELLED, Failure, NEEDS_ATTENTION, USAGE};
use crate::output::Output;
use crate::process::Machine;

/// Adds the tools. An instance or an image that lacks them afterwards needs attention.
pub(super) async fn run(
    machine: Machine,
    ids: Vec<String>,
    pool: Option<String>,
    output: &mut Output,
) -> Result<u8, Failure> {
    let client = machine.client();
    let work = async |workshop: &Workshop, cancel: &CancellationToken| {
        let mut progress = |text: String| output.print(&format!("  {text}…"));
        // It can make an image, which is a large future.
        Box::pin(workshop.add_toolchains(ids, pool, &mut progress, cancel)).await
    };
    match until_ended(machine, work).await? {
        Ok(added) => {
            tell(&added, output);
            if added.is_config_changed {
                reload(&client, output).await;
            }
            Ok(if added.is_complete() { 0 } else { NEEDS_ATTENTION })
        }
        Err(AddError::Usage(text)) => Err(Failure::new(text, USAGE)),
        Err(AddError::Cancelled { is_config_changed }) => {
            if is_config_changed {
                reload(&client, output).await;
            }
            output.note("cancelled — run the same command again to finish");
            Ok(CANCELLED)
        }
        Err(error) => Err(error.into()),
    }
}

/// `ToolchainsCommand.addSummary`
fn tell(added: &AddedTools, output: &mut Output) {
    let AddedTools {
        title,
        prepare_command,
        updated,
        ..
    } = added;
    output.print(&if added.is_config_changed {
        format!("✓ config.yaml: toolchains added to {title}")
    } else {
        format!("config.yaml already lists these for {title}")
    });
    output.print(&if updated.is_empty() {
        "No running instance was updated.".to_owned()
    } else {
        format!("✓ installed on {} running: {}", updated.len(), updated.join(", "))
    });
    output.print(&match &added.image {
        ImageOutcome::Updated => format!("✓ added to {title}: new instances have the tools"),
        ImageOutcome::AlreadyThere => format!("{title} already has them"),
        ImageOutcome::Failed(why) => format!(
            "✗ {title} was not updated ({why}); new instances lack the tools until you run the command again or \
             `{prepare_command}`"
        ),
    });
    for instance in &added.not_updated {
        output.note(&format!("not updated: {}: {}", instance.id, instance.reason));
    }
}

/// Tells the daemon that runs about the new config file.
async fn reload(client: &Client, output: &mut Output) {
    if !client.is_alive().await {
        return;
    }
    match client.reload_config().await {
        Ok(()) => output.print("daemon notified — config reloaded"),
        Err(error) => output.warn(&format!("saved, but the daemon did not accept the reload — {error}")),
    }
}
