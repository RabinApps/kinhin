//! `TelemetrySettingsTests` and `TelemetryResolverTests` in Swift.

use kinhin_domain::{OsVersion, Secret};

use super::*;

const PLACE: &str = "the token file";

fn enabled() -> Telemetry {
    Telemetry {
        enabled: true,
        ..Telemetry::default()
    }
}

/// `good` has a token, `odd` one that fits in no header, and that of `locked` cannot be read.
fn stored(name: &str) -> Result<Option<Secret<String>>, String> {
    match name {
        "good" => Ok(Some(Secret::new("collector-token".to_owned()))),
        "odd" => Ok(Some(Secret::new("two\nlines".to_owned()))),
        "blank" => Ok(Some(Secret::new(String::new()))),
        "locked" => Err("it is locked".to_owned()),
        _ => Ok(None),
    }
}

fn resolve_on(os: HostOs, arch: HostArch, config: &Telemetry, environment: &[(&str, &str)]) -> Resolved {
    let facts = Facts {
        environment: &environment.iter().copied().collect(),
        host: "mini",
        machine: HostFacts {
            os,
            arch,
            memory_gb: 8,
            os_version: OsVersion {
                major: 26,
                minor: 1,
                patch: 2,
            },
        },
        version: "1.2.3",
        read_token: &stored,
        place: PLACE,
        redactor: &LogRedactor::new().unwrap(),
    };
    Resolved::new(config, &facts)
}

fn resolve(config: &Telemetry, environment: &[(&str, &str)]) -> (Settings, Vec<String>) {
    let resolved = resolve_on(HostOs::Linux, HostArch::X86_64, config, environment);
    (resolved.settings.unwrap(), resolved.warnings)
}

fn addresses(settings: &Settings) -> Vec<&str> {
    settings.endpoints.values().map(Url::as_str).collect()
}

#[test]
fn only_the_config_turns_it_on() {
    let is_on = |config: &Telemetry, environment: &[(&str, &str)]| {
        let resolved = resolve_on(HostOs::Linux, HostArch::X86_64, config, environment);
        resolved.settings.is_some()
    };
    let endpoint = ("OTEL_EXPORTER_OTLP_ENDPOINT", "http://collector:4318");
    assert!(!is_on(&Telemetry::default(), &[endpoint]));
    assert!(is_on(&enabled(), &[("OTEL_SDK_DISABLED", "false")]));
    assert!(!is_on(&enabled(), &[("OTEL_SDK_DISABLED", " TRUE ")]));
}

#[test]
fn without_more_it_all_goes_to_this_machine() {
    let (settings, warnings) = resolve(&enabled(), &[]);
    assert_eq!(warnings, [""; 0]);
    let local = |port: u16, paths: [&str; 3]| paths.map(|path| format!("http://localhost:{port}/{path}"));
    assert_eq!(
        addresses(&settings),
        local(4318, ["v1/metrics", "v1/traces", "v1/logs"])
    );
    assert_eq!(settings.interval, Duration::from_mins(1));
    assert_eq!(settings.sampler, Sampler::ALWAYS);
    let grpc = Telemetry {
        protocol: OtlpProtocol::Grpc,
        ..enabled()
    };
    assert_eq!(addresses(&resolve(&grpc, &[]).0), local(4317, [""; 3]));
}

#[test]
fn the_environment_wins_over_the_config() {
    let config = Telemetry {
        endpoint: Some("https://collector.example.com/otlp/?token=1".to_owned()),
        ..enabled()
    };
    let (settings, _) = resolve(&config, &[]);
    assert_eq!(
        addresses(&settings)[0],
        "https://collector.example.com/otlp/v1/metrics?token=1"
    );
    let (settings, warnings) = resolve(
        &config,
        &[
            ("OTEL_EXPORTER_OTLP_ENDPOINT", "http://env:4318"),
            ("OTEL_EXPORTER_OTLP_TRACES_ENDPOINT", "http://traces/own"),
            ("OTEL_LOGS_EXPORTER", "None"),
            ("OTEL_METRICS_EXPORTER", "otlp"),
            ("OTEL_METRIC_EXPORT_INTERVAL", "1500"),
            ("OTEL_EXPORTER_OTLP_CERTIFICATE", "/ca.pem"),
        ],
    );
    assert_eq!(
        addresses(&settings),
        ["http://env:4318/v1/metrics", "http://traces/own"]
    );
    assert_eq!(settings.interval, Duration::from_millis(1_500));
    assert_eq!(settings.ca_file, Some("/ca.pem".into()));
    assert_eq!(
        warnings,
        ["the collector CA file has no effect: no telemetry endpoint uses https"]
    );
    let (settings, warnings) = resolve(&enabled(), &[("OTEL_EXPORTER_OTLP_PROTOCOL", "grpc")]);
    assert_eq!((settings.protocol, warnings.len()), (OtlpProtocol::Grpc, 0));
}

#[test]
fn what_is_of_no_use_is_ignored_with_a_word() {
    let config = Telemetry {
        endpoint: Some("ftp://nowhere".to_owned()),
        ..enabled()
    };
    let environment = [
        ("OTEL_EXPORTER_OTLP_PROTOCOL", "pigeon"),
        ("OTEL_EXPORTER_OTLP_LOGS_ENDPOINT", "nonsense"),
        ("OTEL_METRIC_EXPORT_INTERVAL", "5"),
        ("OTEL_EXPORTER_OTLP_HEADERS", "bad name=secret-value"),
        ("OTEL_TRACES_SAMPLER", "dice"),
        (
            "OTEL_RESOURCE_ATTRIBUTES",
            "service.name=other,telemetry.sdk.name=x,team=ci%20a,=x,y",
        ),
        ("OTEL_SERVICE_NAME", "other"),
    ];
    let (settings, warnings) = resolve(&config, &environment);
    assert_eq!(
        warnings,
        [
            "OTEL_EXPORTER_OTLP_PROTOCOL 'pigeon' is not http/protobuf or grpc; ignored",
            "telemetry endpoint is not an http or https URL; using the default collector address",
            "OTEL_EXPORTER_OTLP_LOGS_ENDPOINT is not an http or https URL; ignored",
            "OTEL_EXPORTER_OTLP_HEADERS: 'bad name' is not a header; ignored",
            "OTEL_METRIC_EXPORT_INTERVAL '5' is not 1000-3600000 ms; ignored",
            "OTEL_RESOURCE_ATTRIBUTES cannot set 'service.name': kinhin owns the service identity",
            "OTEL_RESOURCE_ATTRIBUTES cannot set 'telemetry.sdk.name': kinhin owns the service identity",
            "OTEL_SERVICE_NAME is not honoured: the service name is always kinhin",
            "OTEL_TRACES_SAMPLER 'dice' is not always_on, always_off, traceidratio or parentbased_traceidratio; ignored",
        ]
    );
    assert_eq!(addresses(&settings).last(), Some(&"http://localhost:4318/v1/logs"));
    assert_eq!(settings.resource["team"], "ci a");
}

#[test]
fn the_resource_says_who_sends() {
    let config = Telemetry {
        resource_attributes: [("host.name".to_owned(), "lab".to_owned())].into(),
        ..enabled()
    };
    for (os, arch, expected) in [
        (HostOs::MacOs, HostArch::Arm64, ["darwin", "arm64"]),
        (HostOs::Linux, HostArch::X86_64, ["linux", "amd64"]),
        (HostOs::Windows, HostArch::X86_64, ["windows", "amd64"]),
    ] {
        let resource = resolve_on(os, arch, &config, &[]).settings.unwrap().resource;
        assert_eq!([&resource["os.type"], &resource["host.arch"]], expected);
        assert_eq!(resource["host.name"], "lab");
        assert_eq!(resource["service.instance.id"], "mini");
        assert_eq!(resource["os.version"], "26.1.2");
        assert_eq!(
            (&*resource["service.name"], &*resource["service.version"]),
            ("kinhin", "1.2.3")
        );
    }
}

/// `testKeychainTokenBecomesABearerHeader` and its neighbours.
#[test]
fn a_stored_token_signs_in_unless_the_environment_does() {
    let with = |name: &str| Telemetry {
        headers_keychain: Some(name.to_owned()),
        ..enabled()
    };
    let header = |settings: &Settings, name: &str| {
        let value = settings.headers.get(name).map(HeaderValue::as_bytes);
        value.map(|value| String::from_utf8_lossy(value).into_owned())
    };
    let (settings, warnings) = resolve(&with("good"), &[("OTEL_EXPORTER_OTLP_HEADERS", "X-Scope=a%2Cb")]);
    assert_eq!(
        header(&settings, "authorization").as_deref(),
        Some("Bearer collector-token")
    );
    assert_eq!(header(&settings, "x-scope").as_deref(), Some("a,b"));
    assert_eq!(warnings.len(), 0);
    let own = [("OTEL_EXPORTER_OTLP_HEADERS", "authorization=Basic x")];
    let (settings, _) = resolve(&with("good"), &own);
    assert_eq!(header(&settings, "authorization").as_deref(), Some("Basic x"));
    for (name, why) in [
        ("none", "no token stored for 'none'"),
        ("blank", "no token stored for 'blank'"),
        ("odd", "the token stored for 'odd' cannot be sent in a header"),
        ("locked", "could not read 'locked' from the token file (it is locked)"),
    ] {
        let (settings, warnings) = resolve(&with(name), &[]);
        assert!(settings.headers.is_empty());
        let expected = format!("telemetry.headers_keychain: {why}; exporting without an Authorization header");
        assert_eq!(warnings, [expected]);
    }
}

#[test]
fn some_traces_are_left_out() {
    let with_ratio = |ratio, environment: &[(&str, &str)]| {
        let config = Telemetry {
            sampling_ratio: ratio,
            ..enabled()
        };
        let (settings, warnings) = resolve(&config, environment);
        (settings.sampler.to_string(), warnings.join(" "))
    };
    let named = |name| [("OTEL_TRACES_SAMPLER", name), ("OTEL_TRACES_SAMPLER_ARG", "0.25")];
    let text = |text: &str| (text.to_owned(), String::new());
    assert_eq!(with_ratio(1.0, &[]), text("always_on"));
    assert_eq!(with_ratio(0.0, &[]), text("always_off"));
    assert_eq!(with_ratio(0.5, &[]), text("parentbased_traceidratio(0.5)"));
    assert_eq!(with_ratio(0.5, &named("always_on")), text("always_on"));
    assert_eq!(with_ratio(0.5, &named("parentbased_always_off")), text("always_off"));
    assert_eq!(with_ratio(0.5, &named("TraceIdRatio")), text("traceidratio(0.25)"));
    let parent = "parentbased_traceidratio";
    assert_eq!(with_ratio(0.5, &named(parent)), text("parentbased_traceidratio(0.25)"));
    let (sampler, warning) = with_ratio(1.0, &[("OTEL_TRACES_SAMPLER", parent)]);
    assert_eq!(sampler, "always_on");
    assert!(warning.contains("needs OTEL_TRACES_SAMPLER_ARG"));
    let odd = [("OTEL_TRACES_SAMPLER", parent), ("OTEL_TRACES_SAMPLER_ARG", "2")];
    assert!(with_ratio(1.0, &odd).1.contains("'2' is not a number from 0 to 1"));

    let half = Sampler::of_ratio(0.5);
    let id = |first| {
        let mut id = [0xFF; 16];
        id[0] = first;
        id
    };
    assert!(half.takes(id(0x7F)) && !half.takes(id(0x80)));
    assert!(Sampler::ALWAYS.takes([0xFF; 16]) && !Sampler::NEVER.takes([0; 16]));
}

/// `testDescriptionNeverContainsHeaderValues`
#[test]
fn the_line_in_the_log_has_no_secret() {
    let config = Telemetry {
        endpoint: Some("https://me:hidden@collector:4318/?token=hidden#hidden".to_owned()),
        headers_keychain: Some("good".to_owned()),
        prometheus_listen: ListenAddress::parse("9464"),
        ca_file: Some("/ca.pem".to_owned()),
        persist: true,
        ..enabled()
    };
    assert_eq!(
        resolve(&config, &[]).0.to_string(),
        "telemetry enabled protocol=http/protobuf signals=metrics,traces,logs interval=60s \
         metrics=https://collector:4318/v1/metrics traces=https://collector:4318/v1/traces \
         logs=https://collector:4318/v1/logs headers=1 set sampler=always_on log_level=info ca=custom persist=on \
         prometheus=127.0.0.1:9464"
    );
    let only_metrics = Telemetry {
        signals: [Signal::Metrics].into(),
        ..enabled()
    };
    assert_eq!(
        resolve(&only_metrics, &[]).0.to_string(),
        "telemetry enabled protocol=http/protobuf signals=metrics interval=60s metrics=http://localhost:4318/v1/metrics"
    );
}
