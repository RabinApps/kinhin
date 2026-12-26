//! What the command line of `workflow route` asks for. `WorkflowRouteCommand+Parse.swift`.

use std::path::{Path, PathBuf};

use kinhin_config::{Config, Container};
use kinhin_domain::{HostOs, RuntimeId};
use kinhin_features::workflow::is_workflow;

use super::wrong;
use crate::arguments::RouteWorkflow;
use crate::failure::Failure;

/// How somebody named the workflow.
#[derive(Debug, PartialEq, Eq)]
pub(super) enum Named {
    File(PathBuf),
    Name(String),
}

/// A command line that makes sense.
#[derive(Debug, PartialEq, Eq)]
pub(super) struct Request {
    pub(super) workflow: Named,
    pub(super) runtime: RuntimeId,
    pub(super) job: Option<String>,
    pub(super) pool: Option<String>,
    pub(super) is_dry_run: bool,
    pub(super) is_json: bool,
}

const RUNTIMES: &str = "expected one of: tart, appleContainer, docker, hyperV, host";

impl Request {
    /// Reads `asked` on a machine with `os`.
    pub(super) fn read(asked: RouteWorkflow, os: HostOs) -> Result<Self, Failure> {
        let (runtime, words) = runtime(asked.words)?;
        if asked.pool.is_some() && runtime != RuntimeId::AppleContainer {
            let text = "--pool names a container.pools: entry: it applies to appleContainer only";
            return Err(wrong(text));
        }
        let workflow = workflow(words)?;
        match (runtime, asked.consent) {
            (RuntimeId::Host, false) => {
                let risk = format!("host routes run repo code directly on your {}, unisolated", os.noun());
                return Err(wrong(format!("{risk}. Review the risk, then re-run with --consent")));
            }
            (RuntimeId::Host, true) | (_, false) => {}
            (_, true) => return Err(wrong("--consent applies to host routes only")),
        }
        Ok(Self {
            workflow,
            runtime,
            job: asked.job,
            pool: asked.pool,
            is_dry_run: asked.dry_run,
            is_json: asked.json,
        })
    }

    /// Where the jobs go, for a person.
    pub(super) fn target(&self) -> String {
        let pool = self.pool.as_ref().map(|pool| format!(" (pool {pool})"));
        format!("{}{}", self.runtime.as_str(), pool.unwrap_or_default())
    }
}

/// The runtime among `words`, and the rest of them. It is the last one, or else the only one that is a runtime.
fn runtime(mut words: Vec<String>) -> Result<(RuntimeId, Vec<String>), Failure> {
    let last = words.last().and_then(|word| RuntimeId::from_raw(word));
    if let Some(runtime) = last {
        words.pop();
        return Ok((runtime, words));
    }
    let named: Vec<_> = words.iter().filter_map(|word| RuntimeId::from_raw(word)).collect();
    if let [runtime] = named[..] {
        words.retain(|word| RuntimeId::from_raw(word).is_none());
        return Ok((runtime, words));
    }
    let place = words.last().map(|word| format!(" after '{word}'"));
    let place = place.unwrap_or_default();
    Err(wrong(format!("missing target runtime{place} — {RUNTIMES}")))
}

fn workflow(words: Vec<String>) -> Result<Named, Failure> {
    let mut words = words.into_iter();
    let Some(word) = words.next() else {
        return Err(wrong(
            "no workflow file given — pass a path or a workflow name; run `kinhin workflow test --list` to see names",
        ));
    };
    let extra: Vec<_> = words.collect();
    if !extra.is_empty() {
        return Err(wrong(format!("unexpected: {}", extra.join(", "))));
    }
    Ok(if is_workflow(Path::new(&word)) {
        Named::File(word.into())
    } else {
        Named::Name(word)
    })
}

/// What somebody has to do so that `config` has a pool on `runtime`, on a machine with `os`.
pub(super) fn hint(os: HostOs, runtime: RuntimeId, config: &Config) -> String {
    let guide = "see docs/runtimes.md#choosing-a-linux-runtime";
    match runtime {
        RuntimeId::Tart | RuntimeId::AppleContainer if os != HostOs::MacOs => {
            format!("it needs a Mac. Here jobs run in docker; {guide}")
        }
        RuntimeId::AppleContainer if config.container.is_none() => {
            format!("add a container: section and prepare it: kinhin image prepare --container; {guide}")
        }
        RuntimeId::AppleContainer => "prepare the container image: kinhin image prepare --container".to_owned(),
        RuntimeId::Docker if config.docker.is_none() => {
            format!("add a docker: section: kinhin image prepare --docker; {guide}")
        }
        RuntimeId::Docker => "prepare the docker image: kinhin image prepare --docker".to_owned(),
        RuntimeId::Tart if config.runtimes.is_some() => "set runtimes.tart.enabled: true in the config".to_owned(),
        RuntimeId::Tart => {
            "the fleet is single-pool on its default runtime — create the runtimes: section first, with \
                            that runtime as its default:"
                .to_owned()
        }
        RuntimeId::HyperV if os != HostOs::Windows => {
            "it needs a Windows PC; see docs/runtimes.md#hyper-v-vms".to_owned()
        }
        RuntimeId::HyperV => "add a hyperv: section with an image; see docs/runtimes.md#hyper-v-vms".to_owned(),
        // It has one with every config, so nobody asks.
        RuntimeId::Host => "see docs/runtimes.md#host-mode-run-jobs-directly-on-your-mac".to_owned(),
    }
}

/// Why there is no container pool `name`.
pub(super) fn no_such_pool(name: &str, config: &Config) -> Failure {
    let pools = config.container.iter().flat_map(Container::enabled_pools);
    let names: Vec<_> = pools.filter_map(|pool| pool.name.as_deref()).collect();
    if names.is_empty() {
        return wrong("--pool needs named container pools, and the container: section has no pools:");
    }
    let names = names.join(", ");
    wrong(format!("no container pool '{name}' — the config has: {names}"))
}

#[cfg(test)]
mod tests {
    use kinhin_domain::RuntimeId::{AppleContainer, Docker, Host, HyperV, Tart};

    use super::*;
    use crate::commands::runtimes::show::tests::config;

    const APPLE: &str = "container: {image: a, cpus: 1, memory_gb: 2}\n";
    const DOCKER: &str = "docker: {image: a}\n";

    /// `testUnconfiguredPoolIsRefusedWithSetupHint`
    #[test]
    fn a_runtime_that_is_not_there_says_how_to_get_it() {
        let sections = "runtimes: {default: docker, tart: {enabled: false}}\n";
        for (os, runtime, text, expected) in [
            (
                HostOs::Linux,
                Tart,
                DOCKER,
                "it needs a Mac. Here jobs run in docker; see docs/runtimes.md",
            ),
            (HostOs::Windows, AppleContainer, DOCKER, "it needs a Mac."),
            (
                HostOs::MacOs,
                AppleContainer,
                DOCKER,
                "add a container: section and prepare it: kinhin image prepare ",
            ),
            (
                HostOs::MacOs,
                AppleContainer,
                APPLE,
                "prepare the container image: kinhin image prepare --container",
            ),
            (
                HostOs::MacOs,
                Docker,
                APPLE,
                "add a docker: section: kinhin image prepare --docker; see docs/",
            ),
            (
                HostOs::Linux,
                Docker,
                DOCKER,
                "prepare the docker image: kinhin image prepare --docker",
            ),
            (
                HostOs::MacOs,
                Tart,
                DOCKER,
                "the fleet is single-pool on its default runtime — create the runtimes: ",
            ),
            (
                HostOs::MacOs,
                Tart,
                &(DOCKER.to_owned() + sections),
                "set runtimes.tart.enabled: true in the config",
            ),
            (HostOs::Linux, HyperV, DOCKER, "it needs a Windows PC;"),
            (HostOs::Windows, HyperV, DOCKER, "add a hyperv: section with an image;"),
            (HostOs::MacOs, Host, DOCKER, "see docs/runtimes.md#host-mode"),
        ] {
            let told = hint(os, runtime, &config(os, text));
            assert!(told.starts_with(expected), "{told}");
        }
    }

    #[test]
    fn the_pools_that_are_there_are_told() {
        let told = |text: &str| no_such_pool("x", &config(HostOs::MacOs, text)).message;
        let none = "--pool needs named container pools, and the container: section has no pools:";
        assert_eq!((told(DOCKER).as_str(), told(APPLE).as_str()), (none, none));
        let pools = "container:
  cpus: 1
  memory_gb: 2
  pools: {b: {image: a, labels: [b]}, a: {image: a, default: true}, off: {image: a, labels: [o], enabled: false}}
";
        assert_eq!(told(pools), "no container pool 'x' — the config has: a, b");
    }

    #[test]
    fn a_pool_is_part_of_the_target() {
        let asked = RouteWorkflow {
            words: ["ci.yaml", "appleContainer"].map(str::to_owned).to_vec(),
            pool: Some("big".to_owned()),
            ..RouteWorkflow::default()
        };
        let request = Request::read(asked, HostOs::MacOs).unwrap();
        assert_eq!(request.target(), "appleContainer (pool big)");
        assert_eq!(request.workflow, Named::File("ci.yaml".into()));
    }
}
