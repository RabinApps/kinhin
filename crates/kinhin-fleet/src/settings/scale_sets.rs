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
            labels: self.labels_on(runtime, None).to_vec(),
        };
        let host = self.host.as_ref().map(|_| RuntimeId::Host);
        let places: Vec<_> = self.pools.runtimes().chain(host).collect();
        if let [runtime] = places.as_slice() {
            return vec![target(set.name.clone(), *runtime)];
        }
        // As the labels of the runners there: `kinhin-docker`.
        let end = |runtime| match runtime {
            RuntimeId::AppleContainer => "container",
            other => other.as_str(),
        };
        places
            .into_iter()
            .map(|runtime| target(format!("{}-{}", set.name, end(runtime)), runtime))
            .collect()
    }
}
