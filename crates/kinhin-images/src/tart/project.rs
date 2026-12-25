//! The images of Tart for single projects. `ProjectImageBuilder.swift`, without its queue: the engine decides when one is
//! made.

use std::collections::{BTreeMap, BTreeSet};
use std::time::{Duration, UNIX_EPOCH};

use kinhin_domain::{ForgeId, Timestamp};
use tokio_util::sync::CancellationToken;

use super::{COMPONENT, TartBake, TartBase, TartImages};
use crate::project::{ProjectBake, ProjectImage, ProjectImageLimits, plan_project_prune};
use crate::{ImageError, Registry};

impl TartImages {
    /// The images for projects that a VM can start from. Not one whose base was made again since: it has the runner agents
    /// from before. Swift removes those when the command makes the base, but not when the engine does.
    ///
    /// # Errors
    /// When Tart does not say which there are.
    pub async fn project_images(&self, cancel: &CancellationToken) -> Result<Vec<ProjectImage>, ImageError> {
        let vms = self.tart.images(cancel).await?;
        let baked = self.bench.baked.all().await.into_iter();
        let baked: BTreeMap<_, _> = baked.map(|record| (record.image, record.baked_at)).collect();
        let mut images = self.bench.baked.projects().all().await;
        images.retain(|image| {
            let is_older = baked.get(&image.base).is_some_and(|at| *at > image.created_at);
            !is_older && vms.iter().any(|vm| vm.name == image.name)
        });
        Ok(images)
    }

    /// Makes the image of `bake`, with the runner agents of `forges`. Each step may take `limit`. The user's own scripts do
    /// not run: they are for the base, which has what they did.
    ///
    /// # Errors
    /// Any [`ImageError`] but those of a registry.
    pub async fn prepare_project(
        &self,
        bake: &ProjectBake,
        limit: Duration,
        forges: &BTreeSet<ForgeId>,
        cancel: &CancellationToken,
    ) -> Result<(), ImageError> {
        let name = bake.name();
        let order = TartBake {
            base: TartBase::new(&bake.base),
            target: name.clone(),
            toolchains: Some(bake.toolchains.clone()),
            // Only what its own repository trusts writes there.
            cache: bake.cache.is_some().then(|| bake.key()),
            provision_script: None,
            macos_provision_script: None,
            linux_provision_script: None,
            step_timeout: limit,
        };
        let begun = self.bench.clock.wall().duration_since(UNIX_EPOCH).unwrap_or_default();
        let begun = Timestamp::from_unix_seconds(begun.as_secs_f64())?;
        let text = format!("baking project image {name} from {}", bake.base);
        self.services.log.info(COMPONENT, &text);
        self.prepare(&order, Registry, forges, cancel).await?;
        self.bench.baked.projects().made(bake, begun).await;
        let text = format!("project image {name} is ready");
        self.services.log.info(COMPONENT, &text);
        Ok(())
    }

    /// Removes the images for projects that `limits` leave no place for, but none of `in_use`. Returns the names of those
    /// that are gone.
    ///
    /// # Errors
    /// [`ImageError::Deletion`] with those that Tart did not remove, and when another kinhin is making images.
    pub async fn prune_projects(
        &self,
        limits: ProjectImageLimits,
        in_use: &BTreeSet<String>,
        now: Timestamp,
        cancel: &CancellationToken,
    ) -> Result<Vec<String>, ImageError> {
        let records = self.bench.baked.projects().all().await;
        let doomed = plan_project_prune(&records, limits, in_use, now);
        if !doomed.is_empty() {
            self.remove(&doomed, cancel).await?;
        }
        for name in &doomed {
            self.services
                .log
                .info(COMPONENT, &format!("pruned project image {name}"));
        }
        Ok(doomed)
    }
}
