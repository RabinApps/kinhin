//! Which runtime a job goes to that no route and no label of a runtime is about.
//!
//! `RuntimeRouter` in Swift sends all of them to the default runtime. Its runners do not have the labels that only a pool of
//! another one has, so there an instance starts that never gets the job.

use std::iter::once;

use kinhin_domain::{ForgeId, LinuxPlatform, RuntimeId};

use super::Settings;

impl Settings {
    /// The default runtime, or the first other one whose runners have the labels `asked` if those of the default have not.
    ///
    /// # Errors
    /// Why a job of `account` that asks for them runs nowhere. An instance could only stand idle beside it.
    pub(super) fn fitting(&self, account: &str, asked: &[String]) -> Result<RuntimeId, String> {
        let default = self.pools.default().runtime;
        let known = self.known(account, asked);
        let taking = |runtime: RuntimeId| self.pools.taking(runtime, asked);
        let fits = |runtime: &RuntimeId| {
            let pool = taking(*runtime);
            pool.is_some_and(|pool| known.iter().all(|label| pool.offers(label)))
        };
        let others = self.pools.runtimes().filter(|runtime| *runtime != default);
        if let Some(runtime) = once(default).chain(others).find(fits) {
            return Ok(runtime);
        }
        // It mixes labels of several pools of the default runtime, or leaves one out that its pool wants. No pool claims
        // such a job, so it is for the default one, as docs/runtimes.md says.
        let is_offered = |label: &&String| self.pools.on(default).any(|pool| pool.offers(label));
        if taking(default).is_some() && known.iter().all(is_offered) {
            return Ok(default);
        }
        Err(no_runner(known))
    }

    /// Those of `asked` that say something about where a job of `account` can run: the ones that only some runners of this
    /// fleet may have. Any other may be one that the server knows and this engine does not.
    fn known<'a>(&self, account: &str, asked: &'a [String]) -> Vec<&'a String> {
        let own = self.labels_everywhere(account);
        let x64 = LinuxPlatform::Amd64.runner_label();
        let offered = self.all_labels();
        let mut asked: Vec<_> = asked.iter().collect();
        asked.retain(|label| {
            let is_in = |labels: &[String]| labels.iter().any(|own| own.eq_ignore_ascii_case(label));
            !is_in(own) && (label.eq_ignore_ascii_case(x64) || is_in(&offered))
        });
        asked
    }

    /// The labels that every runner of `account` gets besides those of its pool.
    fn labels_everywhere(&self, account: &str) -> &[String] {
        let account = self.account(account).map(|account| &account.account);
        let account = account.filter(|account| {
            matches!(
                account.forge,
                ForgeId::Buildkite | ForgeId::AzureDevOps | ForgeId::Bitbucket
            )
        });
        account
            .and_then(|account| account.labels.as_deref())
            .unwrap_or_default()
    }
}

/// Why a job that asks for `labels` runs nowhere.
pub(crate) fn no_runner<'a>(labels: impl IntoIterator<Item = &'a String>) -> String {
    let labels: Vec<_> = labels.into_iter().map(String::as_str).collect();
    format!("no pool has runners with all of [{}]", labels.join(", "))
}
