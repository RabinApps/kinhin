//! Which image a new Tart instance clones.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::{RuntimeId, VmPhase, VmRecord};

use super::demand::image_jobs;
use super::instance::{Instance, Planned};
use super::member::Member;
use super::{Input, MacosVms, count};

/// The image with the most unmet demand, of `queued` Tart jobs; "" for the base image. A named image wins from the base
/// image among equals, and of several named ones the last by name. The first of `pinned` that has unmet demand goes before
/// all of them. `served` counts the instances that serve each image's demand. Only an image that `fits` is chosen; `None`
/// when jobs wait and none of their images does, because a runner of another image could not take them.
fn choose_image<'a>(
    queued: i64,
    by_image: &BTreeMap<&'a str, i64>,
    served: &BTreeMap<&str, i64>,
    pinned: &'a [String],
    fits: impl Fn(&str) -> bool,
) -> Option<&'a str> {
    let unmet = |image: &str| image_jobs(queued, by_image, image) - served.get(image).copied().unwrap_or(0);
    if let Some(image) = pinned.iter().find(|image| unmet(image) > 0 && fits(image)) {
        return Some(image);
    }
    let has_base = fits("");
    let least = if has_base { unmet("").max(1) } else { 1 };
    let named = by_image.keys().filter(|image| !image.is_empty());
    let (able, full): (Vec<_>, Vec<_>) = named
        .map(|image| (unmet(image), *image))
        .filter(|(unmet, _)| *unmet > 0)
        .partition(|(_, image)| fits(image));
    let best = able.into_iter().filter(|(unmet, _)| *unmet >= least).max();
    let base = (has_base && (unmet("") > 0 || full.is_empty())).then_some("");
    best.map(|(_, image)| image).or(base)
}

/// Whether `instance` counts against the limit of macOS VMs.
fn is_macos(limit: &MacosVms, instance: &Instance<'_>) -> bool {
    instance.member.runtime == RuntimeId::Tart && !limit.linux_images.contains(instance.image)
}

impl Input {
    /// How many more VMs of the Tart image `image` macOS allows beside `instances`, when those `in_flight` for the warm pool
    /// have their place too, and those that are being removed still have theirs. `None` for no limit.
    pub(super) fn macos_room(
        &self,
        image: &str,
        instances: &[Instance<'_>],
        in_flight: &[Instance<'_>],
    ) -> Option<i64> {
        // One whose removal failed may stay for ever, or be gone.
        let is_leaving = |record: &&VmRecord| record.phase == VmPhase::Deleting && record.error.is_none();
        let leaving = self
            .records
            .iter()
            .filter(is_leaving)
            .map(|record| self.instance(record));
        self.macos_room_beside(image, instances.iter().chain(in_flight).copied().chain(leaving))
    }

    /// The same beside `instances` alone. `None` for no limit.
    pub(super) fn macos_room_beside<'a>(
        &self,
        image: &str,
        instances: impl Iterator<Item = Instance<'a>>,
    ) -> Option<i64> {
        let limit = self
            .macos_vms
            .as_ref()
            .filter(|limit| !limit.linux_images.contains(image))?;
        Some(limit.most - count(instances.filter(|instance| is_macos(limit, instance))))
    }

    /// Marks the `slots` whose VM macOS would refuse now, because those that make room for it are not gone yet.
    pub(super) fn hold_macos_slots(&self, slots: &mut [Planned<'_>]) {
        let mut present = self.active_instances();
        for slot in slots.iter_mut() {
            if slot.member.runtime != RuntimeId::Tart || slot.claim.is_some() {
                continue;
            }
            slot.waits = !self.tart_image_fits(slot.member.name, &present, &[]);
            if !slot.waits {
                present.push(self.started(slot));
            }
        }
    }

    /// Whether macOS allows one more VM of the Tart image `image`, as [`macos_room`](Self::macos_room) counts.
    pub(super) fn tart_image_fits(&self, image: &str, instances: &[Instance<'_>], in_flight: &[Instance<'_>]) -> bool {
        let room = self.macos_room(image, instances, in_flight);
        room.is_none_or(|room| room > 0)
    }

    /// The image a new Tart instance beside `instances` clones; "" for the base image. By each account's own unmet jobs
    /// when they are known and images are told apart. `None` when macOS allows no VM of an image that jobs wait for.
    pub(super) fn choose_tart_image(&self, instances: &[Instance<'_>], in_flight: &[Instance<'_>]) -> Option<&str> {
        let fits = |image: &str| self.tart_image_fits(image, instances, in_flight);
        let tells_apart = self.tells_images_apart();
        if tells_apart && !self.per_account.images.is_empty() {
            let mut images: BTreeSet<&str> = self.image_demand.keys().map(String::as_str).collect();
            images.insert("");
            let unmet: BTreeMap<&str, i64> = images
                .into_iter()
                .map(|image| (image, self.unmet_of(Member::new(RuntimeId::Tart, image), instances)))
                .collect();
            return choose_image(unmet.values().sum(), &unmet, &BTreeMap::new(), &self.pins.images, fits);
        }
        // While images are not told apart, a busy instance counts for its image although its job left the queue.
        let serving = instances
            .iter()
            .filter(|instance| instance.member.runtime == RuntimeId::Tart && (!tells_apart || self.covers(instance)));
        let mut served: BTreeMap<&str, i64> = BTreeMap::new();
        for instance in serving {
            *served.entry(instance.image).or_default() += 1;
        }
        let by_image = self.image_demand.iter().map(|(image, jobs)| (image.as_str(), *jobs));
        choose_image(
            self.jobs_on(RuntimeId::Tart),
            &by_image.collect(),
            &served,
            &self.pins.images,
            fits,
        )
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn choose(queued: i64, by_image: &[(&'static str, i64)], served: &[(&str, i64)], pinned: &[&str]) -> String {
        let pinned: Vec<String> = pinned.iter().map(|image| (*image).to_owned()).collect();
        let by_image = by_image.iter().copied().collect();
        let served = served.iter().copied().collect();
        choose_image(queued, &by_image, &served, &pinned, |_| true)
            .unwrap()
            .to_owned()
    }

    // ScalePlanWarmPoolTests.testChooseImagePrefersTheImageWithUnmetDemand
    #[test]
    fn the_image_with_the_most_unmet_demand_is_cloned() {
        for (queued, by_image, served, expected) in [
            (1, &[("xcode", 1)][..], &[][..], "xcode"),
            (3, &[("xcode", 1)], &[], ""),
            (1, &[("xcode", 1)], &[("xcode", 1)], ""),
            (2, &[], &[], ""),
            // Listed base jobs are base demand, not a name to clone.
            (1, &[("", 1)], &[], ""),
            (1, &[("", 1)], &[("", 1)], ""),
            (1, &[("", 2), ("xcode", 1)], &[], ""),
            // Equal: a named image before the base image, and the last by name.
            (2, &[("xcode", 1)], &[], "xcode"),
            (2, &[("a", 1), ("b", 1)], &[], "b"),
            (4, &[("a", 2), ("b", 1)], &[], "a"),
        ] {
            assert_eq!(
                choose(queued, by_image, served, &[]),
                expected,
                "{queued} {by_image:?} {served:?}"
            );
        }
    }

    #[test]
    fn the_first_pinned_image_with_unmet_demand_goes_first() {
        let by_image = [("a", 1), ("b", 5)];
        for (pinned, served, expected) in [
            (&["a", "b"][..], &[][..], "a"),
            (&["a", "b"], &[("a", 1)], "b"),
            (&["gone", "a"], &[], "a"),
            (&["", "a"], &[], ""),
            (&["", "a"], &[("", 1)], "a"),
        ] {
            assert_eq!(choose(7, &by_image, served, pinned), expected, "{pinned:?} {served:?}");
        }
    }
}
