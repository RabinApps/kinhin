//! Whether a project needs all of Xcode. `XcodeDetector.swift`.

use super::hits::lines;
use super::{ProjectFiles, XcodeNeed, workflows};

/// Where Xcode projects are: also in the folders of Flutter and React Native.
const FOLDERS: [&str; 3] = ["", "ios", "macos"];
/// What in a workflow only works with Xcode. The command line tools have `xcrun` too.
const COMMANDS: [&str; 5] = [
    "xcodebuild",
    "setup-xcode",
    "xcresulttool",
    "xcode-select -s",
    "xcode-select --switch",
];
/// A package for these is built with `xcodebuild`, one for macOS or Linux with `swift`.
const PLATFORMS: [&str; 4] = [".iOS(", ".tvOS(", ".watchOS(", ".visionOS("];

pub(super) fn need(files: &dyn ProjectFiles) -> Option<XcodeNeed> {
    let pin = files.text(".xcode-version");
    let has =
        |text: Option<String>, parts: &[&str]| text.is_some_and(|text| parts.iter().any(|part| text.contains(part)));
    let is_project = |name: &String| name.ends_with(".xcodeproj") || name.ends_with(".xcworkspace");
    let is_needed = pin.is_some()
        || FOLDERS.iter().any(|folder| files.list(folder).iter().any(is_project))
        || has(files.text("Package.swift"), &PLATFORMS)
        || workflows::paths(files).any(|path| has(files.text(&path), &COMMANDS));
    let version = pin.as_deref().and_then(|pin| lines(pin).next());
    is_needed.then(|| XcodeNeed {
        version: version.map(|version| version.trim().to_owned()),
    })
}
