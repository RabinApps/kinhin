//! What the jobs of each repository find installed: `ProjectToolchainsOverview`, `RepoInspector` and
//! `ProjectImageService` in Swift.

mod add;
mod inspect;
mod overview;
mod project;
mod sources;

use kinhin_config::Config;
use kinhin_fleet::ProjectBuild;
use kinhin_schema::rpc::ToolchainsInspectRequest;

pub use add::{AddError, AddedTools, ImageOutcome, NotUpdated};
pub(crate) use add::{Kind, Target};
pub use project::{ProjectError, ProjectToolchains, ToolchainsOrigin};

use crate::{Answer, Refusal, SetupError, Workshop};

/// How much of a message is shown. It can quote a forge or a file.
const SHOWN: usize = 300;

/// `text` as one short line.
fn plain(text: &str) -> String {
    let plain = text.chars().map(|c| if c.is_control() { ' ' } else { c });
    plain.take(SHOWN).collect()
}

impl Workshop {
    /// The answer of `toolchains_overview`. `builds` is what the engine knows about images that are not there.
    pub(crate) async fn answer_overview(&self, builds: Vec<ProjectBuild>) -> Result<Answer, Refusal> {
        Answer::with(&self.toolchains_overview(builds).await)
    }

    /// The answer of `toolchains_inspect`.
    pub(crate) async fn answer_inspection(&self, asked: &ToolchainsInspectRequest) -> Result<Answer, Refusal> {
        let reply = self.inspect_toolchains(asked).await;
        reply.and_then(|reply| Answer::with(&reply))
    }

    /// The config, which has to be there.
    async fn config_of_projects(&self) -> Result<Config, SetupError> {
        let images = self.images().await?;
        let config = images.config().cloned();
        config.ok_or_else(|| SetupError::NoConfig(self.paths.config()))
    }
}
