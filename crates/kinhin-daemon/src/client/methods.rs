//! One function per method that Swift's client has one for. The others go through [`Client::command`].
//!
//! All of them fail as [`Client::command`] does, and with [`Error::UnreadableAnswer`] for a payload of the wrong shape.
#![allow(clippy::missing_errors_doc, reason = "the module says it once for all of them")]

use kinhin_schema::SecretText;
use kinhin_schema::rpc::{
    AccountTokenReplaceRequest, BenchReportEntry, BenchReportRequest, BenchReportsReply, BenchStartReply,
    BenchStatusRequest, BenchmarkOptions, BenchmarkReport, BenchmarkRunStatus, CredentialDeleteRequest,
    CredentialSetReply, CredentialSetRequest, EtaRebuildReply, EtaStatus, EtaStoreRequest, FleetStatus,
    HealingEventRequest, HealingSnapshot, LogEntry, PingReply, PipelineDetail, PipelineLog, PipelineLogRequest,
    RpcMethod, StatusRequest, TelemetryStatus, TokenReplaceRequest, VmDeleteRequest,
};

use super::{Client, accepted, optional, required};
use crate::{Error, TokenOwner};

impl Client {
    /// Whether a daemon answers. One that cannot be reached or misbehaves reads as none.
    pub async fn is_alive(&self) -> bool {
        self.send(RpcMethod::Ping, None, Self::PING_LIMIT)
            .await
            .is_ok_and(|response| response.ok)
    }

    /// Asks the daemon for its version and methods. One from before those fields leaves them out.
    pub async fn ping(&self) -> Result<PingReply, Error> {
        let response = self.send(RpcMethod::Ping, None, Self::PING_LIMIT).await;
        let bare = PingReply {
            capabilities: None,
            pong: true,
            protocol: None,
            version: None,
        };
        response
            .and_then(accepted)
            .map(|response| optional(&response).ok().flatten().unwrap_or(bare))
    }

    /// The state of the fleet. Without `include_usage` the daemon does not sample the CPU and memory in use.
    pub async fn status(&self, include_usage: bool) -> Result<FleetStatus, Error> {
        let response = if include_usage {
            // Without a payload, which every daemon understands.
            self.command(RpcMethod::Status, None).await
        } else {
            self.command_with(RpcMethod::Status, &StatusRequest { include_usage })
                .await
        };
        required(&response?, "status payload")
    }

    /// The pipeline that an instance runs, or `None` when it runs none.
    pub async fn pipeline_detail(&self, id: &str) -> Result<Option<PipelineDetail>, Error> {
        let asked = VmDeleteRequest { id: id.to_owned() };
        optional(&self.command_with(RpcMethod::PipelineDetail, &asked).await?)
    }

    /// The output of a step or a job, or `None` when there is none to show.
    pub async fn pipeline_log(&self, asked: &PipelineLogRequest) -> Result<Option<PipelineLog>, Error> {
        optional(&self.command_with(RpcMethod::PipelineLog, asked).await?)
    }

    /// Starts a benchmark and returns the id of its run. [`Error::NoBenchmarks`] when the daemon is too old.
    pub async fn bench_start(&self, options: &BenchmarkOptions) -> Result<String, Error> {
        let response = self
            .command_with(RpcMethod::BenchStart, options)
            .await
            .map_err(|error| if is_too_old(&error) { Error::NoBenchmarks } else { error })?;
        required(&response, "run id").map(|reply: BenchStartReply| reply.run_id)
    }

    /// The state of a benchmark, the most recent one without `run_id`.
    pub async fn bench_status(&self, run_id: Option<String>) -> Result<BenchmarkRunStatus, Error> {
        let asked = BenchStatusRequest { run_id };
        let response = self.command_with(RpcMethod::BenchStatus, &asked).await?;
        required(&response, "benchmark status")
    }

    /// Cancels a benchmark, the most recent one without `run_id`. False when none is running.
    pub async fn bench_cancel(&self, run_id: Option<String>) -> Result<bool, Error> {
        let asked = BenchStatusRequest { run_id };
        match self.command_with(RpcMethod::BenchCancel, &asked).await {
            Err(Error::Rejected(reason)) if reason.contains("no benchmark run") => Ok(false),
            result => result.map(|_| true),
        }
    }

    /// The benchmarks that left a report, the newest first.
    pub async fn bench_reports(&self) -> Result<Vec<BenchReportEntry>, Error> {
        let response = self.command(RpcMethod::BenchReports, None).await;
        let response = response.map_err(|error| too_old_for("benchmark reports", error))?;
        required(&response, "benchmark reports").map(|reply: BenchReportsReply| reply.reports)
    }

    /// The report of a benchmark.
    pub async fn bench_report(&self, run_id: String) -> Result<BenchmarkReport, Error> {
        let asked = BenchReportRequest { run_id };
        let response = self.command_with(RpcMethod::BenchReport, &asked).await?;
        required(&response, "benchmark report")
    }

    /// The healing agent's policy and journal.
    pub async fn healing_status(&self) -> Result<HealingSnapshot, Error> {
        let response = self.command(RpcMethod::HealingStatus, None).await;
        required(
            &response.map_err(|error| too_old_for("healing", error))?,
            "healing status",
        )
    }

    /// Carries out the fix of a healing event, or closes the event.
    pub async fn healing_decide(&self, id: &str, approve: bool) -> Result<(), Error> {
        let method = if approve {
            RpcMethod::HealingApprove
        } else {
            RpcMethod::HealingDismiss
        };
        let event = HealingEventRequest { id: id.to_owned() };
        let response = self.command_with(method, &event).await;
        response.map(drop).map_err(|error| too_old_for("healing", error))
    }

    /// The daemon's newest log lines, oldest first.
    pub async fn logs(&self) -> Result<Vec<LogEntry>, Error> {
        let response = self.command(RpcMethod::Logs, None).await?;
        optional(&response).map(Option::unwrap_or_default)
    }

    /// What the daemon's telemetry does.
    pub async fn telemetry_status(&self) -> Result<TelemetryStatus, Error> {
        let response = self.command(RpcMethod::TelemetryStatus, None).await;
        let response = response.map_err(|error| too_old_for("telemetry status", error))?;
        required(&response, "telemetry status")
    }

    /// How long the queue and the running jobs will take.
    pub async fn eta_status(&self) -> Result<EtaStatus, Error> {
        let response = self.command(RpcMethod::EtaStatus, None).await;
        required(&response.map_err(|error| too_old_for("ETA", error))?, "eta status")
    }

    /// Makes the daemon forget how long finished jobs took.
    pub async fn eta_clear(&self) -> Result<(), Error> {
        let done = self.command_with(RpcMethod::EtaClear, &EtaStoreRequest {}).await;
        done.map(drop).map_err(|error| too_old_for("ETA", error))
    }

    /// Makes the daemon look for finished jobs that it has not recorded.
    pub async fn eta_rebuild(&self) -> Result<EtaRebuildReply, Error> {
        let response = self.command_with(RpcMethod::EtaRebuild, &EtaStoreRequest {}).await;
        let response = response.map_err(|error| too_old_for("ETA", error))?;
        // A Swift daemon from before the answer had anything in it.
        let bare = EtaRebuildReply {
            enabled: true,
            rebuilt: true,
        };
        optional(&response).map(|reply| reply.unwrap_or(bare))
    }

    /// Tells the daemon to use another GitHub token, which has to be stored already.
    pub async fn replace_token(&self, token: SecretText) -> Result<(), Error> {
        let swap = TokenReplaceRequest { pat: token };
        self.command_with(RpcMethod::ReplaceToken, &swap).await.map(drop)
    }

    /// Tells the daemon to use another token for an account, which has to be stored already.
    pub async fn replace_account_token(&self, account: &str, token: SecretText) -> Result<(), Error> {
        let account = account.to_owned();
        let swap = AccountTokenReplaceRequest { account, token };
        self.command_with(RpcMethod::ReplaceAccountToken, &swap).await.map(drop)
    }

    /// Lets the daemon store the token of an account and use it. `None` when the daemon is too old to store one itself.
    pub async fn credential_set(
        &self,
        owner: &TokenOwner,
        token: SecretText,
    ) -> Result<Option<CredentialSetReply>, Error> {
        let (forge, name, webhook) = owner.on_the_wire();
        let asked = CredentialSetRequest {
            forge,
            name,
            token,
            webhook,
        };
        match self.command_with(RpcMethod::CredentialSet, &asked).await {
            Err(error) if is_too_old(&error) => Ok(None),
            answer => required(&answer?, "answer").map(Some),
        }
    }

    /// Lets the daemon remove a stored token. False when it is too old to do that.
    pub async fn credential_delete(&self, owner: &TokenOwner) -> Result<bool, Error> {
        let (forge, name, webhook) = owner.on_the_wire();
        let asked = CredentialDeleteRequest { forge, name, webhook };
        match self.command_with(RpcMethod::CredentialDelete, &asked).await {
            Err(error) if is_too_old(&error) => Ok(false),
            answer => answer.map(|_| true),
        }
    }

    /// Tells the daemon to read the config file again, which has to be valid already.
    pub async fn reload_config(&self) -> Result<(), Error> {
        self.command(RpcMethod::ReloadConfig, None).await.map(drop)
    }
}

/// A daemon that does not know a method says this.
fn is_too_old(error: &Error) -> bool {
    matches!(error, Error::Rejected(reason) if reason == "undecodable request")
}

fn too_old_for(feature: &str, error: Error) -> Error {
    if is_too_old(&error) {
        Error::Rejected(format!(
            "this daemon predates {feature} — restart it after updating kinhin"
        ))
    } else {
        error
    }
}
