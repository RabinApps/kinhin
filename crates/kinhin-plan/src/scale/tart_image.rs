//! Which image a new Tart instance clones.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::RuntimeId;

use super::Input;
use super::demand::image_jobs;
use super::instance::Instance;
use super::member::Member;

/// The image with the most unmet demand, of `queued` Tart jobs; "" for the base image. A named image wins from the base
/// image among equals, and of several named ones the last by name. The first of `pinned` that has unmet demand goes before
/// all of them. `served` counts the instances that serve each image's demand.
fn choose_image<'a>(
    queued: i64,
    by_image: &BTreeMap<&'a str, i64>,
    served: &BTreeMap<&str, i64>,
    pinned: &'a [String],
) -> &'a str {
    let unmet = |image: &str| image_jobs(queued, by_image, image) - served.get(image).copied().unwrap_or(0);
    if let Some(image) = pinned.iter().find(|image| unmet(image) > 0) {
        return image;
    }
    let least = unmet("").max(1);
    let named = by_image.keys().filter(|image| !image.is_empty());
    let best = named
        .map(|image| (unmet(image), *image))
        .filter(|(unmet, _)| *unmet >= least)
        .max();
    best.map_or("", |(_, image)| image)
}

impl Input {
    /// The image a new Tart instance beside `instances` clones; "" for the base image. By each account's own unmet jobs
    /// when they are known and images are told apart.
    pub(super) fn choose_tart_image(&self, instances: &[Instance<'_>]) -> &str {
        let tells_apart = self.tells_images_apart();
        if tells_apart && !self.per_account.images.is_empty() {
            let mut images: BTreeSet<&str> = self.image_demand.keys().map(String::as_str).collect();
            images.insert("");
            let unmet: BTreeMap<&str, i64> = images
                .into_iter()
                .map(|image| (image, self.unmet_of(Member::new(RuntimeId::Tart, image), instances)))
                .collect();
            return choose_image(unmet.values().sum(), &unmet, &BTreeMap::new(), &self.pins.images);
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
        )
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn choose(queued: i64, by_image: &[(&'static str, i64)], served: &[(&str, i64)], pinned: &[&str]) -> String {
        let pinned: Vec<String> = pinned.iter().map(|image| (*image).to_owned()).collect();
        let by_image = by_image.iter().copied().collect();
        choose_image(queued, &by_image, &served.iter().copied().collect(), &pinned).to_owned()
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
