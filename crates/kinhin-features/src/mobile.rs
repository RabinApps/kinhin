//! `kinhin mobile init`: fastlane and a release pipeline for the project of a mobile app. Ported from
//! `Sources/KinhinKit/Mobile`.
//!
//! The project can come from anybody. Its files are only looked at within bounds, nothing is written through a link that
//! leads out of its repository, and all of that is checked before the first file is written.

mod error;
mod pipeline;
mod plan;
mod project;
mod templates;

use std::path::{Path, PathBuf};
use std::sync::Arc;

use kinhin_core::os::{FileKind, Os};

use crate::project_files::without_dots;
use crate::video::{CiSystem, Repository};
pub use error::MobileError;
use pipeline::Pipeline;
use plan::Plan;
use project::Project;

/// How a mobile app is built.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Framework {
    /// An Xcode project.
    Ios,
    /// A Gradle project.
    Android,
    /// Both, without a framework.
    Native,
    /// Flutter.
    Flutter,
    /// React Native.
    ReactNative,
    /// Expo.
    Expo,
    /// A web app that Capacitor or Ionic wraps.
    Capacitor,
    /// Kotlin Multiplatform, with `iosApp/` and `androidApp/`.
    Kmp,
    /// .NET MAUI.
    Maui,
}

impl Framework {
    /// All of them.
    pub const ALL: [Self; 9] = [
        Self::Ios,
        Self::Android,
        Self::Native,
        Self::Flutter,
        Self::ReactNative,
        Self::Expo,
        Self::Capacitor,
        Self::Kmp,
        Self::Maui,
    ];

    /// Its name on a command line.
    #[must_use]
    pub const fn name(self) -> &'static str {
        match self {
            Self::Ios => "ios",
            Self::Android => "android",
            Self::Native => "native",
            Self::Flutter => "flutter",
            Self::ReactNative => "react-native",
            Self::Expo => "expo",
            Self::Capacitor => "capacitor",
            Self::Kmp => "kmp",
            Self::Maui => "maui",
        }
    }
}

/// The system of a phone.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum MobilePlatform {
    /// iPhone and iPad.
    Ios,
    /// Android.
    Android,
}

impl MobilePlatform {
    /// Its name, which is also that of its folder in most projects.
    #[must_use]
    pub const fn name(self) -> &'static str {
        match self {
            Self::Ios => "ios",
            Self::Android => "android",
        }
    }
}

/// What to set up.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct MobileSetup {
    /// The folder of the app, from the root of the disk.
    pub folder: PathBuf,
    /// How it is built. `None`: what its files look like.
    pub framework: Option<Framework>,
    /// Where it is released. `None`: what its repository uses.
    pub ci: Option<CiSystem>,
    /// Overwrite files that are there.
    pub force: bool,
    /// Write nothing.
    pub is_dry_run: bool,
}

/// What was done, or would be.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct MobileReport {
    /// The folder of the app, without `..`.
    pub folder: PathBuf,
    /// How it is built.
    pub framework: Framework,
    /// The systems it is for. None for Expo, which has a service of its own.
    pub platforms: Vec<MobilePlatform>,
    /// Where it is released. `None` for Expo.
    pub ci: Option<CiSystem>,
    /// The file with the pipeline, from the root of the repository. `None` for Expo.
    pub pipeline: Option<String>,
    /// Each file, and what became of it.
    pub lines: Vec<String>,
}

/// Adds fastlane and a release pipeline to the project of an app. Files that are there stay, unless `force` is on, so it can
/// run again.
///
/// # Errors
///
/// When there is no such project, or something in it cannot be written. Unless the disk fails in the middle, nothing is
/// written then.
pub fn set_up(shared: &Arc<dyn Os>, setup: &MobileSetup) -> Result<MobileReport, MobileError> {
    let os = &**shared;
    let folder = without_dots(&setup.folder);
    if !os.metadata(&folder).is_ok_and(|info| info.kind == FileKind::Directory) {
        return Err(MobileError::NoFolder(folder.display().to_string()));
    }
    let project = Project { os, folder: &folder };
    let found = setup.framework.or_else(|| project.framework());
    let framework = found.ok_or_else(|| MobileError::NoProject(folder.display().to_string()))?;
    let platforms = project.platforms(framework)?;
    let repository = repository_of(os, &folder);
    let mut plan = Plan::new(os, &folder, repository, setup.force);
    let released = if framework == Framework::Expo {
        plan.write("eas.json", templates::EAS);
        plan.note("Expo uses EAS Build/Submit by default; no fastlane workflow is written.");
        plan.note("For fastlane, run 'npx expo prebuild' and re-run with --framework react-native.");
        None
    } else {
        let ci = setup.ci.unwrap_or_else(|| {
            let repository = Repository::new(Arc::clone(shared), repository);
            CiSystem::detect(&repository)
        });
        let pipeline = Pipeline {
            project: &project,
            framework,
            platforms: &platforms,
            ci,
        };
        let path = add_fastlane(&mut plan, &pipeline)?;
        Some((ci, path))
    };
    let lines = plan.carry_out(setup.is_dry_run)?;
    let (ci, pipeline) = released.unzip();
    Ok(MobileReport {
        folder: folder.clone(),
        framework,
        platforms,
        ci,
        pipeline,
        lines,
    })
}

/// Plans the lanes and the pipeline that runs them, and returns its path.
fn add_fastlane(plan: &mut Plan, pipeline: &Pipeline) -> Result<String, MobileError> {
    let app = plan.app().to_owned();
    if !pipeline::is_safe(&app, pipeline.ci) {
        return Err(MobileError::UnsafePath(app));
    }
    let Pipeline { project, framework, .. } = *pipeline;
    plan.gemfile()?;
    for platform in pipeline.platforms {
        let folder = project.lanes_folder(*platform, framework);
        add_lanes(plan, *platform, folder, framework);
    }
    let path = pipeline.add_to(plan);
    if pipeline.platforms.contains(&MobilePlatform::Ios) {
        let folder = project.lanes_folder(MobilePlatform::Ios, framework);
        if let Some((target, file)) = project.low_ios_target(folder) {
            plan.note(&format!(
                "iOS deployment target is {target} in {file}; Xcode 26 needs 15.0 or higher. Set \
                 IPHONEOS_DEPLOYMENT_TARGET to 15.0 there."
            ));
        }
    }
    Ok(path)
}

/// Plans what fastlane reads for `platform`, whose project is in `folder`.
fn add_lanes(plan: &mut Plan, platform: MobilePlatform, folder: &str, framework: Framework) {
    let has_screenshots = framework != Framework::Maui;
    for (name, text) in templates::lanes(platform) {
        plan.write(&join(&join(folder, "fastlane"), name), text);
    }
    if !has_screenshots {
        return;
    }
    for (name, text) in templates::screenshots(platform) {
        plan.write(&join(&join(folder, "fastlane"), name), text);
    }
    match platform {
        MobilePlatform::Ios => {
            for (name, text) in templates::UI_TESTS {
                plan.write(&join(&join(folder, "UITests"), name), text);
            }
        }
        MobilePlatform::Android => {
            // In Kotlin Multiplatform the folder is the module.
            let module = if framework == Framework::Kmp { "." } else { "app" };
            let sources = join(&join(folder, module), "src");
            let test = "androidTest/java/screenshots/ScreenshotTest.java";
            plan.write(&join(&sources, test), templates::SCREENSHOT_TEST);
            // One that is there has permissions that the app needs.
            plan.write_if_absent(
                &join(&sources, "debug/AndroidManifest.xml"),
                templates::DEBUG_MANIFEST,
                "add the Screengrab permissions listed in that template to the existing debug manifest",
            );
        }
    }
}

/// `child` in `base`, both with `/`. The folder itself is `.`.
fn join(base: &str, child: &str) -> String {
    match (base, child) {
        (".", path) | (path, ".") => path.to_owned(),
        _ => format!("{base}/{child}"),
    }
}

/// The nearest folder around `folder` that is a repository, or itself.
fn repository_of<'a>(os: &dyn Os, folder: &'a Path) -> &'a Path {
    let is_repository = |folder: &&Path| os.metadata(&folder.join(".git")).is_ok();
    folder.ancestors().find(is_repository).unwrap_or(folder)
}

#[cfg(test)]
mod tests;
