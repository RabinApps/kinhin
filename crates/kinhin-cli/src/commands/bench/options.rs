//! What the command line of `bench` asks for.

use std::path::Path;

use kinhin_domain::RuntimeId;
use kinhin_features::bench::{default_options, default_suites};
use kinhin_schema::rpc::{
    BenchmarkOptions, BenchmarkOptionsIntensity as Intensity, BenchmarkOptionsSuite as Suite, RuntimeId as NamedRuntime,
};

use crate::arguments::Benchmark;
use crate::failure::{Failure, USAGE};

fn wrong(text: String) -> Failure {
    Failure::new(text, USAGE)
}

/// The options for `asked`, which was typed in `folder`. What a run may not do is not checked here.
pub(super) fn read(asked: &Benchmark, folder: &Path) -> Result<BenchmarkOptions, Failure> {
    let toolchains = named(&asked.tools.toolchains);
    Ok(BenchmarkOptions {
        suites: suites(asked, !toolchains.is_empty() || asked.tools.all_toolchains)?,
        iterations: asked.iterations.as_deref().map(count).transpose()?,
        runtimes: runtimes(&named(&asked.runtime))?,
        toolchains,
        all_toolchains: asked.tools.all_toolchains,
        intensity: if asked.scale.thorough {
            Intensity::Thorough
        } else {
            Intensity::Quick
        },
        include_host: asked.include_host,
        network_url: asked.network.clone(),
        // The daemon has another working directory.
        project_path: asked.project.as_deref().map(|path| full_path(path, folder)),
        keep: asked.keep,
        force: asked.fleet.force,
        ..default_options()
    })
}

/// The words of a list, without the empty ones.
fn named(words: &[String]) -> Vec<String> {
    let words = words.iter().map(|word| word.trim());
    words.filter(|word| !word.is_empty()).map(ToOwned::to_owned).collect()
}

fn count(text: &str) -> Result<i64, Failure> {
    let wrong = |_| wrong(format!("--iterations needs a whole number, got '{text}'"));
    text.parse().map_err(wrong)
}

/// Each suite once, in the order in which they run.
fn suites(asked: &Benchmark, has_toolchains: bool) -> Result<Vec<Suite>, Failure> {
    let known = || Suite::KNOWN.iter();
    let is_unknown = |name: &&String| !known().any(|suite| suite.as_str() == name.as_str());
    if let Some(unknown) = asked.suites.iter().find(is_unknown) {
        let names: Vec<_> = known().map(Suite::as_str).collect();
        return Err(wrong(format!("unknown suite '{unknown}': use {}", names.join(", "))));
    }
    if asked.suites.is_empty() && !has_toolchains {
        return Ok(default_suites());
    }
    let is_asked = |suite: &&Suite| {
        (has_toolchains && **suite == Suite::Toolchains) || asked.suites.iter().any(|name| name == suite.as_str())
    };
    Ok(known().filter(is_asked).cloned().collect())
}

/// `None` for all of them.
fn runtimes(names: &[String]) -> Result<Option<Vec<NamedRuntime>>, Failure> {
    let runtime = |name: &String| match name.as_str() {
        "container" => Ok(RuntimeId::AppleContainer),
        name => RuntimeId::from_raw(name).ok_or_else(|| {
            wrong(format!(
                "unknown runtime '{name}': use tart, appleContainer, docker, host or all"
            ))
        }),
    };
    let is_all = |name: &&String| *name == "all";
    let chosen = names.iter().filter(|name| !is_all(name)).map(runtime);
    let chosen = chosen.map(|runtime| runtime.map(|runtime| runtime.as_str().to_owned().into()));
    let chosen = chosen.collect::<Result<Vec<_>, _>>()?;
    let is_open = chosen.is_empty() || names.iter().any(|name| is_all(&name));
    Ok((!is_open).then_some(chosen))
}

/// `~` stays: whoever measures knows the home folder.
fn full_path(path: &str, folder: &Path) -> String {
    if path.starts_with('~') {
        return path.to_owned();
    }
    folder.join(path).to_string_lossy().into_owned()
}
