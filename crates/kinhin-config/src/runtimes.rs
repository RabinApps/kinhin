//! `runtimes:`: which runtime takes which jobs, and which runtimes this host has.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::{HostFacts, HostOs, IsolationMode, RuntimeId};

use crate::containers::Container;
use crate::docker::Docker;
use crate::error::{ConfigError, Result};
use crate::findings::Findings;
use crate::hyperv::HyperV;
use crate::value::{double, isolation, listed};
use crate::{suggestion, written};

/// `runtimes:`.
#[derive(Clone, Debug, PartialEq)]
pub struct Runtimes {
    /// `runtimes.default`: where a job runs that no route is about.
    pub default: RuntimeId,
    /// `runtimes.budget`: the share of the host each runtime has. What is left is the default runtime's.
    pub budget: BTreeMap<RuntimeId, f64>,
    /// `runtimes.routes`: the first one about a job counts.
    pub routes: Vec<Route>,
    /// `runtimes.tart.enabled`: Tart VMs take jobs.
    pub tart_enabled: bool,
    /// `runtimes.borrow_idle`: containers may use what the other runtimes leave idle.
    pub borrow_idle: bool,
}

/// One `runtimes.routes` entry: where the jobs of a repository, or of one of its workflows, run.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Route {
    /// `owner/name` or `owner/name@Workflow`.
    pub pattern: String,
    /// Where they run. [`RuntimeId::Host`] is only possible when the user consented to it.
    pub runtime: RuntimeId,
    /// Their isolation, or `None` for the project's or the fleet's.
    pub isolation: Option<IsolationMode>,
}

/// The sections that `runtimes:` can name.
#[derive(Clone, Copy)]
pub(crate) struct Sections<'a> {
    pub(crate) container: Option<&'a Container>,
    pub(crate) docker: Option<&'a Docker>,
    pub(crate) hyperv: Option<&'a HyperV>,
}

impl Sections<'_> {
    fn has_docker(self) -> bool {
        self.docker.is_some_and(|docker| docker.enabled)
    }

    fn has_hyperv(self) -> bool {
        self.hyperv.is_some_and(|hyperv| hyperv.enabled)
    }

    /// Where a job runs when neither a route nor `runtimes.default` says so.
    fn usual(self, host: &HostFacts) -> RuntimeId {
        let takes_over = self.has_hyperv() && !self.has_docker();
        // Also when it is off: then that is the problem, not a section that nobody wants.
        let is_alone = self.hyperv.is_some() && self.docker.is_none();
        if RuntimeId::HyperV.is_available(host) && (takes_over || is_alone) {
            RuntimeId::HyperV
        } else {
            RuntimeId::platform_default(host)
        }
    }
}

/// A route whose runtime has not been looked up.
struct NamedRoute<'a> {
    pattern: &'a str,
    runtime: &'a str,
    isolation: Option<IsolationMode>,
}

/// Reads `runtimes:`. It can only name what the other sections configure.
pub(crate) fn read(written: &written::Runtimes, sections: Sections<'_>, host: &HostFacts) -> Result<Runtimes> {
    let budget = written
        .budget
        .iter()
        .flatten()
        .map(|(name, weight)| (name.as_str(), *weight));
    let budget: BTreeMap<&str, f64> = budget.collect();
    for (runtime, weight) in &budget {
        if !(*weight > 0.0 && *weight <= 1.0) {
            invalid!(
                "runtimes.budget weights must be in (0, 1], got {runtime}: {}",
                double(*weight)
            );
        }
    }
    let routes = read_routes(written.routes.as_deref().unwrap_or_default(), host.os)?;
    let usual = sections.usual(host);
    let default = written.default.as_deref().unwrap_or(usual.as_str());
    let names = budget
        .keys()
        .copied()
        .chain(routes.iter().map(|route| route.runtime))
        .chain([default]);
    // In order, so that of several unknown names always the same one is reported.
    let by_name = names
        .collect::<BTreeSet<&str>>()
        .into_iter()
        .map(|name| Ok((name, find_runtime(name, host)?)))
        .collect::<Result<BTreeMap<_, _>>>()?;
    let references = |runtime: RuntimeId| by_name.values().any(|other| *other == runtime);
    if written.default.as_deref() == Some(RuntimeId::Host.as_str()) {
        invalid!("runtimes.default cannot be 'host' — host execution is opt-in per route (with consent: true)");
    }
    if references(RuntimeId::AppleContainer) && sections.container.is_none() {
        invalid!(
            "runtimes routes reference 'appleContainer' but no container: section is configured (it needs an image)"
        );
    }
    if references(RuntimeId::Docker) && sections.docker.is_none() {
        invalid!("runtimes routes reference 'docker' but no docker: section is configured (it needs an image)");
    }
    if references(RuntimeId::HyperV) && RuntimeId::HyperV.is_available(host) && sections.hyperv.is_none() {
        invalid!("runtimes routes reference 'hyperV' but no hyperv: section is configured (it needs an image)");
    }
    // `by_name` has every name there is.
    let budget = by_name
        .iter()
        .filter_map(|(name, runtime)| Some(*runtime).zip(budget.get(name).copied()));
    let routes = routes.into_iter().filter_map(|route| {
        by_name.get(route.runtime).map(|runtime| Route {
            pattern: route.pattern.to_owned(),
            runtime: *runtime,
            isolation: route.isolation,
        })
    });
    let tart_enabled = written.tart.as_ref().and_then(|tart| tart.enabled);
    let runtimes = Runtimes {
        default: by_name.get(default).copied().unwrap_or(usual),
        budget: budget.collect(),
        routes: routes.collect(),
        tart_enabled: tart_enabled.unwrap_or(RuntimeId::Tart.is_available(host)),
        borrow_idle: written.borrow_idle.unwrap_or(false),
    };
    check_enabled(&runtimes, sections, host)?;
    let total: f64 = runtimes.budget.values().sum();
    if total > 1.0001 {
        invalid!("runtimes.budget weights sum to {total:.2} — the total must be <= 1.0");
    }
    Ok(runtimes)
}

fn find_runtime(name: &str, host: &HostFacts) -> Result<RuntimeId> {
    RuntimeId::from_raw(name).ok_or_else(|| {
        // Another host says what Swift says, which has no Hyper-V.
        let has_hyperv = RuntimeId::HyperV.is_available(host);
        let known = || {
            let known = RuntimeId::ALL
                .iter()
                .filter(|runtime| has_hyperv || **runtime != RuntimeId::HyperV);
            known.map(|runtime| runtime.as_str())
        };
        let hint = suggestion::hint(name, known());
        ConfigError::Invalid(format!(
            "runtimes: unknown runtime '{name}'{hint} (known: {})",
            listed(known())
        ))
    })
}

/// Some runtime has to take jobs, and so has each one that a job is sent to. A share of the budget for one that takes
/// none is ignored.
fn check_enabled(runtimes: &Runtimes, sections: Sections<'_>, host: &HostFacts) -> Result<()> {
    let container = sections.container;
    let container_enabled = container.is_some_and(|container| container.enabled_pools().next().is_some());
    let (docker_enabled, hyperv_enabled) = (sections.has_docker(), sections.has_hyperv());
    let can_have_hyperv = RuntimeId::HyperV.is_available(host);
    if can_have_hyperv && !(docker_enabled || hyperv_enabled) {
        invalid!("every pool is disabled — keep docker or hyperv enabled");
    }
    if !(runtimes.tart_enabled || container_enabled || docker_enabled || can_have_hyperv) {
        invalid!("every pool is disabled — keep at least one of runtimes.tart, container or docker enabled");
    }
    let is_used = |runtime| runtimes.default == runtime || runtimes.routes.iter().any(|route| route.runtime == runtime);
    for (runtime, enabled, reason) in [
        (
            RuntimeId::AppleContainer,
            container_enabled,
            "container.enabled is false or every container pool is disabled",
        ),
        (RuntimeId::Docker, docker_enabled, "docker.enabled is false"),
        (
            RuntimeId::HyperV,
            hyperv_enabled || !can_have_hyperv,
            "hyperv.enabled is false",
        ),
        (RuntimeId::Tart, runtimes.tart_enabled, "runtimes.tart.enabled is false"),
    ] {
        if !enabled && is_used(runtime) {
            invalid!(
                "runtimes routes or default reference '{}' but {reason} — enable it or point the route/default at an \
                 enabled pool",
                runtime.as_str()
            );
        }
    }
    Ok(())
}

fn read_routes(written: &[written::Route], os: HostOs) -> Result<Vec<NamedRoute<'_>>> {
    let routes = written
        .iter()
        .map(|route| read_route(route, os))
        .collect::<Result<Vec<_>>>()?;
    let mut patterns = BTreeSet::new();
    if let Some(route) = routes.iter().find(|route| !patterns.insert(route.pattern)) {
        invalid!("duplicate runtimes.routes pattern '{}'", route.pattern);
    }
    Ok(routes)
}

fn read_route(written: &written::Route, os: HostOs) -> Result<NamedRoute<'_>> {
    let pattern = written.pattern.as_deref().unwrap_or_default();
    if pattern.is_empty() {
        invalid!("runtimes.routes entries need a non-empty pattern");
    }
    let key = format!("runtimes.routes entry '{pattern}'");
    let runtime = written.runtime.as_deref().unwrap_or_default();
    if runtime.is_empty() {
        invalid!("{key} needs a runtime");
    }
    let repository = pattern.split('@').find(|part| !part.is_empty()).unwrap_or_default();
    if repository.split('/').filter(|part| !part.is_empty()).count() != 2 {
        let forms = if pattern.contains('@') {
            "owner/name@Workflow or owner/name"
        } else {
            "owner/name (or owner/name@Workflow)"
        };
        invalid!("runtimes.routes pattern '{pattern}' must be {forms}");
    }
    let is_host = runtime == RuntimeId::Host.as_str();
    if is_host && written.consent != Some(true) {
        let rights = os.host_job_rights();
        let rights = rights.map(|rights| format!("{rights}. ")).unwrap_or_default();
        invalid!(
            "{key} targets runtime 'host' — jobs run directly on {}, unisolated. {rights}Review the risk, then add \
             \"consent: true\" to the route",
            os.machine()
        );
    }
    if !is_host && written.consent.is_some() {
        invalid!("{key}: consent applies to host routes only");
    }
    let isolation = isolation(written.isolation.as_deref(), &format!("{key} isolation"))?;
    // Routes match exactly, so this one would never set it.
    if isolation.is_some() && pattern.contains('*') {
        invalid!(
            "{key}: a route that sets isolation must name one repository (routes match exactly; for owner/* use a \
             projects: entry)"
        );
    }
    if let Some(isolation) = isolation.filter(|mode| is_host && *mode != IsolationMode::Off) {
        invalid!(
            "{key}: host jobs run unisolated, so isolation can only be none here (use a tart, appleContainer or docker \
             route for {})",
            isolation.as_str()
        );
    }
    Ok(NamedRoute {
        pattern,
        runtime,
        isolation,
    })
}

/// Refuses what this host cannot run. Without `runtimes:`, a host that has no Tart runs jobs in Docker.
pub(crate) fn for_host(
    runtimes: Option<Runtimes>,
    sections: Sections<'_>,
    host: &HostFacts,
    findings: &mut Findings,
) -> Option<Runtimes> {
    let noun = host.os.noun();
    let has_hyperv = RuntimeId::HyperV.is_available(host);
    if sections.hyperv.is_some() && !has_hyperv {
        findings.add(format!("hyperv: is Windows only — remove it on a {noun}"));
    }
    if RuntimeId::Tart.is_available(host) {
        let routes = runtimes.iter().flat_map(|runtimes| &runtimes.routes);
        let mut used = routes
            .map(|route| route.runtime)
            .chain(runtimes.as_ref().map(|runtimes| runtimes.default));
        if used.any(|runtime| runtime == RuntimeId::HyperV) {
            findings.add(format!("runtimes: 'hyperV' is Windows only — a {noun} runs 'tart'"));
        }
        return runtimes;
    }
    if sections.container.is_some() {
        findings.add(format!("container: is Mac only — use a docker: section on a {noun}"));
    }
    if has_hyperv && !(sections.has_docker() || sections.has_hyperv()) {
        findings.add(format!(
            "a {noun} runs jobs in Docker or in Hyper-V VMs — add a docker: or a hyperv: section with an image"
        ));
    } else if !has_hyperv && !sections.has_docker() {
        findings.add(format!(
            "a {noun} runs jobs in Docker — add a docker: section with an image"
        ));
    }
    let runtimes = runtimes.unwrap_or(Runtimes {
        default: sections.usual(host),
        budget: BTreeMap::new(),
        routes: Vec::new(),
        tart_enabled: false,
        borrow_idle: false,
    });
    let routed = runtimes.routes.iter().map(|route| route.runtime);
    let tart = runtimes.tart_enabled.then_some(RuntimeId::Tart);
    let mut used = [runtimes.default].into_iter().chain(routed).chain(tart);
    if let Some(missing) = used.find(|runtime| !runtime.is_available(host)) {
        let place = if missing == RuntimeId::HyperV { "Windows" } else { "Mac" };
        let runs = if has_hyperv {
            "'docker' and 'hyperV'"
        } else {
            "'docker'"
        };
        findings.add(format!(
            "runtimes: '{}' is {place} only — a {noun} runs {runs}",
            missing.as_str()
        ));
    }
    Some(runtimes)
}
