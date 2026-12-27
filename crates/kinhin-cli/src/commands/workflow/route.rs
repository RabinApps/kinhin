//! `workflow route`. `WorkflowRouteCommand.swift`.

mod asked;
mod config_route;
mod report;

use kinhin_config::{Account, Config};
use kinhin_core::host;
use kinhin_daemon::{Client, SetupError, Workshop};
use kinhin_domain::{ForgeId, RuntimeId};
use kinhin_features::workflow::route::{
    JobEdit, Offer, RoutableWorkflow, RouteError, RoutePlan, find_workflow, pool_marker, relabel,
};

use super::super::live::one_line;
use super::super::runtimes::{reload, without_config};
use crate::arguments::RouteWorkflow;
use crate::failure::{CONFIG, Failure, NEEDS_ATTENTION, USAGE};
use crate::output::Output;
use crate::process::Machine;
use asked::{Named, Request, hint};
use config_route::{Change, Wanted};
use report::Report;

pub(super) async fn run(machine: Machine, asked: RouteWorkflow, output: &mut Output) -> Result<u8, Failure> {
    let request = Request::read(asked, host::OS)?;
    let folder = machine.working_directory.clone();
    let client = machine.client();
    // Nobody writes the log: what goes wrong is the answer.
    let (workshop, _) = machine.workshop()?;
    let config = workshop.config().map_err(unusable)?;
    let file = match &request.workflow {
        Named::File(file) => folder.join(file),
        Named::Name(name) => find_workflow(&*workshop.os, &folder, name).map_err(|error| refused(&error))?,
    };
    let workflow = RoutableWorkflow::open(&*workshop.os, &file).map_err(|error| refused(&error))?;
    let (default, offers) = offers(&workshop, &config, &request)?;
    let account = account(&config)?;
    let plan = plan(&workflow, &request, &offers)?;
    let wanted = Wanted {
        scope: &account.scope,
        workflow: &workflow.document.name,
        runtime: request.runtime,
        default,
        has_skipped: !plan.skipped.is_empty(),
    };
    let change = wanted.change(&config)?;
    if !request.is_dry_run {
        write(&workshop, &workflow, &plan, &wanted, &change).await?;
    }
    let report = Report {
        request: &request,
        workflow: &workflow.document,
        plan: &plan,
        change: &change,
    };
    report.show(output);
    if !request.is_dry_run && change != Change::Unchanged {
        notify(&client, request.is_json, output).await;
    }
    Ok(0)
}

/// The route comes first: it alone carries the jobs, while labels without the route that they need would lead nowhere.
async fn write(
    workshop: &Workshop,
    workflow: &RoutableWorkflow,
    plan: &RoutePlan,
    wanted: &Wanted<'_>,
    change: &Change,
) -> Result<(), Failure> {
    if let Some(edits) = wanted.edits(change, workshop.config().ok().as_ref()) {
        let edited = workshop.edit_config_at_once(edits).await;
        edited.map_err(|why| Failure::new(one_line(&why.into_reason()), CONFIG))?;
    }
    if !plan.edits.iter().any(JobEdit::is_change) {
        return Ok(());
    }
    workflow.write(&*workshop.os, plan).map_err(|error| {
        let Failure { message, code } = refused(&error);
        let done = match change {
            Change::Unchanged => "",
            Change::Added(_) | Change::Replaced(_) => ". The route is in the config already",
        };
        Failure::new(format!("{message}{done}"), code)
    })
}

/// Has a daemon that runs use the new route. With `--json` standard output only has the document.
async fn notify(client: &Client, is_json: bool, output: &mut Output) {
    match reload(client).await {
        Some(Err(why)) if is_json => output.warn(&format!("daemon did not accept the reload — {why}")),
        Some(Err(why)) => output.print(&format!("  warning: daemon did not accept the reload — {why}")),
        Some(Ok(())) if !is_json => output.print("  daemon notified — routing reloaded"),
        Some(Ok(())) | None => {}
    }
}

fn unusable(error: SetupError) -> Failure {
    if let SetupError::NoConfig(path) = &error {
        let text = format!("no kinhin config at {} — run: kinhin config init", path.display());
        return Failure::new(text, CONFIG);
    }
    without_config(error, CONFIG)
}

fn refused(error: &RouteError) -> Failure {
    let code = match error {
        RouteError::Invalid(_) => CONFIG,
        error if error.is_usage() => USAGE,
        _ => NEEDS_ATTENTION,
    };
    Failure::new(one_line(&error.to_string()), code)
}

fn wrong(text: impl Into<String>) -> Failure {
    Failure::new(text, USAGE)
}

/// Where jobs run by default, and what the runners have that `request` is about.
fn offers(workshop: &Workshop, config: &Config, request: &Request) -> Result<(RuntimeId, Vec<Offer>), Failure> {
    let runtime = request.runtime;
    let no_pool = || {
        let why = hint(host::OS, runtime, config);
        let runtime = runtime.as_str();
        wrong(format!("target runtime '{runtime}' has no configured pool — {why}"))
    };
    let is_missing = match runtime {
        RuntimeId::AppleContainer => config.container.is_none(),
        RuntimeId::Docker => config.docker.is_none(),
        RuntimeId::HyperV => config.hyperv.is_none(),
        RuntimeId::Tart | RuntimeId::Host => false,
    };
    // A config without it may be of no use at all, but this is what somebody has to do.
    if is_missing {
        return Err(no_pool());
    }
    let found = workshop.offers(config, runtime);
    let (default, all) = found.map_err(|error| without_config(error, CONFIG))?;
    if all.is_empty() {
        return Err(no_pool());
    }
    in_pool(request.pool.as_deref(), all, config).map(|offers| (default, offers))
}

/// Those of `offers` that are of the Apple container pool `name`, or all of them without one.
fn in_pool(name: Option<&str>, mut offers: Vec<Offer>, config: &Config) -> Result<Vec<Offer>, Failure> {
    let Some(name) = name else { return Ok(offers) };
    let marker = pool_marker(name);
    offers.retain(|offer| offer.labels.contains(&marker));
    if offers.is_empty() {
        return Err(asked::no_such_pool(name, config));
    }
    Ok(offers)
}

/// The account whose repository the workflow is in: the first one of GitHub, else the first one.
fn account(config: &Config) -> Result<&Account, Failure> {
    let accounts = &config.accounts;
    let of_github = accounts.iter().find(|account| account.forge == ForgeId::GitHub);
    let account = of_github.or_else(|| accounts.first()).ok_or_else(|| {
        let way_out = "add an account first: kinhin auth add NAME --github --scope owner/repo";
        wrong(format!("no forge scope configured — {way_out}"))
    })?;
    match account.forge {
        ForgeId::GitHub | ForgeId::Gitea | ForgeId::Forgejo | ForgeId::Bitbucket => Ok(account),
        forge @ (ForgeId::GitLab | ForgeId::Buildkite | ForgeId::AzureDevOps | ForgeId::KinhinRelay) => {
            Err(wrong(format!(
                "{} targets jobs by tags/queues/demands, not runs-on: — write a config route: kinhin runtimes route add \
             owner/repo@workflow tart",
                forge.display_name()
            )))
        }
    }
}

fn plan(workflow: &RoutableWorkflow, request: &Request, offers: &[Offer]) -> Result<RoutePlan, Failure> {
    let jobs = workflow.jobs(request.job.as_deref()).map_err(|error| refused(&error))?;
    let pool = request.pool.as_deref();
    let plan = workflow.plan(&jobs, |labels| relabel(labels, request.runtime, offers, pool));
    plan.map_err(|error| refused(&error))
}

#[cfg(test)]
mod tests {
    use kinhin_domain::HostOs;

    use super::*;
    use crate::commands::runtimes::show::tests::config;

    #[test]
    fn a_pool_that_is_named_is_the_only_one() {
        let offer = |name: &str| Offer {
            labels: vec!["linux".to_owned(), pool_marker(name)],
            registered: Vec::new(),
        };
        let both = || vec![offer("a"), offer("b")];
        let config = config(HostOs::MacOs, "docker: {image: a}\n");
        assert_eq!(in_pool(None, both(), &config), Ok(both()));
        assert_eq!(in_pool(Some("b"), both(), &config), Ok(vec![offer("b")]));
        let refused = in_pool(Some("c"), both(), &config).unwrap_err();
        assert_eq!(refused, asked::no_such_pool("c", &config));
    }
}
