//! Where jobs run, for somebody who wants to see it. `RuntimesPaneViewModel.pools`.

use kinhin_domain::RuntimeId;

use super::{Settings, labels};

/// A runtime that takes jobs.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RuntimePlace {
    /// The runtime.
    pub runtime: RuntimeId,
    /// The labels its runners register with, those of its default pool when it has several.
    pub labels: Vec<String>,
    /// How many instances it has room for. `None` for the machine itself, which has no limit of its own.
    pub cap: Option<i64>,
}

/// The labels of one pool.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct PoolLabels {
    /// Those that say what it is.
    pub labels: Vec<String>,
    /// All that its runners register with: those, and the general names of `placement:`.
    pub registered: Vec<String>,
}

impl Settings {
    /// What a job can ask for to run on `runtime`: the labels of each pool there that takes jobs, those of its default one
    /// first. The machine itself answers also when no route sends jobs to it yet, as if there were one.
    #[must_use]
    pub fn pool_labels(&self, runtime: RuntimeId) -> Vec<PoolLabels> {
        if runtime == RuntimeId::Host {
            let labels = labels::of_host(&self.fleet_labels);
            let registered = labels.clone();
            return vec![PoolLabels { labels, registered }];
        }
        let pools = self.pools.on(runtime).filter(|pool| pool.is_enabled);
        let labels = pools.map(|pool| PoolLabels {
            labels: pool.labels.clone(),
            registered: pool.registered.clone(),
        });
        labels.collect()
    }

    /// Every runtime that takes jobs, in the order of their names. The machine itself is among them also when its jobs wait
    /// because a route asks for an isolation that it cannot give.
    #[must_use]
    pub fn places(&self) -> Vec<RuntimePlace> {
        let is_alone = self.pools.runtimes().count() == 1;
        let place = |runtime: RuntimeId| RuntimePlace {
            runtime,
            labels: self.labels_on(runtime, None).to_vec(),
            cap: self.shares.caps.get(&runtime).copied().map(|cap| {
                // A single one is only held back by the limit of the fleet.
                if is_alone { cap.min(self.bounds.capacity) } else { cap }
            }),
        };
        let host = self.host.iter().map(|_| RuntimeId::Host);
        let mut places: Vec<_> = self.pools.runtimes().chain(host).map(place).collect();
        places.sort_by_key(|place| place.runtime.as_str());
        places
    }

    /// Where a job runs that no route is about.
    #[must_use]
    pub fn default_runtime(&self) -> RuntimeId {
        self.pools.default().runtime
    }
}

#[cfg(test)]
mod tests {
    use kinhin_domain::HostOs;
    use kinhin_domain::RuntimeId::{AppleContainer, Docker, Host, Tart};

    use super::*;
    use crate::settings::tests::{config, gitea, host};

    fn places(more: &str) -> (RuntimeId, Vec<RuntimePlace>) {
        let fleet = Settings::on(HostOs::MacOs, &config(&gitea(more), HostOs::MacOs), &host()).unwrap();
        (fleet.default_runtime(), fleet.places())
    }

    #[test]
    fn each_runtime_that_takes_jobs_is_there_once() {
        let (default, all) = places(
            "docker: {image: b, cpus: 1, memory_gb: 1, max_slots: 1}\ncontainer: {image: a, cpus: 1, memory_gb: 2}\n\
             runtimes: {default: tart, routes: [{pattern: acme/api, runtime: host, consent: true}]}",
        );
        let runtimes: Vec<_> = all.iter().map(|place| place.runtime).collect();
        assert_eq!((default, runtimes), (Tart, vec![AppleContainer, Docker, Host, Tart]));
        for place in &all {
            // Only the default one gets what the others leave.
            assert_eq!(
                place.cap.is_none(),
                matches!(place.runtime, Host | AppleContainer),
                "{place:?}"
            );
            assert!(place.labels.contains(&"self-hosted".to_owned()), "{place:?}");
        }
    }

    #[test]
    fn each_pool_says_what_a_job_can_ask_for() {
        let more = "container:
  cpus: 1
  memory_gb: 2
  pools: {small: {default: true, image: a}, big: {image: b, labels: [gpu]}, off: {image: c, labels: [x], enabled: false}}
runtimes: {default: appleContainer}
";
        let text = config(&gitea(more), HostOs::MacOs);
        let fleet = Settings::on(HostOs::MacOs, &text, &host()).unwrap();
        let of = |runtime| -> Vec<String> {
            let pools = fleet.pool_labels(runtime).into_iter();
            pools.filter_map(|pool| pool.labels.last().cloned()).collect()
        };
        assert_eq!(of(AppleContainer), ["kinhin-container-small", "kinhin-container-big"]);
        assert_eq!(of(Docker).len(), 0);
        assert_eq!(of(Host), ["kinhin-host"]);
    }

    #[test]
    fn a_single_runtime_has_the_limit_of_the_fleet() {
        let cap = |more: &str| {
            let (default, all) = places(&format!(
                "docker: {{image: b, cpus: 1, memory_gb: 1, max_slots: 3}}\n{more}"
            ));
            assert_eq!(default, Docker);
            all.into_iter().map(|place| place.cap).collect::<Vec<_>>()
        };
        assert_eq!(cap("max_runners: 1"), [Some(1)]);
        assert_eq!(cap("max_runners: 2"), [Some(2)]);
    }
}
