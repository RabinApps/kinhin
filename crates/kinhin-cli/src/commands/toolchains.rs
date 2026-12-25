//! `toolchains`. `ToolchainsCommand.swift`, so far only `prune`.

use kinhin_daemon::{CachePrune, megabytes};
use kinhin_domain::counted;

use crate::failure::{Failure, NEEDS_ATTENTION};
use crate::output::Output;
use crate::process::Machine;

/// Removes old downloads, whatever `auto_prune` says: somebody asked for it. Swift also removes images for projects here;
/// this daemon does that by itself.
pub(super) async fn prune(machine: Machine, is_dry: bool, output: &mut Output) -> Result<u8, Failure> {
    let (workshop, _writer) = machine.workshop()?;
    let done = workshop.prune_downloads(is_dry).await?;
    Ok(tell(&done, is_dry, output))
}

/// Says what was `done`, and returns the exit code.
fn tell(done: &CachePrune, is_dry: bool, output: &mut Output) -> u8 {
    let (begin, freed, nothing) = if is_dry {
        ("Would prune:", "Would free", "Nothing to prune.")
    } else {
        ("Pruned:", "Freed", "Cache is clean — nothing pruned.")
    };
    let files = |count: usize| counted(count, "file", "files");
    if done.removed.is_empty() {
        output.print(nothing);
    } else {
        output.print(begin);
        for (folder, (count, bytes)) in &done.removed {
            output.print(&format!("  {folder}  {} ({})", files(*count), megabytes(*bytes)));
        }
        output.print(&format!("{freed} {} total.", megabytes(done.total().1)));
    }
    if done.failed == 0 {
        return 0;
    }
    output.warn(&format!("{} could not be removed", files(done.failed)));
    NEEDS_ATTENTION
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn what_stays_although_it_is_old_needs_attention() {
        let mut output = Output::new(Box::new(std::io::sink()), Box::new(std::io::sink()), false);
        let mut done = CachePrune::default();
        assert_eq!(tell(&done, false, &mut output), 0);
        done.failed = 1;
        assert_eq!(tell(&done, false, &mut output), NEEDS_ATTENTION);
    }
}
