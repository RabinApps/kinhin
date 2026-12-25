//! The videos of projects: which folders are used for a client, and what builds a video and finds music here.

use std::path::Path;
use std::sync::Arc;
use std::thread::available_parallelism;

use kinhin_features::video::music::{Application, MusicError, MusicService, Openverse, SystemLookup};
use kinhin_features::video::{IMAGE_VARIABLE, Repository, VideoError, VideoRunner, video_image};

use crate::Workshop;

/// Of kinhin. The image of the same version builds the videos.
const VERSION: &str = env!("CARGO_PKG_VERSION");

impl Workshop {
    /// The project in the folder at `path`, for whoever asks from another process: it has to belong to the user of this one.
    pub(crate) fn video_project(&self, path: &str) -> Result<Repository, VideoError> {
        Repository::of_client(Arc::clone(&self.os), Path::new(path), &self.home)
    }

    /// Builds videos in a container.
    pub(crate) fn video_runner(&self) -> VideoRunner {
        VideoRunner {
            commands: self.outside.task_commands(),
            find: self.outside.tool_installer().find,
            cpus: available_parallelism().map_or(1, Into::into),
        }
    }

    /// The image that it uses.
    pub(crate) fn video_image(&self) -> String {
        video_image(None, self.variable(IMAGE_VARIABLE).as_deref(), VERSION)
    }

    /// Finds music for them.
    pub(crate) fn music(&self) -> Result<MusicService, MusicError> {
        let [stand_in, id, secret] = [
            "KINHIN_OPENVERSE_URL",
            "KINHIN_OPENVERSE_CLIENT_ID",
            "KINHIN_OPENVERSE_CLIENT_SECRET",
        ]
        .map(|name| self.variable(name));
        // Only for tests: whoever answers there says where tracks are.
        let stand_in = stand_in.filter(|_| cfg!(debug_assertions));
        let application = Application::new(id.as_deref(), secret.as_deref());
        Ok(MusicService {
            openverse: Openverse::new(stand_in.as_deref(), application, VERSION)?,
            lookup: Arc::new(SystemLookup),
        })
    }

    fn variable(&self, name: &str) -> Option<String> {
        let value = self.credentials.environment.value(name);
        value.map(|value| value.to_string_lossy().into_owned())
    }
}
