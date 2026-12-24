// Generated from docs/schema/rpc.schema.json by tests/codegen. Do not edit.

use kinhin_schema::rpc;
use serde_json::Value;

use crate::round_trip;

/// Reads the JSON as the type and writes it back.
pub type RoundTrip = fn(Value) -> serde_json::Result<Value>;

/// Every type of the RPC schema.
pub const RPC_TYPES: &[(&str, RoundTrip)] = &[
    (
        "AccountTokenReplaceRequest",
        round_trip::<rpc::AccountTokenReplaceRequest>,
    ),
    ("AttachedForge", round_trip::<rpc::AttachedForge>),
    ("BenchStartReply", round_trip::<rpc::BenchStartReply>),
    ("BenchStatusRequest", round_trip::<rpc::BenchStatusRequest>),
    ("BenchmarkOptions", round_trip::<rpc::BenchmarkOptions>),
    (
        "BenchmarkOptionsIntensity",
        round_trip::<rpc::BenchmarkOptionsIntensity>,
    ),
    ("BenchmarkOptionsSuite", round_trip::<rpc::BenchmarkOptionsSuite>),
    ("BenchmarkOutcome", round_trip::<rpc::BenchmarkOutcome>),
    ("BenchmarkProgress", round_trip::<rpc::BenchmarkProgress>),
    ("BenchmarkReport", round_trip::<rpc::BenchmarkReport>),
    ("BenchmarkReportHost", round_trip::<rpc::BenchmarkReportHost>),
    ("BenchmarkReportSetup", round_trip::<rpc::BenchmarkReportSetup>),
    ("BenchmarkRunStatus", round_trip::<rpc::BenchmarkRunStatus>),
    ("BenchmarkRunStatusState", round_trip::<rpc::BenchmarkRunStatusState>),
    ("BenchmarkStep", round_trip::<rpc::BenchmarkStep>),
    ("BenchmarkSuiteResult", round_trip::<rpc::BenchmarkSuiteResult>),
    ("FleetJobsReportEntry", round_trip::<rpc::FleetJobsReportEntry>),
    ("FleetStatus", round_trip::<rpc::FleetStatus>),
    ("FleetStatusAlert", round_trip::<rpc::FleetStatusAlert>),
    ("ForgeID", round_trip::<rpc::ForgeId>),
    ("ForgeJobsRequest", round_trip::<rpc::ForgeJobsRequest>),
    (
        "ForgejoTokenReplaceRequest",
        round_trip::<rpc::ForgejoTokenReplaceRequest>,
    ),
    ("GiteaTokenReplaceRequest", round_trip::<rpc::GiteaTokenReplaceRequest>),
    ("HealingEvent", round_trip::<rpc::HealingEvent>),
    ("HealingEventOutcome", round_trip::<rpc::HealingEventOutcome>),
    ("HealingEventRequest", round_trip::<rpc::HealingEventRequest>),
    ("HealingEventSource", round_trip::<rpc::HealingEventSource>),
    ("HealingSignal", round_trip::<rpc::HealingSignal>),
    ("HealingSignalEvidence", round_trip::<rpc::HealingSignalEvidence>),
    ("HealingSignalKind", round_trip::<rpc::HealingSignalKind>),
    ("HealingSnapshot", round_trip::<rpc::HealingSnapshot>),
    ("HostUsage", round_trip::<rpc::HostUsage>),
    ("LogEntries", round_trip::<rpc::LogEntries>),
    ("LogEntry", round_trip::<rpc::LogEntry>),
    ("PingReply", round_trip::<rpc::PingReply>),
    ("PipelineDetail", round_trip::<rpc::PipelineDetail>),
    ("PipelineGranularity", round_trip::<rpc::PipelineGranularity>),
    ("PipelineJob", round_trip::<rpc::PipelineJob>),
    ("PipelineLog", round_trip::<rpc::PipelineLog>),
    ("PipelineLogRequest", round_trip::<rpc::PipelineLogRequest>),
    ("PipelineLogScope", round_trip::<rpc::PipelineLogScope>),
    ("PipelineStep", round_trip::<rpc::PipelineStep>),
    ("PipelineStepState", round_trip::<rpc::PipelineStepState>),
    ("QueuedJobRequest", round_trip::<rpc::QueuedJobRequest>),
    ("RPCMethod", round_trip::<rpc::RpcMethod>),
    ("RPCRequest", round_trip::<rpc::RpcRequest>),
    ("RPCResponse", round_trip::<rpc::RpcResponse>),
    ("Remediation", round_trip::<rpc::Remediation>),
    ("RemediationKind", round_trip::<rpc::RemediationKind>),
    ("ResourceUsage", round_trip::<rpc::ResourceUsage>),
    ("RunningJobStamp", round_trip::<rpc::RunningJobStamp>),
    ("RuntimeID", round_trip::<rpc::RuntimeId>),
    ("StatusRequest", round_trip::<rpc::StatusRequest>),
    ("TelemetryStatus", round_trip::<rpc::TelemetryStatus>),
    ("TokenReplaceRequest", round_trip::<rpc::TokenReplaceRequest>),
    ("ToolchainBenchRow", round_trip::<rpc::ToolchainBenchRow>),
    ("VMDeleteRequest", round_trip::<rpc::VmDeleteRequest>),
    ("VMPhase", round_trip::<rpc::VmPhase>),
    ("VMRecord", round_trip::<rpc::VmRecord>),
];
