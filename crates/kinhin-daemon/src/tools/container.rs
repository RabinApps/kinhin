//! Apple's `container` among the tools of a Mac.

use kinhin_config::Container;
use kinhin_domain::RuntimeHealth;
use kinhin_schema::rpc::{RunnerImage, RunnerImageState, RuntimeId, RuntimeToolStatus, SetupToolStatus};

use super::{options, setup_state, shown, source, tool_health};
use crate::ContainerFindings;
use crate::doctor::container_image_problem;
use crate::workshop::container_images;

/// What was found of it.
pub(crate) struct ContainerSurvey {
    /// The images of its runners.
    images: Vec<String>,
    /// The labels of its runners, as far as the config says them.
    labels: Vec<String>,
    found: ContainerFindings,
}

impl ContainerSurvey {
    /// For the runners of `container`, which register with `labels`.
    pub(crate) fn new(container: &Container, labels: Vec<String>, found: ContainerFindings) -> Self {
        let images = container_images(container);
        Self {
            images: images.into_iter().map(str::to_owned).collect(),
            labels,
            found,
        }
    }

    /// Why its runners could not start now, if they could not.
    pub(crate) fn problem(&self) -> Option<String> {
        self.setup().problem
    }

    pub(super) fn setup(&self) -> SetupToolStatus {
        let (state, problem) = setup_state(Some(&self.found.health), self.found.blocked.clone());
        SetupToolStatus {
            image: self.image(),
            options: options::container(),
            problem: problem.or_else(|| self.no_kernel()),
            runtime: RuntimeId::AppleContainer,
            state,
        }
    }

    pub(super) fn runtime(&self) -> RuntimeToolStatus {
        let (health, problem) = tool_health(Some(&self.found.health));
        let missing = self.found.missing_images.as_ref();
        let built = missing.and_then(|missing| missing.as_ref().ok()).map(|missing| {
            let images = self.images.iter();
            images.filter(|image| !missing.contains(image)).cloned().collect()
        });
        let path = self.found.program.as_deref();
        RuntimeToolStatus {
            app_path: None,
            blocked: self.found.blocked.clone(),
            built_images: built,
            health,
            image: self.image(),
            install_options: options::container(),
            labels: self.labels.clone(),
            path: path.map(shown),
            problem: problem.or_else(|| self.no_kernel()),
            runtime: RuntimeId::AppleContainer,
            source: source(path),
        }
    }

    /// Its service also runs without a kernel, and then nothing starts.
    fn no_kernel(&self) -> Option<String> {
        let is_missing = self.found.health == RuntimeHealth::Ready && !self.found.has_kernel;
        is_missing.then(|| {
            "no Linux kernel is installed, so no container can start: container system kernel set --recommended"
                .to_owned()
        })
    }

    /// The images of the runners, as one.
    fn image(&self) -> RunnerImage {
        let state = match &self.found.missing_images {
            Some(Ok(missing)) if missing.is_empty() => RunnerImageState::Ready,
            Some(Ok(_)) => RunnerImageState::Missing,
            Some(Err(_)) | None => RunnerImageState::Unclear,
        };
        let name = self.images.join(", ");
        RunnerImage {
            problem: container_image_problem(&name, self.found.missing_images.as_ref()),
            name,
            state,
        }
    }
}
