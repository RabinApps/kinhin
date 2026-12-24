//! The jobs that run on the machine itself, and which job runs where. `RuntimeRouter` in `RuntimeRouting.swift` and
//! `KinhinConfig.hostSandboxMode`.

use kinhin_config::{Config, Route};
use kinhin_domain::{ForgeJob, HostSandboxMode, IsolationMode, RuntimeId};

use super::{Settings, labels};

/// The runners on the machine itself. There are some only when a route sends jobs to them.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct HostPool {
    /// The labels they register with.
    pub(crate) labels: Vec<String>,
    pub(crate) sandbox: HostSandboxMode,
}

impl HostPool {
    pub(super) fn new(config: &Config, routes: &[Route]) -> Option<Self> {
        let mut unset = Vec::new();
        let mut refused = None;
        for route in routes.iter().filter(|route| route.runtime == RuntimeId::Host) {
            // `shared` is how an account accepts shared containers. It does not ask for host jobs in a sandbox.
            match route.isolation.or(config.fleet.isolation) {
                Some(IsolationMode::Off) => {}
                Some(IsolationMode::Strict) => {
                    refused.get_or_insert_with(|| format!("host route {}", route.pattern));
                }
                Some(IsolationMode::Shared) | None => unset.push(route.pattern.clone()),
            }
        }
        let sandbox = match refused {
            Some(scope) => HostSandboxMode::Refuse(scope),
            None if unset.is_empty() => HostSandboxMode::Unisolated,
            None => HostSandboxMode::Warn(unset),
        };
        config.uses_host().then(|| Self {
            labels: labels::of_host(&config.fleet.labels),
            sandbox,
        })
    }

    /// Why none of its runners is started, if none is.
    pub(crate) fn refusal(&self) -> Option<String> {
        let HostSandboxMode::Refuse(scope) = &self.sandbox else {
            return None;
        };
        Some(format!(
            "no runner is started on this machine itself: {scope} asks for isolation there, which kinhin cannot give \
             a CI runner agent yet. Its jobs wait. Send them to docker, or set isolation: none on the route"
        ))
    }
}

/// `owner/name` and the workflow of `owner/name@Workflow`.
fn split(pattern: &str) -> (&str, Option<&str>) {
    let (repository, workflow) = pattern.split_once('@').unwrap_or((pattern, ""));
    (repository, Some(workflow).filter(|workflow| !workflow.is_empty()))
}

/// Whether `route` sends jobs of `scope`, a repository or an organization, to the machine itself.
/// `KinhinConfig.hasHostRoute`.
pub(super) fn sends_to_host(route: &Route, scope: &str) -> bool {
    let (pattern, scope) = (route.pattern.to_lowercase(), scope.to_lowercase());
    let rest = pattern.strip_prefix(&scope);
    route.runtime == RuntimeId::Host && rest.is_some_and(|rest| rest.is_empty() || rest.starts_with(['/', '@']))
}

impl Settings {
    /// What the runtime of the machine itself has to do about isolation.
    #[must_use]
    pub fn host_sandbox(&self) -> HostSandboxMode {
        let pool = self.host.as_ref();
        pool.map_or(HostSandboxMode::Unisolated, |pool| pool.sandbox.clone())
    }

    /// Whether runners may start on `runtime`.
    pub(crate) fn runs(&self, runtime: RuntimeId) -> bool {
        runtime == RuntimeId::Docker || self.host.as_ref().is_some_and(|pool| pool.refusal().is_none())
    }

    /// The labels the runners on `runtime` register with.
    pub(crate) fn labels_on(&self, runtime: RuntimeId) -> &[String] {
        let host = self.host.as_ref().filter(|_| runtime == RuntimeId::Host);
        host.map_or(&self.labels, |pool| &pool.labels)
    }

    /// Every label some runner registers with. A forge is asked for the jobs that fit these.
    pub(crate) fn all_labels(&self) -> Vec<String> {
        let mut labels = self.labels.clone();
        let host = self.host.iter().flat_map(|pool| &pool.labels);
        labels.extend(host.filter(|label| !self.labels.contains(label)).cloned());
        labels
    }

    /// Where `job` runs: where a route for its workflow says, else one for its repository, else where one of its labels
    /// says, else in Docker.
    pub(crate) fn runtime_for(&self, job: &ForgeJob) -> RuntimeId {
        let Some(host) = &self.host else {
            return RuntimeId::Docker;
        };
        // GitHub names a job `Workflow / job`.
        let workflow = job.name.split(" / ").next().unwrap_or_default().trim();
        let routed = |wants_workflow: bool| {
            let mut routes = self.routes.iter().filter(|route| {
                let (repository, only) = split(&route.pattern);
                let is_its_repository = job
                    .repository
                    .as_deref()
                    .is_some_and(|own| own.eq_ignore_ascii_case(repository));
                let is_its_workflow = only.map_or(!wants_workflow, |only| {
                    wants_workflow && only.eq_ignore_ascii_case(workflow)
                });
                is_its_repository && is_its_workflow
            });
            routes.next().map(|route| route.runtime)
        };
        let asked = job.labels.as_deref().unwrap_or_default();
        let marked = || {
            let pools = [
                (RuntimeId::Docker, &self.labels, labels::DOCKER),
                (RuntimeId::Host, &host.labels, labels::HOST),
            ];
            let mut pools = pools.into_iter().filter(|(_, labels, marker)| {
                let is_marker = |label: &String| label == marker;
                labels.iter().any(is_marker) && asked.iter().any(is_marker)
            });
            pools.next().map(|(runtime, ..)| runtime)
        };
        let known = job
            .runtime_hint
            .filter(|runtime| matches!(runtime, RuntimeId::Docker | RuntimeId::Host));
        let found = known.or_else(|| routed(true)).or_else(|| routed(false)).or_else(marked);
        found.unwrap_or(RuntimeId::Docker)
    }
}
