//! The tests of `ProjectDetection`.

use super::hits::{Hit, Source};
use super::specs::clean;
use super::*;

/// A checkout in memory.
struct Files(Vec<(String, String)>);

impl ProjectFiles for Files {
    fn has(&self, path: &str) -> bool {
        self.text(path).is_some()
    }

    fn text(&self, path: &str) -> Option<String> {
        let mut files = self.0.iter();
        files.find(|(name, _)| name == path).map(|(_, text)| text.clone())
    }

    fn list(&self, folder: &str) -> Vec<String> {
        let prefix = if folder.is_empty() {
            String::new()
        } else {
            format!("{folder}/")
        };
        let inside = self.0.iter().filter_map(|(path, _)| path.strip_prefix(&prefix));
        let mut names: Vec<_> = inside.map(|path| path.split('/').next().unwrap().to_owned()).collect();
        names.sort();
        names.dedup();
        names
    }
}

fn found(files: &[(&str, &str)]) -> Detection {
    let owned = files
        .iter()
        .map(|(path, text)| ((*path).to_owned(), (*text).to_owned()));
    detect(&Files(owned.collect()))
}

fn specs(files: &[(&str, &str)]) -> Vec<String> {
    found(files).specs
}

fn workflow(steps: &str) -> Detection {
    let text = format!("jobs:\n  j:\n    steps:\n{steps}");
    found(&[(".github/workflows/ci.yml", &text)])
}

fn hit(id: &str, version: Option<&str>, source: Source) -> Hit {
    Hit {
        id: id.to_owned(),
        is_stack: false,
        version: version.map(str::to_owned),
        source,
        file: "a-file".to_owned(),
        reason: "it says so".to_owned(),
    }
}

fn from(hits: impl IntoIterator<Item = Hit>) -> Detection {
    specs::from(Hits(hits.into_iter().collect()))
}

/// `VersionFileProbeTests`.
#[test]
fn a_file_with_a_version_pins_it() {
    for (file, spec) in [
        (".nvmrc", "node@1.2.3"),
        (".node-version", "node@1.2.3"),
        (".python-version", "python@1.2.3"),
        (".ruby-version", "ruby@1.2.3"),
        (".go-version", "go@1.2.3"),
        (".swift-version", "swift@1.2.3"),
        (".terraform-version", "terraform@1.2.3"),
        (".bun-version", "bun@1.2.3"),
        (".java-version", "java@1.2.3"),
    ] {
        assert_eq!(specs(&[(file, "\nv1.2.3 \nmore\n")]), [spec], "{file}");
    }
    let versions = "nodejs 20.11.0\n# all\n\ngolang 1.22.5 # pinned\ntofu 1.8\njust\ncowsay 1\n";
    let all = found(&[(".tool-versions", versions)]);
    assert_eq!(all.specs, ["go@1.22.5", "just@latest", "node@20.11.0", "opentofu@1.8"]);
    assert_eq!(all.unmatched, ["cowsay"]);
}

#[test]
fn mise_lists_its_tools_in_several_ways() {
    let text = "[env]\nFOO = \"bar\"\n[tools]\nnode = \"22\"\n'python' = [\"3.12\", \"3.11\"]\ngo = { version = '1.23' }\n\
                deno = 2\nzig = \"\"\nruby = [3]\nlua = \"5\nno entry\n\"\" = \"1\"\n[tasks]\njq = \"1.7\"\n";
    let expected = [
        "deno@2",
        "go@1.23",
        "lua@latest",
        "node@22",
        "python@3.12",
        "ruby@4.0.7",
        "zig@latest",
    ];
    for file in ["mise.toml", ".mise.toml"] {
        assert_eq!(specs(&[(file, text)]), expected);
    }
}

/// `ManifestProbeTests.testPackageJSONEnginesPackageManagerAndDependencies` and those beside it.
#[test]
fn a_package_says_what_it_is_built_with() {
    let text = r#"{"engines": {"node": "^20.1"}, "packageManager": "pnpm@9.1.0+sha512.abc",
        "dependencies": {"typescript": "4", "vercel": "^39.1.2", "wrangler": "3", "nx": 1},
        "devDependencies": {"typescript": "5", "eslint": "workspace:*", "left-pad": "1"}}"#;
    let all = found(&[("package.json", text), ("pnpm-lock.yaml", "")]);
    assert_eq!(all.specs, ["eslint", "node@20", "nx", "pnpm@9.1.0", "typescript@5"]);
    assert_eq!(all.stacks, ["cloudflare@3", "vercel@39.1"]);
    assert_eq!(
        specs(&[(
            "package.json",
            r#"{"volta": {"node": "18.1.0"}, "packageManager": "npm@10"}"#
        )]),
        ["node@18.1.0"]
    );
    for (packages, stack) in [
        (r#""expo": "1", "react-native": "1""#, "expo"),
        (r#""react-native": "1""#, "react-native"),
    ] {
        let text = format!("{{\"dependencies\": {{{packages}}}}}");
        assert_eq!(found(&[("package.json", &text)]).stacks, [stack]);
    }
    for broken in ["{nope", "[]"] {
        assert_eq!(found(&[("package.json", broken)]), Detection::default());
    }
}

/// `testEcosystemMarkers`.
#[test]
fn some_files_only_have_to_be_there() {
    for (file, expected) in [
        ("yarn.lock", &["node@22.23.3", "yarn"][..]),
        ("bun.lockb", &["bun@latest"]),
        ("deno.jsonc", &["deno@2"]),
        ("CMakeLists.txt", &["cmake@latest"]),
        ("justfile", &["just@latest"]),
        ("Taskfile.yml", &["task@latest"]),
        ("Chart.yaml", &["helm@latest"]),
        ("mix.exs", &["elixir@latest", "erlang@latest"]),
        ("uv.lock", &["uv@latest"]),
        ("setup.py", &["python@3.13.16"]),
        ("Cargo.toml", &["rust@stable"]),
        ("fastlane/Fastfile", &["fastlane"]),
        ("pom.xml", &["java@temurin-21", "maven@latest"]),
        ("build.sbt", &["java@temurin-21", "sbt@latest", "scala@latest"]),
        ("settings.gradle", &["gradle@latest", "java@temurin-21"]),
        ("App.csproj", &["dotnet"]),
        ("global.json", &["dotnet"]),
        ("Dockerfile", &["hadolint@latest"]),
        ("Dockerfile.dev", &["hadolint@latest"]),
        ("main.tf", &["terraform@latest"]),
        ("README.md", &[]),
    ] {
        assert_eq!(specs(&[(file, "")]), expected, "{file}");
    }
    assert_eq!(found(&[("wrangler.json", "")]).stacks, ["cloudflare"]);
}

#[test]
fn a_language_has_its_version_in_its_manifest() {
    for (file, text, expected) in [
        (
            "go.mod",
            "module x\n\ngo 1.22\ntoolchain go1.22.5\n",
            &["go@1.22.5"][..],
        ),
        ("go.mod", "module x\n\ngo 1.22.5\n", &["go@1.22.5"]),
        ("go.mod", "module x\n", &["go@1.27.2"]),
        (
            "Package.swift",
            "// swift-tools-version: 6.0\nplatforms: [.macOS(.v15)]",
            &["swift@6.0"],
        ),
        ("Package.swift", "// no version\n", &["swift@6.4.0"]),
        (
            "rust-toolchain.toml",
            "[toolchain]\nchannel = \"1.80\" # ours\n",
            &["rust@1.80"],
        ),
        ("rust-toolchain", "# ours\nnightly\n", &["rust@nightly"]),
        ("rust-toolchain", "[toolchain]\nchannel = \"beta\"\n", &["rust@beta"]),
        ("Cargo.toml", "[package]\nrust-version = \"1.75\"\n", &["rust@1.75"]),
        (
            "pyproject.toml",
            "[project]\nrequires-python = \">=3.11,<4\"\n[tool.uv]\n",
            &["python@3.11", "uv@latest"],
        ),
        (
            "pyproject.toml",
            "[project]\nrequires-python = \"3.12\"\n",
            &["python@3.12"],
        ),
        ("Pipfile", "[requires]\npython_version = \"3.11\"\n", &["python@3.11"]),
        ("runtime.txt", "python-3.12.1", &["python@3.12.1"]),
        (
            "Gemfile",
            "source 'x'\nruby '3.3.0'\ngem 'fastlane'\n",
            &["fastlane", "ruby@3.3.0"],
        ),
        ("Gemfile", "gem 'rake'\n", &["ruby@4.0.7"]),
        ("mix.exs", "[elixir: \"~> 1.15\"]", &["elixir@1.15", "erlang@latest"]),
        (
            "main.tf",
            "terraform {\n  required_version = \"~> 1.5\"\n}\n",
            &["terraform@1.5"],
        ),
        // It takes no version.
        ("composer.json", r#"{"require": {"php": "^8.2"}}"#, &["composer", "php"]),
        ("composer.json", "{", &["composer", "php"]),
        (
            "pubspec.yaml",
            "environment:\n  sdk: \">=3.4.0 <4.0.0\"\n",
            &["dart@3.4"],
        ),
        ("pubspec.yaml", "name: [", &["dart@latest"]),
        (
            "pom.xml",
            "<java.version>17</java.version>",
            &["java@17", "maven@latest"],
        ),
        (
            "pom.xml",
            "<maven.compiler.source>1.8</maven.compiler.source>",
            &["java@8", "maven@latest"],
        ),
        (
            "build.gradle",
            "sourceCompatibility = JavaVersion.VERSION_1_8",
            &["gradle@latest", "java@8"],
        ),
        (
            "build.gradle",
            "languageVersion = JavaLanguageVersion.of(21)",
            &["gradle@latest", "java@21"],
        ),
    ] {
        assert_eq!(specs(&[(file, text)]), expected, "{file}: {text}");
    }
}

/// `testMavenCompilerLevelAndWrapper`, `testKotlinPluginInASharedModuleIsDetected`.
#[test]
fn a_wrapper_and_a_plugin_have_versions_too() {
    let maven = [
        ("pom.xml", ""),
        (
            ".mvn/wrapper/maven-wrapper.properties",
            "distributionUrl=https://x/apache-maven-3.9.6-bin.zip",
        ),
    ];
    assert_eq!(specs(&maven), ["java@temurin-21", "maven@3.9.6"]);
    let plugin = "kotlin { jvmToolchain(17) }\nplugins { id(\"org.jetbrains.kotlin.jvm\") version \"1.9.22\" }";
    let gradle = [
        ("build.gradle.kts", plugin),
        (
            "gradle/wrapper/gradle-wrapper.properties",
            "distributionUrl=x/gradle-8.5-bin.zip",
        ),
    ];
    assert_eq!(specs(&gradle), ["gradle@8.5", "java@17", "kotlin@1.9.22"]);
    let shared = [
        ("settings.gradle.kts", "include(\":shared\")"),
        ("shared/build.gradle.kts", "plugins { kotlin(\"multiplatform\") }"),
    ];
    assert_eq!(specs(&shared), ["gradle@latest", "java@temurin-21", "kotlin@latest"]);
}

/// `testFlutterPinsFromFvmThenPubspecAndDartRange`.
#[test]
fn flutter_is_pinned_by_fvm_and_else_has_an_oldest_version() {
    let pubspec = "environment:\n  flutter: \">=3.19.0\"\ndependencies:\n  flutter:\n    sdk: flutter\n";
    let pubspec = ("pubspec.yaml", pubspec);
    assert_eq!(found(&[pubspec]).stacks, ["flutter@3.19.0"]);
    assert_eq!(
        found(&[(".fvmrc", r#"{"flutter": "3.24.1"}"#), pubspec]).stacks,
        ["flutter@3.24.1"]
    );
    let old = (".fvm/fvm_config.json", r#"{"flutterSdkVersion": "3.22.0"}"#);
    assert_eq!(found(&[old, pubspec]).stacks, ["flutter@3.22.0"]);
    let bare = ("pubspec.yaml", "dependencies:\n  flutter:\n    sdk: flutter\n");
    assert_eq!(found(&[bare]).stacks, ["flutter"]);
}

/// `testMAUIProjectOneFolderDownIsDotnet`.
#[test]
fn a_maui_app_can_be_one_folder_down() {
    let project = "<Project><UseMaui>true</UseMaui></Project>";
    assert_eq!(specs(&[("App/App.csproj", project)]), ["dotnet"]);
    for files in [
        ("node_modules/App.csproj", project),
        (".old/App.csproj", project),
        ("App/App.csproj", "<Project/>"),
        ("App/App.xml", project),
    ] {
        assert_eq!(specs(&[files]), [""; 0], "{}", files.0);
    }
}

/// `WorkflowProbeTests`.
#[test]
fn a_workflow_sets_tools_up_and_runs_them() {
    let steps = "      - uses: actions/setup-node@v4\n        with: {node-version: 20}\n\
                 \x20     - uses: actions/setup-python@v5\n        with: {python-version: \"3.10\"}\n\
                 \x20     - uses: dtolnay/rust-toolchain@stable\n\
                 \x20     - uses: actions/setup-dotnet@v4\n\
                 \x20     - uses: actions/checkout@v4\n\
                 \x20     - uses: subosito/flutter-action@v2\n        with: {flutter-version: 3.24.0}\n\
                 \x20     - uses: actions/setup-go@v5\n        with:\n          go-version: ${{ matrix.go }}\n";
    let all = workflow(steps);
    assert_eq!(
        all.specs,
        ["dotnet", "go@1.27.2", "node@20", "python@3.10", "rust@stable"]
    );
    assert_eq!(all.stacks, ["flutter@3.24.0"]);
    let run = "      - run: |\n          cd terraform\n          # kubectl apply\n          terraform plan && npx playwright \
               test\n          echo done\n";
    assert_eq!(workflow(run).specs, ["node@22.23.3", "playwright", "terraform@latest"]);
    for broken in ["jobs: [unclosed", "jobs: 1", "", "jobs: {j: 1, k: {steps: [1]}}"] {
        assert_eq!(found(&[(".github/workflows/ci.yaml", broken)]), Detection::default());
    }
    let elsewhere = (".github/workflows/notes.md", "jobs: {j: {steps: [{run: gh pr}]}}");
    assert_eq!(specs(&[elsewhere]), [""; 0]);
}

/// A checkout of someone else can be made to keep us busy.
#[test]
fn a_text_that_is_made_to_be_large_ends_soon() {
    let steps = format!("x: &s [{}]\n", "{run: gh pr},".repeat(2_000));
    let jobs = (0..20_000).map(|job| format!("  j{job}: {{steps: *s}}\n"));
    let text = format!("{steps}jobs:\n{}", jobs.collect::<String>());
    assert_eq!(specs(&[(".github/workflows/ci.yml", &text)]), ["gh@latest"]);
    let merges = (1..60).map(|level| format!("m{level}: &m{level} {{<<: [*m{0}, *m{0}]}}\n", level - 1));
    let text = format!(
        "m0: &m0 {{sdk: 3.4.0}}\n{}environment: *m59\n",
        merges.collect::<String>()
    );
    assert_eq!(specs(&[("pubspec.yaml", &text)]), ["dart@latest"]);
    let deep = "[".repeat(200_000);
    assert_eq!(specs(&[("pubspec.yaml", &deep), (".fvmrc", &deep)]), ["dart@latest"]);
}

/// `ProjectToolchainDetectorTests`, the ones about Xcode.
#[test]
fn a_project_for_xcode_gets_no_swift() {
    let pinned = found(&[
        ("App.xcodeproj/project.pbxproj", ""),
        ("Package.swift", ""),
        (".xcode-version", "16.2\n"),
    ]);
    assert_eq!(pinned.specs, [""; 0]);
    assert_eq!(pinned.xcode.unwrap().version.as_deref(), Some("16.2"));
    for (file, text) in [
        ("Package.swift", "platforms: [.iOS(.v17)]"),
        ("ios/Runner.xcworkspace/x", ""),
        (
            ".github/workflows/ci.yml",
            "jobs: {j: {steps: [{run: xcodebuild test}]}}",
        ),
    ] {
        assert_eq!(
            found(&[(file, text)]).xcode,
            Some(XcodeNeed { version: None }),
            "{file}"
        );
    }
    let tools = "jobs: {j: {steps: [{run: xcrun notarytool submit x.zip}]}}";
    let plain = found(&[("Package.swift", ""), (".github/workflows/release.yml", tools)]);
    assert_eq!((plain.specs, plain.xcode), (vec!["swift@6.4.0".to_owned()], None));
}

/// `testConflictingPinsPreferVersionFile`, `testGoRepoWithWorkflowPin`.
#[test]
fn the_best_source_with_a_version_wins() {
    use Source::{Manifest, Pin, Workflow};
    let all = [
        hit("node", Some("20"), Workflow),
        hit("node", Some("22"), Pin),
        hit("node", Some("18"), Manifest),
        hit("node", Some("17"), Manifest),
    ];
    assert_eq!(from(all.clone()).specs, ["node@22"]);
    assert_eq!(
        from([all[0].clone(), all[2].clone(), all[3].clone()]).specs,
        ["node@18"]
    );
    assert_eq!(from([hit("node", None, Manifest), all[0].clone()]).specs, ["node@20"]);
    assert_eq!(from([hit("node", Some("lts/*"), Pin)]).specs, ["node@22.23.3"]);
    assert_eq!(from([hit("php", Some("8.3"), Manifest)]).specs, ["php"]);
}

/// `testCleanVersion`.
#[test]
fn a_version_is_made_fit_for_a_spec() {
    for (version, tool, expected) in [
        ("v22.1.0", "node", Some("22.1.0")),
        ("^20.1", "node", Some("20")),
        (">= 20 || 22", "node", Some("20")),
        (">=3.11,<4", "python", Some("3.11")),
        ("20.x", "node", Some("20")),
        ("~> 1.5", "terraform", Some("1.5")),
        ("^5.4.2", "typescript", Some("5.4")),
        ("1.8", "java", Some("8")),
        ("temurin-21", "java", Some("temurin-21")),
        (">=3.24.0", "flutter", Some("3.24.0")),
        (">=3.24", "flutter", None),
        ("workspace:*", "typescript", None),
        ("lts/*", "node", None),
        ("latest", "node", None),
        ("*", "node", None),
        ("$(evil)", "node", None),
        ("-rf", "node", None),
        ("1;evil", "node", None),
        ("", "node", None),
    ] {
        assert_eq!(clean(version, tool).as_deref(), expected, "{version} of {tool}");
    }
}

/// `BuildFileVersionProbeTests`, `ManifestProbeTests` and `ProjectToolchainDetectorTests.testEvidence…`, in the words of
/// Swift.
#[test]
fn each_pick_says_why() {
    let reasons = |files: &[(&str, &str)]| {
        let evidence = found(files).evidence.into_iter();
        let lines = evidence.map(|finding| format!("{} {}: {}", finding.spec, finding.source, finding.reason));
        lines.collect::<Vec<_>>()
    };
    let package = r#"{"engines": {"node": ">=20 <23"}, "packageManager": "pnpm@9.1.0+sha512.abc", "volta": {"node": "20"},
        "dependencies": {"expo": "1", "wrangler": "3", "turbo": "2"}}"#;
    for (files, expected) in [
        (
            &[("package.json", package), ("pnpm-lock.yaml", "")][..],
            &[
                "cloudflare@3 package.json: depends on wrangler",
                "expo package.json: depends on expo",
                "node@20 package.json: engines.node >=20 <23",
                "node@20 package.json: volta pins node",
                "pnpm@9.1.0 package.json: packageManager pnpm@9.1.0",
                "pnpm@9.1.0 pnpm-lock.yaml: pnpm-lock.yaml present",
                "turbo@2 package.json: depends on turbo",
            ][..],
        ),
        (
            &[
                ("package.json", r#"{"packageManager": "yarn@$(x)"}"#),
                (".nvmrc", "lts/*"),
            ],
            &[
                "node@22.23.3 .nvmrc: .nvmrc pins node lts/*",
                "node@22.23.3 package.json: package.json present",
                "yarn package.json: packageManager yarn",
            ],
        ),
        (
            &[(".tool-versions", "nodejs 20.1\njust\n")],
            &[
                "just@latest .tool-versions: .tool-versions lists just",
                "node@20.1 .tool-versions: .tool-versions pins nodejs 20.1",
            ],
        ),
        (
            &[
                ("Gemfile", "ruby '3.3'\ngem 'fastlane'\n"),
                ("global.json", ""),
                ("main.tf", "required_version = \"1.5\""),
            ],
            &[
                "dotnet global.json: global.json present",
                "fastlane Gemfile: Gemfile lists fastlane",
                "ruby@3.3 Gemfile: Gemfile ruby 3.3",
                "terraform@1.5 main.tf: main.tf present",
                "terraform@1.5 main.tf: required_version 1.5",
            ],
        ),
        (
            &[("pyproject.toml", "[tool.uv]\n")],
            &[
                "python@3.13.16 pyproject.toml: pyproject.toml present",
                "uv@latest pyproject.toml: [tool.uv] section",
            ],
        ),
        (
            &[("App/App.csproj", "<UseMaui>true</UseMaui>")],
            &["dotnet App/App.csproj: App/App.csproj uses .NET MAUI"],
        ),
        (
            &[
                ("yarn.lock", ""),
                (
                    ".github/workflows/ci.yml",
                    "jobs: {j: {steps: [{run: gh pr}, {run: gh pr}, {uses: actions/setup-go@v5}]}}",
                ),
            ],
            &[
                "gh@latest .github/workflows/ci.yml: runs `gh`",
                "go@1.27.2 .github/workflows/ci.yml: uses actions/setup-go",
                "node@22.23.3 implied: required by yarn",
                "yarn yarn.lock: yarn.lock present",
            ],
        ),
        (
            &[
                ("ios/App.xcodeproj/x", ""),
                (".xcode-version", "16.2"),
                ("Package.swift", ".iOS(.v17)"),
                (".github/workflows/ci.yml", "xcodebuild"),
            ],
            &[
                "xcode (base image) ios/App.xcodeproj: Xcode project",
                "xcode (base image) .xcode-version: pins Xcode 16.2",
                "xcode (base image) Package.swift: targets an Apple platform beyond macOS",
                "xcode (base image) .github/workflows/ci.yml: calls xcodebuild",
            ],
        ),
    ] {
        assert_eq!(reasons(files), expected);
    }
}

/// Whoever wrote the checkout also wrote these.
#[test]
fn what_is_shown_is_short_and_plain() {
    let long = "9".repeat(200);
    let versions = format!("node {long}\n\u{1b}[31mred 1\n{long} 1\n");
    let many: Vec<_> = (0..300).map(|tool| format!("tool{tool} 1\n")).collect();
    let many = many.concat();
    let all = found(&[
        (".tool-versions", &format!("{versions}{many}")),
        ("a\n\u{202e}b.tf", "required_version = \"1\u{1b}[2J\""),
        (".xcode-version", "\u{1b}[2J"),
    ]);
    assert_eq!(all.specs, ["node@22.23.3", "terraform@latest"]);
    assert_eq!(all.unmatched.len(), 100);
    assert_eq!(all.unmatched[0], format!("{}…", "9".repeat(80)));
    assert_eq!(all.unmatched[1], "?[31mred");
    let reasons: Vec<_> = all
        .evidence
        .iter()
        .map(|it| (it.source.as_str(), it.reason.as_str()))
        .collect();
    let expected = [
        (".tool-versions", ".tool-versions lists node"),
        ("a??b.tf", "a??b.tf present"),
        ("a??b.tf", "required_version"),
        (".xcode-version", "pins Xcode"),
    ];
    assert_eq!(reasons, expected);
    assert_eq!(all.xcode, Some(XcodeNeed { version: None }));
}

/// `ToolchainDetection.yaml()`, `XcodeDetector.recommendation`
#[test]
fn it_is_written_as_a_config_file() {
    let both = found(&[(".nvmrc", "20"), ("vercel.json", "")]);
    assert!(!both.is_empty());
    assert_eq!(
        both.yaml(),
        "toolchains:\n  specs: [\"node@20\"]\n  stacks: [\"vercel\"]\n"
    );
    let one = found(&[(".nvmrc", "20")]).yaml();
    assert_eq!(one, "toolchains:\n  specs: [\"node@20\"]\n");
    assert!(crate::read_project_file(one.as_bytes()).unwrap().is_some());
    assert_eq!(Detection::default().yaml(), "# kinhin: no toolchains detected\n");
    let advice = |version: Option<&str>| {
        let version = version.map(str::to_owned);
        XcodeNeed { version }.advice()
    };
    assert!(advice(Some("16.2")).starts_with("Full Xcode is needed (pins Xcode 16.2) and cannot be installed"));
    assert!(advice(None).ends_with("such as ghcr.io/cirruslabs/macos-tahoe-xcode:latest"));
    assert!(advice(None).starts_with("Full Xcode is needed and"));
}

/// `RepoInspectorTests.testWantedPaths…`
#[test]
fn of_a_repository_only_the_files_that_matter_are_fetched() {
    let names = |paths: &[&str]| paths.iter().map(|path| (*path).to_owned()).collect::<Vec<_>>();
    let mut files = RepositoryFiles::new(names(&[
        "src/main.rs",
        "yarn.lock",
        "package.json",
        ".nvmrc",
        ".github/workflows/ci.yml",
        ".github/workflows/old/ci.yml",
        ".github/workflows/notes.md",
        "main.tf",
        "modules/main.tf",
        "App/App.csproj",
        "a/b/c.csproj",
        "../../user.csproj",
        "a//b.csproj",
        "x\\y.tf",
        &format!("{}.tf", "x".repeat(300)),
    ]));
    let wanted = [
        ".nvmrc",
        "package.json",
        ".github/workflows/ci.yml",
        "main.tf",
        "App/App.csproj",
    ];
    assert_eq!(files.wanted(), wanted);
    files.add(".nvmrc".to_owned(), b"20".to_vec());
    files.add("package.json".to_owned(), vec![b' '; MOST_FILE_BYTES + 1]);
    files.add("main.tf".to_owned(), vec![0xff]);
    assert!(files.has("package.json") && files.text("package.json").is_none() && files.text("main.tf").is_none());
    let all = detect(&files);
    assert_eq!(all.specs, ["node@20", "terraform@latest", "yarn"]);

    let many = (0..500).flat_map(|n| {
        [
            format!(".github/workflows/{n}.yml"),
            format!("{n}.tf"),
            format!("{n}/a.csproj"),
        ]
    });
    let many = RepositoryFiles::new(many.chain(names(&TEXTS_OF_NODE)).collect());
    assert_eq!(many.wanted().len(), 120);
    assert_eq!(many.wanted()[0], ".nvmrc");
}

const TEXTS_OF_NODE: [&str; 2] = [".nvmrc", "package.json"];
