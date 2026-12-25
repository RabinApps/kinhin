//! Keeping what Tart pulled within bounds. `TartCachePrune.swift` and `TartPullGuard.swift`.

use std::time::Duration;

use kinhin_core::state_file::read_bounded;
use kinhin_domain::{RuntimeError, Timestamp};
use tokio_util::sync::CancellationToken;

use super::TartRuntime;
use crate::Error;
use crate::tool::Tool;

const TIMEOUT: Duration = Duration::from_mins(10);
/// A pull that ended less than this many seconds ago keeps the cache as it is.
const GRACE: f64 = 3600.0;
/// A clone of an image in a registry pulls it too. Another process can do both, such as `kinhin image prepare`.
const PULLS: &str = "tart (pull|clone)";
/// The time at which the last pull ended, in seconds since 1970. Swift writes and reads it too.
pub(super) const LAST_PULL: &str = "tart-last-pull";
/// More than a number takes.
const MARKER_BYTES: u64 = 256;

impl TartRuntime {
    /// Removes what Tart has pulled and not used, beyond `max_gb` or for `max_age_days`; 0 is no bound. The VMs stay. It says
    /// what it did, and `None` when there is no bound: Tart would remove everything then.
    ///
    /// # Errors
    /// [`Error::PruneDeferred`] while something is pulled or was a moment ago, and when Tart fails.
    pub async fn prune_cache(
        &self,
        max_gb: u32,
        max_age_days: u32,
        now: Timestamp,
        cancel: &CancellationToken,
    ) -> Result<Option<String>, RuntimeError> {
        let bounds = [
            (max_gb, "--space-budget", format!("budget {max_gb} GB")),
            (max_age_days, "--older-than", format!("unused for {max_age_days} days")),
        ];
        let bounds: Vec<_> = bounds.into_iter().filter(|(bound, ..)| *bound > 0).collect();
        if bounds.is_empty() {
            return Ok(None);
        }
        let tool = self.tool()?;
        if let Some(reason) = self.pull_in_the_way(now, cancel).await? {
            return Err(Error::PruneDeferred(reason).into());
        }
        let mut arguments = ["prune", "--entries", "caches"].map(str::to_owned).to_vec();
        for (bound, option, _) in &bounds {
            arguments.extend([(*option).to_owned(), bound.to_string()]);
        }
        let result = tool.run(&tool.command(arguments, TIMEOUT), cancel).await?;
        tool.require(result, "tart prune caches")?;
        let done: Vec<_> = bounds.into_iter().map(|(_, _, done)| done).collect();
        Ok(Some(format!("pruned Tart's OCI cache ({})", done.join(", "))))
    }

    async fn pull_in_the_way(
        &self,
        now: Timestamp,
        cancel: &CancellationToken,
    ) -> Result<Option<String>, RuntimeError> {
        let look = Tool::new("/usr/bin/pgrep".into(), self.services.clone());
        let found = look
            .run(&look.command(["-f", PULLS], Duration::from_secs(10)), cancel)
            .await;
        // It ends with 1 when there is none. Whatever else happens counts as a pull: not to prune does no harm.
        match found {
            Err(RuntimeError::Cancelled) => return Err(RuntimeError::Cancelled),
            Ok(found) if found.exit_code == 1 => {}
            _ => return Ok(Some("a tart pull or clone is in progress".to_owned())),
        }
        // What cannot be read only loses the grace.
        let marker = self.settings.state.join(LAST_PULL);
        let marker = read_bounded(&*self.host.files, &marker, MARKER_BYTES).unwrap_or_default();
        let ended = String::from_utf8_lossy(&marker).trim().parse::<f64>().ok();
        let age = ended.map(|ended| now.unix_seconds() - ended);
        // One that is far ahead comes from a clock that was wrong.
        let recent = age.filter(|age| age.abs() < GRACE);
        Ok(recent.map(|age| format!("a tart pull finished {:.0} min ago", (age / 60.0).floor().max(0.0))))
    }
}
