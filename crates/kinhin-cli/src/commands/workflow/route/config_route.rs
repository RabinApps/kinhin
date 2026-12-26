//! The route in the config that a workflow needs besides its labels. `WorkflowRouteCommand+Routes.swift`.

use kinhin_config::{Config, Edit, EntryList, Route, Setting, Values};
use kinhin_domain::RuntimeId;
use kinhin_features::workflow::LONGEST_NAME;

use super::super::super::live::one_line;
use super::super::super::video::shell_word;
use super::wrong;
use crate::failure::Failure;

/// What happens to the routes.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) enum Change {
    Unchanged,
    /// A route with this pattern is new.
    Added(String),
    /// The one with this pattern leads somewhere else.
    Replaced(String),
}

/// Where the jobs of a workflow are to run.
pub(super) struct Wanted<'a> {
    pub(super) scope: &'a str,
    pub(super) workflow: &'a str,
    pub(super) runtime: RuntimeId,
    /// Where jobs run that no route is about.
    pub(super) default: RuntimeId,
    /// Some of them keep the labels that they have.
    pub(super) has_skipped: bool,
}

impl Wanted<'_> {
    /// What has to happen to the routes of `config`.
    pub(super) fn change(&self, config: &Config) -> Result<Change, Failure> {
        let pattern = format!("{}@{}", self.scope, self.workflow);
        // Where jobs run is decided without a look at the case.
        let is_known = |route: &&Route| route.pattern.to_lowercase() == pattern.to_lowercase();
        if let Some(route) = routes(config).find(is_known) {
            return Ok(if route.runtime == self.runtime {
                Change::Unchanged
            } else {
                Change::Replaced(route.pattern.clone())
            });
        }
        if !self.needs_route(config) {
            return Ok(Change::Unchanged);
        }
        if !self.scope.contains('/') {
            let (runtime, scope) = (self.runtime.as_str(), self.scope);
            let route = shell_word(&one_line(&format!("<owner/repo>@{}", self.workflow)));
            return Err(wrong(format!(
                "routing to {runtime} needs a config route, but scope '{scope}' is org-wide — add one for this workflow's \
                 repo first: kinhin runtimes route add {route} {runtime}, then re-run"
            )));
        }
        if self.workflow.chars().count() >= LONGEST_NAME {
            let text =
                format!("the name of the workflow is too long for a route: it has to have less than {LONGEST_NAME}");
            return Err(wrong(format!("{text} characters")));
        }
        Ok(Change::Added(pattern))
    }

    /// Whether the labels alone do not lead every job to the runtime. A route for the workflow counts before one for the
    /// repository, that before a label, and the default comes last.
    fn needs_route(&self, config: &Config) -> bool {
        let is_whole = |route: &&Route| route.pattern.eq_ignore_ascii_case(self.scope);
        if let Some(route) = routes(config).find(is_whole) {
            return route.runtime != self.runtime;
        }
        match self.runtime {
            // Its runners are only there with a route.
            RuntimeId::Host => true,
            runtime if runtime == self.default => false,
            // No label leads there.
            RuntimeId::Tart => true,
            RuntimeId::AppleContainer | RuntimeId::Docker | RuntimeId::HyperV => self.has_skipped,
        }
    }

    /// How `config` gets there.
    pub(super) fn edits(&self, change: &Change, config: Option<&Config>) -> Option<Vec<Edit>> {
        let list = EntryList::Routes;
        let runtime = Setting::Text(self.runtime.as_str().to_owned());
        let consent = (self.runtime == RuntimeId::Host).then_some(Setting::Flag(true));
        let mut values: Values = vec![("runtime".to_owned(), Some(runtime))];
        match change {
            Change::Unchanged => None,
            Change::Added(pattern) => {
                values.extend(consent.map(|consent| ("consent".to_owned(), Some(consent))));
                let name = pattern.clone();
                let route = Edit::Add { list, name, values };
                // With the section other jobs would go to the usual runtime of the system.
                let is_new = config.is_some_and(|config| config.runtimes.is_none());
                let default = Setting::Text(self.default.as_str().to_owned());
                let default = is_new.then(|| Edit::Set(vec![("runtimes.default".to_owned(), Some(default))]));
                Some(default.into_iter().chain([route]).collect())
            }
            Change::Replaced(pattern) => {
                // What somebody wrote about the other runtime does not hold for this one.
                values.extend([("consent".to_owned(), consent), ("isolation".to_owned(), None)]);
                Some(vec![Edit::Update {
                    list,
                    name: pattern.clone(),
                    new_name: None,
                    values,
                }])
            }
        }
    }
}

fn routes(config: &Config) -> impl Iterator<Item = &Route> {
    config.runtimes.iter().flat_map(|runtimes| &runtimes.routes)
}

#[cfg(test)]
mod tests {
    use kinhin_domain::HostOs;
    use kinhin_domain::RuntimeId::{AppleContainer, Docker, Host, Tart};

    use super::*;
    use crate::commands::runtimes::show::tests::config;

    const POOLS: &str = "docker: {image: a}\ncontainer: {image: a, cpus: 1, memory_gb: 2}\n";

    fn wanted(runtime: RuntimeId, has_skipped: bool) -> Wanted<'static> {
        Wanted {
            scope: "acme/api",
            workflow: "CI",
            runtime,
            default: Docker,
            has_skipped,
        }
    }

    /// `testRouteToTartOffDefaultWritesWorkflowRoute`, `testConflictingRepoRouteIsOverriddenByWorkflowRoute` and
    /// `testHostRouteRequiresAndCarriesConsent`
    #[test]
    fn a_route_is_only_written_where_labels_do_not_lead() {
        let added = || Change::Added("acme/api@CI".to_owned());
        for (routes, runtime, has_skipped, expected) in [
            ("", Docker, true, Change::Unchanged),
            ("", AppleContainer, false, Change::Unchanged),
            ("", AppleContainer, true, added()),
            ("", Tart, false, added()),
            ("", Host, false, added()),
            ("{pattern: other/api, runtime: tart}", Docker, false, Change::Unchanged),
            // One for the whole repository counts before a label and before the default.
            ("{pattern: Acme/API, runtime: tart}", Docker, false, added()),
            ("{pattern: acme/api, runtime: tart}", Tart, true, Change::Unchanged),
            ("{pattern: acme/api@ci, runtime: tart}", Tart, true, Change::Unchanged),
            (
                "{pattern: acme/api@ci, runtime: tart}",
                Docker,
                false,
                Change::Replaced("acme/api@ci".to_owned()),
            ),
        ] {
            let text = format!("{POOLS}runtimes: {{default: docker, routes: [{routes}]}}\n");
            let change = wanted(runtime, has_skipped).change(&config(HostOs::MacOs, &text));
            assert_eq!(change, Ok(expected), "{routes} {runtime:?}");
        }
    }

    /// The fleet of a Mac without the section has one runtime, and its other jobs stay on it.
    #[test]
    fn a_new_section_keeps_the_default() {
        let config = config(HostOs::MacOs, "docker: {image: a}\n");
        let wanted = wanted(Host, false);
        let change = wanted.change(&config).unwrap();
        let edits = wanted.edits(&change, Some(&config)).unwrap();
        let default = Some(Setting::Text("docker".to_owned()));
        assert_eq!(edits[0], Edit::Set(vec![("runtimes.default".to_owned(), default)]));
        assert_eq!(edits.len(), 2);
        assert_eq!(wanted.edits(&change, None).unwrap()[..], edits[1..]);
        assert_eq!(wanted.edits(&Change::Unchanged, None), None);
    }

    #[test]
    fn a_name_that_was_cut_is_no_route() {
        let name = "x".repeat(LONGEST_NAME);
        let wanted = Wanted {
            workflow: &name,
            ..wanted(Host, false)
        };
        let refused = wanted.change(&config(HostOs::MacOs, POOLS)).unwrap_err();
        let text = "the name of the workflow is too long for a route: it has to have less than 200 characters";
        assert_eq!(refused.message, text);
    }
}
