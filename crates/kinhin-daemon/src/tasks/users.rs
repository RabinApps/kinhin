//! The separate users of a Mac that `isolation: strict` tasks run as, for the daemon and the doctor.

use kinhin_domain::HostOs;
#[cfg(unix)]
use kinhin_features::tasks::TaskProblem;
use kinhin_schema::rpc::IsolationUsers;

use crate::Workshop;

#[cfg(unix)]
mod mac {
    use std::sync::Arc;

    use kinhin_core::tree::SystemTree;
    use kinhin_features::sandbox::{RootHost, SandboxUsers, UsersMachine, UsersStatus};
    use kinhin_features::tasks::{Executor, SandboxUserExecutor};
    use kinhin_schema::rpc::{IsolationUser, IsolationUsers};

    use crate::Workshop;
    use crate::tasks::sandbox;

    pub(super) fn users(workshop: &Workshop) -> SandboxUsers {
        let sandbox = sandbox(workshop);
        SandboxUsers {
            machine: UsersMachine {
                root: RootHost {
                    tree: Arc::new(SystemTree),
                    effective_user: workshop.os.effective_user(),
                },
                commands: Arc::clone(&sandbox.commands),
                redactor: Arc::clone(&sandbox.redactor),
                kinhin: sandbox.mac.kinhin.clone(),
            },
            sandbox,
        }
    }

    pub(in crate::tasks) fn user_executor(workshop: &Workshop) -> Arc<dyn Executor> {
        Arc::new(SandboxUserExecutor(users(workshop)))
    }

    pub(super) fn reply(status: UsersStatus) -> IsolationUsers {
        IsolationUsers {
            ok: status.is_ok(),
            fix: status.fix.map(str::to_owned),
            installed: status.is_installed,
            per_task_users: status.makes_users,
            problems: status.problems,
            tool_problems: status.tool_problems,
            users: status
                .users
                .into_iter()
                .map(|user| IsolationUser {
                    busy: user.is_busy,
                    name: user.name,
                    uid: user.id.into(),
                })
                .collect(),
        }
    }
}

#[cfg(unix)]
pub(super) use mac::user_executor;

/// No task gets here on Windows: see [`placement`](kinhin_features::tasks::placement).
#[cfg(not(unix))]
pub(super) fn user_executor(workshop: &Workshop) -> std::sync::Arc<dyn kinhin_features::tasks::Executor> {
    std::sync::Arc::new(kinhin_features::tasks::SandboxExecutor(super::sandbox(workshop)))
}

impl Workshop {
    /// Whether tasks can run as sandbox users on a machine with `os`. `None` when it has none. With `asks_root` it also
    /// tries `sudo`.
    #[cfg_attr(not(unix), allow(clippy::unused_async, reason = "the one for a Mac has to wait"))]
    pub async fn users_status(&self, os: HostOs, asks_root: bool) -> Option<IsolationUsers> {
        #[cfg(unix)]
        if os == HostOs::MacOs {
            return Some(mac::reply(mac::users(self).status(asks_root).await));
        }
        let _ = (os, asks_root);
        None
    }

    /// Why a task cannot run as a sandbox user on a machine with `os`, if it cannot.
    #[cfg_attr(not(unix), allow(clippy::unused_async, reason = "the one for a Mac has to wait"))]
    pub async fn users_problem(&self, os: HostOs) -> Option<String> {
        #[cfg(unix)]
        if os == HostOs::MacOs {
            let problem = mac::users(self).problem().await;
            return problem.map(|problem| TaskProblem::Sandbox { problem }.describe());
        }
        let _ = os;
        None
    }
}

#[cfg(all(test, unix))]
mod tests {
    use kinhin_features::sandbox::{PoolUser, UsersStatus};

    use super::*;

    #[test]
    fn what_was_found_is_told_as_it_is() {
        let status = UsersStatus {
            is_installed: true,
            users: vec![PoolUser {
                name: "_kinhinsb1".to_owned(),
                id: 451,
                is_busy: true,
            }],
            makes_users: Some(true),
            fix: Some("fix it"),
            ..UsersStatus::default()
        };
        let reply = mac::reply(status);
        assert!(reply.ok && reply.installed && reply.per_task_users == Some(true));
        assert_eq!(reply.fix.as_deref(), Some("fix it"));
        assert_eq!(
            (reply.users[0].name.as_str(), reply.users[0].uid, reply.users[0].busy),
            ("_kinhinsb1", 451, true)
        );
    }
}
