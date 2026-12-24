//! What kinhin measures about itself, as the config wants it. `TelemetryService.shared` in Swift.

use std::sync::Arc;

use kinhin_core::credentials;
use kinhin_domain::DateError;
use kinhin_features::telemetry::{Service, Status, Surroundings};
use kinhin_schema::rpc;

use crate::Workshop;
use crate::dispatch::date;
use crate::workshop::stored;

/// The telemetry of this process, which is kinhin `version`. It is off until it gets a config.
pub(crate) fn service(workshop: &Workshop, version: &str) -> Service {
    let settings = workshop.credentials.clone();
    Service::new(Surroundings {
        log: workshop.log.clone(),
        redactor: Arc::clone(&workshop.redactor),
        clock: Arc::clone(&workshop.clock),
        os: Arc::clone(&workshop.os),
        support: workshop.paths.support().to_owned(),
        environment: settings.environment.clone(),
        version: version.to_owned(),
        place: settings.place(),
        read_token: Arc::new(move |name| stored(settings.clone(), &credentials::Account::telemetry(name))),
    })
}

/// `telemetry_status` on the wire. `TelemetryStatus.disabled` when it is off.
pub(crate) fn on_the_wire(status: Option<Status>) -> Result<rpc::TelemetryStatus, DateError> {
    let is_on = status.is_some();
    let text = |names: Vec<&str>| names.into_iter().map(str::to_owned).collect();
    let mut answer = rpc::TelemetryStatus {
        enabled: is_on,
        endpoints: std::collections::BTreeMap::new(),
        export_failures: 0,
        job_attributes: Vec::new(),
        last_failure: None,
        last_failure_at: None,
        otlp_protocol: None,
        persist: None,
        prometheus: None,
        sampling_ratio: None,
        signals: Vec::new(),
        started_at: None,
    };
    if let Some(status) = status {
        let (failed_at, failure) = status.last_failure.unzip();
        let endpoints = status.endpoints.into_iter();
        answer.endpoints = endpoints.map(|(signal, url)| (signal.to_owned(), url)).collect();
        answer.export_failures = i64::try_from(status.failures).unwrap_or(i64::MAX);
        answer.job_attributes = text(status.job_attributes);
        answer.last_failure = failure;
        answer.last_failure_at = failed_at.map(date).transpose()?.map(Into::into);
        answer.otlp_protocol = Some(status.protocol.to_owned());
        answer.persist = Some(status.persist);
        answer.prometheus = status.prometheus;
        answer.sampling_ratio = Some(status.sampling_ratio);
        answer.signals = text(status.signals);
        answer.started_at = Some(date(status.started_at)?.into());
    }
    Ok(answer)
}

#[cfg(test)]
mod tests {
    use std::time::{Duration, SystemTime};

    use super::*;

    #[test]
    fn a_date_after_9999_is_no_answer() {
        let far = SystemTime::UNIX_EPOCH + Duration::from_secs(300_000_000_001);
        let status = |started_at, failed_at| Status {
            started_at,
            last_failure: Some((failed_at, "refused".to_owned())),
            endpoints: std::collections::BTreeMap::new(),
            failures: 1,
            job_attributes: Vec::new(),
            persist: false,
            prometheus: None,
            protocol: "grpc",
            sampling_ratio: 1.0,
            signals: Vec::new(),
        };
        let now = SystemTime::UNIX_EPOCH;
        assert!(on_the_wire(Some(status(now, now))).is_ok());
        for wrong in [status(far, now), status(now, far)] {
            assert_eq!(on_the_wire(Some(wrong)).unwrap_err(), DateError::OutOfRange);
        }
    }
}
