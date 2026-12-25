//! The pipeline that runs the lanes, for each CI system. On GitHub the workflow has the steps itself. The others only start
//! `.kinhin/mobile-release.sh`, which has them.

use super::plan::Plan;
use super::project::Project;
use super::{Framework, MobilePlatform, join, templates};
use crate::video::CiSystem;

/// The script, from the folder of the app.
const SCRIPT: &str = ".kinhin/mobile-release.sh";
/// The main file of Bitbucket, which has every pipeline of a repository.
const BITBUCKET: &str = "bitbucket-pipelines.yml";
const BESIDE_BITBUCKET: &str = "bitbucket-pipelines.mobile-release.yml";

/// Which app is released, and where.
pub(super) struct Pipeline<'a> {
    pub(super) project: &'a Project<'a>,
    pub(super) framework: Framework,
    pub(super) platforms: &'a [MobilePlatform],
    pub(super) ci: CiSystem,
}

/// Where the pipeline goes, from the root of the repository.
const fn path(ci: CiSystem) -> &'static str {
    match ci {
        CiSystem::Github => ".github/workflows/mobile-release.yml",
        CiSystem::Gitea => ".gitea/workflows/mobile-release.yml",
        CiSystem::Forgejo => ".forgejo/workflows/mobile-release.yml",
        CiSystem::Gitlab => ".gitlab/mobile-release.yml",
        CiSystem::Bitbucket => BITBUCKET,
        CiSystem::Azure => ".azure-pipelines/mobile-release.yml",
        CiSystem::Buildkite => ".buildkite/mobile-release.yml",
    }
}

/// Whether the folder `app` can be named in a pipeline for `ci`. Whoever made the repository chose the name. It goes into
/// YAML, and everywhere but on GitHub into a command, where `$(…)`, `${{ … }}` or a quote would do something. YAML alone
/// takes a space.
pub(super) fn is_safe(app: &str, ci: CiSystem) -> bool {
    let is_allowed = |letter: char| {
        letter.is_ascii_alphanumeric() || "._-+@/".contains(letter) || (letter == ' ' && ci == CiSystem::Github)
    };
    let is_part = |part: &str| !part.starts_with(['-', '@', ' ']) && !part.ends_with(' ');
    app.chars().all(is_allowed) && app.split('/').all(is_part)
}

impl Pipeline<'_> {
    /// Plans the pipeline, and returns its path from the root of the repository.
    pub(super) fn add_to(&self, plan: &mut Plan) -> String {
        if self.ci == CiSystem::Github {
            let jobs = self
                .platforms
                .iter()
                .map(|platform| self.github_job(*platform, plan.app()));
            let text = templates::text(templates::header(self.ci)) + &jobs.collect::<String>();
            plan.write_in_repository(path(self.ci), text);
            return path(self.ci).to_owned();
        }
        plan.write(SCRIPT, &self.script());
        let mut path = path(self.ci);
        if self.ci == CiSystem::Bitbucket && plan.is_in_repository(BITBUCKET) {
            path = BESIDE_BITBUCKET;
            plan.note(&format!(
                "{BITBUCKET} exists and is not changed: copy the mobile-release entry from {path} under its pipelines: \
                 custom: section."
            ));
        }
        plan.write_in_repository(path, self.text(path, plan.app()));
        match self.ci {
            CiSystem::Gitlab => plan.include_for_gitlab(path),
            CiSystem::Azure => plan.note(&format!(
                "Create a pipeline from {path}: Pipelines > New pipeline > Existing Azure Pipelines YAML file."
            )),
            CiSystem::Buildkite => plan.note(&format!(
                "Make a Buildkite pipeline whose steps are: buildkite-agent pipeline upload {path}"
            )),
            CiSystem::Github | CiSystem::Gitea | CiSystem::Forgejo | CiSystem::Bitbucket => {}
        }
        path.to_owned()
    }

    fn folder(&self, platform: MobilePlatform) -> &'static str {
        self.project.lanes_folder(platform, self.framework)
    }

    fn script(&self) -> String {
        templates::RELEASE_SCRIPT
            .replace("__FRAMEWORK__", self.framework.name())
            .replace("__IOS_DIR__", self.folder(MobilePlatform::Ios))
            .replace("__ANDROID_DIR__", self.folder(MobilePlatform::Android))
    }

    /// The pipeline that goes to `path`, for the app in the folder `app`.
    fn text(&self, path: &str, app: &str) -> String {
        let screenshots = |platform, folder| join(app, &join(self.folder(platform), folder));
        let jobs = self.platforms.iter().map(|platform| templates::job(self.ci, *platform));
        let parts = [templates::header(self.ci)].into_iter().chain(jobs);
        let text: String = parts.map(templates::text).collect();
        text.replace("__WORKFLOW_PATH__", path)
            .replace(
                "__IOS_SCREENSHOTS__",
                &screenshots(MobilePlatform::Ios, "fastlane/screenshots"),
            )
            .replace(
                "__ANDROID_SCREENSHOTS__",
                &screenshots(MobilePlatform::Android, "fastlane/metadata/android"),
            )
            .replace("__SCRIPT__", &join(app, SCRIPT))
    }

    fn github_job(&self, platform: MobilePlatform, app: &str) -> String {
        let steps = templates::text(templates::first_steps(self.framework, platform)).replace("__APP__", app);
        let folder = join(app, self.folder(platform));
        // The Android library of Capacitor 8 needs Java 21.
        let java = if self.framework == Framework::Capacitor {
            "21"
        } else {
            "17"
        };
        let line = |line: &str| match line {
            "__PREBUILD__" => steps.clone(),
            line => line.replace("__JAVA_VERSION__", java).replace("__DIR__", &folder) + "\n",
        };
        templates::job(self.ci, platform).lines().map(line).collect()
    }
}
