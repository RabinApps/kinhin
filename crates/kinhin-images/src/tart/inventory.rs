//! The images of Tart: what there is, and removing it. The Tart parts of `ImageInventory` and `ImageDeletePlan`.

use std::collections::BTreeSet;

use kinhin_domain::{InstanceNaming, RuntimeError, RuntimeId};
use tokio_util::sync::CancellationToken;

use super::{TartBake, TartBase, TartImages};
use crate::{ImageError, InstalledImage};

impl TartImages {
    /// Every image, without the VMs of runners and bakes, whose names `naming` tells. `configured` are the images that the
    /// config wants.
    ///
    /// An image counts as used while there is any runner VM, when runners start from it. One that kinhin downloaded to make
    /// another one is its own too.
    ///
    /// # Errors
    /// When Tart does not say which there are.
    pub async fn installed(
        &self,
        configured: &[TartBake],
        naming: &InstanceNaming,
        cancel: &CancellationToken,
    ) -> Result<Vec<InstalledImage>, ImageError> {
        let vms = self.tart.images(cancel).await?;
        let records = self.bench.baked.all().await;
        let projects = self.bench.baked.projects().all().await;
        let targets: BTreeSet<&str> = configured.iter().map(|bake| bake.target.as_str()).collect();
        let newest = |bake: &TartBake| {
            let mut records = records.iter();
            let record = records.find(|record| record.image == bake.target && record.source == bake.base.reference);
            let digest = record.and_then(|record| record.digests.first());
            bake.base
                .argument(bake.base.digest.as_ref().or(digest).map(String::as_str))
        };
        // The name with the tag, and the version that the next bake probably takes as well.
        let bases = configured
            .iter()
            .flat_map(|bake| [bake.base.reference.clone(), newest(bake)]);
        let bases: BTreeSet<String> = bases.collect();
        let pulled = records.iter().flat_map(|record| {
            let base = TartBase::new(&record.source);
            let versions = record.digests.iter().map(move |digest| base.argument(Some(digest)));
            versions.collect::<Vec<_>>()
        });
        let pulled: BTreeSet<String> = pulled.collect();
        let (runners, images): (Vec<_>, Vec<_>) = vms.into_iter().partition(|vm| naming.is_ours(&vm.name));
        let scratch = InstanceNaming::bakes();
        let runners = runners
            .into_iter()
            .map(|vm| vm.name)
            .filter(|name| !scratch.is_ours(name));
        let runners: Vec<String> = runners.collect();
        let installed = images.into_iter().map(|vm| {
            let record = records.iter().find(|record| record.image == vm.name);
            // The engine makes such an image and removes it, so it is no leftover, although the config does not name it.
            let is_for_projects = projects.iter().any(|project| project.name == vm.name);
            let is_target = targets.contains(vm.name.as_str()) || is_for_projects;
            InstalledImage {
                runtime: RuntimeId::Tart,
                size_gb: vm.size_gb.and_then(|size| u64::try_from(size).ok()),
                is_configured: is_target || bases.contains(&vm.name),
                is_owned: record.is_some() || is_for_projects || pulled.contains(&vm.name),
                is_required: false,
                used_by: if is_target { runners.clone() } else { Vec::new() },
                toolchains: record.and_then(|record| record.toolchains.clone()).unwrap_or_default(),
                name: vm.name,
            }
        });
        Ok(installed.collect())
    }

    /// Removes the images with these names, and says at the end which are still there.
    ///
    /// # Errors
    /// [`ImageError::Deletion`] with those that Tart did not remove, and when another kinhin is making images.
    pub async fn remove(&self, names: &[String], cancel: &CancellationToken) -> Result<(), ImageError> {
        let work = self.tart.image_work()?;
        let mut failures = Vec::new();
        for name in names {
            if cancel.is_cancelled() {
                return Err(RuntimeError::Cancelled.into());
            }
            match work.remove(name).await {
                Ok(()) => {
                    self.bench.baked.forget(name).await;
                    self.bench.baked.projects().forget(name).await;
                }
                Err(error) => failures.push(format!("tart/{name}: {error}")),
            }
        }
        if failures.is_empty() {
            Ok(())
        } else {
            Err(ImageError::Deletion(failures))
        }
    }
}
