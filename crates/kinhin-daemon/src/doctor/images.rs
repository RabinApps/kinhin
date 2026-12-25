//! What the images on this machine take: `DoctorReportBuilder+ImageSections.swift`.

use std::collections::BTreeMap;

use kinhin_images::{InstalledImage, plan_prune};
use kinhin_schema::rpc::DoctorReplyImagePrune;

/// The images of the runtimes that the config uses.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub(crate) struct ImageFindings {
    /// Those of each runtime that could list them, by its name in Swift's report.
    pub(crate) installed: BTreeMap<&'static str, Vec<InstalledImage>>,
    /// Whether all of these runtimes did.
    pub(crate) is_complete: bool,
}

impl ImageFindings {
    /// How many GB they take on each runtime that knows it. Images that share data each count in full.
    pub(super) fn total_gb(&self) -> Option<BTreeMap<String, i64>> {
        let of = |(name, images): (&&str, &Vec<InstalledImage>)| Some(((*name).to_owned(), sum(images)?));
        let totals: BTreeMap<_, _> = self.installed.iter().filter_map(of).collect();
        (!totals.is_empty()).then_some(totals)
    }

    /// What `kinhin image prune` would offer to remove, if that is anything.
    pub(super) fn prune(&self) -> Option<DoctorReplyImagePrune> {
        let unused: Vec<_> = self.installed.values().flat_map(|images| plan_prune(images)).collect();
        (!unused.is_empty()).then(|| DoctorReplyImagePrune {
            command: "kinhin image prune".to_owned(),
            count: i64::try_from(unused.len()).unwrap_or(i64::MAX),
            reclaim_gb: sum(unused),
        })
    }
}

/// `None` when no image has a size.
fn sum<'a>(images: impl IntoIterator<Item = &'a InstalledImage>) -> Option<i64> {
    let sizes = images.into_iter().filter_map(|image| image.size_gb);
    let total = sizes.reduce(u64::saturating_add)?;
    Some(i64::try_from(total).unwrap_or(i64::MAX))
}

#[cfg(test)]
mod tests {
    use kinhin_domain::RuntimeId;

    use super::*;

    fn image(name: &str, size_gb: Option<u64>, is_configured: bool) -> InstalledImage {
        InstalledImage {
            runtime: RuntimeId::Docker,
            name: name.to_owned(),
            size_gb,
            is_configured,
            is_owned: true,
            is_required: false,
            used_by: Vec::new(),
            toolchains: Vec::new(),
        }
    }

    // DoctorReportTests on imageTotalGB and imagePrune
    #[test]
    fn the_images_are_added_up_and_the_unused_ones_named() {
        let of = |images| ImageFindings {
            installed: BTreeMap::from([("docker", images), ("tart", Vec::new())]),
            is_complete: true,
        };
        let found = of(vec![
            image("used", Some(4), true),
            image("old", Some(3), false),
            image("odd", None, false),
        ]);
        assert_eq!(found.total_gb(), Some(BTreeMap::from([("docker".to_owned(), 7)])));
        let prune = found.prune().unwrap();
        assert_eq!((prune.count, prune.reclaim_gb), (2, Some(3)));
        assert_eq!(prune.command, "kinhin image prune");

        let used = of(vec![image("used", None, true)]);
        assert_eq!((used.total_gb(), used.prune()), (None, None));
    }
}
