//! Which jobs run, and in what order. The first half of `LocalWorkflowRunner.swift`.

use std::collections::{BTreeMap, BTreeSet};

use super::{WorkflowDocument, WorkflowError, WorkflowJob};

/// The shells that a step can have, each also with `-e`, which it gets anyway.
const SHELLS: [&str; 6] = ["bash", "sh", "zsh", "bash -e", "sh -e", "zsh -e"];
const USUAL_SHELL: &str = "bash";

impl WorkflowDocument {
    /// The jobs to run, in order: all of them after those that they need, or only the one that was `asked` for, without what
    /// that needs.
    ///
    /// # Errors
    ///
    /// When there is no such order or no such job, or when a step has a shell that is not supported. Nothing has run then.
    pub fn plan(&self, asked: Option<&str>) -> Result<Vec<&WorkflowJob>, WorkflowError> {
        let planned = match asked {
            Some(id) => vec![self.job(id)?],
            None => self.in_order()?,
        };
        for job in planned.iter().filter(|job| job.gap.is_none()) {
            for step in job.steps.iter().filter(|step| step.run.is_some()) {
                let shell = self.shell(job, step.shell.as_deref());
                if !SHELLS.contains(&shell) {
                    return Err(WorkflowError::UnsupportedShell(shell.to_owned()));
                }
            }
        }
        Ok(planned)
    }

    /// The shell of a step in `job` that asks for `own`.
    pub(super) fn shell<'a>(&'a self, job: &'a WorkflowJob, own: Option<&'a str>) -> &'a str {
        let usual = job.defaults.shell.as_deref().or(self.defaults.shell.as_deref());
        own.or(usual).unwrap_or(USUAL_SHELL)
    }

    fn job(&self, id: &str) -> Result<&WorkflowJob, WorkflowError> {
        let found = self.jobs.iter().find(|job| job.id == id);
        found.ok_or_else(|| {
            let ids = self.jobs.iter().map(|job| job.id.clone()).collect();
            WorkflowError::UnknownJob(id.to_owned(), ids)
        })
    }

    fn in_order(&self) -> Result<Vec<&WorkflowJob>, WorkflowError> {
        let mut order = Order {
            jobs: self.jobs.iter().map(|job| (job.id.as_str(), job)).collect(),
            done: BTreeSet::new(),
            chain: Vec::new(),
            ordered: Vec::new(),
        };
        for job in &self.jobs {
            order.visit(&job.id)?;
        }
        Ok(order.ordered)
    }
}

struct Order<'a> {
    jobs: BTreeMap<&'a str, &'a WorkflowJob>,
    done: BTreeSet<&'a str>,
    /// The jobs that wait for the one that is looked at, the outermost first.
    chain: Vec<&'a str>,
    ordered: Vec<&'a WorkflowJob>,
}

impl<'a> Order<'a> {
    /// Goes as deep as there are jobs, whose number is bounded.
    fn visit(&mut self, id: &'a str) -> Result<(), WorkflowError> {
        if self.done.contains(id) {
            return Ok(());
        }
        if self.chain.contains(&id) {
            let chain = self.chain.iter().copied().chain([id]);
            return Err(WorkflowError::CyclicNeeds(chain.map(str::to_owned).collect()));
        }
        let Some(job) = self.jobs.get(id).copied() else {
            let ids = self.jobs.keys().map(|id| (*id).to_owned()).collect();
            return Err(WorkflowError::UnknownJob(id.to_owned(), ids));
        };
        self.chain.push(id);
        for need in &job.needs {
            self.visit(need)?;
        }
        self.chain.pop();
        self.done.insert(id);
        self.ordered.push(job);
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use std::fmt::Write;
    use std::path::Path;

    use super::*;

    fn plan(text: &str, asked: Option<&str>) -> Result<Vec<String>, String> {
        let document = WorkflowDocument::parse(text.as_bytes(), Path::new("ci.yml")).unwrap();
        let planned = document.plan(asked).map_err(|error| error.to_string())?;
        Ok(planned.iter().map(|job| job.id.clone()).collect())
    }

    const THREE: &str = "jobs: {c: {needs: [a, b]}, b: {needs: a}, a: {steps: []}}";

    /// `LocalWorkflowRunnerTests.testRunsJobsInNeedsOrderWithOneShellCallPerStep` and `testSelectedJobDoesNotRunItsNeeds`
    #[test]
    fn a_job_comes_after_what_it_needs() {
        assert_eq!(plan(THREE, None).unwrap(), ["a", "b", "c"]);
        assert_eq!(plan(THREE, Some("c")).unwrap(), ["c"]);
    }

    /// `LocalWorkflowRunnerTests.testDetectsDependencyCycles`
    #[test]
    fn what_has_no_order_is_refused() {
        for (text, asked, why) in [
            (THREE, Some("x"), "no job named or keyed 'x'; jobs: c, b, a"),
            (
                "jobs: {b: {needs: x}, a: {}}",
                None,
                "no job named or keyed 'x'; jobs: a, b",
            ),
            (
                "jobs: {a: {needs: b}, b: {needs: a}}",
                None,
                "circular or invalid `needs:` dependency: a → b → a",
            ),
        ] {
            assert_eq!(plan(text, asked).unwrap_err(), why);
        }
    }

    #[test]
    fn a_long_chain_has_an_order_too() {
        let mut text = "jobs:\n  j0: {steps: []}\n".to_owned();
        for number in 1..500 {
            writeln!(text, "  j{number}: {{needs: j{}}}", number - 1).unwrap();
        }
        let mut lines: Vec<_> = text.lines().collect();
        lines[1..].reverse();
        let planned = plan(&lines.join("\n"), None).unwrap();
        assert_eq!((planned.len(), planned[499].as_str()), (500, "j499"));
    }

    #[test]
    fn a_shell_that_nobody_knows_is_refused_before_anything_runs() {
        let refused = Err("unsupported shell 'pwsh'; only bash, sh and zsh are supported".to_owned());
        let alone = Ok(vec!["a".to_owned()]);
        for (text, expected) in [
            ("jobs: {a: {steps: [{run: x, shell: pwsh}]}}", &refused),
            (
                "defaults: {run: {shell: pwsh}}\njobs: {a: {steps: [{run: x}]}}",
                &refused,
            ),
            (
                "defaults: {run: {shell: pwsh}}\njobs: {a: {defaults: {run: {shell: sh -e}}, steps: [{run: x}]}}",
                &alone,
            ),
            ("jobs: {a: {steps: [{uses: x, shell: pwsh}, {run: x}]}}", &alone),
            (
                "jobs: {a: {runs-on: windows-latest, steps: [{run: x, shell: pwsh}]}}",
                &alone,
            ),
        ] {
            assert_eq!(&plan(text, None), expected);
        }
    }
}
