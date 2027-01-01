//! The jobs that run on the machine itself, and which job runs where. `RuntimeRouter` in `RuntimeRouting.swift` and
//! `KinhinConfig.hostSandboxMode`.

use kinhin_config::{Config, Route};
use kinhin_domain::{ForgeJob, HostSandboxMode, IsolationMode, JobResources, RuntimeId, VmRecord};
use kinhin_plan::placement::all_names;
use kinhin_plan::scale::{IdleKey, SlotSize};
use kinhin_plan::sizing::{JobSizing, SizingTarget};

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

    /// The labels the runners of `record`'s instance register with. One that was started for a size has that too.
    pub(crate) fn labels_of(&self, record: &VmRecord) -> Vec<String> {
        let mut labels = self.labels_on(runtime_of(record), pool_name(record)).to_vec();
        labels.extend(record.requested.iter().flat_map(JobResources::labels));
        labels
    }

    /// The labels the runners on `runtime` register with, in the container pool or from the image `pool` if it has such.
    pub(crate) fn labels_on(&self, runtime: RuntimeId, pool: Option<&str>) -> &[String] {
        let host = self.host.as_ref().filter(|_| runtime == RuntimeId::Host);
        host.map_or_else(|| &self.pools.of(runtime, pool).registered, |host| &host.labels)
    }

    /// Every label some runner registers with, and every general name: a job that asks for one which no target has is still
    /// one of this fleet, and the status says why it waits. A forge is asked for the jobs that fit these.
    pub(crate) fn all_labels(&self) -> Vec<String> {
        let host = self.host.iter().flat_map(|pool| &pool.labels);
        let pools = self.pools.iter().filter(|pool| pool.is_enabled);
        let mut labels = Vec::new();
        let general = self.general.iter().flat_map(|general| all_names(&general.sizes));
        let labeled = pools.flat_map(|pool| &pool.labels).chain(host).cloned();
        let sizes = self.sizing.iter().flat_map(JobSizing::served_labels);
        for label in labeled.chain(general).chain(sizes) {
            if !labels.contains(&label) {
                labels.push(label);
            }
        }
        labels
    }

    /// Where `job` of `account` runs: where a route for its workflow says, else one for its repository, else where one of
    /// its labels says, else [where its labels fit](Self::fitting).
    ///
    /// # Errors
    /// Why it runs nowhere.
    pub(crate) fn runtime_for(&self, account: &str, job: &ForgeJob) -> Result<RuntimeId, String> {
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
        let hint = job.runtime_hint.filter(has);
        let found = hint.or_else(|| routed(true)).or_else(|| routed(false)).or_else(marked);
        found.map_or_else(|| self.fitting(account, asked), Ok)
    }

    /// The runtime whose own label is one of `asked`.
    fn marked(&self, asked: &[String]) -> Option<RuntimeId> {
        let places = [
            (RuntimeId::AppleContainer, labels::APPLE),
            (RuntimeId::Docker, labels::DOCKER),
            (RuntimeId::HyperV, labels::HYPERV),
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

    /// The size of an instance for `job` at `key`; `None` when it takes the configured one.
    ///
    /// # Errors
    /// Why nothing starts for it: its labels are no size, or not one that it can have there.
    pub(crate) fn size_for(&self, job: &ForgeJob, key: &IdleKey) -> Result<Option<SlotSize>, String> {
        let Some((sizing, asked)) = self.sizing.as_ref().zip(job.resources.as_ref()) else {
            return Ok(None);
        };
        let runtime = key.on();
        // On the machine itself no job has a size, whatever pool this is.
        let pool = self.pools.of(runtime, key.name());
        let target = SizingTarget {
            runtime,
            configured: pool.shape,
            is_macos: pool.is_macos,
        };
        let budget = sizing.size(asked, &target)?;
        let request = asked.asked().unwrap_or_default();
        Ok(Some(SlotSize { request, budget }))
    }

    /// What the plan counts `job` by on `runtime`: its container pool, its image, or the runtime itself. `None` for a job
    /// that no container pool can take.
    pub(crate) fn key_for(&self, job: &ForgeJob, runtime: RuntimeId) -> Option<IdleKey> {
        let asked = job.labels.as_deref().unwrap_or_default();
        if runtime == RuntimeId::Host {
            return Some(IdleKey::runtime(runtime));
        }
        self.pools.taking(runtime, asked).map(Pool::key)
    }
}
