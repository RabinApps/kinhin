//! `telemetry:`: metrics, traces and logs for other programs.

use std::collections::{BTreeMap, BTreeSet};
use std::io;

use kinhin_domain::HostOs;

use crate::alerts::keychain_name;
use crate::error::Result;
use crate::facts::Facts;
use crate::text::trim_spaces;
use crate::url::Url;
use crate::value::{Choice, choose, double, find, within};
use crate::written;

choice! {
    /// How data is sent to the collector.
    pub enum OtlpProtocol {
        /// OTLP over http.
        HttpProtobuf = "http/protobuf",
        /// OTLP over gRPC.
        Grpc = "grpc",
    }
}

choice! {
    /// One kind of data.
    pub enum Signal {
        /// Numbers over time.
        Metrics = "metrics",
        /// What happened to each job.
        Traces = "traces",
        /// Log lines.
        Logs = "logs",
    }
}

choice! {
    /// Something about a job that is added to its metrics.
    pub enum JobAttribute {
        /// Its repository.
        Repository = "repository",
        /// Its workflow.
        Workflow = "workflow",
    }
}

choice! {
    /// What a line of kinhin's log file looks like.
    pub enum LogFormat {
        /// Plain text.
        Text = "text",
        /// A JSON object.
        Json = "json",
    }
}

choice! {
    /// How much a log line matters.
    pub enum LogLevel {
        /// Details for finding a bug.
        Debug = "debug",
        /// What kinhin does.
        Info = "info",
        /// Something that may need a look.
        Warn = "warn",
        /// Something that failed.
        Error = "error",
    }
}

/// `telemetry:`.
#[derive(Clone, Debug, PartialEq)]
pub struct Telemetry {
    /// `telemetry.enabled`.
    pub enabled: bool,
    /// `telemetry.endpoint`: the URL of the collector, or `None` for the usual one on this machine.
    pub endpoint: Option<String>,
    /// `telemetry.protocol`.
    pub protocol: OtlpProtocol,
    /// `telemetry.export_interval_seconds`: how often data is sent.
    pub export_interval_seconds: i64,
    /// `telemetry.signals`: what is sent.
    pub signals: BTreeSet<Signal>,
    /// `telemetry.resource_attributes`: sent with everything.
    pub resource_attributes: BTreeMap<String, String>,
    /// `telemetry.prometheus_listen`: where metrics can be fetched, if anywhere.
    pub prometheus_listen: Option<ListenAddress>,
    /// `telemetry.log_format`, which counts even when telemetry is off.
    pub log_format: LogFormat,
    /// `telemetry.job_attributes`.
    pub job_attributes: BTreeSet<JobAttribute>,
    /// `telemetry.sampling_ratio`: the share of the jobs whose traces are sent, from 0 to 1.
    pub sampling_ratio: f64,
    /// `telemetry.log_level`: the least that is sent.
    pub log_level: LogLevel,
    /// `telemetry.headers_keychain`: the name the collector's token is stored under, if it wants one.
    pub headers_keychain: Option<String>,
    /// `telemetry.ca_file`: the absolute path of the certificates to trust instead of the system's.
    pub ca_file: Option<String>,
    /// `telemetry.persist`: what could not be sent is kept on disk.
    pub persist: bool,
}

impl Default for Telemetry {
    fn default() -> Self {
        Self {
            enabled: false,
            endpoint: None,
            protocol: OtlpProtocol::HttpProtobuf,
            export_interval_seconds: 60,
            signals: Signal::CASES.iter().map(|(signal, _)| *signal).collect(),
            resource_attributes: BTreeMap::new(),
            prometheus_listen: None,
            log_format: LogFormat::Text,
            job_attributes: BTreeSet::new(),
            sampling_ratio: 1.0,
            log_level: LogLevel::Info,
            headers_keychain: None,
            ca_file: None,
            persist: false,
        }
    }
}

/// An address to listen on.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ListenAddress {
    /// The host name or address, without the brackets of an IPv6 one.
    pub host: String,
    /// The port, which is not 0.
    pub port: u16,
}

impl ListenAddress {
    /// Reads `9464`, `host:9464` or `[::1]:9464`. A port alone is one of this machine only.
    #[must_use]
    pub fn parse(text: &str) -> Option<Self> {
        let text = trim_spaces(text);
        let (host, port) = if let Some(rest) = text.strip_prefix('[') {
            let (host, port) = rest.split_once(']')?;
            (host, port.strip_prefix(':')?)
        } else {
            text.split_once(':').unwrap_or(("127.0.0.1", text))
        };
        let port = port.parse::<u16>().ok().filter(|port| *port > 0)?;
        let is_host = !host.is_empty() && !host.contains(|c: char| c.is_whitespace() || c == '/');
        is_host.then(|| Self {
            host: host.to_owned(),
            port,
        })
    }
}

/// Why the certificates in `telemetry.ca_file` cannot be used.
#[derive(Debug, thiserror::Error)]
#[non_exhaustive]
pub enum CaFileError {
    /// The path depends on where kinhin was started.
    #[error("'{0}' is not an absolute path (use /full/path or ~/path)")]
    NotAbsolute(String),
    /// The file cannot be read.
    #[error("cannot read '{path}': {source}")]
    Unreadable {
        /// The file.
        path: String,
        /// Why not.
        source: io::Error,
    },
    /// There is no certificate in the file.
    #[error("'{0}' contains no PEM certificate (-----BEGIN CERTIFICATE-----)")]
    NoCertificates(String),
    /// Something in the file looks like a certificate but is none.
    #[error("'{0}' contains a certificate that does not parse")]
    InvalidCertificate(String),
    /// This host only trusts the certificates of the system.
    #[error("a custom CA bundle is Mac only; add the CA to the system trust store")]
    UnsupportedHost,
}

pub(crate) fn read(written: Option<&written::Telemetry>, facts: &Facts) -> Result<Telemetry> {
    let default = Telemetry::default();
    let Some(written) = written else { return Ok(default) };
    let endpoint = written.endpoint.as_deref().map(endpoint).transpose()?;
    let protocol = written.protocol.as_deref();
    let protocol = protocol
        .map(|raw| choose(raw, "telemetry.protocol", "http/protobuf or grpc"))
        .transpose()?;
    let interval = export_interval(written)?;
    let signals = set(
        written.signals.as_deref(),
        "telemetry.signals",
        "metrics, traces or logs",
    )?;
    let job_attributes = set(
        written.job_attributes.as_deref(),
        "telemetry.job_attributes",
        "repository or workflow",
    )?;
    let resource_attributes = written.resource_attributes.clone().unwrap_or_default();
    resource_attributes.keys().try_for_each(|key| check_resource_key(key))?;
    let prometheus_listen = written.prometheus_listen.as_deref().map(listen_address).transpose()?;
    let log_format = written.log_format.as_deref();
    let log_format = log_format
        .map(|raw| choose(raw, "telemetry.log_format", "text or json"))
        .transpose()?;
    let sampling_ratio = written.sampling_ratio.unwrap_or(default.sampling_ratio);
    if !(0.0..=1.0).contains(&sampling_ratio) {
        invalid!(
            "telemetry.sampling_ratio must be between 0 and 1, got {}",
            double(sampling_ratio)
        );
    }
    let log_level = written.log_level.as_deref();
    let levels = "debug, info, warn or error";
    let log_level = log_level
        .map(|raw| choose(raw, "telemetry.log_level", levels))
        .transpose()?;
    let headers_keychain = written.headers_keychain.as_deref();
    let headers_keychain = headers_keychain
        .map(|raw| keychain_name(raw, "telemetry.headers_keychain"))
        .transpose()?;
    let ca_file = written.ca_file.as_deref().map(|raw| ca_file(raw, facts)).transpose()?;
    let signals = signals.unwrap_or(default.signals);
    if prometheus_listen.is_some() && !signals.contains(&Signal::Metrics) {
        invalid!("telemetry.prometheus_listen serves metrics: add 'metrics' to telemetry.signals");
    }
    Ok(Telemetry {
        enabled: written.enabled.unwrap_or(default.enabled),
        endpoint,
        protocol: protocol.unwrap_or(default.protocol),
        export_interval_seconds: interval.unwrap_or(default.export_interval_seconds),
        signals,
        resource_attributes,
        prometheus_listen,
        log_format: log_format.unwrap_or(default.log_format),
        job_attributes: job_attributes.unwrap_or_default(),
        sampling_ratio,
        log_level: log_level.unwrap_or(default.log_level),
        headers_keychain,
        ca_file,
        persist: written.persist.unwrap_or(default.persist),
    })
}

fn endpoint(raw: &str) -> Result<String> {
    let endpoint = trim_spaces(raw);
    if !Url::parse(endpoint).is_some_and(|url| url.is_http() || url.is_https()) {
        invalid!("telemetry.endpoint must be an http or https URL, got '{raw}'");
    }
    Ok(endpoint.to_owned())
}

/// The interval, which has two names.
fn export_interval(written: &written::Telemetry) -> Result<Option<i64>> {
    let (interval, alias) = (written.export_interval_seconds, written.export_interval);
    if interval.is_some() && alias.is_some() && interval != alias {
        invalid!(
            "telemetry.export_interval and telemetry.export_interval_seconds disagree; keep export_interval_seconds"
        );
    }
    within(
        interval.or(alias),
        &(1..=3600),
        "telemetry.export_interval_seconds",
        " seconds",
    )
}

/// The values of a list whose order does not matter.
fn set<T: Choice + Ord>(raw: Option<&[String]>, key: &str, expected: &str) -> Result<Option<BTreeSet<T>>> {
    let Some(raw) = raw else { return Ok(None) };
    let mut values = BTreeSet::new();
    for name in raw {
        let Some(value) = find(name) else {
            invalid!("{key} entries must be {expected}, got '{name}'");
        };
        values.insert(value);
    }
    Ok(Some(values))
}

fn check_resource_key(key: &str) -> Result<()> {
    if key.is_empty() || key.contains(char::is_whitespace) {
        invalid!("telemetry.resource_attributes has an invalid key '{key}'");
    }
    if matches!(key, "service.name" | "service.version") || key.starts_with("telemetry.sdk.") {
        invalid!(
            "telemetry.resource_attributes cannot set '{key}': kinhin owns the service identity (service.name, \
             service.version, telemetry.sdk.*)"
        );
    }
    Ok(())
}

fn listen_address(raw: &str) -> Result<ListenAddress> {
    let Some(address) = ListenAddress::parse(raw) else {
        invalid!("telemetry.prometheus_listen must be a port or host:port (for example 127.0.0.1:9464), got '{raw}'");
    };
    Ok(address)
}

/// The absolute path of the file, which has to be good now rather than when the first data is sent.
fn ca_file(raw: &str, facts: &Facts) -> Result<String> {
    if facts.host.os != HostOs::MacOs {
        return Err(CaFileError::UnsupportedHost.into());
    }
    let raw = trim_spaces(raw);
    let path = facts.expand(raw);
    if !path.starts_with('/') {
        return Err(CaFileError::NotAbsolute(raw.to_owned()).into());
    }
    facts.probe.check_ca_file(&path)?;
    Ok(path)
}
