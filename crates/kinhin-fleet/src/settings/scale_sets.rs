//! The scale sets of a GitHub account. `scaleSetPlan` in `FleetEngine+Accounts.swift`.

use kinhin_config::ScaleSet;
use kinhin_domain::RuntimeId;
use kinhin_forges::github::ScaleSetTarget;

use super::Settings;

impl Settings {
    /// The scale sets that `set` stands for. A workflow can only name one (`runs-on: kinhin-docker`), so each place where
    /// jobs run has its own. With one such place that is `set` itself.
    pub(crate) fn scale_sets(&self, set: &ScaleSet) -> Vec<ScaleSetTarget> {
        let target = |name: String, runtime| ScaleSetTarget {
            name,
            runtime,
            labels: self.labels_on(runtime).to_vec(),
        };
        if self.host.is_none() {
            return vec![target(set.name.clone(), RuntimeId::Docker)];
        }
        let places = [RuntimeId::Docker, RuntimeId::Host];
        places
            .map(|runtime| target(format!("{}-{}", set.name, runtime.as_str()), runtime))
            .into()
    }
}
