//! `runtimes route add` and `runtimes route remove`.

use kinhin_config::{Config, Edit, EntryList, Setting, Values};
use kinhin_core::host;
use kinhin_daemon::{Client, Workshop};
use kinhin_domain::RuntimeId;

use super::{reload, unchangeable};
use crate::arguments::RouteCommand;
use crate::failure::{Failure, USAGE};
use crate::output::Output;

/// Changes the config file, and has a daemon that runs use it. Exits with 2 when the change cannot be.
pub(super) async fn run(
    workshop: &Workshop,
    client: &Client,
    command: RouteCommand,
    output: &mut Output,
) -> Result<u8, Failure> {
    let (pattern, added) = match command {
        RouteCommand::Add {
            pattern,
            runtime,
            consent,
        } => (pattern, Some((runtime.unwrap_or_default(), consent))),
        RouteCommand::Remove { pattern } => (pattern, None),
    };
    let pattern = checked(pattern.as_deref().unwrap_or_default())?;
    let before = workshop.config().map_err(unchangeable)?;
    let exists = patterns(&before).any(|known| *known == pattern);
    let (edit, done) = match added {
        Some((name, consent)) => {
            let runtime = runtime(&name, consent)?;
            if exists {
                return Err(wrong(format!(
                    "a route for '{pattern}' already exists — remove it first: kinhin runtimes route remove {pattern}"
                )));
            }
            let runtime = runtime.as_str();
            (
                add(&pattern, runtime, consent),
                format!("✓ routed {pattern} → {runtime}"),
            )
        }
        None if !exists => return Err(wrong(format!("no route for '{pattern}'"))),
        None => {
            let done = format!("✓ removed route {pattern}");
            let list = EntryList::Routes;
            (Edit::Remove { list, name: pattern }, done)
        }
    };
    let edited = workshop.edit_config(edit).await;
    edited.map_err(|why| wrong(why.into_reason()))?;
    // Somebody else can have changed the file meanwhile, also so that it does not load.
    let after = workshop.config().ok();
    let count = match after.iter().flat_map(patterns).count() {
        0 => "  routes: (none — every job uses the default pool)".to_owned(),
        count => format!("  routes: {count}"),
    };
    let note = after.and_then(|after| created(&before, &after));
    for line in note.into_iter().chain([done, count]) {
        output.print(&line);
    }
    match reload(client).await {
        None => {}
        Some(Ok(())) => output.print("  daemon notified — routing reloaded"),
        Some(Err(why)) => output.print(&format!("  warning: daemon did not accept the reload — {why}")),
    }
    Ok(0)
}

fn wrong(text: impl Into<String>) -> Failure {
    Failure::new(text, USAGE)
}

fn patterns(config: &Config) -> impl Iterator<Item = &String> {
    let routes = config.runtimes.iter().flat_map(|runtimes| &runtimes.routes);
    routes.map(|route| &route.pattern)
}

fn checked(pattern: &str) -> Result<String, Failure> {
    let pattern = pattern.trim();
    if pattern.is_empty() {
        let text = "missing pattern — e.g. owner/repo for a whole repo, or owner/repo@Workflow Name for one workflow";
        return Err(wrong(text));
    }
    if pattern.starts_with('@') || pattern.ends_with('@') {
        let text = "workflow routes look like owner/repo@Workflow Name — the '@' cannot be first or last";
        return Err(wrong(text));
    }
    Ok(pattern.to_owned())
}

/// The runtime `name`. Jobs only run on the machine itself for somebody who knows what that means.
fn runtime(name: &str, consent: bool) -> Result<RuntimeId, Failure> {
    let runtime = RuntimeId::from_raw(name).ok_or_else(|| {
        let text = "expected 'tart', 'appleContainer', 'docker', or 'host'";
        wrong(format!("unknown or missing runtime '{name}' — {text}"))
    })?;
    match (runtime, consent) {
        (RuntimeId::Host, false) => {
            let noun = host::OS.noun();
            let risk = format!("host routes run repo code directly on your {noun}, unisolated");
            Err(wrong(format!("{risk}. Review the risk, then re-run with --consent")))
        }
        (RuntimeId::Host, true) | (_, false) => Ok(runtime),
        (_, true) => Err(wrong("--consent applies to host routes only")),
    }
}

fn add(pattern: &str, runtime: &str, consent: bool) -> Edit {
    let mut values: Values = vec![("runtime".to_owned(), Some(Setting::Text(runtime.to_owned())))];
    if consent {
        values.push(("consent".to_owned(), Some(Setting::Flag(true))));
    }
    Edit::Add {
        list: EntryList::Routes,
        name: pattern.to_owned(),
        values,
    }
}

/// The first route also makes the section. Only a Mac can do without one, for its VMs.
fn created(before: &Config, after: &Config) -> Option<String> {
    let made = after.runtimes.as_ref().filter(|_| before.runtimes.is_none())?;
    let default = made.default.as_str();
    Some(format!("note: created the runtimes: section (default: {default})"))
}

#[cfg(test)]
mod tests {
    use kinhin_domain::HostOs;

    use super::*;
    use crate::commands::runtimes::show::tests::config;

    /// `scripts/golden/expected/runtimes.txt`
    #[test]
    fn a_new_section_is_told() {
        let [without, with] =
            ["", "runtimes: {default: tart}"].map(|text| config(HostOs::MacOs, &format!("poll_interval: 60\n{text}")));
        let note = "note: created the runtimes: section (default: tart)";
        assert_eq!(created(&without, &with).as_deref(), Some(note));
        assert_eq!(created(&with, &with), None);
        assert_eq!(created(&without, &without), None);
    }
}
