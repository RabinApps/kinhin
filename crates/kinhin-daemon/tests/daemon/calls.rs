//! What each call does: `DaemonHandlerTests` and `docs/rpc-protocol.md`.

use kinhin_core::host;
use kinhin_daemon::{Client, Error};
use kinhin_domain::{InstanceNaming, ResourceUsage};
use kinhin_features::sandbox::no_own_user_choice;
use kinhin_schema::SecretText;
use kinhin_schema::rpc::{
    AccountTokenReplaceRequest, AllowOwnUserSandboxRequest, BenchStatusRequest, ForgeId, ForgeJobsRequest,
    PipelineLogRequest, QueuedJobRequest, RpcMethod, TokenReplaceRequest,
};
use kinhin_testkit::command::Reply;
use kinhin_testkit::runtime::RuntimeOperation;
use serde::Serialize;

use crate::world::{CONFIG, World, until};

async fn tell(client: &Client, method: RpcMethod) {
    client.command(method, None).await.unwrap();
}

/// Why the daemon refused.
pub async fn refusal(client: &Client, method: RpcMethod, parameters: &(impl Serialize + Sync)) -> String {
    match client.command_with(method, parameters).await {
        Err(Error::Rejected(why)) => why,
        other => panic!("not refused: {other:?}"),
    }
}

#[tokio::test]
async fn the_fleet_is_stopped_started_paused_and_drained() {
    let world = World::new();
    let daemon = world.start().await;
    let client = &daemon.client;
    let state = async || {
        let status = daemon.status().await;
        (status.running, status.paused, status.draining)
    };
    tell(client, RpcMethod::Stop).await;
    assert_eq!(state().await, (false, false, Some(false)));
    assert!(!world.file("fleet-running").exists());
    tell(client, RpcMethod::Start).await;
    tell(client, RpcMethod::Pause).await;
    assert_eq!(state().await, (true, true, Some(false)));
    tell(client, RpcMethod::Drain).await;
    assert_eq!(state().await, (true, true, Some(true)));
    tell(client, RpcMethod::Undrain).await;
    assert_eq!(state().await, (true, true, Some(false)));
    tell(client, RpcMethod::Drain).await;
    // `DaemonDrainTests`: a resume is also the way out of a drain.
    tell(client, RpcMethod::Resume).await;
    assert_eq!(state().await, (true, false, Some(false)));
    tell(client, RpcMethod::CancelTasks).await;
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn an_instance_can_be_deleted_and_a_job_pinned() {
    let world = World::new();
    world.wait_for_jobs(1);
    let daemon = world.start().await;
    let status = daemon
        .until_status("an instance and a job", |status| {
            !status.records.is_empty() && status.queued_jobs.as_ref().is_some_and(|jobs| !jobs.is_empty())
        })
        .await;
    let client = &daemon.client;
    let id = status.records[0].id.clone();
    assert_eq!(client.pipeline_detail(&id).await.unwrap(), None);
    let log = |id: &str, step_index| PipelineLogRequest {
        id: id.to_owned(),
        job_id: "1".to_owned(),
        step_index,
    };
    assert_eq!(client.pipeline_log(&log(&id, Some(0))).await.unwrap(), None);

    let job = status.queued_jobs.unwrap()[0].id.clone().unwrap();
    let pin = |id: &str, index| QueuedJobRequest {
        id: id.to_owned(),
        index,
    };
    for index in [None, Some(0)] {
        client
            .command_with(RpcMethod::PinQueuedJob, &pin(&job, index))
            .await
            .unwrap();
        let queued = daemon.status().await.queued_jobs.unwrap();
        assert_eq!(queued[0].pinned, Some(true));
        client
            .command_with(RpcMethod::UnpinQueuedJob, &pin(&job, None))
            .await
            .unwrap();
    }

    tell(client, RpcMethod::Pause).await;
    let asked = kinhin_schema::rpc::VmDeleteRequest { id };
    client.command_with(RpcMethod::DeleteVm, &asked).await.unwrap();
    until("it is gone", async || daemon.status().await.records.is_empty()).await;
    assert!(world.outside.runtime.control().count(RuntimeOperation::Teardown) > 0);
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn what_cannot_be_done_is_refused_with_the_reason() {
    let world = World::new();
    let daemon = world.start().await;
    let client = &daemon.client;
    let vm = "'kinhin-1-deadbeef' is not a VM managed by kinhin";
    let unknown = kinhin_schema::rpc::VmDeleteRequest {
        id: "kinhin-1-deadbeef".to_owned(),
    };
    assert_eq!(refusal(client, RpcMethod::DeleteVm, &unknown).await, vm);
    assert_eq!(refusal(client, RpcMethod::PipelineDetail, &unknown).await, vm);
    let log = PipelineLogRequest {
        id: "kinhin-1-deadbeef".to_owned(),
        job_id: "1".to_owned(),
        step_index: None,
    };
    assert_eq!(refusal(client, RpcMethod::PipelineLog, &log).await, vm);
    for (method, index) in [
        (RpcMethod::PinQueuedJob, None),
        (RpcMethod::PinQueuedJob, Some(0)),
        (RpcMethod::UnpinQueuedJob, None),
    ] {
        let job = QueuedJobRequest {
            id: String::new(),
            index,
        };
        assert!(refusal(client, method, &job).await.starts_with("no queued job ''"));
    }
    let gitea = ForgeJobsRequest { forge: ForgeId::Gitea };
    for method in [RpcMethod::RequeueQueuedJobs, RpcMethod::SkipQueuedJobs] {
        assert_eq!(
            refusal(client, method, &gitea).await,
            "no queue implementation for Gitea"
        );
    }
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn features_that_are_not_ported_are_refused_and_not_advertised() {
    let world = World::new();
    let daemon = world.start().await;
    let client = &daemon.client;
    let run = BenchStatusRequest { run_id: None };
    let options = serde_json::json!({"intensity": "quick", "suites": []});
    let benchmarks = "kinhin's Rust daemon does not have benchmarks yet";
    assert!(refusal(client, RpcMethod::BenchStart, &options).await.contains("bench"));
    assert!(
        refusal(client, RpcMethod::BenchStatus, &run)
            .await
            .starts_with(benchmarks)
    );
    assert!(
        refusal(client, RpcMethod::BenchCancel, &run)
            .await
            .starts_with(benchmarks)
    );

    let capabilities = client.ping().await.unwrap().capabilities.unwrap();
    assert!(!capabilities.iter().any(|name| name.starts_with("bench")));
    // Only a Mac asks an administrator. Who asks for it elsewhere hears why.
    let refusal_here = no_own_user_choice(host::OS);
    let missing = if refusal_here.is_some() { 4 } else { 3 };
    assert_eq!(capabilities.len(), RpcMethod::KNOWN.len() - missing);
    let is_named = capabilities.contains(&"allow_own_user_sandbox".to_owned());
    assert_eq!(is_named, refusal_here.is_none());
    let allow = AllowOwnUserSandboxRequest { allowed: true };
    let not_agreed = Reply::fails(1, "execution error: User canceled. (-128)");
    let answers = [not_agreed, Reply::says("")];
    world.outside.task_commands.on("on run argv", answers);
    let why = refusal(client, RpcMethod::AllowOwnUserSandbox, &allow).await;
    assert!(why.starts_with(refusal_here.unwrap_or("cancelled: ")), "{why}");
    let agreed = client.command_with(RpcMethod::AllowOwnUserSandbox, &allow).await;
    assert_eq!(agreed.is_ok(), refusal_here.is_none());
    daemon.end().await.unwrap();
}

/// `DaemonHandlerTests`: a swap for an account that is not configured is ignored.
#[tokio::test]
async fn a_token_is_swapped() {
    let world = World::new();
    let daemon = world.start().await;
    let swap = |account: &str| AccountTokenReplaceRequest {
        account: account.to_owned(),
        token: SecretText::new("another-token".to_owned()),
    };
    let method = RpcMethod::ReplaceAccountToken;
    daemon
        .client
        .command_with(method.clone(), &swap("gitea"))
        .await
        .unwrap();
    daemon
        .client
        .command_with(method.clone(), &swap("nobody"))
        .await
        .unwrap();
    assert!(daemon.logged("token replaced for unknown account 'nobody' — ignoring"));
    world.refuse("the token was refused");
    let why = refusal(&daemon.client, method, &swap("gitea")).await;
    assert!(
        why.contains("the token was refused") && !why.contains("another-token"),
        "{why}"
    );

    let pat = TokenReplaceRequest {
        pat: SecretText::new("a-pat".to_owned()),
    };
    daemon.client.command_with(RpcMethod::ReplaceToken, &pat).await.unwrap();
    assert!(daemon.logged("GitHub token replaced but GitHub is not configured — ignoring"));
    daemon.end().await.unwrap();
}

/// `FleetEngine.replaceCredentials` and `KinhinConfig.primaryGitHub`: the account named `github`, else the first.
#[tokio::test]
async fn a_github_token_is_for_the_first_account_of_github() {
    let account = |name: &str| format!("{{name: {name}, forge: github, scope: acme/{name}}}");
    let docker =
        "docker: {image: runner}\nruntimes: {default: docker, tart: {enabled: false}}\nhealing: {enabled: false}";
    let pat = TokenReplaceRequest {
        pat: SecretText::new("a-pat".to_owned()),
    };
    for (accounts, expected) in [
        (account("hub") + ", " + &account("github"), "acme/github"),
        (account("hub") + ", " + &account("lab"), "acme/hub"),
    ] {
        let mut world = World::empty();
        let variables = ["KINHIN_TOKEN_HUB", "KINHIN_TOKEN_LAB", "KINHIN_TOKEN_GITHUB"];
        let tokens = variables.map(|name| (name, "a-stored-token".to_owned()));
        world.environment.extend(tokens);
        world.configure(&format!("accounts: [{accounts}]\n{docker}"));
        let daemon = world.start().await;
        let method = RpcMethod::ReplaceToken;
        world.refuse("the token was refused");
        let why = refusal(&daemon.client, method.clone(), &pat).await;
        assert!(why.contains("the token was refused") && !why.contains("a-pat"), "{why}");
        let replaced = format!("GitHub credentials replaced (scope: {expected})");
        assert!(!daemon.logged(&replaced));
        daemon.client.command_with(method, &pat).await.unwrap();
        assert!(daemon.logged(&replaced));
        daemon.end().await.unwrap();
    }

    // Without a fleet it is a reason to try again, with the token the caller has stored.
    let world = World::empty();
    let daemon = world.start().await;
    refusal(&daemon.client, RpcMethod::ReplaceToken, &pat).await;
    world.configure(CONFIG);
    daemon.client.command_with(RpcMethod::ReplaceToken, &pat).await.unwrap();
    assert!(daemon.status().await.running);
    daemon.end().await.unwrap();
}

/// `UsageSamplerTests.testStatusWithoutUsageSkipsSampling`
#[tokio::test]
async fn the_status_has_the_cpu_and_memory_in_use_if_asked_to() {
    let world = World::new();
    world.wait_for_jobs(1);
    let daemon = world.start().await;
    let status = daemon
        .until_status("an instance", |status| !status.records.is_empty())
        .await;
    assert_eq!((status.host, status.records[0].usage.clone()), (None, None));
    let control = world.outside.runtime.control();
    assert_eq!(control.count(RuntimeOperation::Usage), 0);

    let name = &status.records[0].id;
    let id = InstanceNaming::default().existing_instance_id(name).unwrap();
    let usage = ResourceUsage {
        cpu_percent: Some(7.5),
        memory_used_mb: Some(512),
        memory_limit_mb: Some(4_096),
        disk_used_gb: None,
    };
    world.outside.runtime.set_usage(&id, usage);
    let status = daemon.client.status(true).await.unwrap();
    // This machine is measured.
    let host = status.host.unwrap();
    assert!(host.memory_used_gb > 0.0 && host.memory_used_gb <= host.memory_total_gb);
    let record = status.records.iter().find(|record| record.id == *name).unwrap();
    let found = record.usage.as_ref().unwrap();
    assert_eq!((found.cpu_percent, found.memory_used_mb), (Some(7.5), Some(512)));
    assert_eq!((found.memory_limit_mb, found.disk_used_gb), (Some(4_096), None));
    daemon.end().await.unwrap();
}
