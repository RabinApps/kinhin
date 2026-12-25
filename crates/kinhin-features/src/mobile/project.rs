//! What a folder looks like: which framework, which systems, and where their projects are.

use std::path::{Path, PathBuf};

use kinhin_core::os::{FileKind, Os};
use kinhin_core::state_file::read_bounded;

use super::{Framework, MobileError, MobilePlatform, join};

/// The largest file of a project that is read, in bytes. Only that of Xcode gets large.
const LARGEST: u64 = 16 * 1024 * 1024;
/// How many files and folders are looked at, how deep, and how many files are read, in case it is no such project at all.
const MOST_ENTRIES: usize = 200_000;
const DEEPEST: usize = 32;
const MOST_FILES: usize = 500;
/// Folders with copies of other projects.
const NOT_OURS: [&str; 6] = ["node_modules", "Pods", "build", "bin", "obj", "DerivedData"];
/// The same for Xcode. The projects in `Pods` have old targets that nobody has to change.
const NOT_OURS_IN_XCODE: [&str; 6] = ["Pods", "node_modules", "build", "DerivedData", ".git", ".symlinks"];
const TARGET: &str = "IPHONEOS_DEPLOYMENT_TARGET = ";
/// The lowest target that Xcode 26 takes. `flutter create` still writes 13.0.
const LOWEST_TARGET: f64 = 15.0;

/// A folder that may hold an app.
pub(super) struct Project<'a> {
    pub(super) os: &'a dyn Os,
    pub(super) folder: &'a Path,
}

impl Project<'_> {
    fn at(&self, relative: &str) -> PathBuf {
        super::plan::below(self.folder, relative)
    }

    fn has(&self, relative: &str) -> bool {
        self.os.metadata(&self.at(relative)).is_ok()
    }

    fn has_folder(&self, relative: &str) -> bool {
        let info = self.os.metadata(&self.at(relative));
        info.is_ok_and(|info| info.kind == FileKind::Directory)
    }

    /// The text of a file, or nothing when it cannot be read: then it does not say what the project is.
    fn text(&self, relative: &str) -> String {
        let bytes = read_bounded(self.os, &self.at(relative), LARGEST).unwrap_or_default();
        String::from_utf8(bytes).unwrap_or_default()
    }

    /// The names in a folder, in order.
    fn names(&self, relative: &str) -> Vec<String> {
        let names = self.os.read_dir(&self.at(relative)).unwrap_or_default();
        let mut names: Vec<_> = names.into_iter().filter_map(|name| name.into_string().ok()).collect();
        names.sort();
        names
    }

    /// What it looks like. A framework counts before the folders that it makes.
    pub(super) fn framework(&self) -> Option<Framework> {
        if self.has("pubspec.yaml") {
            return Some(Framework::Flutter);
        }
        let package = self.text("package.json");
        let by_package = [
            ("\"expo\"", Framework::Expo),
            ("\"@capacitor/core\"", Framework::Capacitor),
            ("\"react-native\"", Framework::ReactNative),
        ];
        let known = by_package.into_iter().find(|(name, _)| package.contains(name));
        if let Some((_, framework)) = known {
            return Some(framework);
        }
        if self.is_maui() {
            return Some(Framework::Maui);
        }
        if self.is_kmp() {
            return Some(Framework::Kmp);
        }
        match (self.has_ios(), self.has_android()) {
            (true, true) => Some(Framework::Native),
            (true, false) => Some(Framework::Ios),
            (false, true) => Some(Framework::Android),
            (false, false) => None,
        }
    }

    /// The systems that an app of `framework` is for here.
    pub(super) fn platforms(&self, framework: Framework) -> Result<Vec<MobilePlatform>, MobileError> {
        use MobilePlatform::{Android, Ios};
        let found = match framework {
            Framework::Ios => vec![Ios],
            Framework::Android => vec![Android],
            Framework::Expo => Vec::new(),
            Framework::Kmp | Framework::Maui => vec![Ios, Android],
            Framework::Native | Framework::Flutter | Framework::ReactNative | Framework::Capacitor => {
                let there = [(self.has_ios(), Ios), (self.has_android(), Android)];
                let found: Vec<_> = there.into_iter().filter(|(is_there, _)| *is_there).collect();
                if found.is_empty() {
                    let folder = self.folder.display().to_string();
                    return Err(MobileError::NoPlatform(folder, framework.name()));
                }
                found.into_iter().map(|(_, platform)| platform).collect()
            }
        };
        Ok(found)
    }

    /// The folder of the project for `platform`, which gets the folder `fastlane`.
    pub(super) fn lanes_folder(&self, platform: MobilePlatform, framework: Framework) -> &'static str {
        match (framework, platform) {
            (Framework::Kmp, MobilePlatform::Ios) => "iosApp",
            (Framework::Kmp, MobilePlatform::Android) => "androidApp",
            // It has none of its own, so they are made.
            (Framework::Maui, _) => platform.name(),
            _ if self.has_folder(platform.name()) => platform.name(),
            _ => ".",
        }
    }

    fn has_ios(&self) -> bool {
        let is_project = |name: &String| name.ends_with(".xcodeproj") || name.ends_with(".xcworkspace");
        self.has_folder("ios") || self.names(".").iter().any(is_project)
    }

    fn has_android(&self) -> bool {
        self.has_folder("android") || self.has("settings.gradle") || self.has("settings.gradle.kts")
    }

    /// Whether a C# project here or one folder down is one of MAUI.
    fn is_maui(&self) -> bool {
        let own = self.names(".");
        let is_ours = |name: &&String| !name.starts_with('.') && !NOT_OURS.contains(&name.as_str());
        let below = own.iter().filter(is_ours).take(MOST_ENTRIES);
        let below = below.flat_map(|folder| self.names(folder).into_iter().map(|name| join(folder, &name)));
        let mut projects = own
            .iter()
            .cloned()
            .chain(below)
            .filter(|path| path.ends_with(".csproj"));
        let mut projects = projects.by_ref().take(MOST_FILES);
        projects.any(|path| self.text(&path).contains("<UseMaui>true</UseMaui>"))
    }

    fn is_kmp(&self) -> bool {
        let has_settings = self.has("settings.gradle.kts") || self.has("settings.gradle");
        let mut builds = [
            "build.gradle.kts",
            "build.gradle",
            "shared/build.gradle.kts",
            "shared/build.gradle",
        ]
        .iter();
        self.has_folder("iosApp") && has_settings && builds.any(|path| self.text(path).contains("multiplatform"))
    }

    /// The first iOS version in the Xcode projects below `folder` that is too old for Xcode 26, and the file that says so.
    pub(super) fn low_ios_target(&self, folder: &str) -> Option<(String, String)> {
        let mut files = self.xcode_projects(folder, MOST_ENTRIES);
        files.sort();
        files.into_iter().take(MOST_FILES).find_map(|file| {
            let text = self.text(&file);
            let targets = text.split(TARGET).skip(1).filter_map(|rest| rest.split_once(';'));
            let mut targets = targets.map(|(target, _)| target);
            let is_low = |target: &&str| {
                let is_number = target.chars().all(|letter| letter.is_ascii_digit() || letter == '.');
                is_number && target.parse().is_ok_and(|version: f64| version < LOWEST_TARGET)
            };
            let target = targets.find(is_low)?.to_owned();
            // A line break in a name would look like a line of ours.
            Some((target, file.replace(char::is_control, "?")))
        })
    }

    /// The files of the Xcode projects below `folder`. It follows no link.
    fn xcode_projects(&self, folder: &str, most_entries: usize) -> Vec<String> {
        let mut found = Vec::new();
        let mut left = most_entries;
        let mut folders = vec![(folder.to_owned(), 0)];
        while let Some((folder, depth)) = folders.pop() {
            for name in self.names(&folder).into_iter().take(left) {
                left -= 1;
                let path = join(&folder, &name);
                if name == "project.pbxproj" {
                    found.push(path);
                    continue;
                }
                let info = self.os.symlink_metadata(&self.at(&path));
                let is_folder = info.is_ok_and(|info| info.kind == FileKind::Directory);
                if is_folder && depth < DEEPEST && !NOT_OURS_IN_XCODE.contains(&name.as_str()) {
                    folders.push((path, depth + 1));
                }
            }
        }
        found
    }
}

#[cfg(test)]
mod tests {
    use std::fs;

    use kinhin_core::os::SystemOs;
    use tempfile::TempDir;

    use super::*;

    #[test]
    fn a_huge_folder_is_not_looked_at_for_ever() {
        let disk = TempDir::new().unwrap();
        for folder in ["a.xcodeproj", "b.xcodeproj"] {
            fs::create_dir(disk.path().join(folder)).unwrap();
            fs::write(disk.path().join(folder).join("project.pbxproj"), "").unwrap();
        }
        let project = Project {
            os: &SystemOs,
            folder: disk.path(),
        };
        let found = |most| project.xcode_projects(".", most).len();
        assert_eq!([found(1), found(2), found(3), found(4)], [0, 0, 1, 2]);
    }
}
