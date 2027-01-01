//! What a user's fleet goes through.

use std::fs;
use std::time::Duration;

use kinhin_schema::rpc::{
    EtaStatus, PipelineLog, PipelineLogRequest, RpcMethod, TaskDetailReply, TaskNameRequest, TaskRunRecordStatus,
    VmPhase,
};
use rustix::process::Signal;
use tokio::time::sleep;

use crate::disk::SmallDisk;
use crate::docker::run;
use crate::host::TestHost;
use crate::server::{Down, Hanging, Job, base64, private_address, variable};

#[tokio::test(flavor = "multi_thread")]
#[ignore = "scripts/rust/live-test.sh runs it"]
async fn jobs_pass_fail_and_run_side_by_side() {
    let host = TestHost::new("jobs", 2).await;
    host.repository.commit("passes", &[("passes", "echo it works")]);
    host.repository.commit("fails", &[("fails", "exit 3")]);
    host.repository
        .commit("pair", &[("left", "sleep 10"), ("right", "sleep 10")]);
    let daemon = host.daemon().await;
    host.repository.dispatch("passes");
    host.repository.dispatch("fails");
    let passed = host.until_ended("passes", "success").await;
    let failed = host.until_ended("fails", "failure").await;
    host.until_empty().await;

    host.repository.dispatch("pair");
    let is_pair = async || host.instances(VmPhase::Busy).await.len() == 2;
    host.until("two jobs run at once", is_pair).await;
    assert_eq!(host.containers().len(), 2);
    let left = host.until_ended("left", "success").await;
    let right = host.until_ended("right", "success").await;
    assert_ne!(left.runner, right.runner);
    assert!(![passed.runner, failed.runner].contains(&left.runner));
    host.until_empty().await;
    host.finish(daemon).await;
}

/// The labels are compared as they are written, by the server too.
#[tokio::test(flavor = "multi_thread")]
#[ignore = "scripts/rust/live-test.sh runs it"]
async fn a_job_that_no_runner_fits_starts_none() {
    let host = TestHost::new("unfit", 2).await;
    for (name, label) in [("other", "no-such-label"), ("upper", "KINHIN-DOCKER")] {
        host.repository.commit_for(label, "", name, &[(name, "echo never")]);
        host.repository.dispatch(name);
    }
    host.repository.commit("fits", &[("fits", "echo it works")]);
    let daemon = host.daemon().await;
    sleep(Duration::from_secs(12)).await;
    assert_eq!(host.containers(), Vec::<String>::new(), "{}", host.log());
    host.repository.dispatch("fits");
    host.until_ended("fits", "success").await;
    for name in ["other", "upper"] {
        assert_eq!(host.repository.job(name).runner, "", "{name}");
    }
    host.until_empty().await;
    host.finish(daemon).await;
}

/// What a job reads of its own container: the limits of cgroup v2, or those of v1. `cpus` is in 100,000 parts.
fn expects_limits(cpus: u32, memory_gb: u64) -> String {
    format!(
        "cd /sys/fs/cgroup
quota=$(cut -d' ' -f1 cpu.max 2>/dev/null || cat cpu/cpu.cfs_quota_us)
memory=$(cat memory.max 2>/dev/null || cat memory/memory.limit_in_bytes)
echo \"quota $quota, memory $memory\"
test \"$quota\" = {} && test \"$memory\" = {}",
        cpus * 100_000,
        memory_gb << 30
    )
}

/// `job_resources:`. Every other job has what the config says: 1 CPU and 1 GB.
#[tokio::test(flavor = "multi_thread")]
#[ignore = "scripts/rust/live-test.sh runs it"]
async fn a_job_gets_the_size_it_asks_for() {
    let host = TestHost::new("sizes", 2).await;
    host.add_config("job_resources: {enabled: true, max_cpus: 2}\n");
    for (name, labels, cpus, memory_gb) in [
        ("plain", "kinhin-docker", 1, 1),
        ("both", "[kinhin-docker, kinhin-cpu-2, kinhin-memory-2gb]", 2, 2),
        ("memory", "[kinhin-docker, kinhin-memory-3gb]", 1, 3),
    ] {
        let script = expects_limits(cpus, memory_gb);
        host.repository.commit_for(labels, "", name, &[(name, &script)]);
    }
    for (name, label) in [("large", "kinhin-cpu-3"), ("misspelled", "kinhin-memory-2")] {
        let labels = format!("[kinhin-docker, {label}]");
        host.repository.commit_for(&labels, "", name, &[(name, "echo never")]);
    }
    let daemon = host.daemon().await;
    for name in ["both", "memory"] {
        host.repository.dispatch(name);
    }
    let both = host.until_ended("both", "success").await;
    let memory = host.until_ended("memory", "success").await;
    assert_ne!(both.runner, memory.runner);
    host.until_empty().await;

    host.repository.dispatch("large");
    host.repository.dispatch("misspelled");
    // Forgejo only tells about the jobs whose labels it is asked for.
    if host.repository.forge() == "gitea" {
        host.until("both refusals are told", async || {
            let alerts = host.alerts().await;
            alerts.contains("it asks for 3 CPUs, more than job_resources.max_cpus (2)")
                && alerts.contains("'kinhin-memory-2' is not a size")
        })
        .await;
    } else {
        sleep(Duration::from_secs(12)).await;
    }
    // They hold up no other job.
    host.repository.dispatch("plain");
    host.until("the next job runs", async || !host.containers().is_empty())
        .await;
    host.until_empty().await;
    for name in ["large", "misspelled"] {
        assert_eq!(host.repository.job(name).runner, "", "{name}");
    }
    host.finish(daemon).await;
}

#[tokio::test(flavor = "multi_thread")]
#[ignore = "scripts/rust/live-test.sh runs it"]
async fn a_job_outlives_its_daemon_and_the_records() {
    let host = TestHost::new("crash", 1).await;
    host.repository.commit("long", &[("long", "sleep 30")]);
    let first = host.daemon().await;
    let instance = host.run_job("long").await;

    assert_eq!(first.end(Signal::TERM).await, Some(0));
    assert_eq!(host.containers(), std::slice::from_ref(&instance));
    let second = host.daemon().await;
    let is_adopted = async || host.instances(VmPhase::Busy).await == std::slice::from_ref(&instance);
    host.until("the next daemon has the job", is_adopted).await;

    assert_eq!(second.end(Signal::KILL).await, None);
    assert_eq!(host.containers(), std::slice::from_ref(&instance));
    fs::write(host.support().join("state/fleet.json"), "[{\"id\": tru").unwrap();
    let third = host.daemon().await;
    if host.repository.lists_runners() {
        host.until("the job is found without records", is_adopted).await;
    } else {
        // Nothing says which instance has the job. So each one without a record stays while any job runs.
        let question = format!("no record of {instance}; asking every forge whether it runs a job");
        host.until("the instance is kept without records", async || {
            host.log().contains(&question)
        })
        .await;
        sleep(Duration::from_secs(12)).await;
        assert_eq!(host.repository.job("long").status, "in_progress");
        assert_eq!(host.containers(), std::slice::from_ref(&instance));
    }
    let job = host.until_ended("long", "success").await;
    assert_eq!(job.runner, instance);
    host.until_empty().await;
    host.finish(third).await;
}

#[tokio::test(flavor = "multi_thread")]
#[ignore = "scripts/rust/live-test.sh runs it"]
async fn a_server_that_hangs_or_is_down_costs_no_job() {
    let host = TestHost::alone("server", 1).await;
    host.repository.commit("hangs", &[("hangs", "sleep 25")]);
    host.repository.commit("down", &[("down", "sleep 25")]);
    let daemon = host.daemon().await;

    let instance = host.run_job("hangs").await;
    let hanging = Hanging::begin();
    host.say("the server hangs");
    sleep(Duration::from_secs(15)).await;
    assert_eq!(host.instances(VmPhase::Busy).await, std::slice::from_ref(&instance));
    drop(hanging);
    assert_eq!(host.until_ended("hangs", "success").await.runner, instance);
    host.until_empty().await;

    let instance = host.run_job("down").await;
    let down = Down::begin();
    host.say("the server is down");
    sleep(Duration::from_secs(12)).await;
    assert_eq!(host.instances(VmPhase::Busy).await, std::slice::from_ref(&instance));
    drop(down);
    host.until("the server is back", async || host.repository.is_up()).await;
    assert_eq!(host.until_ended("down", "success").await.runner, instance);
    host.until_empty().await;
    host.finish(daemon).await;
}

#[tokio::test(flavor = "multi_thread")]
#[ignore = "scripts/rust/live-test.sh runs it"]
async fn a_full_disk_costs_no_job_and_holds_new_ones() {
    let host = TestHost::new("disk", 1).await;
    let config = fs::read(host.support().join("config.yaml")).unwrap();
    let Some(disk) = SmallDisk::mount(host.support()) else {
        println!("SKIPPED: a disk that is full needs root on Linux");
        return;
    };
    fs::write(host.support().join("config.yaml"), config).unwrap();
    host.repository.commit("during", &[("during", "sleep 20")]);
    host.repository.commit("after", &[("after", "echo after")]);
    let first = host.daemon().await;
    let instance = host.run_job("during").await;
    disk.fill();
    host.say("the disk is full");
    assert_eq!(first.end(Signal::KILL).await, None);
    let second = host.daemon().await;
    assert_eq!(host.until_ended("during", "success").await.runner, instance);
    host.until_empty().await;

    host.repository.dispatch("after");
    let is_held = async || host.alerts().await.contains("disk pressure: ");
    host.until("an alert says that the disk is full", is_held).await;
    assert_eq!(host.containers(), Vec::<String>::new());
    disk.make_room();
    host.say("there is room again");
    host.until_ended("after", "success").await;
    host.until_empty().await;
    assert!(!is_held().await);
    host.finish(second).await;
}

/// Three ways to use up a container. Each ends the job as failed, and the next job gets a new instance.
#[tokio::test(flavor = "multi_thread")]
#[ignore = "scripts/rust/live-test.sh runs it"]
async fn a_job_that_uses_up_its_container_fails() {
    let host = TestHost::new("greedy", 1).await;
    // One process takes all the memory, and the kernel ends that one: exit code 137. Only then does the job fail.
    host.repository
        .commit("memory", &[("memory", "tail /dev/zero || test $? -ne 137")]);
    // The kernel ends the runner itself: the job says nothing any more.
    let kill = "sleep 3\nfor process in /proc/[0-9]*; do
if [ \"$(cat $process/comm)\" = gitea-runner ]; then kill -KILL ${process##*/}; fi
done";
    host.repository.commit("runner", &[("runner", kill)]);
    // Much output, and then a file system without room.
    let writes = "seq -f 'line %g of a job that writes a lot' 100000\ncat /dev/zero >/dev/shm/ballast";
    host.repository.commit("writes", &[("writes", writes)]);
    host.repository.commit("next", &[("next", "echo next")]);
    let daemon = host.daemon().await;
    for name in ["memory", "writes", "runner"] {
        host.repository.dispatch(name);
        host.until_ended(name, "failure").await;
        host.until_empty().await;
    }
    host.repository.dispatch("next");
    host.until_ended("next", "success").await;
    host.finish(daemon).await;
}

#[tokio::test(flavor = "multi_thread")]
#[ignore = "scripts/rust/live-test.sh runs it"]
async fn docker_that_goes_away_costs_no_job() {
    let host = TestHost::new("docker", 1).await;
    host.repository.commit("during", &[("during", "sleep 20")]);
    host.repository.commit("after", &[("after", "echo after")]);
    let daemon = host.daemon().await;
    let instance = host.run_job("during").await;
    host.docker.go_away();
    host.say("docker is gone");
    assert_eq!(host.until_ended("during", "success").await.runner, instance);
    let has_failed = async || {
        let records = host.status().await.records;
        records.iter().any(|record| {
            record
                .error
                .as_deref()
                .is_some_and(|error| error.contains("teardown failed"))
        })
    };
    host.until("the instance cannot be removed", has_failed).await;
    assert_eq!(host.containers(), std::slice::from_ref(&instance));
    host.repository.dispatch("after");
    sleep(Duration::from_secs(12)).await;
    assert_eq!(host.containers(), std::slice::from_ref(&instance));
    if !host.repository.lists_runners() {
        // The server cannot remove the runner either, so that one goes on taking jobs.
        assert_eq!(host.until_ended("after", "success").await.runner, instance);
    }

    host.docker.come_back();
    host.say("docker is back");
    if host.repository.lists_runners() {
        let job = host.until_ended("after", "success").await;
        assert_ne!(job.runner, instance);
    }
    host.until_empty().await;
    host.finish(daemon).await;
}

/// Tries to reach each address, and fails when one answers.
fn reach(addresses: &[String]) -> String {
    let try_each = addresses.iter().map(|address| {
        let (host, port) = address.rsplit_once(':').unwrap();
        format!("if timeout 3 bash -c '</dev/tcp/{host}/{port}'; then echo 'reached {address}'; found=1; fi\n")
    });
    format!("found=0\n{}exit $found", try_each.collect::<String>())
}

/// An older Forgejo would give a runner's credential any number of jobs. The runner of the test image does not hide it
/// from its job, as the one that kinhin builds does. So kinhin has to say why it starts none, and the job has to wait.
async fn no_strict_job_runs(host: &TestHost) {
    host.repository.commit("waits", &[("waits", "echo never")]);
    let daemon = host.daemon().await;
    host.repository.dispatch("waits");
    let refusal = "isolation: strict starts no runner here: this server ignores --ephemeral";
    let is_said = async || host.alerts().await.contains(refusal);
    host.until("an alert says that strict refuses the server", is_said)
        .await;
    assert!(host.support().join("state/one-job-unenforced/live").exists());
    assert_eq!(host.repository.job("waits"), Job::default());
    assert_eq!(host.instances(VmPhase::Busy).await, Vec::<String>::new());
    host.finish(daemon).await;
    assert_eq!(host.repository.job("waits"), Job::default());
}

#[tokio::test(flavor = "multi_thread")]
#[ignore = "scripts/rust/live-test.sh runs it"]
async fn a_strict_job_is_alone_and_reaches_nothing_private() {
    let public = variable("KINHIN_LIVE_PUBLIC_URL");
    if public.is_empty() {
        println!("SKIPPED: a server with a public address on this machine needs root and iptables on Linux");
        return;
    }
    let host = TestHost::new("strict", 1).await;
    host.configure(&public, "strict", 1);
    if !host.repository.holds_runners_to_one_job() {
        return no_strict_job_runs(&host).await;
    }
    // The server on this machine's own address, and in Docker's network.
    let machine = variable("KINHIN_LIVE_URL").replace("http://", "");
    let forbidden = [machine, format!("{}:3000", private_address())];
    // Without the firewall both answer, so the check below means something.
    for address in &forbidden {
        let (script, image) = (reach(std::slice::from_ref(address)), variable("KINHIN_LIVE_IMAGE"));
        let name = format!("{}strictcheck", variable("KINHIN_LIVE_PREFIX"));
        let answer = run(
            "docker",
            &["run", "--rm", "--name", &name, &image, "bash", "-c", &script],
        );
        assert!(answer.unwrap_err().contains(&format!("reached {address}")));
    }
    let script = format!("test ! -e /tmp/was-here\ntouch /tmp/was-here\n{}", reach(&forbidden));
    host.repository.commit("first", &[("first", &script)]);
    host.repository.commit("second", &[("second", &script)]);
    let daemon = host.daemon().await;
    host.repository.dispatch("first");
    host.repository.dispatch("second");
    let first = host.until_ended("first", "success").await;
    let second = host.until_ended("second", "success").await;
    assert_ne!(first.runner, second.runner);
    host.until_empty().await;
    host.finish(daemon).await;
}

/// The rest of the fleet is shared.
#[tokio::test(flavor = "multi_thread")]
#[ignore = "scripts/rust/live-test.sh runs it"]
async fn the_jobs_of_a_strict_project_reach_nothing_private() {
    let public = variable("KINHIN_LIVE_PUBLIC_URL");
    if public.is_empty() {
        println!("SKIPPED: a server with a public address on this machine needs root and iptables on Linux");
        return;
    }
    let host = TestHost::new("project", 1).await;
    host.configure(&public, "shared", 1);
    let machine = [variable("KINHIN_LIVE_URL").replace("http://", "")];
    host.repository
        .commit("shared", &[("shared", &format!("! ({})", reach(&machine)))]);
    host.repository.commit("strict", &[("strict", &reach(&machine))]);
    let first = host.daemon().await;
    host.repository.dispatch("shared");
    host.until_ended("shared", "success").await;
    host.until_empty().await;
    host.finish(first).await;
    if !host.repository.holds_runners_to_one_job() {
        return;
    }

    let project = format!(
        "projects: [{{pattern: {}, isolation: strict}}]\n",
        host.repository.scope
    );
    host.add_config(&project);
    let second = host.daemon().await;
    host.start().await;
    host.repository.dispatch("strict");
    host.until_ended("strict", "success").await;
    host.until_empty().await;
    host.finish(second).await;
}

#[tokio::test(flavor = "multi_thread")]
#[ignore = "scripts/rust/live-test.sh runs it"]
async fn the_output_of_a_running_job_is_shown_without_secrets() {
    let host = TestHost::new("output", 1).await;
    // The server does not know that this is a secret, so only kinhin can mask it. The log also shows the script, so
    // that has the words in another form. The runner itself writes whole lines; a job can add an unfinished one to the
    // same file.
    let secret = base64(&host.repository.token);
    let script = format!(
        "secret=$(echo {secret} | base64 -d)\nprintf 'a %s line %s\\n' whole \"$secret\"\nsleep 5
printf 'an %s line %s' unfinished \"$secret\" | tee -a /opt/gitea-runner/run-*/joblogs/*.log >/dev/null\nsleep 15"
    );
    host.repository.commit("talks", &[("talks", &script)]);
    let daemon = host.daemon().await;
    let instance = host.run_job("talks").await;
    let client = host.client();
    // Forgejo does not say which job a runner has. Then there is a pipeline as soon as the job's output arrives.
    let detail = async || client.pipeline_detail(&instance).await.unwrap();
    host.until("the job has a pipeline", async || detail().await.is_some())
        .await;
    let detail = detail().await.unwrap();
    host.say(&format!("  {} {:?}", detail.title, detail.jobs));
    let asked = PipelineLogRequest {
        id: instance.clone(),
        job_id: detail.jobs[0].id.clone(),
        step_index: None,
    };
    let log = async || -> Option<PipelineLog> { client.pipeline_log(&asked).await.unwrap() };
    let has_line = async || log().await.is_some_and(|log| log.text.contains("an unfinished line "));
    host.until("the log shows the unfinished line", has_line).await;
    let text = log().await.unwrap().text;
    host.say(&format!("  {:?}", text.lines().last()));
    assert_eq!(host.repository.job("talks").status, "in_progress");
    assert!(text.contains("a whole line [REDACTED]\n"), "{text}");
    // A secret that may still go on is held back instead. No part of it may show.
    let (_, unfinished) = text.rsplit_once("an unfinished line ").unwrap();
    assert!(["[REDACTED]", ""].contains(&unfinished), "{text}");
    assert!(!text.contains(&host.repository.token), "the log shows the token");
    host.until_ended("talks", "success").await;
    host.finish(daemon).await;
}

/// One runner serves every job. The history has each of them, and the time that is left of one goes down.
#[tokio::test(flavor = "multi_thread")]
#[ignore = "scripts/rust/live-test.sh runs it"]
async fn the_estimates_know_every_job_of_a_runner() {
    let host = TestHost::new("estimates", 1).await;
    host.add_config("min_runners: 1\neta: {enabled: true, min_samples: 1}\n");
    for name in ["first", "second"] {
        host.repository.commit(name, &[(name, "sleep 25")]);
    }
    let daemon = host.daemon().await;
    let client = host.client();
    let eta = async || -> EtaStatus {
        let answer = client.command(RpcMethod::EtaStatus, None).await.unwrap();
        serde_json::from_slice(answer.payload.unwrap().document()).unwrap()
    };
    let has_samples = async |count| eta().await.samples == Some(count);

    let instance = host.run_job("first").await;
    assert_eq!(host.until_ended("first", "success").await.runner, instance);
    host.until("the first job is in the history", async || has_samples(1).await)
        .await;
    assert_eq!(host.run_job("second").await, instance);

    let stamps = async || host.status().await.records.remove(0).running_jobs.unwrap_or_default();
    // Forgejo tells neither which runner has a job nor since when.
    if host.repository.forge() == "gitea" {
        host.until("the status shows the job", async || !stamps().await.is_empty())
            .await;
        let stamp = stamps().await.remove(0);
        assert_eq!(stamp.job, "second");
        let detail = client.pipeline_detail(&instance).await.unwrap().unwrap();
        assert_eq!(detail.jobs[0].name, "second");
        assert_eq!(detail.jobs[0].started_at, stamp.started_at);
        assert!(stamp.started_at.is_some());
    }
    let left = async || {
        let running = eta().await.running_job_estimates.unwrap_or_default();
        running.first().and_then(|job| job.estimated_remaining_seconds)
    };
    if host.repository.forge() == "gitea" {
        let before = left().await.unwrap();
        sleep(Duration::from_secs(5)).await;
        let after = left().await.unwrap();
        host.say(&format!("  {before} s left, then {after} s"));
        assert!(after < before - 4.0, "{before} {after}");
    }
    assert_eq!(host.until_ended("second", "success").await.runner, instance);
    host.until("the second job is in the history", async || has_samples(2).await)
        .await;
    host.finish(daemon).await;
}

/// One instance fits on the host. A job waits for a task, and an idle runner makes room for one.
#[tokio::test(flavor = "multi_thread")]
#[ignore = "scripts/rust/live-test.sh runs it"]
async fn jobs_and_tasks_share_the_room() {
    let host = TestHost::new("room", 1).await;
    host.add_config("min_runners: 1\ntasks: [{name: nap, runtime: docker, isolation: shared, run: sleep 15}]\n");
    host.repository.commit("after", &[("after", "echo it works")]);
    let daemon = host.daemon().await;
    let is_idle = async || host.instances(VmPhase::Ready).await.len() == 1;
    host.until("a runner waits for jobs", is_idle).await;

    let client = host.client();
    let nap = TaskNameRequest { name: "nap".to_owned() };
    client.command_with(RpcMethod::TaskRun, &nap).await.unwrap();
    host.until("the idle runner goes", async || {
        host.log().contains("deleting instance (a task waits for its room)")
    })
    .await;
    host.repository.dispatch("after");
    host.until("the job waits for the task", async || {
        host.log()
            .contains("not starting a runner yet: 1 instance is running or about to and this")
    })
    .await;
    assert_eq!(host.containers(), Vec::<String>::new());

    let status = async || {
        let answer = client.command_with(RpcMethod::TaskDetail, &nap).await.unwrap();
        let detail: TaskDetailReply = serde_json::from_slice(answer.payload.unwrap().document()).unwrap();
        detail.runs[0].status.clone()
    };
    host.until("the task ended", async || {
        // Never both, however often one looks.
        let is_running = status().await == TaskRunRecordStatus::Running;
        assert!(!is_running || host.containers().is_empty());
        !is_running
    })
    .await;
    assert_eq!(status().await, TaskRunRecordStatus::Succeeded);
    host.until_ended("after", "success").await;
    host.finish(daemon).await;
}
