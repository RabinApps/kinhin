//! What to send where. `TelemetrySettings.swift`.

use std::collections::{BTreeMap, BTreeSet};
use std::fmt;
use std::path::PathBuf;
use std::time::Duration;

use kinhin_config::{JobAttribute, ListenAddress, LogLevel, OtlpProtocol, Signal, Telemetry};
use kinhin_core::credentials::Environment;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{HostArch, HostFacts, HostOs};
use percent_encoding::percent_decode_str;
use reqwest::Url;
use reqwest::header::{AUTHORIZATION, HeaderMap, HeaderName, HeaderValue};

use crate::alerts::ReadToken;

/// `telemetry:` with the standard variables of OpenTelemetry applied. Two are equal when nothing has to be started anew.
#[derive(Clone, PartialEq)]
pub struct Settings {
    pub(super) protocol: OtlpProtocol,
    /// Where each signal goes that is sent. For HTTP with the path of the signal.
    pub(super) endpoints: BTreeMap<Signal, Url>,
    /// Sent along. They are secrets.
    pub(super) headers: HeaderMap,
    pub(super) interval: Duration,
    /// Says who sends.
    pub(super) resource: BTreeMap<String, String>,
    pub(super) prometheus: Option<ListenAddress>,
    pub(super) job_attributes: BTreeSet<JobAttribute>,
    pub(super) sampler: Sampler,
    pub(super) log_level: LogLevel,
    pub(super) ca_file: Option<PathBuf>,
    pub(super) persist: bool,
}

/// What the machine and the process say.
pub(super) struct Facts<'a> {
    pub(super) environment: &'a Environment,
    pub(super) host: &'a str,
    pub(super) machine: HostFacts,
    pub(super) version: &'a str,
    /// Reads the token that is stored under a name.
    pub(super) read_token: &'a ReadToken,
    /// Where the tokens are.
    pub(super) place: &'a str,
    /// Learns every header.
    pub(super) redactor: &'a LogRedactor,
}

impl Facts<'_> {
    /// The variable `name`, unless it is blank.
    fn variable(&self, name: &str) -> Option<String> {
        let value = self.environment.value(name)?.to_string_lossy();
        let value = value.trim();
        (!value.is_empty()).then(|| value.to_owned())
    }
}

/// Which traces are recorded. That is decided once for each.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Sampler {
    name: &'static str,
    ratio: f64,
}

impl Sampler {
    /// Records every trace.
    pub const ALWAYS: Self = Self {
        name: "always_on",
        ratio: 1.0,
    };
    /// Records none.
    pub const NEVER: Self = Self {
        name: "always_off",
        ratio: 0.0,
    };

    /// From `telemetry.sampling_ratio`.
    pub(super) fn of_ratio(ratio: f64) -> Self {
        if ratio >= 1.0 {
            Self::ALWAYS
        } else if ratio <= 0.0 {
            Self::NEVER
        } else {
            Self {
                name: "parentbased_traceidratio",
                ratio,
            }
        }
    }

    /// The share of the traces that are recorded.
    #[must_use]
    pub const fn ratio(self) -> f64 {
        self.ratio
    }

    /// Whether the trace `id` is recorded. The ids are random, so the first bytes of them are too.
    pub(super) fn takes(self, id: [u8; 16]) -> bool {
        let [a, b, c, d, ..] = id;
        f64::from(u32::from_be_bytes([a, b, c, d])) < self.ratio * (f64::from(u32::MAX) + 1.0)
    }
}

impl fmt::Display for Sampler {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        let is_a_part = self.ratio > 0.0 && self.ratio < 1.0;
        let ratio = is_a_part.then(|| format!("({})", self.ratio));
        write!(formatter, "{}{}", self.name, ratio.unwrap_or_default())
    }
}

/// The settings, or `None` when telemetry is off, and what was ignored on the way.
#[derive(Default)]
pub(super) struct Resolved {
    pub(super) settings: Option<Settings>,
    pub(super) warnings: Vec<String>,
}

impl Resolved {
    /// The environment wins over the config, but it never turns telemetry on. `OTEL_SDK_DISABLED=true` turns it off.
    pub(super) fn new(config: &Telemetry, facts: &Facts<'_>) -> Self {
        let is_disabled = facts.variable("OTEL_SDK_DISABLED");
        if !config.enabled || is_disabled.is_some_and(|value| value.eq_ignore_ascii_case("true")) {
            return Self::default();
        }
        let mut warnings = Vec::new();
        let protocol = protocol(config, facts, &mut warnings);
        let signals = signals(config, facts);
        let endpoints = endpoints(config, facts, protocol, &signals, &mut warnings);
        let ca_file = facts.variable("OTEL_EXPORTER_OTLP_CERTIFICATE");
        let ca_file = ca_file.or_else(|| config.ca_file.clone()).map(PathBuf::from);
        if ca_file.is_some() && !endpoints.values().any(|url| url.scheme() == "https") {
            warnings.push("the collector CA file has no effect: no telemetry endpoint uses https".to_owned());
        }
        let settings = Settings {
            protocol,
            headers: headers(config, facts, &mut warnings),
            interval: interval(config, facts, &mut warnings),
            resource: resource(config, facts, &mut warnings),
            prometheus: config
                .prometheus_listen
                .clone()
                .filter(|_| signals.contains(&Signal::Metrics)),
            job_attributes: config.job_attributes.clone(),
            sampler: sampler(config, facts, &mut warnings),
            log_level: config.log_level,
            persist: config.persist,
            endpoints,
            ca_file,
        };
        Self {
            settings: Some(settings),
            warnings,
        }
    }
}

fn protocol(config: &Telemetry, facts: &Facts<'_>, warnings: &mut Vec<String>) -> OtlpProtocol {
    let Some(raw) = facts.variable("OTEL_EXPORTER_OTLP_PROTOCOL") else {
        return config.protocol;
    };
    let known = [OtlpProtocol::HttpProtobuf, OtlpProtocol::Grpc];
    known.into_iter().find(|it| it.as_str() == raw).unwrap_or_else(|| {
        warnings.push(format!(
            "OTEL_EXPORTER_OTLP_PROTOCOL '{raw}' is not http/protobuf or grpc; ignored"
        ));
        config.protocol
    })
}

/// The variables of a signal: what takes it out, and where it goes.
const fn variables(signal: Signal) -> (&'static str, &'static str) {
    match signal {
        Signal::Metrics => ("OTEL_METRICS_EXPORTER", "OTEL_EXPORTER_OTLP_METRICS_ENDPOINT"),
        Signal::Traces => ("OTEL_TRACES_EXPORTER", "OTEL_EXPORTER_OTLP_TRACES_ENDPOINT"),
        Signal::Logs => ("OTEL_LOGS_EXPORTER", "OTEL_EXPORTER_OTLP_LOGS_ENDPOINT"),
    }
}

fn signals(config: &Telemetry, facts: &Facts<'_>) -> BTreeSet<Signal> {
    let is_off = |signal: Signal| {
        let exporter = facts.variable(variables(signal).0);
        exporter.is_some_and(|value| value.eq_ignore_ascii_case("none"))
    };
    config
        .signals
        .iter()
        .copied()
        .filter(|signal| !is_off(*signal))
        .collect()
}

fn endpoints(
    config: &Telemetry,
    facts: &Facts<'_>,
    protocol: OtlpProtocol,
    signals: &BTreeSet<Signal>,
    warnings: &mut Vec<String>,
) -> BTreeMap<Signal, Url> {
    let base = facts
        .variable("OTEL_EXPORTER_OTLP_ENDPOINT")
        .or_else(|| config.endpoint.clone())
        .and_then(|raw| {
            let url = address(&raw);
            if url.is_none() {
                let text = "telemetry endpoint is not an http or https URL; using the default collector address";
                warnings.push(text.to_owned());
            }
            url
        })
        .or_else(|| Url::parse(default_collector(protocol)).ok());
    let endpoint = |signal: Signal| {
        let name = variables(signal).1;
        if let Some(raw) = facts.variable(name) {
            let url = address(&raw);
            if url.is_some() {
                return url;
            }
            warnings.push(format!("{name} is not an http or https URL; ignored"));
        }
        base.clone().map(|mut url| {
            // With gRPC only the machine and the port count.
            if protocol == OtlpProtocol::HttpProtobuf {
                let path = format!("{}/v1/{}", url.path().trim_end_matches('/'), signal.as_str());
                url.set_path(&path);
            }
            url
        })
    };
    let found = signals.iter().copied().map(endpoint).collect::<Vec<_>>();
    let found = signals.iter().copied().zip(found);
    found.filter_map(|(signal, url)| url.map(|url| (signal, url))).collect()
}

fn address(raw: &str) -> Option<Url> {
    let url = Url::parse(raw).ok()?;
    let is_web = matches!(url.scheme(), "http" | "https") && url.has_host();
    is_web.then_some(url)
}

/// The collector on this machine, at the usual port of the protocol.
const fn default_collector(protocol: OtlpProtocol) -> &'static str {
    match protocol {
        OtlpProtocol::HttpProtobuf => "http://localhost:4318",
        OtlpProtocol::Grpc => "http://localhost:4317",
    }
}

fn interval(config: &Telemetry, facts: &Facts<'_>, warnings: &mut Vec<String>) -> Duration {
    if let Some(raw) = facts.variable("OTEL_METRIC_EXPORT_INTERVAL") {
        let milliseconds = raw.parse::<u64>().ok();
        if let Some(milliseconds) = milliseconds.filter(|it| (1_000..=3_600_000).contains(it)) {
            return Duration::from_millis(milliseconds);
        }
        warnings.push(format!(
            "OTEL_METRIC_EXPORT_INTERVAL '{raw}' is not 1000-3600000 ms; ignored"
        ));
    }
    Duration::from_secs(u64::try_from(config.export_interval_seconds).unwrap_or(60))
}

/// `k1=v1,k2=v2` with values in percent encoding.
fn pairs(raw: Option<String>) -> Vec<(String, String)> {
    let raw = raw.unwrap_or_default();
    let pairs = raw.split(',').filter_map(|pair| pair.split_once('='));
    let pairs = pairs.map(|(key, value)| (key.trim().to_owned(), percent_decode_str(value.trim())));
    pairs
        .filter(|(key, _)| !key.is_empty())
        .map(|(key, value)| (key, value.decode_utf8_lossy().into_owned()))
        .collect()
}

/// The headers of the environment, and the stored token unless they sign in already. A problem never quotes a value.
fn headers(config: &Telemetry, facts: &Facts<'_>, warnings: &mut Vec<String>) -> HeaderMap {
    let mut headers = HeaderMap::new();
    let mut add = |name: &str, value: &str| {
        facts.redactor.register_secret(value);
        let name = HeaderName::from_bytes(name.as_bytes()).ok();
        let is_added = name.zip(HeaderValue::from_str(value).ok()).map(|(name, mut value)| {
            value.set_sensitive(true);
            headers.insert(name, value);
        });
        is_added.is_some()
    };
    for (name, value) in pairs(facts.variable("OTEL_EXPORTER_OTLP_HEADERS")) {
        if !add(&name, &value) {
            warnings.push(format!("OTEL_EXPORTER_OTLP_HEADERS: '{name}' is not a header; ignored"));
        }
    }
    let Some(account) = &config.headers_keychain else {
        return headers;
    };
    if headers.contains_key(AUTHORIZATION) {
        return headers;
    }
    let problem = match (facts.read_token)(account) {
        Ok(token) => {
            let token = token.filter(|token| !token.expose().is_empty());
            let Some(token) = token else {
                warnings.push(format!(
                    "telemetry.headers_keychain: no token stored for '{account}'; exporting without an Authorization \
                     header"
                ));
                return headers;
            };
            facts.redactor.register_secret(token.expose());
            let value = HeaderValue::from_str(&format!("Bearer {}", token.expose()));
            value
                .map(|mut value| {
                    value.set_sensitive(true);
                    headers.insert(AUTHORIZATION, value);
                })
                .err()
                .map(|_| format!("the token stored for '{account}' cannot be sent in a header"))
        }
        Err(why) => Some(format!("could not read '{account}' from {} ({why})", facts.place)),
    };
    warnings
        .extend(problem.map(|problem| {
            format!("telemetry.headers_keychain: {problem}; exporting without an Authorization header")
        }));
    headers
}

/// `OTEL_TRACES_SAMPLER` and its argument, over `telemetry.sampling_ratio`.
fn sampler(config: &Telemetry, facts: &Facts<'_>, warnings: &mut Vec<String>) -> Sampler {
    let configured = Sampler::of_ratio(config.sampling_ratio);
    let Some(raw) = facts.variable("OTEL_TRACES_SAMPLER") else {
        return configured;
    };
    let name = match raw.to_ascii_lowercase().as_str() {
        "always_on" | "parentbased_always_on" => return Sampler::ALWAYS,
        "always_off" | "parentbased_always_off" => return Sampler::NEVER,
        "traceidratio" => "traceidratio",
        "parentbased_traceidratio" => "parentbased_traceidratio",
        _ => {
            warnings.push(format!(
                "OTEL_TRACES_SAMPLER '{raw}' is not always_on, always_off, traceidratio or parentbased_traceidratio; \
                 ignored"
            ));
            return configured;
        }
    };
    let Some(text) = facts.variable("OTEL_TRACES_SAMPLER_ARG") else {
        warnings.push(format!(
            "OTEL_TRACES_SAMPLER '{raw}' needs OTEL_TRACES_SAMPLER_ARG (0-1); ignored"
        ));
        return configured;
    };
    let ratio = text.parse::<f64>().ok().filter(|ratio| (0.0..=1.0).contains(ratio));
    let Some(ratio) = ratio else {
        warnings.push(format!(
            "OTEL_TRACES_SAMPLER_ARG '{text}' is not a number from 0 to 1; sampler ignored"
        ));
        return configured;
    };
    Sampler { name, ratio }
}

/// Who sends: what the machine says, then the config, then the environment. That it is kinhin is not up to them.
fn resource(config: &Telemetry, facts: &Facts<'_>, warnings: &mut Vec<String>) -> BTreeMap<String, String> {
    let system = match facts.machine.os {
        HostOs::MacOs => "darwin",
        HostOs::Linux => "linux",
        HostOs::Windows => "windows",
    };
    let processor = match facts.machine.arch {
        HostArch::Arm64 => "arm64",
        HostArch::X86_64 => "amd64",
    };
    let known = [
        ("host.name", facts.host),
        ("host.arch", processor),
        ("os.type", system),
        ("os.version", &facts.machine.os_version.to_string()),
        ("service.instance.id", facts.host),
    ];
    let known = known.map(|(key, value)| (key.to_owned(), value.to_owned()));
    let mut resource = BTreeMap::from(known);
    resource.extend(config.resource_attributes.clone());
    for (key, value) in pairs(facts.variable("OTEL_RESOURCE_ATTRIBUTES")) {
        if matches!(key.as_str(), "service.name" | "service.version") || key.starts_with("telemetry.sdk.") {
            warnings.push(format!(
                "OTEL_RESOURCE_ATTRIBUTES cannot set '{key}': kinhin owns the service identity"
            ));
        } else {
            resource.insert(key, value);
        }
    }
    if facts.variable("OTEL_SERVICE_NAME").is_some() {
        warnings.push("OTEL_SERVICE_NAME is not honoured: the service name is always kinhin".to_owned());
    }
    let own = [
        ("service.name", "kinhin"),
        ("service.version", facts.version),
        ("telemetry.sdk.name", "kinhin"),
        ("telemetry.sdk.language", "rust"),
        ("telemetry.sdk.version", facts.version),
    ];
    resource.extend(own.map(|(key, value)| (key.to_owned(), value.to_owned())));
    resource
}

/// `url` without what can be secret in it.
pub(super) fn shown(url: &Url) -> String {
    let mut url = url.clone();
    // Both only fail for an address without a machine, which has no user either.
    let _ = (url.set_username(""), url.set_password(None));
    url.set_query(None);
    url.set_fragment(None);
    url.to_string()
}

impl fmt::Display for Settings {
    /// One line for the log, without any secret.
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        let names: Vec<_> = self.endpoints.keys().map(|signal| signal.as_str()).collect();
        let endpoints = self.endpoints.iter();
        let endpoints = endpoints.map(|(signal, url)| format!("{}={}", signal.as_str(), shown(url)));
        let has = |signal| self.endpoints.contains_key(&signal);
        let parts = [
            (!self.headers.is_empty()).then(|| format!("headers={} set", self.headers.len())),
            has(Signal::Traces).then(|| format!("sampler={}", self.sampler)),
            has(Signal::Logs).then(|| format!("log_level={}", self.log_level.as_str())),
            self.ca_file.as_ref().map(|_| "ca=custom".to_owned()),
            self.persist.then(|| "persist=on".to_owned()),
            self.prometheus
                .as_ref()
                .map(|address| format!("prometheus={}:{}", address.host, address.port)),
        ];
        let parts: Vec<_> = endpoints.chain(parts.into_iter().flatten()).collect();
        write!(
            formatter,
            "telemetry enabled protocol={} signals={} interval={}s {}",
            self.protocol.as_str(),
            names.join(","),
            self.interval.as_secs(),
            parts.join(" ")
        )
    }
}

#[cfg(test)]
mod tests;
