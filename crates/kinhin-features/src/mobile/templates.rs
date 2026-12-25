//! The text of the files that are written. The files in `templates/` are those of `templates/mobile/` in this repository,
//! which `MobileTemplates.swift` holds too; a test compares all three.

use super::{Framework, MobilePlatform};
use crate::video::CiSystem;

macro_rules! template {
    ($path:literal) => {
        include_str!(concat!("templates/", $path))
    };
}

/// A name and what the file is to hold.
type File = (&'static str, &'static str);

pub(super) const GEMFILE: &str = template!("Gemfile");
pub(super) const EAS: &str = template!("expo/eas.json");
pub(super) const RELEASE_SCRIPT: &str = template!("ci/mobile-release.sh");
pub(super) const UI_TESTS: [File; 2] = [
    ("SnapshotHelper.swift", template!("ios/UITests/SnapshotHelper.swift")),
    ("ScreenshotTests.swift", template!("ios/UITests/ScreenshotTests.swift")),
];
pub(super) const SCREENSHOT_TEST: &str = template!("android/app/src/androidTest/java/screenshots/ScreenshotTest.java");
pub(super) const DEBUG_MANIFEST: &str = template!("android/app/src/debug/AndroidManifest.xml");

/// The lanes and their settings, for the folder `fastlane`.
pub(super) const fn lanes(platform: MobilePlatform) -> &'static [File] {
    match platform {
        MobilePlatform::Ios => &[
            ("Fastfile", template!("ios/fastlane/Fastfile")),
            ("Appfile", template!("ios/fastlane/Appfile")),
            ("Matchfile", template!("ios/fastlane/Matchfile")),
        ],
        MobilePlatform::Android => &[
            ("Fastfile", template!("android/fastlane/Fastfile")),
            ("Appfile", template!("android/fastlane/Appfile")),
        ],
    }
}

/// The settings for screenshots, for the same folder.
pub(super) const fn screenshots(platform: MobilePlatform) -> &'static [File] {
    match platform {
        MobilePlatform::Ios => &[
            ("Snapfile", template!("ios/fastlane/Snapfile")),
            ("Framefile.json", template!("ios/fastlane/Framefile.json")),
        ],
        MobilePlatform::Android => &[("Screengrabfile", template!("android/fastlane/Screengrabfile"))],
    }
}

/// The start of a pipeline.
pub(super) const fn header(ci: CiSystem) -> &'static str {
    match ci {
        CiSystem::Github => template!("ci/github/header.yml"),
        CiSystem::Gitea | CiSystem::Forgejo => template!("ci/gitea/header.yml"),
        CiSystem::Gitlab => template!("ci/gitlab/header.yml"),
        CiSystem::Bitbucket => template!("ci/bitbucket/header.yml"),
        CiSystem::Azure => template!("ci/azure/header.yml"),
        CiSystem::Buildkite => template!("ci/buildkite/header.yml"),
    }
}

/// The job of a pipeline that releases for `platform`.
pub(super) const fn job(ci: CiSystem, platform: MobilePlatform) -> &'static str {
    use MobilePlatform::{Android, Ios};
    match (ci, platform) {
        (CiSystem::Github, Ios) => template!("ci/github/ios.job.yml"),
        (CiSystem::Github, Android) => template!("ci/github/android.job.yml"),
        (CiSystem::Gitea | CiSystem::Forgejo, Ios) => template!("ci/gitea/ios.job.yml"),
        (CiSystem::Gitea | CiSystem::Forgejo, Android) => template!("ci/gitea/android.job.yml"),
        (CiSystem::Gitlab, Ios) => template!("ci/gitlab/ios.job.yml"),
        (CiSystem::Gitlab, Android) => template!("ci/gitlab/android.job.yml"),
        (CiSystem::Bitbucket, Ios) => template!("ci/bitbucket/ios.job.yml"),
        (CiSystem::Bitbucket, Android) => template!("ci/bitbucket/android.job.yml"),
        (CiSystem::Azure, Ios) => template!("ci/azure/ios.job.yml"),
        (CiSystem::Azure, Android) => template!("ci/azure/android.job.yml"),
        (CiSystem::Buildkite, Ios) => template!("ci/buildkite/ios.job.yml"),
        (CiSystem::Buildkite, Android) => template!("ci/buildkite/android.job.yml"),
    }
}

/// The steps that a job on GitHub needs before fastlane.
pub(super) const fn first_steps(framework: Framework, platform: MobilePlatform) -> &'static str {
    use MobilePlatform::{Android, Ios};
    match (framework, platform) {
        (Framework::Flutter, Ios) => template!("ci/github/prebuild/flutter-ios.yml"),
        (Framework::Flutter, Android) => template!("ci/github/prebuild/flutter-android.yml"),
        (Framework::ReactNative, Ios) => template!("ci/github/prebuild/react-native-ios.yml"),
        (Framework::ReactNative, Android) => template!("ci/github/prebuild/react-native-android.yml"),
        (Framework::Capacitor, Ios) => template!("ci/github/prebuild/capacitor-ios.yml"),
        (Framework::Capacitor, Android) => template!("ci/github/prebuild/capacitor-android.yml"),
        (Framework::Kmp, Ios) => template!("ci/github/prebuild/kmp-ios.yml"),
        (Framework::Kmp, Android) => template!("ci/github/prebuild/kmp-android.yml"),
        (Framework::Maui, Ios) => template!("ci/github/prebuild/maui-ios.yml"),
        (Framework::Maui, Android) => template!("ci/github/prebuild/maui-android.yml"),
        (Framework::Ios | Framework::Android | Framework::Native | Framework::Expo, _) => "",
    }
}

/// `template` as Swift writes it: its lines end as in a repository, however Git wrote the sources of kinhin on this system,
/// and one empty line at its end is left out.
pub(super) fn text(template: &str) -> String {
    let mut text = template.replace("\r\n", "\n");
    if text.ends_with("\n\n") {
        text.pop();
    }
    text
}
