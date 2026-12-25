//! Whether a project needs all of Xcode. `XcodeDetector.swift`.

use super::hits::{is_plain, lines, said, shown};
use super::{Finding, ProjectFiles, XcodeNeed, workflows};

/// The file with the version of Xcode.
const PIN: &str = ".xcode-version";
/// How many reasons are given.
const MOST: usize = 20;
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

/// What is needed, and why.
pub(super) fn need(files: &dyn ProjectFiles) -> (Option<XcodeNeed>, Vec<Finding>) {
    let mut signs = Vec::new();
    let mut sign = |file: &str, reason: String| {
        signs.push(Finding {
            spec: "xcode (base image)".to_owned(),
            source: shown(file),
            reason,
        });
    };
    for folder in FOLDERS {
        let names = files.list(folder).into_iter();
        let projects = names.filter(|name| name.ends_with(".xcodeproj") || name.ends_with(".xcworkspace"));
        for name in projects {
            let path = if folder.is_empty() {
                name
            } else {
                format!("{folder}/{name}")
            };
            sign(&path, "Xcode project".to_owned());
        }
    }
    let pin = files.text(PIN);
    let version = pin.as_deref().and_then(|pin| lines(pin).next());
    let version = version.map(str::trim).filter(|version| is_plain(version));
    if pin.is_some() {
        sign(PIN, said("pins Xcode", version, "pins Xcode"));
    }
    let package = files.text("Package.swift").unwrap_or_default();
    if PLATFORMS.iter().any(|platform| package.contains(platform)) {
        let reason = "targets an Apple platform beyond macOS";
        sign("Package.swift", reason.to_owned());
    }
    for path in workflows::paths(files) {
        let text = files.text(&path).unwrap_or_default();
        if let Some(command) = COMMANDS.iter().find(|command| text.contains(*command)) {
            sign(&path, format!("calls {command}"));
        }
    }
    signs.truncate(MOST);
    let need = XcodeNeed {
        version: version.map(str::to_owned),
    };
    ((!signs.is_empty()).then_some(need), signs)
}
