//! Healing, alerts and telemetry.

use std::collections::BTreeMap;

record! {
    /// `healing:`.
    struct Healing {
        enabled: bool = "enabled",
        auto: String = "auto",
        ai: String = "ai",
        max_attempts: i64 = "max_attempts",
        ollama: Ollama = "ollama",
        idle_reclaim: String = "idle_reclaim",
        idle_grace: i64 = "idle_grace",
    }
}

record! {
    /// `healing.ollama:`.
    struct Ollama {
        host: String = "host",
        model: String = "model",
        fast_model: String = "fast_model",
        keep_alive: String = "keep_alive",
    }
}

record! {
    /// `alerts:`. `webhook:` is the form from before `webhooks:`.
    struct Alerts {
        enabled: bool = "enabled",
        webhook: Webhook = "webhook",
        webhooks: Vec<Webhook> = "webhooks",
        min_severity: String = "min_severity",
        cooldown_seconds: i64 = "cooldown_seconds",
        notify_on_resolve: bool = "notify_on_resolve",
    }
}

record! {
    /// One `alerts.webhooks:` entry.
    struct Webhook {
        name: String = "name",
        url: String = "url",
        format: String = "format",
        headers_keychain: String = "headers_keychain",
        min_severity: String = "min_severity",
        events: Vec<String> = "events",
        notify_on_resolve: bool = "notify_on_resolve",
    }
}

record! {
    /// `telemetry:`.
    struct Telemetry {
        enabled: bool = "enabled",
        endpoint: String = "endpoint",
        protocol: String = "protocol",
        export_interval_seconds: i64 = "export_interval_seconds",
        export_interval: i64 = "export_interval",
        job_attributes: Vec<String> = "job_attributes",
        signals: Vec<String> = "signals",
        resource_attributes: BTreeMap<String, String> = "resource_attributes",
        prometheus_listen: String = "prometheus_listen",
        log_format: String = "log_format",
        sampling_ratio: f64 = "sampling_ratio",
        log_level: String = "log_level",
        headers_keychain: String = "headers_keychain",
        ca_file: String = "ca_file",
        persist: bool = "persist",
    }
}
