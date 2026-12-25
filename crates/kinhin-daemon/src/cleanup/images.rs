//! The images that kinhin made. Swift removes those that the config names, also one that the user made, and forgets those for
//! projects.

use kinhin_config::Config;
use kinhin_domain::RuntimeId;
use kinhin_images::{ImageError, InstalledImage};
use kinhin_runtimes::ContainerTool;
use tokio_util::sync::CancellationToken;

use super::{Cleanup, CleanupPlan};
use crate::{Images, Refusal, Workshop};

/// The images that kinhin made or downloaded to make one.
pub(super) struct OwnImages {
    /// Removes them.
    images: Images,
    pub(super) own: Vec<InstalledImage>,
    /// Why some may be missing here.
    pub(super) notes: Vec<String>,
}

impl Cleanup {
    /// The images that kinhin made or downloaded to make one, and why some may be missing here.
    pub(super) async fn own_images(&self, config: Option<Config>) -> Result<OwnImages, Refusal> {
        let make = move |workshop: &Workshop| (workshop.images_for(config), workshop.outside.container_tools());
        let (images, tools) = self.workshop.away(make).await?;
        let has_docker = tools
            .iter()
            .map(ContainerTool::runtime)
            .any(|runtime| runtime == RuntimeId::Docker);
        let (mut own, mut notes) = (Vec::new(), Vec::new());
        for runtime in images.runtimes() {
            // Without Docker there are none, and that is no problem.
            if runtime == RuntimeId::Docker && !has_docker {
                continue;
            }
            match images.installed(runtime, &CancellationToken::new()).await {
                // Apple's tool needs some of them to start anything.
                Ok(found) => own.extend(found.into_iter().filter(|image| image.is_owned && !image.is_required)),
                Err(error) => {
                    let why = self.workshop.without_secrets(&error.to_string(), images.config());
                    notes.push(format!("could not list the images ({why}); they stay"));
                }
            }
        }
        Ok(OwnImages { images, own, notes })
    }

    /// Removes the images of `plan` that no instance uses.
    pub(super) async fn remove_images(
        &self,
        config: Option<Config>,
        plan: &CleanupPlan,
        left: &mut Vec<String>,
    ) -> Result<(), Refusal> {
        if plan.images.is_empty() {
            return Ok(());
        }
        // Asked again: the instances that used them may be gone now.
        let found = self.own_images(config).await?;
        let (images, mut found, notes) = (found.images, found.own, found.notes);
        left.extend(notes);
        found.retain(|image| {
            let mut planned = plan.images.iter();
            planned.any(|(runtime, name)| *runtime == image.runtime && *name == image.name)
        });
        let (free, used): (Vec<_>, Vec<_>) = found.into_iter().partition(|image| image.used_by.is_empty());
        left.extend(used.iter().map(|image| {
            let users = image.used_by.join(", ");
            format!("the image {} stays, because something uses it: {users}", image.name)
        }));
        let removed: Result<(), ImageError> = images.remove(&free, &CancellationToken::new()).await;
        if let Err(error) = removed {
            left.push(self.workshop.without_secrets(&error.to_string(), images.config()));
        }
        Ok(())
    }
}
