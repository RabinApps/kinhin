//! Tart among the tools of a Mac.

use kinhin_schema::rpc::{RunnerImage, RunnerImageState, RuntimeId, RuntimeToolStatus, SetupToolStatus};

use super::{options, setup_state, shown, source, tool_health};
use crate::doctor::missing_tart_image;
use crate::{TartFindings, TartImage};

/// What was found of it.
pub(crate) struct TartSurvey {
    /// The image of its VMs.
    pub(crate) image: String,
    /// The labels of its runners, as far as the config says them.
    pub(crate) labels: Vec<String>,
    pub(crate) found: TartFindings,
}

impl TartSurvey {
    pub(super) fn setup(&self) -> SetupToolStatus {
        let (state, problem) = setup_state(Some(&self.found.health), self.found.blocked.clone());
        SetupToolStatus {
            image: self.image(),
            options: options::tart(),
            problem,
            runtime: RuntimeId::Tart,
            state,
        }
    }

    pub(super) fn runtime(&self) -> RuntimeToolStatus {
        let (health, problem) = tool_health(Some(&self.found.health));
        let built_images = match &self.found.image {
            Some(Ok(TartImage::Local)) => Some(vec![self.image.clone()]),
            Some(Ok(TartImage::Registry | TartImage::Missing)) => Some(Vec::new()),
            Some(Err(_)) | None => None,
        };
        let path = self.found.program.as_deref();
        RuntimeToolStatus {
            app_path: None,
            blocked: self.found.blocked.clone(),
            built_images,
            health,
            image: self.image(),
            install_options: options::tart(),
            labels: self.labels.clone(),
            path: path.map(shown),
            problem,
            runtime: RuntimeId::Tart,
            source: source(path),
        }
    }

    fn image(&self) -> RunnerImage {
        let name = &self.image;
        let unclear = |why: &str| {
            (
                RunnerImageState::Unclear,
                Some(format!("could not look for image '{name}': {why}")),
            )
        };
        let (state, problem) = match &self.found.image {
            // Tart gets it by itself, so nothing is left to do.
            Some(Ok(TartImage::Local | TartImage::Registry)) => (RunnerImageState::Ready, None),
            Some(Ok(TartImage::Missing)) => (RunnerImageState::Missing, Some(missing_tart_image(name))),
            Some(Err(why)) => unclear(why),
            None => unclear("Tart does not answer"),
        };
        RunnerImage {
            name: name.clone(),
            problem,
            state,
        }
    }
}
