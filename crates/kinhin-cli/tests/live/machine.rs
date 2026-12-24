//! Jobs on this machine itself, with a real runner. All they do is sleep, print and write in their own folder.
//!
//! The runner is the one of the Linux image, so there is nothing to run on another system.

use std::fs;
use std::os::unix::fs::symlink;
use std::time::Duration;

use kinhin_schema::rpc::VmPhase;
use rustix::process::Signal;
use tokio::time::sleep;

use crate::docker::run;
use crate::host::TestHost;
use crate::server::Job;

/// A host whose jobs run on this machine itself, or `None` where the runner does not.
async fn on_machine(name: &'static str) -> Option<TestHost> {
    if !cfg!(target_os = "linux") {
        println!("SKIPPED: the runner of the test image is a program for Linux");
        return None;
    }
    Some(TestHost::on_machine(name).await)
}

fn commit(host: &TestHost, name: &str, script: &str) {
    host.repository.commit_for("kinhin-host", "", name, &[(name, script)]);
}

/// How many processes have exactly this command line.
fn count(command: &str) -> usize {
    run("pgrep", &["-f", "-x", command]).map_or(0, |ids| ids.lines().count())
}

#[tokio::test(flavor = "multi_thread")]
#[ignore = "scripts/rust/live-test.sh runs it"]
async fn jobs_run_on_the_machine_itself() {
    let Some(host) = on_machine("machine").await else {
        return;
    };
    let folder = host.support().join("host-instances");
    // In the folder of the instance, without kinhin's own variables, and with a clean folder each time.
    let script = format!(
        "case \"$PWD\" in {}/*) ;; *) echo \"in $PWD\"; exit 1 ;; esac\n! env | grep -q '^KINHIN_'\n\
         test ! -e was-here\ntouch was-here",
        folder.display()
    );
    commit(&host, "passes", &script);
    commit(&host, "again", &script);
    commit(&host, "fails", "exit 3");
    let daemon = host.daemon().await;
    let mut runners = Vec::new();
    for (name, conclusion) in [("passes", "success"), ("again", "success"), ("fails", "failure")] {
        host.repository.dispatch(name);
        let job = host.until_ended(name, conclusion).await;
        assert!(!runners.contains(&job.runner), "{job:?}");
        runners.push(job.runner);
        host.until_empty().await;
    }
    assert_eq!(host.containers(), Vec::<String>::new());
    host.finish(daemon).await;
}

#[tokio::test(flavor = "multi_thread")]
#[ignore = "scripts/rust/live-test.sh runs it"]
async fn what_a_job_leaves_running_on_the_machine_ends_with_it() {
    let Some(host) = on_machine("leftovers").await else {
        return;
    };
    // A child of the shell, one without a terminal, one in a session of its own, and one whose parent has ended.
    // None holds the output of the step: the runner fails a step whose output stays open for ten seconds.
    let script = "sleep 600.25 >/dev/null 2>&1 &
nohup sleep 600.25 >/dev/null 2>&1 &
setsid sleep 600.25 >/dev/null 2>&1 &
(setsid bash -c 'sleep 600.25 & disown' >/dev/null 2>&1 &)
sleep 12";
    commit(&host, "leaves", script);
    let daemon = host.daemon().await;
    host.repository.dispatch("leaves");
    host.until("four processes run", async || count("sleep 600.25") == 4)
        .await;
    host.until_ended("leaves", "success").await;
    host.until_empty().await;
    assert_eq!(count("sleep 600.25"), 0);
    host.finish(daemon).await;
}

#[tokio::test(flavor = "multi_thread")]
#[ignore = "scripts/rust/live-test.sh runs it"]
async fn a_job_on_the_machine_outlives_its_daemon() {
    let Some(host) = on_machine("outlives").await else {
        return;
    };
    commit(&host, "long", "sleep 25.5");
    let first = host.daemon().await;
    let instance = host.run_job("long").await;
    assert_eq!(first.end(Signal::KILL).await, None);
    assert_eq!(count("sleep 25.5"), 1);
    let second = host.daemon().await;
    let is_adopted = async || host.instances(VmPhase::Busy).await == std::slice::from_ref(&instance);
    host.until("the next daemon has the job", is_adopted).await;
    assert_eq!(host.until_ended("long", "success").await.runner, instance);
    host.until_empty().await;
    host.finish(second).await;
}

/// An update removes the program that runs. The daemon goes on with the new one for its runners, or says what to do.
#[tokio::test(flavor = "multi_thread")]
#[ignore = "scripts/rust/live-test.sh runs it"]
async fn an_update_of_kinhin_costs_no_job_on_the_machine() {
    let Some(mut host) = on_machine("updated").await else {
        return;
    };
    for name in ["before", "after"] {
        commit(&host, name, "sleep 1");
    }
    let versions = host.install();
    let daemon = host.daemon().await;
    host.repository.dispatch("before");
    host.until_ended("before", "success").await;
    host.until_empty().await;

    fs::rename(versions.join("1"), versions.join("2")).unwrap();
    host.repository.dispatch("after");
    let is_said = async || host.log().contains("Restart the daemon: kinhin daemon restart");
    host.until("the log says to restart the daemon", is_said).await;
    assert_eq!(host.repository.job("after").runner, Job::default().runner);
    symlink(versions.join("2"), versions.with_file_name("current")).unwrap();
    host.until_ended("after", "success").await;
    host.until_empty().await;
    // The command that stops it is the new one too.
    symlink(versions.join("2"), versions.join("1")).unwrap();
    host.finish(daemon).await;
}

#[tokio::test(flavor = "multi_thread")]
#[ignore = "scripts/rust/live-test.sh runs it"]
async fn a_cancelled_job_on_the_machine_ends() {
    let Some(host) = on_machine("cancelled").await else {
        return;
    };
    if !host.repository.has_concurrency_groups() {
        println!("SKIPPED: nothing but its web page cancels a job on this server");
        return;
    }
    // The API cannot cancel a run. A newer one of the same group can.
    let group = "concurrency:\n  group: one\n  cancel-in-progress: true\n";
    for (name, script) in [("old", "sleep 600.5"), ("new", "echo new")] {
        host.repository
            .commit_for("kinhin-host", group, name, &[(name, script)]);
    }
    let daemon = host.daemon().await;
    host.run_job("old").await;
    host.until("the job sleeps", async || count("sleep 600.5") == 1).await;
    host.repository.dispatch("new");
    host.until_ended("old", "cancelled").await;
    host.until("its process has ended", async || count("sleep 600.5") == 0)
        .await;
    host.until_ended("new", "success").await;
    host.until_empty().await;
    host.finish(daemon).await;
}

#[tokio::test(flavor = "multi_thread")]
#[ignore = "scripts/rust/live-test.sh runs it"]
async fn isolation_on_the_machine_is_refused() {
    let Some(host) = on_machine("refused").await else {
        return;
    };
    commit(&host, "waits", "echo never");
    let is_said = async |text: &str| host.alerts().await.contains(text);
    // A route cannot even ask for it.
    host.configure_machine("shared", ", isolation: strict");
    let daemon = host.daemon().await;
    let refusal = "host jobs run unisolated, so isolation can only be none here";
    host.until("the config is refused", async || is_said(refusal).await)
        .await;

    host.configure_machine("strict", "");
    host.start().await;
    let refusal = "no runner is started on this machine itself: host route live/refused asks for isolation";
    host.until("an alert says that there is no isolation", async || {
        is_said(refusal).await
    })
    .await;
    host.repository.dispatch("waits");
    // Longer than it takes to look for jobs once.
    sleep(Duration::from_secs(12)).await;
    let job = host.repository.job("waits");
    assert!(["", "queued"].contains(&job.status.as_str()), "{job:?}");
    assert_eq!(job.runner, Job::default().runner);
    assert_eq!((host.folders(), host.containers()), (Vec::new(), Vec::new()));
    assert!(host.status().await.records.is_empty());
    host.finish_without_runners(daemon).await;
}

/// Its job can read the credential of its runner, so the server has to limit that to one job.
#[tokio::test(flavor = "multi_thread")]
#[ignore = "scripts/rust/live-test.sh runs it"]
async fn a_strict_account_gets_a_runner_for_one_job_or_none() {
    let Some(host) = on_machine("onejob").await else {
        return;
    };
    host.configure_strict_machine("reads");
    let folder = host.support().join("host-instances");
    // Not `grep -r`, which would wait at the pipes in the folder.
    let script = format!(
        "find {} -name .runner -exec cat {{}} + | grep '\"ephemeral\": true'",
        folder.display()
    );
    commit(&host, "reads", &script);
    let daemon = host.daemon().await;
    host.repository.dispatch("reads");
    if host.repository.holds_runners_to_one_job() {
        host.until_ended("reads", "success").await;
        host.until_empty().await;
        host.finish(daemon).await;
        return;
    }
    let is_said = async || host.alerts().await.contains("isolation: strict refuses accounts.live;");
    host.until("an alert says that strict refuses the server", is_said)
        .await;
    // Longer than it takes to look for jobs once.
    sleep(Duration::from_secs(12)).await;
    assert_eq!((host.folders(), host.containers()), (Vec::new(), Vec::new()));
    assert_eq!(host.repository.job("reads"), Job::default());
    host.finish_without_runners(daemon).await;
}
