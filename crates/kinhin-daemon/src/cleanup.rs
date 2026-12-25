//! Removes what the fleet and the images left on this machine. `CleanupPlan.swift`, but only what is proven to be kinhin's.
//!
//! Swift goes by the names of the VMs, and takes them away from an engine that still runs. Here an instance needs a record
//! that kinhin wrote before it made it, and nothing is removed while a fleet runs.

mod images;
mod instances;

use images::OwnImages;
use kinhin_config::Config;
use kinhin_domain::RuntimeId;
use kinhin_images::is_project_key;
use kinhin_runtimes::{CachePrune, ToolchainCache};

use crate::workshop::megabytes;
use crate::{Client, DaemonLock, Error, Refusal, Workshop, lock_path};

/// What to look for.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct CleanupTargets {
    /// Instances that nobody looks after any more, and VMs in which an image was being made.
    pub instances: bool,
    /// The images that kinhin made or downloaded to make one.
    pub images: bool,
    /// The downloads of toolchains that jobs share.
    pub cache: bool,
}

/// An instance that nobody looks after any more.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct LeftInstance {
    /// Its name.
    pub name: String,
    /// What it runs on.
    pub runtime: RuntimeId,
    /// Whether its runner is on this machine and only the steps are inside.
    pub keeps_runner_outside: bool,
}

/// The instances that are there although no daemon manages them. A fleet in a terminal has its own among them.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Orphans {
    /// Those that kinhin made, by name.
    pub instances: Vec<LeftInstance>,
    /// The VMs in which an image is made, or was when that broke off.
    pub scratch_vms: Vec<String>,
    /// Those that have such a name, but no record says that kinhin made them.
    pub strays: Vec<String>,
    /// For each that has a record and that nobody could look for, a sentence that says why.
    pub unseen: Vec<String>,
}

/// What a cleanup would remove.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CleanupPlan {
    /// What was looked for.
    pub targets: CleanupTargets,
    /// The instances, by name.
    pub instances: Vec<LeftInstance>,
    /// The VMs in which an image was being made.
    pub scratch_vms: Vec<String>,
    /// The images. The same name can be there for two runtimes.
    pub images: Vec<(RuntimeId, String)>,
    /// The bytes of the toolchain cache, if it has any.
    pub cache_bytes: Option<u64>,
    /// What stays although it may be kinhin's, or could not be looked at, one sentence each.
    pub notes: Vec<String>,
}

impl CleanupPlan {
    /// Whether there is nothing to remove.
    #[must_use]
    pub const fn is_empty(&self) -> bool {
        self.instances.is_empty() && self.scratch_vms.is_empty() && self.images.is_empty() && self.cache_bytes.is_none()
    }

    /// One line for each kind of thing.
    #[must_use]
    pub fn describe(&self, will_delete: bool) -> String {
        let verb = if will_delete { "removing" } else { "would remove" };
        let line = |names: Vec<&str>, what: &str, end: &str| {
            let count = names.len();
            (count > 0).then(|| format!("{verb} {count} {what}: {}{end}", names.join(", ")))
        };
        let instances = |is_outside: bool| {
            let instances = self.instances.iter();
            let instances = instances.filter(|instance| instance.keeps_runner_outside == is_outside);
            instances.map(|instance| instance.name.as_str()).collect()
        };
        let cache = self.cache_bytes.map(megabytes);
        let lines = [
            line(instances(false), "runner instance(s)", ""),
            line(
                instances(true),
                "Bitbucket runner(s) on this machine and their instances",
                "",
            ),
            line(
                self.scratch_vms.iter().map(String::as_str).collect(),
                "leftover image-build scratch VM(s)",
                " (from a crashed or killed bake)",
            ),
            line(
                self.images.iter().map(|(_, name)| name.as_str()).collect(),
                "image(s)",
                " (re-create them with `kinhin image prepare`)",
            ),
            cache.map(|size| format!("{verb} the toolchain cache ({size})")),
        ];
        lines.into_iter().flatten().collect::<Vec<_>>().join("\n")
    }
}

/// Who has the instances now.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Fleet {
    /// No daemon runs.
    Nobody,
    /// A daemon whose fleet is stopped, or that has none.
    Stopped,
    /// A daemon whose fleet runs.
    Runs,
}

/// What a cleanup works with.
pub struct Cleanup {
    /// Knows where everything is.
    pub workshop: Workshop,
    /// Reaches the daemon.
    pub daemon: Client,
}

impl Cleanup {
    /// What there is while no daemon runs. It only looks. `RunCommands.orphanScan`
    ///
    /// # Errors
    /// When the records of the instances cannot be read.
    pub async fn orphans(&self) -> Result<Orphans, Refusal> {
        let (config, _) = self.workshop.outlined().await;
        self.look_for_orphans(config.as_ref()).await
    }

    /// What a cleanup would remove. It only looks.
    ///
    /// # Errors
    /// When a daemon does not answer, or the records of the instances cannot be read.
    pub async fn plan(&self, targets: CleanupTargets) -> Result<CleanupPlan, Refusal> {
        let (config, problem) = self.workshop.outlined().await;
        let problem = problem.map(|why| format!("config.yaml does not load ({why}); only a part of it counts here"));
        let mut plan = CleanupPlan {
            targets,
            instances: Vec::new(),
            scratch_vms: Vec::new(),
            images: Vec::new(),
            cache_bytes: None,
            notes: problem.into_iter().collect(),
        };
        if targets.instances {
            let fleet = self.fleet().await?;
            self.look_at_instances(config.as_ref(), fleet, &mut plan).await?;
        }
        if targets.images {
            let OwnImages { own, notes, .. } = self.own_images(config.clone()).await?;
            plan.images = own.into_iter().map(|image| (image.runtime, image.name)).collect();
            plan.notes.extend(notes);
        }
        if !targets.cache {
            return Ok(plan);
        }
        self.clear_cache(config, true).await.map(|cache| {
            plan.cache_bytes = Some(cache.total().1).filter(|bytes| *bytes > 0);
            plan
        })
    }

    /// Removes what `plan` says and is still nobody's. Returns what stays, one sentence each.
    ///
    /// # Errors
    /// When a fleet runs, or nobody can tell. Nothing is removed then.
    pub async fn execute(&self, plan: &CleanupPlan) -> Result<Vec<String>, Refusal> {
        // `lock` is held to the end, so that no daemon starts and takes the instances back meanwhile.
        let lock = match self.fleet().await? {
            Fleet::Runs => return Err(busy()),
            Fleet::Stopped => None,
            Fleet::Nobody => Some(self.lock().await?),
        };
        let (config, _) = self.workshop.outlined().await;
        let mut left = Vec::new();
        // Before the images, which these may use.
        if lock.is_some() {
            self.remove_instances(config.as_ref(), plan, &mut left).await?;
        } else if !plan.instances.is_empty() {
            left.push("the instances stay: a daemon started meanwhile, and looks after them".to_owned());
        }
        self.remove_scratch_vms(config.clone(), plan, &mut left).await;
        self.remove_images(config.clone(), plan, &mut left).await?;
        if plan.cache_bytes.is_none() {
            return Ok(left);
        }
        self.clear_cache(config, false).await.map(|cache| {
            left.extend(files_left(cache.failed));
            left
        })
    }

    async fn fleet(&self) -> Result<Fleet, Refusal> {
        if !self.daemon.is_alive().await {
            return Ok(Fleet::Nobody);
        }
        let status = self.daemon.status(false).await?;
        Ok(if status.running { Fleet::Runs } else { Fleet::Stopped })
    }

    /// A fleet in a terminal has it too, and answers nobody.
    async fn lock(&self) -> Result<DaemonLock, Refusal> {
        let take = |workshop: &Workshop| {
            DaemonLock::acquire(&*workshop.os, &lock_path(&workshop.paths)).map_err(|error| match error {
                Error::AlreadyRunning => busy(),
                error => error.into(),
            })
        };
        self.workshop.away(take).await.flatten()
    }

    /// Empties the toolchain cache, or says what would go. The folders stay: a VM can have one as its share. Of a folder
    /// that the user chose only those parts go whose name kinhin gives: anything can be in it. Swift empties all of it.
    async fn clear_cache(&self, config: Option<Config>, is_dry: bool) -> Result<CachePrune, Refusal> {
        let clear = move |workshop: &Workshop| {
            let folder = workshop.toolchain_cache(config.as_ref());
            let is_own = folder == workshop.paths.default_toolchain_cache();
            ToolchainCache::new(folder).clear(|name| may_go(is_own, name), is_dry)
        };
        self.workshop.away(clear).await
    }
}

/// Whether the part `name` of a cache folder may go, which kinhin's own folder is or not.
fn may_go(is_own: bool, name: &str) -> bool {
    is_own || is_project_key(name)
}

fn files_left(count: usize) -> Option<String> {
    (count > 0).then(|| format!("{count} file(s) of the toolchain cache could not be removed"))
}

fn busy() -> Refusal {
    Refusal::new("the fleet runs, so nothing was removed. Stop it first: kinhin stop")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_folder_of_the_user_gives_only_what_kinhin_names() {
        assert!(may_go(true, "npm") && may_go(false, "p0123456789abcdef"));
        assert!(!may_go(false, "photos"));
    }

    #[test]
    fn files_that_stay_are_counted() {
        assert_eq!(files_left(0), None);
        let text = "2 file(s) of the toolchain cache could not be removed";
        assert_eq!(files_left(2).as_deref(), Some(text));
    }
}
