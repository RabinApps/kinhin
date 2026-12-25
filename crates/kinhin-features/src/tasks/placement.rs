//! Which executor runs a task. `DefaultTaskExecutor` and `TaskRunMode.swift`.

use std::sync::Arc;

use async_trait::async_trait;
use kinhin_config::{Task, TaskIsolation, TaskRuntime};
use kinhin_domain::HostOs;
use tokio_util::sync::CancellationToken;

use super::{Attempt, Execution, Executor, SandboxProblem, StartError, TaskProblem};

/// Where a task runs.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Placement {
    /// On this machine, as the user of kinhin: `isolation: none`.
    Host,
    /// On this machine, in the sandbox.
    Sandbox,
    /// On this Mac, in the sandbox and as a user that is made for the run: `isolation: strict`.
    SandboxUser,
    /// In a container of its own.
    Docker,
}

impl Placement {
    /// In the words of the docs and the command, on a host with `os`. `TaskDefinition.runsIn`
    #[must_use]
    pub fn describe(self, os: HostOs) -> String {
        match self {
            Self::Host => format!("this {}, unisolated", os.noun()),
            Self::Sandbox => "sandbox".to_owned(),
            Self::SandboxUser => "sandbox user".to_owned(),
            Self::Docker => "Docker container".to_owned(),
        }
    }
}

/// Where `task` runs on a host with `os`.
///
/// # Errors
///
/// When nothing here gives the isolation that the task asks for. It is not run then, rather than with less.
pub fn placement(task: &Task, os: HostOs) -> Result<Placement, StartError> {
    let is_strict = task.isolation == TaskIsolation::Strict;
    let missing = |what: &str| {
        let text = format!("{what} not supported by this version of kinhin yet, so the task was not run");
        Err(StartError::NotPossible(text))
    };
    let unavailable = || {
        Err(StartError::Refused(TaskProblem::IsolationUnavailable {
            isolation: task.isolation.as_str().to_owned(),
            is_mac_os_host: os == HostOs::MacOs,
        }))
    };
    if task.isolation == TaskIsolation::None {
        return Ok(Placement::Host);
    }
    if task.is_sandboxed() {
        return match os {
            HostOs::Linux if is_strict => Err(StartError::Refused(TaskProblem::Sandbox {
                problem: SandboxProblem::UsersNeedMac {},
            })),
            HostOs::MacOs if is_strict => Ok(Placement::SandboxUser),
            HostOs::Linux | HostOs::MacOs => Ok(Placement::Sandbox),
            HostOs::Windows => missing("the sandbox (runtime: sandboxed) is"),
        };
    }
    match (task.runtime, os) {
        // Only on Linux are the containers of one host as far apart as `strict` wants. Elsewhere they share a VM.
        (Some(TaskRuntime::Docker), HostOs::MacOs) if is_strict => unavailable(),
        (Some(TaskRuntime::Docker), HostOs::Windows) if is_strict => {
            missing("isolation: strict with runtime: docker on Windows is")
        }
        (Some(TaskRuntime::Docker), _) => Ok(Placement::Docker),
        (_, HostOs::Linux) => unavailable(),
        (Some(TaskRuntime::Container), _) => missing("Apple containers (runtime: container) are"),
        (_, _) => missing("Tart VMs (runtime: tart) are"),
    }
}

/// Sends each task to its executor.
pub struct PlacedExecutor {
    /// The system of this host.
    pub os: HostOs,
    /// For [`Placement::Host`].
    pub host: Arc<dyn Executor>,
    /// For [`Placement::Sandbox`].
    pub sandbox: Arc<dyn Executor>,
    /// For [`Placement::SandboxUser`], which only a Mac has.
    pub sandbox_user: Arc<dyn Executor>,
    /// For [`Placement::Docker`].
    pub docker: Arc<dyn Executor>,
}

#[async_trait]
impl Executor for PlacedExecutor {
    async fn start(&self, attempt: Attempt, cancel: &CancellationToken) -> Result<Box<dyn Execution>, StartError> {
        match placement(&attempt.task, self.os)? {
            Placement::Host => self.host.start(attempt, cancel).await,
            Placement::Sandbox => self.sandbox.start(attempt, cancel).await,
            Placement::SandboxUser => self.sandbox_user.start(attempt, cancel).await,
            Placement::Docker => self.docker.start(attempt, cancel).await,
        }
    }

    async fn sweep(&self) {
        self.host.sweep().await;
        self.sandbox.sweep().await;
        self.sandbox_user.sweep().await;
        self.docker.sweep().await;
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::tasks::samples::{FakeExecutor, task};

    fn asks(isolation: TaskIsolation, runtime: Option<TaskRuntime>) -> Task {
        Task {
            isolation,
            runtime,
            ..task("t")
        }
    }

    /// Where it runs on macOS, Linux and Windows, or a part of the refusal.
    fn places(isolation: TaskIsolation, runtime: Option<TaskRuntime>) -> [String; 3] {
        [HostOs::MacOs, HostOs::Linux, HostOs::Windows].map(|os| match placement(&asks(isolation, runtime), os) {
            Ok(place) => format!("{place:?}"),
            Err(StartError::Refused(problem)) => problem.describe(),
            Err(error) => error.to_string(),
        })
    }

    #[test]
    fn each_task_runs_where_it_is_isolated_enough_or_not_at_all() {
        let (none, shared, strict) = (TaskIsolation::None, TaskIsolation::Shared, TaskIsolation::Strict);
        let strict_docker = "isolation 'strict'";
        let sandbox = "the sandbox (runtime: sandboxed) is not";
        let on_linux = "this Linux host has no Tart VMs";
        for (isolation, runtime, expected) in [
            (none, None, ["Host"; 3]),
            (shared, None, ["Sandbox", "Sandbox", sandbox]),
            (shared, Some(TaskRuntime::Sandboxed), ["Sandbox", "Sandbox", sandbox]),
            (strict, Some(TaskRuntime::Sandboxed), ["SandboxUser", "", sandbox]),
            (shared, Some(TaskRuntime::Docker), ["Docker"; 3]),
            (
                strict,
                Some(TaskRuntime::Docker),
                [strict_docker, "Docker", "isolation: strict with"],
            ),
            (strict, None, ["Tart VMs", on_linux, "Tart VMs"]),
            (strict, Some(TaskRuntime::Tart), ["Tart VMs", on_linux, "Tart VMs"]),
            (
                shared,
                Some(TaskRuntime::Container),
                ["Apple containers", on_linux, "Apple containers"],
            ),
        ] {
            let places = places(isolation, runtime);
            for (place, expected) in places.iter().zip(expected) {
                assert!(place.contains(expected), "{place}");
            }
        }
    }

    #[test]
    fn a_place_has_a_name() {
        let names = [
            Placement::Host,
            Placement::Sandbox,
            Placement::SandboxUser,
            Placement::Docker,
        ];
        let names = names.map(|place| place.describe(HostOs::Linux));
        assert_eq!(
            names,
            [
                "this Linux host, unisolated",
                "sandbox",
                "sandbox user",
                "Docker container"
            ]
        );
    }

    #[test]
    fn the_sandbox_user_needs_a_mac() {
        let refused = placement(
            &asks(TaskIsolation::Strict, Some(TaskRuntime::Sandboxed)),
            HostOs::Linux,
        );
        let problem = SandboxProblem::UsersNeedMac {};
        assert_eq!(refused, Err(StartError::Refused(TaskProblem::Sandbox { problem })));
    }

    #[tokio::test]
    async fn a_task_reaches_only_its_own_executor() {
        let fakes = [(); 4].map(|()| FakeExecutor::new([]));
        let [host, sandbox, sandbox_user, docker] = fakes.clone();
        let mut executor = PlacedExecutor {
            os: HostOs::Linux,
            host,
            sandbox,
            sandbox_user,
            docker,
        };
        for (os, task, expected) in [
            (HostOs::Linux, asks(TaskIsolation::None, None), Some([1, 0, 0, 0])),
            (
                HostOs::Linux,
                asks(TaskIsolation::Strict, Some(TaskRuntime::Docker)),
                Some([1, 0, 0, 1]),
            ),
            (HostOs::Linux, asks(TaskIsolation::Shared, None), Some([1, 1, 0, 1])),
            (
                HostOs::MacOs,
                asks(TaskIsolation::Strict, Some(TaskRuntime::Sandboxed)),
                Some([1, 1, 1, 1]),
            ),
            (
                HostOs::Linux,
                asks(TaskIsolation::Shared, Some(TaskRuntime::Tart)),
                None,
            ),
        ] {
            executor.os = os;
            let attempt = Attempt {
                task,
                run: "1".to_owned(),
                number: 1,
                environment: std::collections::BTreeMap::new(),
                secrets: std::collections::BTreeMap::new(),
                notes: tokio::sync::mpsc::unbounded_channel().0,
            };
            let is_started = executor.start(attempt, &CancellationToken::new()).await.is_ok();
            assert_eq!(is_started, expected.is_some());
            let counts = fakes.each_ref().map(|executor| executor.attempts.lock().unwrap().len());
            assert_eq!(counts, expected.unwrap_or([1; 4]));
        }
        executor.sweep().await;
        assert_eq!(fakes.map(|executor| *executor.sweeps.lock().unwrap()), [1; 4]);
    }
}
