use std::collections::BTreeMap;
use std::{fs, io};

use kinhin_core::os::SystemOs;
use kinhin_testkit::os::{Call, FaultyOs};
use tempfile::TempDir;

use super::*;
use crate::project_files::real;

/// The sources of kinhin.
fn sources() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR")).join("..").join("..")
}

fn read(path: &Path) -> String {
    // Git may have written the sources with the line ends of this system.
    fs::read_to_string(path).unwrap().replace("\r\n", "\n")
}

/// Every file below `folder`, by its path with `/`.
fn files(folder: &Path) -> BTreeMap<String, String> {
    let mut found = BTreeMap::new();
    let mut folders = vec![folder.to_owned()];
    while let Some(next) = folders.pop() {
        for entry in fs::read_dir(next).unwrap() {
            let path = entry.unwrap().path();
            if path.is_dir() {
                folders.push(path);
            } else {
                let parts = path.strip_prefix(folder).unwrap().iter();
                let parts: Vec<_> = parts.map(|part| part.to_str().unwrap()).collect();
                found.insert(parts.join("/"), read(&path));
            }
        }
    }
    found
}

/// A repository in a folder of its own.
struct Rig {
    disk: TempDir,
    os: Arc<FaultyOs>,
}

impl Rig {
    /// A path that ends with `/` is a folder. Everything else is a file with this text.
    fn new(paths: &[(&str, &str)]) -> Self {
        let rig = Self {
            disk: TempDir::new().unwrap(),
            os: Arc::new(FaultyOs::new()),
        };
        rig.make(&[(".git/", ""), ("../outside/", "")]);
        rig.make(paths);
        rig
    }

    fn flutter() -> Self {
        Self::new(&[("pubspec.yaml", "name: app\n"), ("ios/", ""), ("android/", "")])
    }

    fn make(&self, paths: &[(&str, &str)]) {
        for (path, text) in paths {
            let file = self.at(path);
            if path.ends_with('/') {
                fs::create_dir_all(file).unwrap();
            } else {
                fs::create_dir_all(file.parent().unwrap()).unwrap();
                fs::write(file, text).unwrap();
            }
        }
    }

    fn at(&self, path: &str) -> PathBuf {
        let root = real(self.disk.path()).join("repo");
        without_dots(&plan::below(&root, path.trim_end_matches('/')))
    }

    fn text(&self, path: &str) -> String {
        fs::read_to_string(self.at(path)).unwrap()
    }

    /// What to do in `folder`, which has files of its own that say how it is built.
    fn setup(&self, folder: &str) -> MobileSetup {
        MobileSetup {
            folder: self.at(".").join(folder),
            framework: None,
            ci: None,
            force: false,
            is_dry_run: false,
        }
    }

    fn run(&self, setup: &MobileSetup) -> Result<MobileReport, MobileError> {
        let os: Arc<dyn Os> = self.os.clone();
        set_up(&os, setup)
    }

    fn run_for(&self, ci: CiSystem, force: bool) -> MobileReport {
        let setup = MobileSetup {
            ci: Some(ci),
            force,
            ..self.setup(".")
        };
        self.run(&setup).unwrap()
    }
}

/// `templates/mobile/` and `MobileTemplates.swift` are what Swift writes. `testEmbeddedTemplatesMatchTheTemplateFiles`
#[test]
fn the_templates_are_those_of_swift() {
    let own = files(&Path::new(env!("CARGO_MANIFEST_DIR")).join("src/mobile/templates"));
    assert_eq!(own, files(&sources().join("templates/mobile")));
    let swift = read(&sources().join("Sources/KinhinKit/Mobile/MobileTemplates.swift"));
    let (names, texts) = swift.split_once("    ]\n").unwrap();
    let blocks: BTreeMap<_, _> = texts
        .split("private static let ")
        .skip(1)
        .map(|block| {
            let (name, rest) = block.split_once(" = #\"\"\"\n").unwrap();
            let (text, _) = rest.split_once("\n        \"\"\"#").unwrap();
            let lines = text
                .split('\n')
                .map(|line| line.strip_prefix("        ").unwrap_or(line));
            (name, lines.collect::<Vec<_>>().join("\n"))
        })
        .collect();
    // `"path": name,`, over one line or two.
    let entries = names.split_once("[String: String] = [").unwrap().1.split(',');
    let entries = entries.filter_map(|entry| entry.trim().split_once(':'));
    let swift: BTreeMap<_, _> = entries
        .map(|(path, name)| (path.trim_matches('"').to_owned(), blocks[name.trim()].clone() + "\n"))
        .collect();
    assert_eq!((own.len(), &own), (43, &swift));
}

/// What Swift wrote into the examples of this repository. `scripts/mobile-e2e.sh`
#[test]
fn the_examples_come_out_as_swift_wrote_them() {
    let maui = "<Project><UseMaui>true</UseMaui></Project>";
    for (app, framework, looks, count) in [
        (
            "flutter_app",
            Framework::Flutter,
            &[("pubspec.yaml", ""), ("ios/", ""), ("android/", "")][..],
            14,
        ),
        (
            "RnApp",
            Framework::ReactNative,
            &[
                ("package.json", "{\"react-native\": 1}"),
                ("ios/", ""),
                ("android/", ""),
            ],
            14,
        ),
        ("ios_native_app", Framework::Ios, &[("App.xcodeproj/", "")], 9),
        (
            "android_native_app",
            Framework::Android,
            &[("settings.gradle.kts", "")],
            7,
        ),
        (
            "expo_app",
            Framework::Expo,
            &[("package.json", "{\"expo\": 1, \"react-native\": 1}")],
            1,
        ),
        (
            "capacitor_app",
            Framework::Capacitor,
            &[
                ("package.json", "{\"@capacitor/core\": 1}"),
                ("ios/", ""),
                ("android/", ""),
            ],
            14,
        ),
        (
            "kmp_app",
            Framework::Kmp,
            &[
                ("settings.gradle.kts", ""),
                ("shared/build.gradle.kts", "multiplatform"),
                ("iosApp/", ""),
                ("androidApp/", ""),
            ],
            14,
        ),
        ("maui_app", Framework::Maui, &[("App/App.csproj", maui)], 7),
    ] {
        let folder = format!("examples/{app}");
        let rig = Rig::new(&[]);
        let looks: Vec<_> = looks
            .iter()
            .map(|(path, text)| (format!("{folder}/{path}"), *text))
            .collect();
        let looks: Vec<_> = looks.iter().map(|(path, text)| (path.as_str(), *text)).collect();
        rig.make(&looks);
        let report = rig.run(&rig.setup(&folder)).unwrap();
        assert_eq!(report.framework, framework);
        let mut written = files(&rig.at("."));
        written.retain(|path, _| looks.iter().all(|(look, _)| look != path));
        assert_eq!(written.len(), count, "{app}");
        for (path, text) in written {
            let place = path.strip_prefix(&format!("{folder}/")).unwrap_or(&path);
            let example = || read(&sources().join("examples").join(app).join(place));
            if place == "Gemfile" {
                // One app had its own before.
                continue;
            }
            if place.ends_with("src/debug/AndroidManifest.xml") {
                // So had some of them here, and got the permissions by hand.
                let (_, permissions) = text.split_once("    <!-- Screengrab").unwrap();
                let (permissions, _) = permissions.split_once("</manifest>").unwrap();
                assert!(example().contains(permissions), "{app}: {place}");
            } else {
                assert_eq!(text, example(), "{app}: {place}");
            }
        }
    }
}

#[test]
fn a_project_is_known_by_its_files() {
    let kmp = [
        ("iosApp/", ""),
        ("settings.gradle", ""),
        ("build.gradle", "multiplatform"),
    ];
    for (looks, framework) in [
        (&[("ios/", ""), ("android/", "")][..], Some(Framework::Native)),
        (&[("App.xcworkspace/", "")], Some(Framework::Ios)),
        (&[("settings.gradle", "")], Some(Framework::Android)),
        (&kmp, Some(Framework::Kmp)),
        (&kmp[..2], Some(Framework::Android)),
        (&[("iosApp/", "")], None),
        // A copy of somebody else's project does not count, and neither does one with another setting.
        (&[("node_modules/a.csproj", "<UseMaui>true</UseMaui>")], None),
        (&[(".hidden/a.csproj", "<UseMaui>true</UseMaui>")], None),
        (&[("App/a.csproj", "<UseMaui>false</UseMaui>")], None),
        (&[], None),
    ] {
        let rig = Rig::new(looks);
        let folder = rig.at(".");
        let project = Project {
            os: &SystemOs,
            folder: &folder,
        };
        assert_eq!(project.framework(), framework, "{looks:?}");
    }
    assert_eq!(Framework::ALL.map(Framework::name).len(), 9);
}

#[test]
fn what_cannot_be_set_up_is_refused_before_anything_is_written() {
    let rig = Rig::new(&[("bare/pubspec.yaml", ""), ("file", "")]);
    let shown = |path: &str| rig.at(path).display().to_string();
    for (folder, error, text) in [
        (
            "no",
            MobileError::NoFolder(shown("no")),
            format!("no such directory: {}", shown("no")),
        ),
        (
            "file",
            MobileError::NoFolder(shown("file")),
            format!("no such directory: {}", shown("file")),
        ),
        (
            "bare/..",
            MobileError::NoProject(shown(".")),
            format!("no iOS or Android project in {}; pass --framework", shown(".")),
        ),
        (
            "./bare",
            MobileError::NoPlatform(shown("bare"), "flutter"),
            format!("no ios/ or android/ folder in {} for a flutter project", shown("bare")),
        ),
    ] {
        let refused = rig.run(&rig.setup(folder)).unwrap_err();
        assert_eq!((refused.to_string(), refused.is_usage()), (text, true));
        assert_eq!(refused, error);
    }
    assert_eq!(files(&rig.at(".")).len(), 2);
}

/// `testAFolderNameThatWouldRunInThePipelineIsRefusedBeforeAnythingIsWritten`
#[test]
fn a_folder_that_would_do_something_in_a_pipeline_is_refused() {
    let long = "a$(touch x)";
    for name in [
        long,
        "a`x`",
        "a;x",
        "a\"b",
        "a'b",
        "a: b #c",
        "${{ github.token }}",
        "-x",
        "@x",
        "a\nb",
        " a",
        "a ",
    ] {
        for ci in CiSystem::ALL {
            assert!(!pipeline::is_safe(&format!("apps/{name}"), ci), "{name}");
        }
    }
    for ci in CiSystem::ALL {
        assert!(pipeline::is_safe(".", ci) && pipeline::is_safe("apps/My-app_1.0+a@b", ci));
        assert_eq!(pipeline::is_safe("my app", ci), ci == CiSystem::Github);
    }
    let rig = Rig::new(&[("apps/a$(touch x)/ios/", "")]);
    let refused = rig.run(&rig.setup("apps/a$(touch x)")).unwrap_err();
    assert!(refused.is_usage());
    let text = "the pipeline has to name the project folder, and \"apps/a$(touch x)\" holds characters a CI system or \
                its shell would read as something else; rename it to letters, digits and . _ - + @";
    assert_eq!(refused.to_string(), text);
    assert_eq!(files(&rig.at(".")).len(), 0);
}

/// `testEveryCISystemGetsAPipelineThatCallsTheReleaseScript`
#[test]
fn each_ci_system_has_its_pipeline() {
    let templates = files(&sources().join("templates/mobile/ci"));
    // A Swift text has no line break at its end, and gets one when it is written.
    let part = |name: String| {
        templates[&name]
            .strip_suffix('\n')
            .unwrap()
            .trim_end_matches('\n')
            .to_owned()
            + "\n"
    };
    for ci in CiSystem::ALL {
        let rig = Rig::flutter();
        let report = rig.run_for(ci, false);
        assert_eq!((report.ci, report.platforms.len()), (Some(ci), 2));
        let path = report.pipeline.unwrap();
        let text = rig.text(&path);
        assert!(!text.contains("__"), "{text}");
        assert_eq!(rig.at(".kinhin/mobile-release.sh").exists(), ci != CiSystem::Github);
        if ci == CiSystem::Github {
            continue;
        }
        let name = if ci == CiSystem::Forgejo { "gitea" } else { ci.name() };
        let parts = ["header.yml", "ios.job.yml", "android.job.yml"].map(|file| part(format!("{name}/{file}")));
        let expected = parts
            .concat()
            .replace("__WORKFLOW_PATH__", &path)
            .replace("__SCRIPT__", ".kinhin/mobile-release.sh")
            .replace("__IOS_SCREENSHOTS__", "ios/fastlane/screenshots")
            .replace("__ANDROID_SCREENSHOTS__", "android/fastlane/metadata/android");
        assert_eq!(text, expected);
        let script = templates["mobile-release.sh"]
            .replace("__FRAMEWORK__", "flutter")
            .replace("__IOS_DIR__", "ios")
            .replace("__ANDROID_DIR__", "android");
        assert_eq!(rig.text(".kinhin/mobile-release.sh"), script);
        assert!(text.contains("bash .kinhin/mobile-release.sh ios"), "{text}");
        let notes: Vec<_> = report.lines.iter().filter(|line| line.starts_with("  note ")).collect();
        assert_eq!(
            notes.len(),
            usize::from(matches!(ci, CiSystem::Azure | CiSystem::Buildkite)),
            "{notes:?}"
        );
    }
}

/// `testMonorepoPipelineCallsTheScriptInTheAppFolder`
#[test]
fn an_app_in_a_folder_of_the_repository_has_its_path_in_the_pipeline() {
    let config = "[remote \"origin\"]\n\turl = https://codeberg.org/acme/app.git\n";
    let rig = Rig::new(&[
        (".git/config", config),
        ("apps/mobile/ios/", ""),
        ("apps/mobile/android/", ""),
    ]);
    let report = rig.run(&rig.setup("apps/other/../mobile")).unwrap();
    assert_eq!(
        (report.ci, report.folder),
        (Some(CiSystem::Forgejo), rig.at("apps/mobile"))
    );
    let last = "  wrote   ../../.forgejo/workflows/mobile-release.yml".to_owned();
    assert_eq!(report.lines.last(), Some(&last));
    let text = rig.text(".forgejo/workflows/mobile-release.yml");
    for part in [
        "bash apps/mobile/.kinhin/mobile-release.sh ios",
        "path: apps/mobile/ios/fastlane/screenshots",
        "path: apps/mobile/android/fastlane/metadata/android",
    ] {
        assert!(text.contains(part), "{text}");
    }
    assert!(rig.at("apps/mobile/.kinhin/mobile-release.sh").exists());
}

/// `testGitLabPipelineIsIncludedFromANewGitLabCIFileButAnExistingOneIsNotEdited` and
/// `testAnExistingBitbucketPipelinesFileIsKeptAndTheReleasePipelineWrittenBesideIt`
#[test]
fn the_main_file_of_a_ci_system_is_never_changed() {
    let rig = Rig::flutter();
    rig.run_for(CiSystem::Gitlab, false);
    let include = "# Written by kinhin mobile init: the manual mobile release jobs.\ninclude:\n  - local: \
                   .gitlab/mobile-release.yml\n";
    assert_eq!(rig.text(".gitlab-ci.yml"), include);
    let again = rig.run_for(CiSystem::Gitlab, true);
    let line = "  keep    .gitlab-ci.yml (already includes .gitlab/mobile-release.yml)".to_owned();
    assert!(again.lines.contains(&line), "{again:?}");
    rig.make(&[
        (".gitlab-ci.yml", "a: {}\n"),
        ("bitbucket-pipelines.yml", "pipelines: {}\n"),
    ]);
    let told = rig.run_for(CiSystem::Gitlab, true).lines;
    let note = "  note    Add this to .gitlab-ci.yml so the release jobs run: include: [{ local: \
                .gitlab/mobile-release.yml }]";
    assert_eq!(told.last().unwrap(), note);
    let beside = rig.run_for(CiSystem::Bitbucket, true);
    assert_eq!(
        beside.pipeline.as_deref(),
        Some("bitbucket-pipelines.mobile-release.yml")
    );
    let note = "  note    bitbucket-pipelines.yml exists and is not changed: copy the mobile-release entry from \
                bitbucket-pipelines.mobile-release.yml under its pipelines: custom: section.";
    assert!(beside.lines.contains(&note.to_owned()), "{beside:?}");
    let text = rig.text("bitbucket-pipelines.mobile-release.yml");
    assert!(text.contains("mobile-release:"), "{text}");
    assert_eq!(rig.text(".gitlab-ci.yml"), "a: {}\n");
    assert_eq!(rig.text("bitbucket-pipelines.yml"), "pipelines: {}\n");
}

/// `testRerunKeepsEditedFilesAndForceOverwritesThem`, `testAnExistingDebugManifestIsNeverOverwritten` and
/// `testDryRunWritesNothing`
#[test]
fn a_file_that_is_there_stays_unless_it_is_forced() {
    let rig = Rig::flutter();
    rig.make(&[("android/app/src/debug/AndroidManifest.xml", "theirs")]);
    let before = files(&rig.at("."));
    let dry = MobileSetup {
        is_dry_run: true,
        ..rig.setup(".")
    };
    let planned = rig.run(&dry).unwrap().lines;
    assert_eq!(
        planned[..2],
        ["  would write Gemfile", "  would write ios/fastlane/Fastfile"]
    );
    assert_eq!(files(&rig.at(".")), before);
    let written = rig.run(&rig.setup(".")).unwrap().lines;
    assert_eq!(written[..2], ["  wrote   Gemfile", "  wrote   ios/fastlane/Fastfile"]);
    assert_eq!(written.len(), planned.len());
    rig.make(&[("ios/fastlane/Fastfile", "mine")]);
    let kept = rig.run(&rig.setup(".")).unwrap().lines;
    let line = "  keep    ios/fastlane/Fastfile (exists; use --force to overwrite)";
    assert_eq!(kept[..2], ["  keep    Gemfile (already has fastlane)", line]);
    assert_eq!(rig.text("ios/fastlane/Fastfile"), "mine");
    let forced = rig.run_for(CiSystem::Github, true).lines;
    assert_ne!(rig.text("ios/fastlane/Fastfile"), "mine");
    let line = "  keep    android/app/src/debug/AndroidManifest.xml (exists and is not overwritten: add the Screengrab \
                permissions listed in that template to the existing debug manifest)";
    assert!(forced.contains(&line.to_owned()), "{forced:?}");
    assert_eq!(rig.text("android/app/src/debug/AndroidManifest.xml"), "theirs");
}

/// `testExpoGetsEASConfigOnlyAndNoWorkflow` and `testExplicitFrameworkFollowsTheFrameworkNotTheFolders`
#[test]
fn a_framework_that_is_named_counts() {
    let rig = Rig::flutter();
    let of = |framework| MobileSetup {
        framework: Some(framework),
        ..rig.setup(".")
    };
    let expo = rig.run(&of(Framework::Expo)).unwrap();
    let nowhere = (None, None, Vec::new());
    assert_eq!((expo.ci, expo.pipeline, expo.platforms), nowhere);
    assert_eq!(
        expo.lines,
        [
            "  wrote   eas.json",
            "  note    Expo uses EAS Build/Submit by default; no fastlane workflow is written.",
            "  note    For fastlane, run 'npx expo prebuild' and re-run with --framework react-native.",
        ]
    );
    let ios = rig.run(&of(Framework::Ios)).unwrap();
    assert_eq!(ios.platforms, [MobilePlatform::Ios]);
    assert!(!rig.at("android/fastlane").exists());
    let native = rig.run(&of(Framework::Native)).unwrap();
    assert_eq!(
        native.platforms.iter().map(|on| on.name()).collect::<Vec<_>>(),
        ["ios", "android"]
    );
}

/// `testFastlaneIsAppendedToAnExistingGemfileOnce` and `testCommentedOutFastlaneDoesNotCountAsInstalled`
#[test]
fn fastlane_is_added_to_a_gemfile_once() {
    let rig = Rig::flutter();
    let own = "source \"https://rubygems.org\"\r\n# gem \"fastlane\"\r\n";
    rig.make(&[("Gemfile", own)]);
    let dry = MobileSetup {
        is_dry_run: true,
        ..rig.setup(".")
    };
    assert_eq!(rig.run(&dry).unwrap().lines[0], "  would append fastlane to Gemfile");
    assert_eq!(rig.text("Gemfile"), own);
    assert_eq!(
        rig.run(&rig.setup(".")).unwrap().lines[0],
        "  append  fastlane to Gemfile"
    );
    let added = "\n# Added by kinhin mobile init: fastlane lanes live in ios/ and android/.\ngem \"fastlane\", \"~> \
                 2.240\"\n";
    assert_eq!(rig.text("Gemfile"), format!("{own}{added}"));
    rig.make(&[("Gemfile", "source \"a\"\r\ngem \"fastlane\"\r\n")]);
    let again = rig.run(&rig.setup(".")).unwrap().lines;
    assert_eq!(again[0], "  keep    Gemfile (already has fastlane)");
    fs::write(rig.at("Gemfile"), [0xE9]).unwrap();
    let unreadable = rig.run(&rig.setup(".")).unwrap_err();
    let path = rig.at("Gemfile").display().to_string();
    assert_eq!(unreadable.to_string(), format!("{path} exists but cannot be read"));
    assert!(!unreadable.is_usage());
    fs::File::create(rig.at("Gemfile"))
        .unwrap()
        .set_len(2 * 1024 * 1024)
        .unwrap();
    assert_eq!(
        rig.run(&rig.setup(".")).unwrap_err(),
        MobileError::UnreadableGemfile(path)
    );
}

/// `testLowIOSDeploymentTargetIsNotedWithTheFix`
#[test]
fn an_ios_version_that_is_too_old_is_told() {
    let rig = Rig::flutter();
    let target = |version: &str| format!("a\n\tIPHONEOS_DEPLOYMENT_TARGET = {version};\n");
    let fine = ["15.0", "26", "1.2.3", "$(OTHER)"].map(target).concat() + "IPHONEOS_DEPLOYMENT_TARGET = 9";
    rig.make(&[
        ("ios/A.xcodeproj/project.pbxproj", &fine),
        ("ios/Pods/Pods.xcodeproj/project.pbxproj", &target("9.0")),
    ]);
    let note = |rig: &Rig| rig.run_for(CiSystem::Github, false).lines.last().unwrap().clone();
    assert!(note(&rig).starts_with("  wrote "));
    rig.make(&[
        (
            "ios/B.xcodeproj/project.pbxproj",
            &(fine + &target("13.0") + &target("12.0")),
        ),
        ("ios/C.xcodeproj/project.pbxproj", &target("11.0")),
    ]);
    let text = "  note    iOS deployment target is 13.0 in ios/B.xcodeproj/project.pbxproj; Xcode 26 needs 15.0 or \
                higher. Set IPHONEOS_DEPLOYMENT_TARGET to 15.0 there.";
    assert_eq!(note(&rig), text);
}

#[test]
fn a_disk_that_fails_is_told_with_the_file() {
    let rig = Rig::flutter();
    let folder = rig.at("ios/fastlane");
    rig.os
        .fail_for(&folder, Call::CreateDir, 1, io::ErrorKind::PermissionDenied);
    let failed = rig.run(&rig.setup(".")).unwrap_err();
    assert!(!failed.is_usage());
    let text = failed.to_string();
    assert!(text.starts_with("cannot write ios/fastlane/Fastfile: "), "{text}");
    // A link whose end nobody can see counts as one that leads outside, and then nothing is written.
    let rig = Rig::flutter();
    rig.make(&[("ios/fastlane/Fastfile", "")]);
    rig.os.fail_for(
        &rig.at("ios/fastlane"),
        Call::Metadata,
        1,
        io::ErrorKind::PermissionDenied,
    );
    let refused = rig.run(&rig.setup(".")).unwrap_err().to_string();
    let text = "a symbolic link there leads outside the repository";
    assert!(refused.ends_with(text), "{refused}");
    assert!(!rig.at("Gemfile").exists());
}

#[cfg(unix)]
mod links {
    use std::os::unix::fs::symlink;

    use super::*;

    /// `testAFolderLinkedOutOfTheRepositoryIsNotWrittenThrough` and the two after it.
    #[test]
    fn nothing_is_written_through_a_link_out_of_the_repository() {
        for (name, shown) in [
            ("ios/fastlane", "ios/fastlane/Fastfile"),
            (".github", ".github/workflows/mobile-release.yml"),
            ("Gemfile", "Gemfile"),
        ] {
            let rig = Rig::flutter();
            let theirs = rig.at("../outside/file");
            fs::write(&theirs, "export A=1\n").unwrap();
            let target = if name == "Gemfile" {
                &theirs
            } else {
                theirs.parent().unwrap()
            };
            symlink(target, rig.at(name)).unwrap();
            let before = files(&rig.at("../outside"));
            for is_dry_run in [true, false] {
                let setup = MobileSetup {
                    is_dry_run,
                    ..rig.setup(".")
                };
                let refused = rig.run(&setup).unwrap_err();
                let text = format!("cannot write {shown}: a symbolic link there leads outside the repository");
                assert_eq!(refused.to_string(), text);
            }
            assert_eq!(files(&rig.at("../outside")), before);
            // Nothing before it either.
            assert!(!rig.at("android/fastlane").exists());
        }
    }

    /// `testALinkWithinTheRepositoryStillWorks`
    #[test]
    fn a_link_within_the_repository_is_followed() {
        let rig = Rig::flutter();
        rig.make(&[("shared/Gems", "a\n")]);
        symlink(rig.at("shared"), rig.at("ios/fastlane")).unwrap();
        symlink("shared/Gems", rig.at("Gemfile")).unwrap();
        rig.run(&rig.setup(".")).unwrap();
        assert!(rig.at("shared/Fastfile").exists());
        assert!(rig.at("Gemfile").is_symlink());
        assert!(rig.text("shared/Gems").contains("gem \"fastlane\""));
    }

    #[test]
    fn a_name_cannot_pretend_to_be_a_line() {
        let rig = Rig::flutter();
        let old = "IPHONEOS_DEPLOYMENT_TARGET = 9.0;";
        rig.make(&[("ios/a\n  wrote b/project.pbxproj", old)]);
        let lines = rig.run(&rig.setup(".")).unwrap().lines;
        let note = lines.last().unwrap();
        assert!(note.contains(" 9.0 in ios/a?  wrote b/project.pbxproj; "), "{note}");
    }
}
