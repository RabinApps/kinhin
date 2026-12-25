//! The scale sets of a GitHub account. `scaleSetPlan` in `FleetEngine+Accounts.swift`.

use kinhin_config::ScaleSet;
use kinhin_domain::RuntimeId;
use kinhin_forges::github::ScaleSetTarget;
use kinhin_plan::placement::all_names;

use super::Settings;
use super::general::leads_back;

impl Settings {
    /// The scale sets that `set` stands for. A workflow can only name one (`runs-on: kinhin-docker`), so each place where
    /// jobs run has its own, and so has each image of the VMs. With one such place that is `set` itself, and else it is the
    /// one for the VMs of the default image.
    pub(crate) fn scale_sets(&self, set: &ScaleSet) -> Vec<ScaleSetTarget> {
        let host = self.host.as_ref().map(|_| RuntimeId::Host);
        let places: Vec<_> = self.pools.runtimes().chain(host).collect();
        let is_only = places.len() == 1;
        // As the labels of the runners there: `kinhin-docker`.
        let name = |runtime| match runtime {
            _ if is_only => set.name.clone(),
            RuntimeId::Tart => set.name.clone(),
            RuntimeId::AppleContainer => format!("{}-container", set.name),
            other => format!("{}-{}", set.name, other.as_str()),
        };
        let runtimes = places
            .into_iter()
            .map(|runtime| self.scale_set(name(runtime), runtime, None));
        // The jobs of a set have its labels, and find the image by them.
        let images = self
            .pools
            .on(RuntimeId::Tart)
            .filter(|pool| leads_back(&self.pools, pool));
        let images = images.filter_map(|pool| pool.vm_name());
        let images = images.map(|image| self.scale_set(format!("{}-{image}", set.name), RuntimeId::Tart, Some(image)));
        runtimes.chain(images).collect()
    }

    /// The set `name` for the jobs on `runtime`, in VMs of the image `image` or of the default one.
    fn scale_set(&self, name: String, runtime: RuntimeId, image: Option<&str>) -> ScaleSetTarget {
        // Its jobs have these labels. They chose their place with the set, so none may look like one that asks for a general
        // name: `placement:` would send it to another place, where a runner of this set never starts.
        let general: Vec<_> = self.general.iter().flat_map(|it| all_names(&it.sizes)).collect();
        let is_own = |label: &&String| !general.iter().any(|name| name.eq_ignore_ascii_case(label));
        ScaleSetTarget {
            name,
            runtime,
            image: (runtime == RuntimeId::Tart).then(|| self.pools.of(runtime, image).image.clone()),
            labels: self.labels_on(runtime, image).iter().filter(is_own).cloned().collect(),
        }
    }
}
