//! `telemetry:`.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_config::{JobAttribute, ListenAddress, LogFormat, LogLevel, OtlpProtocol, Signal, Telemetry};
use kinhin_domain::HostOs;

use crate::support::{Disk, assert_loads, assert_refused, assert_refused_on, config, load_with};

fn telemetry(keys: &str) -> Telemetry {
    config(&format!("telemetry: {{{keys}}}")).telemetry
}

// Swift: TelemetryConfigTests.testOffByDefault, testEveryKeyParses, TelemetryExporterKeysTests,
// TelemetryConfigKeyTests.testJobAttributesParseAndValidate.
#[test]
fn the_section_is_read_and_has_defaults() {
    let default = Telemetry {
        enabled: false,
        endpoint: None,
        protocol: OtlpProtocol::HttpProtobuf,
        export_interval_seconds: 60,
        signals: BTreeSet::from([Signal::Metrics, Signal::Traces, Signal::Logs]),
        resource_attributes: BTreeMap::new(),
        prometheus_listen: None,
        log_format: LogFormat::Text,
        job_attributes: BTreeSet::new(),
        sampling_ratio: 1.0,
        log_level: LogLevel::Info,
        headers_keychain: None,
        ca_file: None,
        persist: false,
    };
    assert_eq!(telemetry(""), default);
    assert_eq!(config("labels: [x]").telemetry, default);
    let full = Telemetry {
        enabled: true,
        endpoint: Some("https://collector.example.com:4317".to_owned()),
        protocol: OtlpProtocol::Grpc,
        export_interval_seconds: 15,
        signals: BTreeSet::from([Signal::Metrics]),
        resource_attributes: BTreeMap::from([("deployment.environment".to_owned(), "lab".to_owned())]),
        prometheus_listen: Some(ListenAddress {
            host: "0.0.0.0".to_owned(),
            port: 9464,
        }),
        log_format: LogFormat::Json,
        job_attributes: BTreeSet::from([JobAttribute::Repository, JobAttribute::Workflow]),
        sampling_ratio: 0.1,
        log_level: LogLevel::Warn,
        headers_keychain: Some("grafana-cloud".to_owned()),
        ca_file: Some("/certs/ca.pem".to_owned()),
        persist: true,
    };
    let keys = "enabled: true, endpoint: ' https://collector.example.com:4317', protocol: grpc, export_interval: 15, \
                signals: [metrics, metrics], resource_attributes: {deployment.environment: lab}, prometheus_listen: \
                '0.0.0.0:9464', log_format: json, job_attributes: [workflow, repository], sampling_ratio: 0.1, \
                log_level: warn, headers_keychain: ' grafana-cloud ', ca_file: /certs/ca.pem, persist: true";
    assert_eq!(telemetry(keys), full);
}

// Swift: TelemetryConfigKeyTests.testExportIntervalSecondsIsTheKeyAndExportIntervalIsAnAlias.
#[test]
fn the_interval_has_two_names() {
    assert_eq!(telemetry("export_interval_seconds: 30").export_interval_seconds, 30);
    assert_eq!(telemetry("export_interval: 45").export_interval_seconds, 45);
    let both = telemetry("export_interval: 20, export_interval_seconds: 20");
    assert_eq!(both.export_interval_seconds, 20);
}

// Swift: TelemetryConfigTests.testBareListenPortBindsLoopback.
#[test]
fn a_port_alone_is_for_this_machine_only() {
    let address = |host: &str, port: u16| {
        Some(ListenAddress {
            host: host.to_owned(),
            port,
        })
    };
    for (text, expected) in [
        ("9464", address("127.0.0.1", 9464)),
        (" metrics.lan:1 ", address("metrics.lan", 1)),
        ("[::1]:9000", address("::1", 9000)),
        (":9000", None),
        ("[]:9000", None),
        ("[::1:9000", None),
        ("[::1]9000", None),
        ("::1:9000", None),
        ("a b:9000", None),
        ("a/b:9000", None),
        ("0", None),
        ("h:65536", None),
        ("", None),
    ] {
        assert_eq!(ListenAddress::parse(text), expected, "{text}");
    }
}

// Swift: TelemetryConfigTests.testBadValuesAreRejectedByName, testServiceIdentityCannotBeSetByConfig,
// TelemetryExporterKeysTests' rejections.
#[test]
fn a_bad_section_is_refused() {
    assert_loads(&["telemetry: {sampling_ratio: 0}", "telemetry: {signals: [logs]}"]);
    assert_refused(&[
        (
            "telemetry: {endpoint: not a url}",
            "telemetry.endpoint must be an http or https URL, got 'not a url'",
        ),
        (
            "telemetry: {endpoint: 'ftp://host'}",
            "telemetry.endpoint must be an http or https URL, got 'ftp://host'",
        ),
        (
            "telemetry: {protocol: carrier-pigeon}",
            "telemetry.protocol must be http/protobuf or grpc, got 'carrier-pigeon'",
        ),
        (
            "telemetry: {export_interval: 0}",
            "telemetry.export_interval_seconds must be between 1 and 3600 seconds, got 0",
        ),
        (
            "telemetry: {export_interval_seconds: 99999}",
            "telemetry.export_interval_seconds must be between 1 and 3600 seconds, got 99999",
        ),
        (
            "telemetry: {export_interval: 20, export_interval_seconds: 30}",
            "telemetry.export_interval and telemetry.export_interval_seconds disagree; keep export_interval_seconds",
        ),
        (
            "telemetry: {signals: [metrics, spans]}",
            "telemetry.signals entries must be metrics, traces or logs, got 'spans'",
        ),
        (
            "telemetry: {job_attributes: [branch]}",
            "telemetry.job_attributes entries must be repository or workflow, got 'branch'",
        ),
        (
            "telemetry: {resource_attributes: {service.name: x}}",
            "telemetry.resource_attributes cannot set 'service.name': kinhin owns the service identity \
             (service.name, service.version, telemetry.sdk.*)",
        ),
        (
            "telemetry: {resource_attributes: {service.version: x}}",
            "telemetry.resource_attributes cannot set 'service.version': kinhin owns the service identity \
             (service.name, service.version, telemetry.sdk.*)",
        ),
        (
            "telemetry: {resource_attributes: {telemetry.sdk.language: x}}",
            "telemetry.resource_attributes cannot set 'telemetry.sdk.language': kinhin owns the service identity \
             (service.name, service.version, telemetry.sdk.*)",
        ),
        (
            "telemetry: {resource_attributes: {a b: x}}",
            "telemetry.resource_attributes has an invalid key 'a b'",
        ),
        (
            "telemetry: {resource_attributes: {'': x}}",
            "telemetry.resource_attributes has an invalid key ''",
        ),
        (
            "telemetry: {prometheus_listen: nowhere}",
            "telemetry.prometheus_listen must be a port or host:port (for example 127.0.0.1:9464), got 'nowhere'",
        ),
        (
            "telemetry: {signals: [traces], prometheus_listen: 9464}",
            "telemetry.prometheus_listen serves metrics: add 'metrics' to telemetry.signals",
        ),
        (
            "telemetry: {log_format: xml}",
            "telemetry.log_format must be text or json, got 'xml'",
        ),
        (
            "telemetry: {sampling_ratio: 1.5}",
            "telemetry.sampling_ratio must be between 0 and 1, got 1.5",
        ),
        (
            "telemetry: {sampling_ratio: -1}",
            "telemetry.sampling_ratio must be between 0 and 1, got -1.0",
        ),
        (
            "telemetry: {log_level: loud}",
            "telemetry.log_level must be debug, info, warn or error, got 'loud'",
        ),
        (
            "telemetry: {headers_keychain: ''}",
            "telemetry.headers_keychain must be a Keychain account name of letters, digits, '.', '_' or '-' (at most \
             128 characters), got ''",
        ),
        (
            "telemetry: {enable: true}",
            "unknown key 'telemetry.enable' — did you mean 'telemetry.enabled'?. Unknown keys are rejected so a typo \
             cannot silently fall back to a default; remove the key, or prefix a top-level note with 'x-'",
        ),
    ]);
}

// Swift: TelemetryExporterKeysTests, for `ca_file`, and TelemetryTLSTests for the texts.
#[test]
fn the_certificates_are_checked_at_once() {
    assert_eq!(
        telemetry("ca_file: /certs/ca.pem").ca_file.as_deref(),
        Some("/certs/ca.pem")
    );
    let in_home = load_with("telemetry: {ca_file: ' ~/ca.pem '}", HostOs::MacOs, &Disk::default());
    // The home folder of the test's Mac has none.
    assert_eq!(
        in_home.unwrap_err().to_string(),
        "config: telemetry.ca_file: cannot read '/Users/me/ca.pem': entity not found"
    );
    assert_refused(&[
        (
            "telemetry: {ca_file: relative/ca.pem}",
            "telemetry.ca_file: 'relative/ca.pem' is not an absolute path (use /full/path or ~/path)",
        ),
        (
            "telemetry: {ca_file: '~other/ca.pem'}",
            "telemetry.ca_file: '~other/ca.pem' is not an absolute path (use /full/path or ~/path)",
        ),
        (
            "telemetry: {ca_file: /certs/empty.pem}",
            "telemetry.ca_file: '/certs/empty.pem' contains no PEM certificate (-----BEGIN CERTIFICATE-----)",
        ),
        (
            "telemetry: {ca_file: /certs/broken.pem}",
            "telemetry.ca_file: '/certs/broken.pem' contains a certificate that does not parse",
        ),
    ]);
    for os in [HostOs::Linux, HostOs::Windows] {
        assert_refused_on(
            os,
            &[(
                "docker: {image: i}\ntelemetry: {ca_file: /certs/ca.pem}",
                "telemetry.ca_file: a custom CA bundle is Mac only; add the CA to the system trust store",
            )],
        );
    }
}
