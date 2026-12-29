//! How requests become calls, and what this crate answers itself: `RPCDaemonDispatchTests`, `DaemonDispatchTests` and the
//! hints of `Tests/Contract`.

use std::collections::BTreeMap;
use std::sync::Arc;
use std::time::{Duration, SystemTime};

use kinhin_config::{Edit, EntryList, ScheduleDraft, Setting, TaskDraft, TaskSecret};
use kinhin_core::clock::{Clock, SystemClock};
use kinhin_daemon::{
    Answer, Call, ConfigChange, DRAIN_LEASE, Handler, InstallableTool, MachineJob, ProbeTarget, Refusal, ResetScope,
    SandboxPart, TaskChange, TokenOwner, VideoCall,
};
use kinhin_domain::AccountName;
use kinhin_features::video::BuildOptions;
use kinhin_schema::SecretText;
use kinhin_schema::rpc::{
    BenchmarkOptions, BenchmarkOptionsIntensity, BenchmarkOptionsSuite, ForgeId, PipelineLogRequest, QueuedJobRequest,
    RpcMethod, RpcResponse, RuntimeId, ToolchainsInspectRequest, VideoCreateRequest, VideoMusicAddRequest,
    VideoMusicSearchRequest, VideoProjectsRequest,
};
use serde::ser::{Error as _, Serialize, Serializer};
use serde_json::{Value, json};

use crate::support::{Daemon, Engine, Setup, done, lines, log_with, refused, shown};

const NEEDS_ID: &str = r#"expected {"id": "..."}"#;
const NEEDS_TRACK: &str =
    r#"expected {"repository": "...", "video": "...", "track": "...", "volume"?: 0.35, "allowAttribution"?: false}"#;
const NEEDS_WORK: &str = r#"expected {"kind": "install", "runtime": "docker", "method"?: "..."}, {"kind": "start_container_service"}, {"kind": "prepare_image", "runtime": "docker", "image"?: "..."}, {"kind": "install_sandbox", "part"?: "engine"}, {"kind": "run_command", "arguments": ["..."], "timeoutSeconds"?: 1800}, {"kind": "reset", "scope": "config", "confirmation"?: "..."}, {"kind": "test_workflow", "path": "...", "job"?: "..."}, {"kind": "make_video", "repository": "...", "video": "...", "fast"?: false}, {"kind": "save_library_image", "save": {...}} or {"kind": "use_library_image", "use": {...}}"#;

fn id(text: &str) -> String {
    text.to_owned()
}

fn token(text: &str) -> SecretText {
    SecretText::new(text.to_owned())
}

fn options(edit: impl FnOnce(&mut Value)) -> Value {
    let mut options = json!({
        "allToolchains": false, "confirmed": true, "force": false, "includeHost": false, "intensity": "quick",
        "keep": false, "runtimes": ["docker"], "suites": ["boot"], "toolchains": [],
    });
    edit(&mut options);
    options
}

/// What [`options`] writes.
fn benchmark() -> BenchmarkOptions {
    BenchmarkOptions {
        all_toolchains: false,
        confirmed: true,
        force: false,
        include_host: false,
        intensity: BenchmarkOptionsIntensity::Quick,
        iterations: None,
        keep: false,
        network_url: None,
        project_path: None,
        runtimes: Some(vec![RuntimeId::Docker]),
        suites: vec![BenchmarkOptionsSuite::Boot],
        toolchains: Vec::new(),
    }
}

/// The methods that need no parameters, and the call that the engine gets.
fn calls_without_parameters() -> Vec<(RpcMethod, Call)> {
    vec![
        (RpcMethod::Status, Call::Status { include_usage: true }),
        (RpcMethod::Start, Call::Start),
        (RpcMethod::Stop, Call::Stop),
        (RpcMethod::Pause, Call::Pause),
        (RpcMethod::Resume, Call::Resume),
        (RpcMethod::Drain, Call::Drain { lease: DRAIN_LEASE }),
        (RpcMethod::Undrain, Call::Undrain),
        (RpcMethod::Shutdown, Call::Shutdown),
        (RpcMethod::CancelTasks, Call::CancelTasks),
        (RpcMethod::TaskList, Call::TaskList),
        (RpcMethod::ReloadConfig, Call::ReloadConfig),
        (RpcMethod::HealingStatus, Call::HealingStatus),
        (RpcMethod::TelemetryStatus, Call::TelemetryStatus),
        (RpcMethod::EtaStatus, Call::EtaStatus),
        (RpcMethod::HostInfo, Call::HostInfo),
        (RpcMethod::IsolationStatus, Call::IsolationStatus),
        (RpcMethod::SetupStatus, Call::SetupStatus),
        (RpcMethod::RuntimesStatus, Call::RuntimesStatus),
        (
            RpcMethod::JobStatus,
            Call::JobStatus {
                id: None,
                after_line: 0,
            },
        ),
        (RpcMethod::CredentialStatus, Call::CredentialStatus),
        (RpcMethod::ConfigGet, Call::ConfigGet),
        (RpcMethod::ConfigValidate, Call::ConfigValidate { text: None }),
        (RpcMethod::Doctor, Call::Doctor { check_tokens: false }),
    ]
}

/// `config_edit` with the whole file.
fn config_text() -> (RpcMethod, Option<Value>, Call) {
    let call = Call::ConfigEdit {
        revision: id("1"),
        change: ConfigChange::Text(id("accounts: []")),
    };
    let asked = json!({"revision": "1", "text": "accounts: []"});
    (RpcMethod::ConfigEdit, Some(asked), call)
}

fn own_user() -> (RpcMethod, Option<Value>, Call) {
    let call = Call::AllowOwnUserSandbox { is_allowed: true };
    (RpcMethod::AllowOwnUserSandbox, Some(json!({"allowed": true})), call)
}

fn pinned_image() -> (RpcMethod, Option<Value>, Call) {
    let call = Call::PinImage {
        reference: id("ubuntu:24.04"),
    };
    (RpcMethod::PinImage, Some(json!({"reference": "ubuntu:24.04"})), call)
}

fn calls_about_toolchains() -> [(RpcMethod, Option<Value>, Call); 3] {
    let one = ToolchainsInspectRequest {
        project: Some(id("acme/api")),
        r#ref: Some(id("main")),
    };
    [
        (RpcMethod::ToolchainsOverview, None, Call::ToolchainsOverview),
        (
            RpcMethod::ToolchainsInspect,
            None,
            Call::ToolchainsInspect(ToolchainsInspectRequest::default()),
        ),
        (
            RpcMethod::ToolchainsInspect,
            Some(json!({"project": "acme/api", "ref": "main"})),
            Call::ToolchainsInspect(one),
        ),
    ]
}

/// The jobs that make a video.
fn video_jobs() -> [(Value, MachineJob); 2] {
    [
        (
            json!({"kind": "make_video", "repository": "/work", "video": "launch"}),
            MachineJob::MakeVideo {
                repository: id("/work"),
                options: Box::new(BuildOptions::of("launch")),
            },
        ),
        (
            json!({"kind": "make_video", "repository": "/work", "video": "launch", "fast": true}),
            MachineJob::MakeVideo {
                repository: id("/work"),
                options: Box::new(BuildOptions {
                    fast: true,
                    ..BuildOptions::of("launch")
                }),
            },
        ),
    ]
}

/// The ones about long work on the machine.
fn calls_about_work() -> Vec<(RpcMethod, Option<Value>, Call)> {
    let install = |tool, method: Option<&str>| MachineJob::Install {
        tool,
        method: method.map(id),
    };
    let image = |runtime, image: Option<&str>| MachineJob::PrepareImage {
        runtime,
        image: image.map(id),
    };
    let starts = [
        (
            json!({"kind": "install", "runtime": "docker", "method": "colima"}),
            install(InstallableTool::Docker, Some("colima")),
        ),
        (
            json!({"kind": "install", "runtime": "appleContainer"}),
            install(InstallableTool::Container, None),
        ),
        (
            json!({"kind": "install", "runtime": "tart"}),
            install(InstallableTool::Tart, None),
        ),
        (
            json!({"kind": "start_container_service"}),
            MachineJob::StartContainerService,
        ),
        (
            json!({"kind": "prepare_image", "runtime": "tart", "image": "vm"}),
            image(kinhin_domain::RuntimeId::Tart, Some("vm")),
        ),
        (
            json!({"kind": "prepare_image", "runtime": "docker"}),
            image(kinhin_domain::RuntimeId::Docker, None),
        ),
        (
            json!({"kind": "install_sandbox"}),
            MachineJob::InstallSandbox {
                part: SandboxPart::Engine,
            },
        ),
        (
            json!({"kind": "install_sandbox", "part": "users"}),
            MachineJob::InstallSandbox {
                part: SandboxPart::Users,
            },
        ),
        (
            json!({"kind": "run_command", "arguments": ["echo", "a b"], "timeoutSeconds": 5}),
            MachineJob::RunCommand {
                arguments: vec![id("echo"), id("a b")],
                timeout: Some(5),
            },
        ),
        (
            json!({"kind": "reset", "scope": "config", "confirmation": "reset"}),
            MachineJob::Reset {
                scope: ResetScope::Config,
                confirmation: Some(id("reset")),
            },
        ),
        (
            json!({"kind": "test_workflow", "path": "/work/ci.yml"}),
            MachineJob::TestWorkflow {
                path: id("/work/ci.yml"),
                job: None,
            },
        ),
        (
            json!({"kind": "test_workflow", "path": "/work/ci.yml", "job": "unit"}),
            MachineJob::TestWorkflow {
                path: id("/work/ci.yml"),
                job: Some(id("unit")),
            },
        ),
        // The refusal names it.
        (json!({"kind": "dance"}), MachineJob::Unknown(id("dance"))),
    ];
    let starts = starts.into_iter().chain(video_jobs());
    let starts = starts.map(|(asked, job)| (RpcMethod::JobStart, Some(asked), Call::JobStart(job)));
    let status = |asked, id: Option<&str>, after_line| {
        let id = id.map(self::id);
        (RpcMethod::JobStatus, Some(asked), Call::JobStatus { id, after_line })
    };
    starts
        .chain([
            status(json!({"id": "a", "afterLine": 7}), Some("a"), 7),
            status(json!({"afterLine": -7}), None, 0),
            status(json!({}), None, 0),
            (
                RpcMethod::JobCancel,
                Some(json!({"id": "a"})),
                Call::JobCancel { id: id("a") },
            ),
        ])
        .collect()
}

/// The ones about tokens.
fn calls_about_tokens() -> [(RpcMethod, Option<Value>, Call); 5] {
    let work = || TokenOwner::Account {
        forge: kinhin_domain::ForgeId::GitHub,
        name: AccountName::new("work").unwrap(),
    };
    let ops = || TokenOwner::Webhook(id("ops"));
    let target = ProbeTarget {
        forge: kinhin_domain::ForgeId::Gitea,
        name: AccountName::new("work").unwrap(),
        scope: id("acme/api"),
        instance: None,
        allow_insecure_http: true,
        token: Some(token("t")),
    };
    [
        (
            RpcMethod::CredentialSet,
            Some(json!({"forge": "github", "name": "work", "token": "t"})),
            Call::CredentialSet {
                owner: work(),
                token: token("t"),
            },
        ),
        (
            RpcMethod::CredentialSet,
            Some(json!({"webhook": "ops", "token": "t"})),
            Call::CredentialSet {
                owner: ops(),
                token: token("t"),
            },
        ),
        (
            RpcMethod::CredentialDelete,
            Some(json!({"forge": "github", "name": "work"})),
            Call::CredentialDelete { owner: work() },
        ),
        (
            RpcMethod::CredentialDelete,
            Some(json!({"webhook": "ops"})),
            Call::CredentialDelete { owner: ops() },
        ),
        (
            RpcMethod::ForgeProbe,
            Some(json!({
                "forge": "gitea", "name": "work", "scope": " acme/api ", "instance": " ", "allowInsecureHTTP": true,
                "token": "t",
            })),
            Call::ForgeProbe(target),
        ),
    ]
}

/// The ones about tasks and their runs.
fn calls_about_tasks() -> [(RpcMethod, Option<Value>, Call); 15] {
    let named = Some(json!({"id": "vm"}));
    let nightly = Some(json!({"name": "nightly"}));
    [
        (RpcMethod::TaskLog, named.clone(), Call::TaskLog { id: id("vm") }),
        (
            RpcMethod::TaskCheckReport,
            named.clone(),
            Call::TaskCheckReport { id: id("vm") },
        ),
        (RpcMethod::TaskCancel, named, Call::TaskCancel { id: id("vm") }),
        (
            RpcMethod::TaskAnalyze,
            Some(json!({"path": "/work/web"})),
            Call::TaskAnalyze { path: id("/work/web") },
        ),
        (
            RpcMethod::WorkflowRead,
            Some(json!({"path": "/work/ci.yml"})),
            Call::WorkflowRead {
                path: id("/work/ci.yml"),
            },
        ),
        (
            RpcMethod::VideoProjects,
            Some(json!({"repository": "/work"})),
            Call::Video(VideoCall::Projects(VideoProjectsRequest {
                repository: id("/work"),
            })),
        ),
        (
            RpcMethod::VideoCreate,
            Some(json!({"repository": "/work", "video": "launch"})),
            Call::Video(VideoCall::Create(VideoCreateRequest {
                repository: id("/work"),
                video: id("launch"),
            })),
        ),
        (
            RpcMethod::VideoMusicSearch,
            Some(json!({"query": "calm"})),
            Call::Video(VideoCall::SearchMusic(VideoMusicSearchRequest {
                allow_attribution: None,
                query: id("calm"),
            })),
        ),
        (
            RpcMethod::VideoMusicAdd,
            Some(json!({"repository": "/work", "video": "launch", "track": "t", "volume": 1.5})),
            Call::Video(VideoCall::AddMusic(VideoMusicAddRequest {
                allow_attribution: None,
                repository: id("/work"),
                track: id("t"),
                video: id("launch"),
                volume: Some(1.5),
            })),
        ),
        (
            RpcMethod::TaskCheck,
            Some(json!({"task": typed(), "replaces": "old", "secretValues": [{"item": "api", "secret": "s"}]})),
            Call::TaskCheck(change(vec![(id("api"), token("s"))])),
        ),
        (
            RpcMethod::TaskDetail,
            nightly.clone(),
            Call::TaskDetail { name: id("nightly") },
        ),
        (RpcMethod::TaskRun, nightly, Call::TaskRun { name: id("nightly") }),
        (
            RpcMethod::TaskSave,
            Some(json!({"task": typed(), "replaces": "old", "secretValues": [{"item": "api", "secret": "s"}]})),
            Call::TaskSave(change(vec![(id("api"), token("s"))])),
        ),
        (
            RpcMethod::TaskPreview,
            Some(json!({"task": typed(), "replaces": "old"})),
            Call::TaskPreview(change(Vec::new())),
        ),
        (
            RpcMethod::TaskSetEnabled,
            Some(json!({"name": "nightly", "enabled": false})),
            Call::TaskSetEnabled {
                name: id("nightly"),
                is_enabled: false,
            },
        ),
    ]
}

/// A task as a client sends one.
fn typed() -> Value {
    json!({
        "name": "nightly", "run": "make", "schedule": {"cron": "0 3 * * *", "timeZone": "UTC"}, "isolation": "strict",
        "profile": "generic", "concurrency": "queue", "missed": "skip", "timeoutSeconds": 60, "retries": 1,
        "env": {"A": "b"}, "secrets": {"KEY": {"item": "api", "env": true}}, "network": ["example.com"],
        "artifacts": ["out"], "allowRead": ["/data"], "inspectTLS": true, "notify": false, "masked": false
    })
}

/// What the engine gets for it.
fn change(secret_values: Vec<(String, SecretText)>) -> Box<TaskChange> {
    let schedule = ScheduleDraft {
        cron: Some(id("0 3 * * *")),
        time_zone: Some(id("UTC")),
        every: None,
    };
    let secret = TaskSecret {
        keychain: id("api"),
        in_environment: true,
    };
    let task = TaskDraft {
        name: id("nightly"),
        run: id("make"),
        schedule: Some(schedule),
        isolation: Some(id("strict")),
        profile: Some(id("generic")),
        timeout: Some(60),
        retries: Some(1),
        concurrency: Some(id("queue")),
        missed: Some(id("skip")),
        env: BTreeMap::from([(id("A"), id("b"))]),
        secrets: BTreeMap::from([(id("KEY"), secret)]),
        network: vec![id("example.com")],
        artifacts: vec![id("out")],
        allow_read: vec![id("/data")],
        inspect_tls: true,
        notify: Some(false),
        ..TaskDraft::default()
    };
    Box::new(TaskChange {
        task,
        replaces: Some(id("old")),
        secret_values,
        revision: None,
    })
}

/// The methods that take parameters, with some and the call that the engine gets.
fn calls_with_parameters() -> Vec<(RpcMethod, Option<Value>, Call)> {
    let job = |index| QueuedJobRequest { id: id("job"), index };
    let log = PipelineLogRequest {
        id: id("vm"),
        job_id: id("7"),
        step_index: Some(2),
    };
    let named = Some(json!({"id": "vm"}));
    let github = Some(json!({"forge": "github"}));
    let swap = Some(json!({"token": "t"}));
    let account = |name: &str| Call::ReplaceAccountToken {
        account: id(name),
        token: token("t"),
    };
    vec![
        (RpcMethod::EtaClear, Some(json!({})), Call::EtaClear),
        (RpcMethod::EtaRebuild, Some(json!({"later": 1})), Call::EtaRebuild),
        (RpcMethod::DeleteVm, named.clone(), Call::DeleteVm { id: id("vm") }),
        (
            RpcMethod::PipelineDetail,
            named.clone(),
            Call::PipelineDetail { id: id("vm") },
        ),
        (
            RpcMethod::PipelineLog,
            Some(json!({"id": "vm", "jobID": "7", "stepIndex": 2})),
            Call::PipelineLog(log),
        ),
        (
            RpcMethod::RequeueQueuedJobs,
            github.clone(),
            Call::RequeueQueuedJobs { forge: ForgeId::Github },
        ),
        (
            RpcMethod::SkipQueuedJobs,
            github,
            Call::SkipQueuedJobs { forge: ForgeId::Github },
        ),
        (
            RpcMethod::PinQueuedJob,
            Some(json!({"id": "job", "index": 1})),
            Call::PinQueuedJob(job(Some(1))),
        ),
        (
            RpcMethod::PinQueuedJob,
            Some(json!({"id": "job"})),
            Call::PinQueuedJob(job(None)),
        ),
        (
            RpcMethod::UnpinQueuedJob,
            Some(json!({"id": "job"})),
            Call::UnpinQueuedJob { id: id("job") },
        ),
        (
            RpcMethod::ReplaceToken,
            Some(json!({"pat": "p"})),
            Call::ReplaceToken { token: token("p") },
        ),
        (RpcMethod::ReplaceGiteaToken, swap.clone(), account("gitea")),
        (RpcMethod::ReplaceForgejoToken, swap, account("forgejo")),
        (
            RpcMethod::ReplaceAccountToken,
            Some(json!({"account": "work", "token": "t"})),
            account("work"),
        ),
        (
            RpcMethod::HealingApprove,
            named.clone(),
            Call::HealingApprove { id: id("vm") },
        ),
        (RpcMethod::HealingDismiss, named, Call::HealingDismiss { id: id("vm") }),
        (
            RpcMethod::ConfigValidate,
            Some(json!({"text": "accounts: []"})),
            Call::ConfigValidate {
                text: Some(id("accounts: []")),
            },
        ),
        config_text(),
        (
            RpcMethod::Doctor,
            Some(json!({"checkTokens": true})),
            Call::Doctor { check_tokens: true },
        ),
    ]
}

fn calls_about_benchmarks() -> Vec<(RpcMethod, Option<Value>, Call)> {
    vec![
        (
            RpcMethod::BenchStart,
            Some(options(|_| ())),
            Call::BenchStart(benchmark()),
        ),
        (
            RpcMethod::BenchStatus,
            Some(json!({"runID": "r"})),
            Call::BenchStatus { run_id: Some(id("r")) },
        ),
        (RpcMethod::BenchStatus, None, Call::BenchStatus { run_id: None }),
        (
            RpcMethod::BenchCancel,
            Some(json!({"runID": "r"})),
            Call::BenchCancel { run_id: Some(id("r")) },
        ),
        (RpcMethod::BenchReports, None, Call::BenchReports),
        (
            RpcMethod::BenchReport,
            Some(json!({"runID": "r"})),
            Call::BenchReport { run_id: id("r") },
        ),
    ]
}

#[tokio::test]
async fn every_method_reaches_the_engine_with_its_parameters() {
    let daemon = Daemon::start();
    let mut cases = calls_with_parameters();
    cases.extend(calls_about_benchmarks());
    cases.extend(calls_about_tokens());
    cases.extend(calls_about_work());
    cases.push(own_user());
    cases.push(pinned_image());
    cases.extend(calls_about_toolchains());
    cases.extend(calls_about_tasks());
    cases.extend(crate::containers::calls());
    cases.extend(crate::library::calls());
    let bare = calls_without_parameters().into_iter();
    cases.extend(bare.map(|(method, call)| (method, None, call)));
    for method in RpcMethod::KNOWN {
        let own = matches!(method, RpcMethod::Ping | RpcMethod::Logs);
        assert!(own || cases.iter().any(|(tested, ..)| tested == method), "{method:?}");
    }
    for (method, payload, call) in cases {
        let response = daemon.call(method.clone(), payload).await.unwrap();
        assert_eq!(shown(&response), done(), "{method:?}");
        assert_eq!(daemon.engine.calls().last(), Some(&call));
    }
    assert_eq!(lines(&daemon.log), [""; 0]);
}

/// The hints of the contract suite; `testDaemonDeleteVMBadPayloadIsRejected`,
/// `testDaemonReplaceGiteaTokenValidatesPayloadShape`.
#[tokio::test]
async fn wrong_or_missing_parameters_get_the_methods_hint() {
    let daemon = Daemon::start();
    let needs_forge = r#"expected {"forge": "github"}"#;
    let needs_token = r#"expected {"token": "..."}"#;
    for (method, hint) in [
        (RpcMethod::DeleteVm, NEEDS_ID),
        (RpcMethod::PipelineDetail, NEEDS_ID),
        (RpcMethod::PipelineLog, r#"expected {"id": "...", "jobID": "..."}"#),
        (RpcMethod::RequeueQueuedJobs, needs_forge),
        (RpcMethod::SkipQueuedJobs, needs_forge),
        (RpcMethod::PinQueuedJob, NEEDS_ID),
        (RpcMethod::UnpinQueuedJob, NEEDS_ID),
        (RpcMethod::ReplaceToken, r#"expected {"pat": "..."}"#),
        (RpcMethod::ReplaceGiteaToken, needs_token),
        (RpcMethod::ReplaceForgejoToken, needs_token),
        (
            RpcMethod::ReplaceAccountToken,
            r#"expected {"account": "...", "token": "..."}"#,
        ),
        (RpcMethod::BenchStart, "expected benchmark options"),
        (RpcMethod::BenchReport, r#"expected {"runID": "..."}"#),
        (RpcMethod::JobStart, NEEDS_WORK),
        (RpcMethod::JobCancel, NEEDS_ID),
        (RpcMethod::PinImage, r#"expected {"reference": "..."}"#),
        (RpcMethod::HealingApprove, NEEDS_ID),
        (RpcMethod::HealingDismiss, NEEDS_ID),
        (RpcMethod::TaskLog, NEEDS_ID),
        (RpcMethod::TaskCancel, NEEDS_ID),
        (RpcMethod::TaskCheckReport, NEEDS_ID),
        (RpcMethod::TaskAnalyze, r#"expected {"path": "..."}"#),
        (RpcMethod::WorkflowRead, r#"expected {"path": "..."}"#),
        (RpcMethod::VideoProjects, r#"expected {"repository": "..."}"#),
        (
            RpcMethod::VideoCreate,
            r#"expected {"repository": "...", "video": "..."}"#,
        ),
        (
            RpcMethod::VideoMusicSearch,
            r#"expected {"query": "...", "allowAttribution"?: false}"#,
        ),
        (RpcMethod::VideoMusicAdd, NEEDS_TRACK),
        (
            RpcMethod::TaskCheck,
            r#"expected {"task": {"name": "...", "run": "...", ...}}"#,
        ),
        (RpcMethod::TaskDetail, r#"expected {"name": "..."}"#),
        (RpcMethod::TaskRun, r#"expected {"name": "..."}"#),
        (
            RpcMethod::TaskSetEnabled,
            r#"expected {"name": "...", "enabled": true}"#,
        ),
        (
            RpcMethod::TaskSave,
            r#"expected {"task": {"name": "...", "run": "...", ...}}"#,
        ),
        (
            RpcMethod::TaskPreview,
            r#"expected {"task": {"name": "...", "run": "...", ...}}"#,
        ),
    ] {
        for payload in [Some(json!({"wrong": 1})), None] {
            let response = daemon.call(method.clone(), payload).await.unwrap();
            assert_eq!(shown(&response), refused(hint), "{method:?}");
        }
    }
    assert_eq!(daemon.engine.calls(), []);
    assert_eq!(
        lines(&daemon.log).len(),
        33,
        "one line per wrong payload, none for a missing one"
    );
}

/// The contract suite's "an unknown forge id gets the same hint"; the values of the other enums are alike.
#[tokio::test]
async fn a_value_this_version_does_not_know_is_a_wrong_parameter() {
    let daemon = Daemon::start();
    let forge = daemon.call(RpcMethod::SkipQueuedJobs, Some(json!({"forge": "nope"})));
    assert_eq!(shown(&forge.await.unwrap()), refused(r#"expected {"forge": "github"}"#));
    for (key, value) in [
        ("intensity", json!("extreme")),
        ("suites", json!(["boot", "nope"])),
        ("runtimes", json!(["nope"])),
    ] {
        let payload = options(|options| options[key] = value);
        let response = daemon.call(RpcMethod::BenchStart, Some(payload)).await.unwrap();
        assert_eq!(shown(&response), refused("expected benchmark options"), "{key}");
    }
    for wrong in [
        json!({"kind": "install"}),
        json!({"kind": "install", "runtime": "host"}),
        json!({"kind": "install", "runtime": "podman"}),
        json!({"kind": "prepare_image"}),
        json!({"kind": "prepare_image", "runtime": "host"}),
        json!({"kind": "install_sandbox", "part": "kernel"}),
        json!({"kind": "run_command", "command": "true"}),
        json!({"kind": "run_command", "arguments": "true"}),
        json!({"kind": "reset"}),
        json!({"kind": "reset", "scope": "disk"}),
        json!({"kind": "test_workflow", "job": "unit"}),
        json!({"kind": "make_video", "video": "launch"}),
        json!({"kind": "make_video", "repository": "/work"}),
    ] {
        let response = daemon.call(RpcMethod::JobStart, Some(wrong.clone())).await.unwrap();
        assert_eq!(shown(&response), refused(NEEDS_WORK), "{wrong}");
    }
    let loud = json!({"repository": "/work", "video": "launch", "track": "t", "volume": 2});
    let response = daemon.call(RpcMethod::VideoMusicAdd, Some(loud)).await.unwrap();
    assert_eq!(shown(&response), refused(NEEDS_TRACK));
    // It could be another job than the client means.
    let response = daemon.call(RpcMethod::JobStatus, Some(json!({"id": 1}))).await.unwrap();
    assert_eq!(shown(&response), refused(r#"expected {"id"?: "...", "afterLine"?: 0}"#));
    let without = options(|options| options["runtimes"] = Value::Null);
    let response = daemon.call(RpcMethod::BenchStart, Some(without)).await.unwrap();
    assert_eq!(shown(&response), done());
}

/// The contract suite's "an optional payload that does not decode reads as absent".
#[tokio::test]
async fn an_optional_parameter_that_is_wrong_counts_as_left_out() {
    let daemon = Daemon::start();
    for (method, payload, call) in [
        (
            RpcMethod::Status,
            json!({"includeUsage": "no"}),
            Call::Status { include_usage: true },
        ),
        (
            RpcMethod::Status,
            json!({"includeUsage": false}),
            Call::Status { include_usage: false },
        ),
        (
            RpcMethod::BenchStatus,
            json!({"runID": 1}),
            Call::BenchStatus { run_id: None },
        ),
        (RpcMethod::BenchCancel, json!([]), Call::BenchCancel { run_id: None }),
    ] {
        assert!(daemon.call(method, Some(payload)).await.unwrap().ok);
        assert_eq!(daemon.engine.calls().last(), Some(&call));
    }
}

#[tokio::test]
async fn the_engines_answer_and_refusal_reach_the_client() {
    let daemon = Daemon::start();
    daemon.engine.answer(Call::HealingStatus, json!({"events": []}));
    daemon.engine.refuse(Call::ReloadConfig, "reload failed: a/b");
    let answer = daemon.call(RpcMethod::HealingStatus, None).await.unwrap();
    assert_eq!(
        shown(&answer),
        json!({"ok": true, "error": null, "payload": {"events": []}})
    );
    let refusal = daemon.call(RpcMethod::ReloadConfig, None).await.unwrap();
    assert_eq!(shown(&refusal), refused("reload failed: a/b"));
}

struct Unwritable;

impl Serialize for Unwritable {
    fn serialize<S: Serializer>(&self, _: S) -> Result<S::Ok, S::Error> {
        Err(S::Error::custom("no form"))
    }
}

#[tokio::test]
async fn parameters_and_answers_without_a_json_form_are_errors() {
    assert_eq!(Answer::with(&Unwritable).unwrap_err(), Refusal::new("no form"));
    assert_eq!(Refusal::new("why").reason(), "why");
    let daemon = Daemon::start();
    let unsent = daemon.client.command_with(RpcMethod::DeleteVm, &Unwritable).await;
    assert_eq!(unsent.unwrap_err().to_string(), "could not write the request: no form");
    assert_eq!(daemon.engine.calls(), []);
}

/// `RPCHardeningTests.testPingReplyCarriesProtocolAndVersion`; the shorter list is section 3 of the protocol.
#[tokio::test]
async fn ping_reports_the_version_and_the_methods_that_are_served() {
    let daemon = Daemon::start();
    let all: Vec<_> = RpcMethod::KNOWN.iter().map(RpcMethod::as_str).collect();
    let response = daemon.call(RpcMethod::Ping, None).await.unwrap();
    assert_eq!(
        shown(&response)["payload"],
        json!({"pong": true, "protocol": 1, "version": "1.2.3", "capabilities": all})
    );

    let teleport = RpcMethod::from("teleport".to_owned());
    let daemon = Setup {
        engine: Engine::serving(vec![RpcMethod::Stop, RpcMethod::Status, teleport.clone()]),
        ..Setup::default()
    }
    .start();
    let ping = daemon.client.ping().await.unwrap();
    assert_eq!(ping.capabilities.unwrap(), ["status", "stop", "logs", "ping"]);
    // The second one the engine claims to serve, but there is no call for it.
    for method in [RpcMethod::Pause, teleport] {
        let response = daemon.call(method, None).await.unwrap();
        assert_eq!((response.id, shown(&response)), (-1, refused("undecodable request")));
    }
}

#[test]
fn a_handler_serves_every_method_unless_it_says_otherwise() {
    struct Plain;
    #[async_trait::async_trait]
    impl Handler for Plain {
        async fn handle(&self, _: Call) -> Result<Answer, Refusal> {
            Ok(Answer::empty())
        }
    }
    assert_eq!(Plain.methods(), RpcMethod::KNOWN);
}

/// `testDaemonLogsReturnsDecodableSnapshot`, and the contract suite's "logs returns at most 300 entries, oldest first".
#[tokio::test]
async fn logs_answers_the_newest_300_lines() {
    let daemon = Daemon::start();
    for number in 1..=301 {
        daemon.log.info("test", &format!("line {number}"));
    }
    let entries = daemon.client.logs().await.unwrap();
    assert_eq!(entries.len(), 300);
    let (first, last) = (&entries[0], &entries[299]);
    assert_eq!((first.seq, first.message.as_str()), (2, "line 2"));
    assert_eq!((last.component.as_str(), last.level.as_str()), ("test", "info"));
    let now = SystemTime::now().duration_since(SystemTime::UNIX_EPOCH).unwrap();
    let age = now.as_secs_f64() - last.timestamp.timestamp().unix_seconds();
    assert!((0.0..60.0).contains(&age), "{age}");
}

#[tokio::test]
async fn logs_with_an_impossible_date_are_refused() {
    struct FarFuture;
    impl Clock for FarFuture {
        fn wall(&self) -> SystemTime {
            SystemTime::UNIX_EPOCH + Duration::from_secs(300_000_000_001)
        }
        fn awake(&self) -> Duration {
            SystemClock::new().awake()
        }
        fn elapsed(&self) -> Duration {
            SystemClock::new().elapsed()
        }
    }
    let daemon = Setup {
        log: log_with(Arc::new(FarFuture)),
        ..Setup::default()
    }
    .start();
    daemon.log.info("test", "later");
    let error = daemon.client.logs().await.unwrap_err();
    assert_eq!(
        error.to_string(),
        "daemon rejected the request: the date is outside the years 1 to 9999"
    );
}

/// `Daemon+Handler.swift`: the two that change the history want an object, though it is empty.
#[tokio::test]
async fn the_history_of_the_estimates_is_not_changed_by_accident() {
    let daemon = Daemon::start();
    for method in [RpcMethod::EtaClear, RpcMethod::EtaRebuild] {
        for payload in [Some(json!(1)), None] {
            let response = daemon.call(method.clone(), payload).await.unwrap();
            assert_eq!(shown(&response), refused("expected {}"));
        }
    }
    assert_eq!(daemon.engine.calls(), []);
}

/// Another text than the client meant must not be checked in its place.
#[tokio::test]
async fn a_text_to_check_has_to_be_a_text() {
    let daemon = Daemon::start();
    let answer = daemon.call(RpcMethod::ConfigValidate, Some(json!({"text": 1})));
    assert_eq!(shown(&answer.await.unwrap()), refused(r#"expected {"text": "..."}"#));
    assert_eq!(daemon.engine.calls(), []);
}

/// Nothing may be stored or removed for somebody else than the client meant.
#[tokio::test]
async fn a_token_belongs_to_an_account_or_a_webhook() {
    let daemon = Daemon::start();
    let owners = [
        json!({}),
        json!({"forge": "github"}),
        json!({"name": "work"}),
        json!({"forge": "nope", "name": "work"}),
        json!({"forge": "github", "name": "a b"}),
        json!({"forge": "github", "name": "work", "webhook": "ops"}),
        json!({"webhook": "a b"}),
    ];
    for owner in owners {
        let mut with_token = owner.clone();
        with_token["token"] = json!("a-secret-token");
        let hint =
            r#"expected {"forge": "github", "name": "...", "token": "..."} or {"webhook": "...", "token": "..."}"#;
        let answer = daemon.call(RpcMethod::CredentialSet, Some(with_token)).await.unwrap();
        assert_eq!(shown(&answer), refused(hint));
        let hint = r#"expected {"forge": "github", "name": "..."} or {"webhook": "..."}"#;
        let answer = daemon.call(RpcMethod::CredentialDelete, Some(owner)).await.unwrap();
        assert_eq!(shown(&answer), refused(hint));
    }
    for target in [
        json!({"forge": "github"}),
        json!({"forge": "nope", "name": "work"}),
        json!({"forge": "github", "name": "a b"}),
    ] {
        let answer = daemon.call(RpcMethod::ForgeProbe, Some(target)).await.unwrap();
        assert_eq!(
            shown(&answer),
            refused(r#"expected {"forge": "github", "name": "..."}"#)
        );
    }
    // A log line about wrong parameters does not have them.
    let wrong = json!({"forge": "github", "name": 1, "token": "a-secret-token"});
    daemon.call(RpcMethod::CredentialSet, Some(wrong)).await.unwrap();
    assert!(!lines(&daemon.log).join("\n").contains("a-secret-token"));
    assert_eq!(daemon.engine.calls(), []);
}

#[tokio::test]
async fn an_edit_of_the_config_says_one_thing() {
    let daemon = Daemon::start();
    let values = json!([
        {"key": "a", "flag": true},
        {"key": "b", "number": 2},
        {"key": "c", "text": "x"},
        {"key": "d", "list": ["x"]},
        {"key": "e", "shares": {"docker": 0.5}},
        {"key": "f"},
    ]);
    let entry = |action: &str, list: &str| json!({"action": action, "list": list, "name": "n"});
    let edits = json!([
        {"action": "set", "values": values},
        entry("add", "accounts"),
        entry("add", "images"),
        entry("add", "routes"),
        {"action": "update", "list": "containerPools", "name": "n", "newName": "m"},
        entry("remove", "webhooks"),
    ]);
    let asked = json!({"revision": "1", "edits": edits});
    daemon.call(RpcMethod::ConfigEdit, Some(asked)).await.unwrap();
    let key = |key: &str, setting| (id(key), setting);
    let add = |list| Edit::Add {
        list,
        name: id("n"),
        values: Vec::new(),
    };
    let edits = vec![
        Edit::Set(vec![
            key("a", Some(Setting::Flag(true))),
            key("b", Some(Setting::Number(2))),
            key("c", Some(Setting::Text(id("x")))),
            key("d", Some(Setting::List(vec![id("x")]))),
            key("e", Some(Setting::Shares([(id("docker"), 0.5)].into()))),
            key("f", None),
        ]),
        add(EntryList::Accounts),
        add(EntryList::Images),
        add(EntryList::Routes),
        Edit::Update {
            list: EntryList::ContainerPools,
            name: id("n"),
            new_name: Some(id("m")),
            values: Vec::new(),
        },
        Edit::Remove {
            list: EntryList::Webhooks,
            name: id("n"),
        },
    ];
    let expected = Call::ConfigEdit {
        revision: id("1"),
        change: ConfigChange::Edits(edits),
    };
    assert_eq!(daemon.engine.calls(), std::slice::from_ref(&expected));

    let hint = r#"expected {"revision": "...", "edits": [...]} or {"revision": "...", "text": "..."}"#;
    let edit = |edit: Value| json!({"revision": "1", "edits": [edit]});
    for wrong in [
        json!({"text": "a"}),
        json!({"revision": "1"}),
        json!({"revision": "1", "text": "a", "edits": []}),
        edit(json!({"action": "set", "values": [{"key": "a", "flag": true, "number": 1}]})),
        edit(json!({"action": "set", "list": "images", "name": "n"})),
        edit(json!({"action": "add", "list": "images"})),
        edit(entry("add", "tasks")),
        edit(entry("move", "images")),
    ] {
        let answer = daemon.call(RpcMethod::ConfigEdit, Some(wrong)).await.unwrap();
        assert_eq!(shown(&answer), refused(hint));
    }
    assert_eq!(daemon.engine.calls(), [expected]);
}

/// A client with buttons does not want to show what to type. Swift's app shows it, or has texts of its own.
#[tokio::test]
async fn a_client_can_have_messages_without_commands() {
    let daemon = Daemon::start();
    let pause = |more: &str| format!("{{\"id\":1,\"method\":\"pause\"{more}}}\n");
    let why = "the token was refused. Fix: kinhin auth set";
    for (more, error) in [
        (",\"withoutCommands\":true", "the token was refused"),
        (",\"withoutCommands\":false", why),
        ("", why),
    ] {
        daemon.engine.refuse(Call::Pause, why);
        let answer = daemon.exchange(pause(more).as_bytes()).await;
        assert_eq!(answer, format!("{{\"error\":\"{error}\",\"id\":1,\"ok\":false}}\n"));
    }
    let payload = json!({"problem": why, "run": why});
    daemon.engine.answer(Call::Pause, payload);
    let answer = daemon.exchange(pause(",\"withoutCommands\":true").as_bytes()).await;
    let answer: RpcResponse = serde_json::from_str(&answer).unwrap();
    let document: Value = serde_json::from_slice(answer.payload.unwrap().document()).unwrap();
    assert_eq!(document, json!({"problem": "the token was refused", "run": why}));
}
