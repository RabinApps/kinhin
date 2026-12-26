//! The runtimes for a person and for a script.

use std::collections::BTreeMap;

use kinhin_core::host;
use kinhin_daemon::{RuntimePlace, RuntimesOverview};
use kinhin_domain::{ForgeId, RuntimeHealth, RuntimeId};
use serde::Serialize;

/// The width of the bar for a share, and how many percent a part of it stands for.
const BAR: (u8, u8) = (20, 5);

/// What `--json` prints. `RuntimesCommand.RuntimesJSON`
#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct Document<'a> {
    /// Every runtime that this system can have, used or not.
    availability: BTreeMap<&'static str, String>,
    default_runtime: &'static str,
    pools: Vec<Pool<'a>>,
    repo: &'a str,
    routes: Vec<Route<'a>>,
    routing_configured: bool,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct Pool<'a> {
    #[serde(skip_serializing_if = "Option::is_none")]
    budget_percent: Option<f64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    cap: Option<i64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    health: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    health_note: Option<String>,
    labels: &'a [String],
    runtime: &'static str,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct Route<'a> {
    is_workflow: bool,
    pattern: &'a str,
    runtime: &'static str,
}

pub(super) fn document(found: &RuntimesOverview) -> Document<'_> {
    let pool = |place: &'_ RuntimePlace| {
        let health = found.health.get(&place.runtime);
        (budget(found, place.runtime), health.map(state), health.and_then(note))
    };
    let pools = found.places.iter().map(|place| {
        let (share, health, health_note) = pool(place);
        Pool {
            budget_percent: share.map(|share| share * 100.0),
            cap: place.cap,
            health,
            health_note,
            labels: &place.labels,
            runtime: place.runtime.as_str(),
        }
    });
    // Whether the machine itself is there is no question.
    let others = found.health.iter().filter(|(runtime, _)| **runtime != RuntimeId::Host);
    Document {
        availability: others
            .map(|(runtime, health)| (runtime.as_str(), state(health)))
            .collect(),
        default_runtime: found.default.as_str(),
        pools: pools.collect(),
        repo: scope(found),
        routes: routes(found).collect(),
        routing_configured: found.config.runtimes.is_some(),
    }
}

/// That of the first GitHub account, which is `repo:` in an older config.
fn scope(found: &RuntimesOverview) -> &str {
    let mut accounts = found.config.accounts.iter();
    let first = accounts.find(|account| account.forge == ForgeId::GitHub);
    first.map_or("", |account| &account.scope)
}

fn routes(found: &RuntimesOverview) -> impl Iterator<Item = Route<'_>> {
    let routes = found.config.runtimes.iter().flat_map(|runtimes| &runtimes.routes);
    routes.map(|route| Route {
        is_workflow: route.pattern.contains('@'),
        pattern: &route.pattern,
        runtime: route.runtime.as_str(),
    })
}

/// The share of the machine that the config gives to `runtime`.
fn budget(found: &RuntimesOverview, runtime: RuntimeId) -> Option<f64> {
    found.config.runtimes.as_ref()?.budget.get(&runtime).copied()
}

fn state(health: &RuntimeHealth) -> String {
    match health {
        RuntimeHealth::Ready => "ready".to_owned(),
        RuntimeHealth::Missing { tool, .. } => format!("missing:{tool}"),
        RuntimeHealth::Broken(why) | RuntimeHealth::TimedOut(why) => format!("broken:{why}"),
    }
}

/// What to do about it.
fn note(health: &RuntimeHealth) -> Option<String> {
    match health {
        RuntimeHealth::Ready => None,
        RuntimeHealth::Missing { tool, fix } => Some(format!("{tool}: not installed — {fix}")),
        RuntimeHealth::Broken(why) | RuntimeHealth::TimedOut(why) => Some(why.clone()),
    }
}

fn title(runtime: RuntimeId) -> String {
    match runtime {
        RuntimeId::Tart => "🍎 Tart VMs (macOS)".to_owned(),
        RuntimeId::AppleContainer => "🐧 Apple containers (Linux)".to_owned(),
        RuntimeId::Docker => "🐳 Docker (Linux)".to_owned(),
        RuntimeId::HyperV => "🪟 Hyper-V VMs (Windows)".to_owned(),
        RuntimeId::Host => format!("🖥 Host (this {})", host::OS.noun()),
    }
}

pub(super) fn text(found: &RuntimesOverview) -> String {
    let kind = if found.config.runtimes.is_some() {
        "routed"
    } else {
        "single-pool"
    };
    let mut lines = vec![
        format!("kinhin runtimes — scope: {} ({kind} fleet)", scope(found)),
        String::new(),
        "Pools & capacity".to_owned(),
    ];
    lines.extend(found.places.iter().flat_map(|place| about(found, place)));
    lines.extend([String::new(), "Budget".to_owned()]);
    lines.extend(found.places.iter().map(|place| share(found, place.runtime)));
    lines.extend([String::new(), "Routes".to_owned()]);
    let routes: Vec<_> = routes(found).collect();
    if routes.is_empty() {
        lines.push("  (none — every job uses the default pool)".to_owned());
    }
    lines.extend(routes.iter().map(|route| {
        let kind = if route.is_workflow { "workflow" } else { "repo" };
        format!("  {:40} → {}  [{kind}]", route.pattern, route.runtime)
    }));
    lines.extend([String::new(), format!("Unmatched jobs → {}", found.default.as_str())]);
    lines.join("\n")
}

fn about(found: &RuntimesOverview, place: &RuntimePlace) -> [String; 3] {
    let cap = place.cap.map_or_else(|| "n/a".to_owned(), |cap| cap.to_string());
    let budget = budget(found, place.runtime);
    let budget = budget.map(|share| format!(" · {:.0}% of budget", share * 100.0));
    let default = if place.runtime == found.default {
        " · default"
    } else {
        ""
    };
    let health = found.health.get(&place.runtime);
    let health = health.map(|health| note(health).map_or_else(|| "✓ ready".to_owned(), |note| format!("⚠︎ {note}")));
    [
        format!(
            "  {} — cap {cap}{}{default}",
            title(place.runtime),
            budget.unwrap_or_default()
        ),
        format!("    labels: {}", place.labels.join(", ")),
        format!("    health: {}", health.unwrap_or_else(|| "(unavailable)".to_owned())),
    ]
}

/// The line of `runtime` in the budget. The default one has what the others leave. `BudgetEditor.displayShares`
fn share(found: &RuntimesOverview, runtime: RuntimeId) -> String {
    let (share, marker) = if runtime == found.default {
        let budgets = found.config.runtimes.iter().flat_map(|runtimes| &runtimes.budget);
        let others = budgets.filter(|(other, _)| **other != runtime);
        let others: f64 = others.map(|(_, share)| share).sum();
        (1.0 - others, " (default, remainder)")
    } else {
        (budget(found, runtime).unwrap_or(0.0), "")
    };
    format!("  {:16} {}{marker}", runtime.as_str(), bar(share))
}

fn bar(share: f64) -> String {
    let (width, part) = BAR;
    let percent = (share * 100.0).round().clamp(0.0, 100.0);
    let is_full = |cell: u8| f64::from((cell + 1) * part) <= percent;
    let cells: String = (0..width).map(|cell| if is_full(cell) { '█' } else { '░' }).collect();
    format!("{cells} {percent}%")
}

#[cfg(test)]
pub(in crate::commands) mod tests;
