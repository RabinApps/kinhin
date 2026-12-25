//! A VM that ends while it starts, and one that only seems to. The time is that of the test, so nobody waits for real.

use std::time::Duration;

use kinhin_domain::{InstanceState, IsolationMode, RepoRoute, Runtime, RuntimeError};
use kinhin_runtimes::Error;
use tokio::time::{Instant, sleep};
use tokio_util::sync::CancellationToken;

use super::{Mac, Run, provision, ready};
use crate::fake::{Answer, failure};
use crate::{id, provider, route};

const VM: &str = "kinhin-a";

fn shared() -> RepoRoute {
    route(IsolationMode::Shared)
}

/// A VM that has no address yet.
fn booting() -> Mac {
    let mac = Mac::new();
    mac.tool().always("ip --wait", failure("no IP"));
    mac
}

#[tokio::test(start_paused = true)]
async fn a_third_macos_vm_fails_at_once_and_says_what_the_limit_is() {
    let mac = booting();
    mac.plan([Run::Ends(false, "Error: The number of VMs exceeds the system limit")]);
    let (runtime, begin) = (mac.runtime(), Instant::now());
    provision(&runtime, VM, &shared()).await.unwrap();
    let error = ready(&runtime, VM).await.unwrap_err();
    assert_eq!(
        error.to_string(),
        "tart run kinhin-a failed: exit status: 1: Error: The number of VMs exceeds the system limit (macOS runs two \
         macOS VMs at a time at most, and those that kinhin did not start count too)"
    );
    assert!(begin.elapsed() < Duration::from_secs(5));
}

#[tokio::test(start_paused = true)]
async fn a_vm_that_dies_before_it_answers_fails_within_seconds() {
    // Whether it has no address yet, or its guest agent does not answer.
    for step in ["ip --wait", "ssh-keygen -A"] {
        for is_noted in [false, true] {
            let mac = Mac::new();
            mac.tool().always(step, failure("not yet"));
            let runtime = mac.runtime();
            provision(&runtime, VM, &shared()).await.unwrap();
            let end = async {
                sleep(Duration::from_secs(20)).await;
                mac.crash(VM, "Guest panicked\n");
                if is_noted {
                    // The fleet looks at its VMs all the time, and hears of the end first.
                    assert_eq!(runtime.state(&id(VM)).await.unwrap(), InstanceState::Stopped);
                }
                Instant::now()
            };
            let (result, died) = tokio::join!(ready(&runtime, VM), end);
            assert!(died.elapsed() < Duration::from_secs(5), "{step}");
            let error = result.unwrap_err().to_string();
            assert_eq!(
                error, "tart run kinhin-a failed: exit status: 1: Guest panicked",
                "{step}"
            );
            let noted = "kinhin-a: tart run ended: exit status: 1: Guest panicked";
            let count = mac.bench.logged().iter().filter(|line| *line == noted).count();
            assert_eq!(count, 1, "{step}");
        }
    }
}

#[tokio::test(start_paused = true)]
async fn the_command_that_asks_is_ended_with_the_vm() {
    let mac = Mac::new();
    mac.tool().next("ip --wait", [Answer::Hangs]);
    let runtime = mac.runtime();
    provision(&runtime, VM, &shared()).await.unwrap();
    mac.crash(VM, "");
    let error = ready(&runtime, VM).await.unwrap_err();
    assert_eq!(error.to_string(), "tart run kinhin-a failed: exit status: 1");
}

// The last kinhin was killed between its `tart run` and the moment in which Tart says that the VM runs. So the new one starts
// it too, and only that second `tart run` ends.
#[tokio::test(start_paused = true)]
async fn a_vm_that_another_tart_run_carries_is_not_given_up() {
    let mac = Mac::new();
    let not_yet = (0..12).map(|_| Answer::Result(failure("no IP")));
    mac.tool().next("ip --wait", not_yet);
    mac.plan([Run::Ends(false, "VM is already running!")]);
    let runtime = mac.runtime();
    provision(&runtime, VM, &shared()).await.unwrap();
    mac.tool().put_container(VM, true);
    assert_eq!(ready(&runtime, VM).await.unwrap().as_deref(), Some("192.168.64.3"));
}

#[tokio::test(start_paused = true)]
async fn a_vm_of_an_earlier_kinhin_is_waited_for_while_it_runs() {
    let mac = booting();
    mac.tool().put_container(VM, true);
    let runtime = mac.runtime();
    // It was started before this kinhin, which so has no process to look at.
    provision(&runtime, VM, &shared()).await.unwrap();
    assert_eq!(mac.started(), []);
    let error = ready(&runtime, VM).await.unwrap_err();
    assert!(matches!(provider(&error), Error::NoAddress(_)), "{error}");

    let end = async {
        sleep(Duration::from_secs(25)).await;
        mac.tool().put_container(VM, false);
        Instant::now()
    };
    let (result, died) = tokio::join!(ready(&runtime, VM), end);
    assert_eq!(
        result.unwrap_err().to_string(),
        "VM 'kinhin-a' ended while it was starting"
    );
    assert!(died.elapsed() <= Duration::from_secs(20));
}

#[tokio::test(start_paused = true)]
async fn no_vm_is_given_up_while_tart_does_not_say_whether_it_runs() {
    for is_own in [true, false] {
        let mac = booting();
        if !is_own {
            mac.tool().put_container(VM, true);
        }
        let runtime = mac.runtime();
        provision(&runtime, VM, &shared()).await.unwrap();
        mac.tool().always("list", failure("Error: busy"));
        if is_own {
            mac.end(false);
        }
        let error = ready(&runtime, VM).await.unwrap_err();
        assert!(matches!(provider(&error), Error::NoAddress(_)), "{is_own}: {error}");
    }
}

#[tokio::test(start_paused = true)]
async fn who_gives_up_hears_that_and_not_of_an_end() {
    let mac = booting();
    let runtime = mac.runtime();
    provision(&runtime, VM, &shared()).await.unwrap();
    let (vm, cancel) = (id(VM), CancellationToken::new());
    let (result, ()) = tokio::join!(runtime.await_ready(&vm, Duration::from_mins(1), &cancel), async {
        sleep(Duration::from_secs(3)).await;
        cancel.cancel();
    });
    let error = result.unwrap_err();
    assert!(matches!(error, RuntimeError::Cancelled), "{error}");
}

// A process that nobody asks for its end stays as a zombie.
#[tokio::test(start_paused = true)]
async fn the_end_of_a_removed_vm_is_still_heard() {
    let mac = Mac::new();
    let runtime = mac.runtime();
    provision(&runtime, VM, &shared()).await.unwrap();
    runtime.teardown(&id(VM)).await.unwrap();
    assert_eq!(runtime.existing_instance_ids().await.unwrap(), []);
    mac.end(true);
    sleep(Duration::from_secs(11)).await;
    for _ in 0..2 {
        assert_eq!(runtime.existing_instance_ids().await.unwrap(), []);
    }
    assert_eq!(mac.bench.logged()[1..], ["kinhin-a: tart run exited"]);
}
