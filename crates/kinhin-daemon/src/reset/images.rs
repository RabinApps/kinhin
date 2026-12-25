//! The images of VMs that kinhin made, for a reset of everything. Swift removes the images that the config names, also one that
//! the user made, and leaves those for projects behind, which nobody knows any more once the state is gone.

use kinhin_domain::{RuntimeId, counted};
use kinhin_images::InstalledImage;
use tokio_util::sync::CancellationToken;

use super::{Reset, ResetPlan, ResetReport};
use crate::Images;

impl Reset {
    /// Adds the images that kinhin made to `plan`, or why nobody knows them.
    pub(super) async fn look_at_images(&self, plan: &mut ResetPlan) {
        match self.own_images().await {
            Ok((_, images)) => plan.images = images.into_iter().map(|image| image.name).collect(),
            Err(why) => plan
                .problems
                .push(format!("could not list the images of VMs ({why}); they stay")),
        }
    }

    /// Removes the images of `names`, which the user has seen, and none that a VM may still run from.
    pub(super) async fn remove_images(&self, names: &[String], report: &mut ResetReport) {
        if names.is_empty() {
            return;
        }
        // Asked again: the fleet has stopped, and its VMs are gone.
        let (images, found) = match self.own_images().await {
            Ok(found) => found,
            Err(why) => {
                let text = format!("could not remove the images of VMs ({why}): {}", names.join(", "));
                report.left_behind.push(text);
                return;
            }
        };
        let found = found.into_iter().filter(|image| names.contains(&image.name));
        let (free, used): (Vec<_>, Vec<_>) = found.partition(|image| image.used_by.is_empty());
        report.left_behind.extend(used.iter().map(|image| {
            let (name, vms) = (&image.name, image.used_by.join(", "));
            format!("the image {name} stays, because there are VMs of it: {vms}")
        }));
        match images.remove(&free, &CancellationToken::new()).await {
            Err(error) => report.left_behind.push(error.to_string()),
            Ok(()) if free.is_empty() => {}
            Ok(()) => {
                let text = format!("removed {}", counted(free.len(), "image of VMs", "images of VMs"));
                report.completed.push(text);
            }
        }
    }

    async fn own_images(&self) -> Result<(Images, Vec<InstalledImage>), String> {
        let workshop = &self.workshop;
        let images = workshop.images().await;
        let images = images.map_err(|error| workshop.without_secrets(&error.to_string(), None))?;
        let installed = images.installed(RuntimeId::Tart, &CancellationToken::new()).await;
        let mut installed = installed.map_err(|error| workshop.without_secrets(&error.to_string(), None))?;
        installed.retain(|image| image.is_owned);
        Ok((images, installed))
    }
}
