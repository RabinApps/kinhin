//! The jobs that run on the machine itself, and which job runs where. `RuntimeRouter` in `RuntimeRouting.swift` and
//! `KinhinConfig.hostSandboxMode`.

use kinhin_config::{Config, Route};
use kinhin_domain::{ForgeJob, HostSandboxMode, IsolationMode, LinuxPlatform, RuntimeId, VmRecord};
use kinhin_plan::scale::IdleKey;

use super::{Pool, Settings, labels};
use crate::isolation::{pool_name, runtime_of};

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
        match runtime {
            RuntimeId::Host => self.host.as_ref().is_some_and(|pool| pool.refusal().is_none()),
            _ => self.pools.runtimes().any(|used| used == runtime),
        }
    }

    /// Every runtime on which runners may start.
    pub(crate) fn runtimes(&self) -> impl Iterator<Item = RuntimeId> {
        let host = Some(RuntimeId::Host).filter(|host| self.runs(*host));
        self.pools.runtimes().chain(host)
    }

    /// The labels the runners of `record`'s instance register with.
    pub(crate) fn labels_of(&self, record: &VmRecord) -> &[String] {
        self.labels_on(runtime_of(record), pool_name(record))
    }

    /// The labels the runners on `runtime` register with, in the container pool or from the image `pool` if it has such.
    pub(crate) fn labels_on(&self, runtime: RuntimeId, pool: Option<&str>) -> &[String] {
        let host = self.host.as_ref().filter(|_| runtime == RuntimeId::Host);
        host.map_or_else(|| &self.pools.of(runtime, pool).labels, |host| &host.labels)
    }

    /// Every label some runner registers with. A forge is asked for the jobs that fit these.
    pub(crate) fn all_labels(&self) -> Vec<String> {
        let host = self.host.iter().flat_map(|pool| &pool.labels);
        let pools = self.pools.iter().filter(|pool| pool.is_enabled);
        let mut labels = Vec::new();
        for label in pools.flat_map(|pool| &pool.labels).chain(host) {
            if !labels.contains(label) {
                labels.push(label.clone());
            }
        }
        labels
    }

    /// Where `job` runs: where a route for its workflow says, else one for its repository, else where one of its labels
    /// says, else on the default runtime.
    pub(crate) fn runtime_for(&self, job: &ForgeJob) -> RuntimeId {
        // A refused place on the machine itself keeps its jobs waiting.
        let has = |runtime: &RuntimeId| match runtime {
            RuntimeId::Host => self.host.is_some(),
            _ => self.runs(*runtime),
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
                is_its_repository && is_its_workflow && has(&route.runtime)
            });
            routes.next().map(|route| route.runtime)
        };
        let asked = job.labels.as_deref().unwrap_or_default();
        let marked = || {
            let named = self.pools.marked(asked).map(|pool| pool.runtime);
            named.or_else(|| self.marked(asked))
        };
        let default = self.pools.default().runtime;
        let hint = job.runtime_hint.filter(has);
        let found = hint.or_else(|| routed(true)).or_else(|| routed(false)).or_else(marked);
        found.or_else(|| self.for_x64(asked, default)).unwrap_or(default)
    }

    /// The runtime whose own label is one of `asked`.
    fn marked(&self, asked: &[String]) -> Option<RuntimeId> {
        let places = [
            (RuntimeId::AppleContainer, labels::APPLE),
            (RuntimeId::Docker, labels::DOCKER),
            (RuntimeId::Host, labels::HOST),
        ];
        let is_there = |runtime| match runtime {
            RuntimeId::Host => self.host.is_some(),
            _ => self.runs(runtime),
        };
        let mut places = places
            .into_iter()
            .filter(|(runtime, marker)| is_there(*runtime) && asked.iter().any(|label| label == marker));
        places.next().map(|(runtime, _)| runtime)
    }

    /// The runtime for a job that asks for `x64`, when the `default` one has no such runners and could never take it.
    fn for_x64(&self, asked: &[String], default: RuntimeId) -> Option<RuntimeId> {
        let x64 = LinuxPlatform::Amd64.runner_label();
        let is_asked = asked.iter().any(|label| label.eq_ignore_ascii_case(x64));
        let mut others = self.pools.runtimes().filter(|runtime| self.pools.serves_x64(*runtime));
        others.next().filter(|_| is_asked && !self.pools.serves_x64(default))
    }

    /// What the plan counts `job` by on `runtime`: its container pool, its image, or the runtime itself. `None` for a job
    /// that no container pool can take.
    pub(crate) fn key_for(&self, job: &ForgeJob, runtime: RuntimeId) -> Option<IdleKey> {
        let asked = job.labels.as_deref().unwrap_or_default();
        match runtime {
            RuntimeId::AppleContainer => self.pools.for_labels(asked).map(Pool::key),
            RuntimeId::Tart => self.pools.image_for(asked).map(Pool::key),
            RuntimeId::Docker | RuntimeId::Host => Some(IdleKey::runtime(runtime)),
        }
    }
}
