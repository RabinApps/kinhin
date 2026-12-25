//! What a benchmark may be asked for, and how much work that is. `BenchmarkOptions.swift`.

use std::path::{Path, PathBuf};

use kinhin_config::{expand_home, find_tool, stacks};
use kinhin_core::os::{FileKind, Os};
use kinhin_domain::RuntimeId;
use kinhin_domain::bench::{
    BenchmarkOptions, BenchmarkOptionsIntensity as Intensity, BenchmarkOptionsSuite as Suite, RuntimeId as NamedRuntime,
};
use reqwest::Url;

use super::BenchError;

/// The most times that something is started, whatever is asked for.
pub const MOST_ITERATIONS: i64 = 10;
/// How large a project may be that is copied into a guest, in MB.
pub(super) const MOST_PROJECT_MB: u64 = 128;
/// Where a repository may be cloned from. Not `ext::`, which runs a command, and nothing that is not encrypted or signed
/// but git's own protocol.
const SCHEMES: [&str; 3] = ["https", "ssh", "git"];

/// The suites of a plain `kinhin bench`: all but the slow ones.
#[must_use]
pub fn default_suites() -> Vec<Suite> {
    vec![Suite::Boot, Suite::Casual, Suite::Xcode, Suite::Large]
}

/// The options of a plain `kinhin bench`.
#[must_use]
pub fn default_options() -> BenchmarkOptions {
    BenchmarkOptions {
        all_toolchains: false,
        confirmed: false,
        force: false,
        include_host: false,
        intensity: Intensity::Quick,
        iterations: None,
        keep: false,
        network_url: None,
        project_path: None,
        runtimes: None,
        suites: default_suites(),
        toolchains: Vec::new(),
    }
}

fn invalid(why: impl Into<String>) -> BenchError {
    BenchError::Invalid(why.into())
}

/// Refuses what must not run. `home` is what a `~` stands for.
///
/// # Errors
/// [`BenchError::Invalid`] with the first thing that is wrong.
pub fn validate(options: &BenchmarkOptions, os: &dyn Os, home: &Path) -> Result<(), BenchError> {
    if options.suites.is_empty() {
        return Err(invalid("no suite selected"));
    }
    if let Some(unknown) = options.suites.iter().find(|suite| !Suite::KNOWN.contains(suite)) {
        return Err(invalid(format!("unknown suite '{}'", unknown.as_str())));
    }
    if !Intensity::KNOWN.contains(&options.intensity) {
        return Err(invalid(format!("unknown intensity '{}'", options.intensity.as_str())));
    }
    if options
        .iterations
        .is_some_and(|count| !(1..=MOST_ITERATIONS).contains(&count))
    {
        return Err(invalid(format!("--iterations must be 1 to {MOST_ITERATIONS}")));
    }
    if let Some(url) = &options.network_url {
        git_url(url)?;
    }
    if let Some(path) = &options.project_path {
        project_folder(path, os, home)?;
    }
    let mut named = options.runtimes.iter().flatten().map(NamedRuntime::as_str);
    if let Some(unknown) = named.find(|name| RuntimeId::from_raw(name).is_none()) {
        return Err(invalid(format!("unknown runtime '{unknown}'")));
    }
    let runtimes = chosen_runtimes(options);
    if runtimes.is_some_and(|chosen| chosen.contains(&RuntimeId::Host)) && !options.include_host {
        let why = "benchmarking the host runtime needs --include-host (jobs run unisolated)";
        return Err(invalid(why));
    }
    let is_known = |id: &String| find_tool(id).is_some() || stacks().iter().any(|stack| stack.id() == id);
    if let Some(unknown) = options.toolchains.iter().find(|id| !is_known(id)) {
        return Err(invalid(format!(
            "unknown toolchain '{unknown}' (see `kinhin toolchains`)"
        )));
    }
    let is_unbounded = options.toolchains.is_empty() && !options.all_toolchains;
    if options.suites.contains(&Suite::Toolchains) && is_thorough(options) && is_unbounded {
        let why = "a thorough toolchains run installs every tool and takes 15 to 30 minutes or more: scope it with \
                   --toolchains <id,…> or pass --all-toolchains";
        return Err(invalid(why));
    }
    Ok(())
}

pub(super) fn is_thorough(options: &BenchmarkOptions) -> bool {
    options.intensity == Intensity::Thorough
}

/// The runtimes that were named, if any were.
pub(super) fn chosen_runtimes(options: &BenchmarkOptions) -> Option<Vec<RuntimeId>> {
    let named = options.runtimes.as_ref()?.iter();
    Some(named.filter_map(|name| RuntimeId::from_raw(name.as_str())).collect())
}

/// The address of a repository as it goes into a script.
pub(super) fn git_url(raw: &str) -> Result<String, BenchError> {
    let url = raw.trim();
    let is_odd = |character: char| character.is_whitespace() || character.is_control();
    if url.is_empty() || url.starts_with('-') || url.contains(is_odd) {
        return Err(invalid("--network needs a git URL without spaces or a leading '-'"));
    }
    let parsed = Url::parse(url).ok();
    let has_host = |url: &Url| url.host_str().is_some_and(|host| !host.is_empty());
    let accepted = parsed.filter(|url| SCHEMES.contains(&url.scheme()) && has_host(url));
    match accepted {
        Some(_) => Ok(url.to_owned()),
        None => Err(invalid("--network accepts only https://, ssh:// or git:// URLs")),
    }
}

/// The folder of a project. The process that measures can have another working directory than whoever asks, so the path has
/// to be a full one.
pub(super) fn project_folder(raw: &str, os: &dyn Os, home: &Path) -> Result<PathBuf, BenchError> {
    let path = PathBuf::from(expand_home(raw, &home.to_string_lossy()));
    if raw.contains('\n') || !path.is_absolute() {
        return Err(invalid("--project needs a directory path"));
    }
    let found = os.metadata(&path);
    if !found.is_ok_and(|info| info.kind == FileKind::Directory) {
        return Err(invalid(format!("--project '{raw}' is not a directory")));
    }
    Ok(path)
}

/// How much work an intensity is.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) struct Profile {
    pub(super) iterations: u32,
    pub(super) overhead_loops: u32,
    pub(super) tree_mb: u32,
    pub(super) git_files: u32,
    pub(super) swift_files: u32,
    pub(super) xcode_files: u32,
    pub(super) blob_mb: u32,
    pub(super) cpu_mb: u32,
}

impl Profile {
    pub(super) fn of(options: &BenchmarkOptions) -> Self {
        let usual = if is_thorough(options) {
            Self {
                iterations: 3,
                overhead_loops: 50,
                tree_mb: 256,
                git_files: 1000,
                swift_files: 200,
                xcode_files: 400,
                blob_mb: 3072,
                cpu_mb: 128,
            }
        } else {
            Self {
                iterations: 1,
                overhead_loops: 20,
                tree_mb: 64,
                git_files: 300,
                swift_files: 60,
                xcode_files: 120,
                blob_mb: 512,
                cpu_mb: 32,
            }
        };
        let asked = options.iterations.and_then(|count| u32::try_from(count).ok());
        Self {
            iterations: asked.unwrap_or(usual.iterations),
            ..usual
        }
    }
}

#[cfg(test)]
mod tests {
    use kinhin_testkit::os::FaultyOs;

    use super::*;

    type Change = Box<dyn FnOnce(&mut BenchmarkOptions)>;

    fn refusal(change: impl FnOnce(&mut BenchmarkOptions)) -> String {
        let mut options = default_options();
        change(&mut options);
        let refused = validate(&options, &FaultyOs::new(), Path::new("/nowhere"));
        refused.err().map(|error| error.to_string()).unwrap_or_default()
    }

    #[test]
    fn what_cannot_run_is_refused_with_its_reason() {
        let runtimes = |ids: &[&str]| {
            let named = ids.iter().map(|id| NamedRuntime::from((*id).to_owned()));
            Some(named.collect::<Vec<_>>())
        };
        let cases: Vec<(Change, &str)> = vec![
            (Box::new(|it| it.suites.clear()), "no suite selected"),
            (
                Box::new(|it| it.suites.push(Suite::Unknown("x".to_owned()))),
                "unknown suite 'x'",
            ),
            (
                Box::new(|it| it.intensity = Intensity::Unknown("mild".to_owned())),
                "unknown intensity 'mild'",
            ),
            (Box::new(|it| it.iterations = Some(0)), "--iterations must be 1 to 10"),
            (Box::new(|it| it.iterations = Some(11)), "--iterations must be 1 to 10"),
            (
                Box::new(|it| it.network_url = Some("file:///x".to_owned())),
                "--network accepts only https://, ssh:// or git:// URLs",
            ),
            (
                Box::new(|it| it.project_path = Some("relative".to_owned())),
                "--project needs a directory path",
            ),
            (
                Box::new(move |it| it.runtimes = runtimes(&["lima"])),
                "unknown runtime 'lima'",
            ),
            (
                Box::new(move |it| it.runtimes = runtimes(&["docker", "host"])),
                "benchmarking the host runtime needs --include-host (jobs run unisolated)",
            ),
            (
                Box::new(|it| it.toolchains = vec!["node".to_owned(), "expo".to_owned(), "cobol".to_owned()]),
                "unknown toolchain 'cobol' (see `kinhin toolchains`)",
            ),
        ];
        for (change, expected) in cases {
            assert_eq!(refusal(change), format!("invalid benchmark option: {expected}"));
        }
        assert_eq!(refusal(|_| {}), "");
    }

    #[test]
    fn a_thorough_run_of_every_tool_has_to_be_asked_for() {
        let thorough = |options: &mut BenchmarkOptions| {
            options.suites = vec![Suite::Toolchains];
            options.intensity = Intensity::Thorough;
        };
        assert!(refusal(thorough).contains("takes 15 to 30 minutes"));
        assert_eq!(
            refusal(|options| {
                thorough(options);
                options.all_toolchains = true;
            }),
            ""
        );
        assert_eq!(
            refusal(|options| {
                thorough(options);
                options.toolchains = vec!["jq".to_owned()];
            }),
            ""
        );
    }

    #[test]
    fn only_addresses_that_run_nothing_are_cloned() {
        for good in [
            "https://example.com/a.git",
            " ssh://git@example.com/a ",
            "git://example.com/a",
        ] {
            assert_eq!(git_url(good), Ok(good.trim().to_owned()));
        }
        for bad in [
            "",
            "-u",
            "https://example.com/a b",
            "https://example.com/\u{1}",
            "http://example.com/a",
            "ext::sh -c x",
            "ssh:///a",
            "git@example.com:a/b",
        ] {
            assert!(git_url(bad).is_err(), "{bad}");
        }
    }

    #[test]
    fn a_project_is_a_folder_that_is_there() {
        let home = tempfile::tempdir().unwrap();
        std::fs::create_dir(home.path().join("app")).unwrap();
        std::fs::write(home.path().join("file"), "").unwrap();
        let find = |raw: &str| project_folder(raw, &FaultyOs::new(), home.path());
        let app = find("~/app").unwrap();
        assert!(app.is_dir());
        assert_eq!(
            find(&home.path().join("app").display().to_string()),
            Ok(home.path().join("app"))
        );
        for bad in ["", "app", "~/a\nb", "~/file", "~/gone"] {
            assert!(find(bad).is_err(), "{bad}");
        }
    }

    #[test]
    fn a_thorough_run_does_more() {
        let mut options = default_options();
        let quick = Profile::of(&options);
        assert_eq!((quick.iterations, quick.blob_mb), (1, 512));
        options.intensity = Intensity::Thorough;
        let thorough = Profile::of(&options);
        assert_eq!((thorough.iterations, thorough.blob_mb), (3, 3072));
        options.iterations = Some(7);
        assert_eq!(Profile::of(&options).iterations, 7);
    }
}
