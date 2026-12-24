//! What every [`Runtime`] has to do, whatever is behind it.
//!
//! A real runtime's tests call these with the runtime itself, so a fake that passes them stands for the real one:
//! [`check_lifecycle`] with a working tool, and [`check_unreachable`] with one that cannot be asked.

use std::collections::BTreeMap;
use std::slice::from_ref;
use std::sync::{Mutex, PoisonError};
use std::time::Duration;

use kinhin_domain::{InstanceId, InstanceState, RepoRoute, Runtime, RuntimeError, Secret, ShellResult};
use tokio_util::sync::CancellationToken;

/// Prints [`OUTPUT`] and exits with 0.
pub const OUTPUT_SCRIPT: &str = "printf kinhin-conformance";
/// What [`OUTPUT_SCRIPT`] prints.
pub const OUTPUT: &str = "kinhin-conformance";
/// Exits with 3.
pub const EXIT_SCRIPT: &str = "exit 3";

/// How long one of the suite's own scripts may take.
const SCRIPT_TIMEOUT: Duration = Duration::from_mins(1);

/// A rule a runtime broke.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
#[error("{rule}: {found}")]
pub struct Violation {
    /// The rule.
    pub rule: &'static str,
    /// What happened instead.
    pub found: String,
}

/// What the suite works with.
pub struct Subject<'a> {
    /// The runtime.
    pub runtime: &'a dyn Runtime,
    /// A route it can provision.
    pub route: &'a RepoRoute,
    /// Two different ids that no instance has.
    pub ids: [&'a InstanceId; 2],
}

/// Takes two instances through their lives: made, found, made again, used, removed, removed again. Whatever it made is
/// removed, also when it stops at a violation.
///
/// # Errors
/// The first [`Violation`].
pub async fn check_lifecycle(subject: &Subject<'_>) -> Result<(), Violation> {
    let result = lifecycle(subject).await;
    if result.is_err() {
        for id in subject.ids {
            // Best effort: the violation is the news.
            let _ = subject.runtime.teardown(id).await;
        }
    }
    result
}

async fn lifecycle(subject: &Subject<'_>) -> Result<(), Violation> {
    let Subject {
        runtime,
        route,
        ids: [first, second],
    } = *subject;
    let ready_within = route.boot_timeout;
    let cancel = CancellationToken::new();

    expect_state(runtime, first, InstanceState::Gone, "an instance nobody made is gone").await?;

    done(
        "a new instance can be made",
        runtime.provision(first, route, &cancel).await,
    )?;
    let ip = done(
        "a new instance becomes ready",
        runtime.await_ready(first, ready_within, &cancel).await,
    )?;
    expect_state(runtime, first, InstanceState::Running, "a new instance runs").await?;

    let result = run(runtime, first, ip.as_deref(), OUTPUT_SCRIPT).await?;
    let expected = ShellResult {
        stdout: OUTPUT.to_owned(),
        ..ShellResult::default()
    };
    ensure("a script's output comes back", result == expected, &result)?;
    let result = run(runtime, first, ip.as_deref(), EXIT_SCRIPT).await?;
    ensure(
        "a failing script is a result with its exit code",
        result.exit_code == 3,
        &result,
    )?;
    check_stream(runtime, first, ip.as_deref()).await?;
    check_cancelled(runtime, first, ip.as_deref()).await?;

    done(
        "an instance that exists can be provisioned",
        runtime.provision(first, route, &cancel).await,
    )?;
    expect_state(
        runtime,
        first,
        InstanceState::Running,
        "provisioning again leaves one running instance",
    )
    .await?;

    done(
        "a second instance can be made",
        runtime.provision(second, route, &cancel).await,
    )?;
    done(
        "a second instance becomes ready",
        runtime.await_ready(second, ready_within, &cancel).await,
    )?;
    done("an instance can be removed", runtime.teardown(first).await)?;
    expect_state(runtime, first, InstanceState::Gone, "a removed instance is gone").await?;
    expect_state(
        runtime,
        second,
        InstanceState::Running,
        "removing one instance leaves the others",
    )
    .await?;
    done(
        "removing an instance that is gone succeeds",
        runtime.teardown(first).await,
    )?;
    done("the last instance can be removed", runtime.teardown(second).await)?;
    expect_state(runtime, second, InstanceState::Gone, "the last instance is gone").await
}

/// Checks a runtime whose tool cannot be asked (missing, or its daemon is down): it says so, and never answers "gone" or
/// "removed".
///
/// # Errors
/// The first [`Violation`].
pub async fn check_unreachable(subject: &Subject<'_>) -> Result<(), Violation> {
    let Subject {
        runtime,
        route,
        ids: [id, _],
    } = *subject;
    let health = runtime.health().await;
    ensure("an unreachable runtime is not ready", !health.is_ready(), &health)?;
    refused(
        "a listing that failed is an error",
        &runtime.existing_instance_ids().await,
    )?;
    refused("a state that cannot be read is an error", &runtime.state(id).await)?;
    refused(
        "states that cannot be read are an error",
        &runtime.states(from_ref(id)).await,
    )?;
    refused(
        "an instance that cannot be made is an error",
        &runtime.provision(id, route, &CancellationToken::new()).await,
    )?;
    refused("a removal that cannot be done is an error", &runtime.teardown(id).await)
}

/// The three ways to ask about an instance have to agree.
async fn expect_state(
    runtime: &dyn Runtime,
    id: &InstanceId,
    expected: InstanceState,
    rule: &'static str,
) -> Result<(), Violation> {
    let state = done(rule, runtime.state(id).await)?;
    let states = done(rule, runtime.states(from_ref(id)).await)?;
    let listed = done(rule, runtime.existing_instance_ids().await)?
        .iter()
        .filter(|listed| *listed == id)
        .count();
    let answers = (state, &states, listed);
    let agreed = (
        expected,
        &BTreeMap::from([(id.clone(), expected)]),
        usize::from(expected != InstanceState::Gone),
    );
    ensure(rule, answers == agreed, &answers)
}

async fn run(runtime: &dyn Runtime, id: &InstanceId, ip: Option<&str>, script: &str) -> Result<ShellResult, Violation> {
    let script = Secret::new(script.to_owned());
    done(
        "a script runs in an instance",
        runtime
            .exec_registration(id, ip, script, SCRIPT_TIMEOUT, &CancellationToken::new())
            .await,
    )
}

async fn check_cancelled(runtime: &dyn Runtime, id: &InstanceId, ip: Option<&str>) -> Result<(), Violation> {
    let cancel = CancellationToken::new();
    cancel.cancel();
    let script = Secret::new(OUTPUT_SCRIPT.to_owned());
    let result = runtime.exec_registration(id, ip, script, SCRIPT_TIMEOUT, &cancel).await;
    let found = match result {
        Err(RuntimeError::Cancelled) => return Ok(()),
        Err(error) => error.to_string(),
        Ok(result) => format!("{result:?}"),
    };
    Err(Violation {
        rule: "a cancelled script is reported as cancelled",
        found,
    })
}

/// Live output is optional, but where there is some it is the script's.
async fn check_stream(runtime: &dyn Runtime, id: &InstanceId, ip: Option<&str>) -> Result<(), Violation> {
    let received = Mutex::new(String::new());
    let sink = |chunk: &str| received.lock().unwrap_or_else(PoisonError::into_inner).push_str(chunk);
    let result = runtime
        .stream_exec(id, ip, OUTPUT_SCRIPT, SCRIPT_TIMEOUT, &CancellationToken::new(), &sink)
        .await;
    if matches!(result, Err(RuntimeError::StreamUnsupported)) {
        return Ok(());
    }
    done("a script's output can be followed", result)?;
    let received = received.into_inner().unwrap_or_else(PoisonError::into_inner);
    ensure("the followed output is complete", received == OUTPUT, &received)
}

fn ensure(rule: &'static str, holds: bool, found: &impl std::fmt::Debug) -> Result<(), Violation> {
    if holds {
        Ok(())
    } else {
        Err(Violation {
            rule,
            found: format!("{found:?}"),
        })
    }
}

fn done<T>(rule: &'static str, result: Result<T, RuntimeError>) -> Result<T, Violation> {
    result.map_err(|error| Violation {
        rule,
        found: error.to_string(),
    })
}

fn refused<T: std::fmt::Debug>(rule: &'static str, result: &Result<T, RuntimeError>) -> Result<(), Violation> {
    ensure(rule, result.is_err(), result)
}
