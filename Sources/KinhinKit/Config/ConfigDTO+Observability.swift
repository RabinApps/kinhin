import Foundation

/// Decode targets for the `healing:`, `alerts:` and `telemetry:` sections.
extension PartialConfig {
    struct PartialHealing: Decodable {
        var enabled: Bool?
        var auto: String?
        var ai: String?
        var maxAttempts: Int?
        var ollama: PartialOllama?
        var idleReclaim: String?
        var idleGrace: Int?

        enum CodingKeys: String, CodingKey, CaseIterable {
            case enabled, auto, ai, ollama
            case maxAttempts = "max_attempts"
            case idleReclaim = "idle_reclaim"
            case idleGrace = "idle_grace"
        }

        struct PartialOllama: Decodable {
            var host: String?
            var model: String?
            var fastModel: String?
            var keepAlive: String?

            enum CodingKeys: String, CodingKey, CaseIterable {
                case host, model
                case fastModel = "fast_model"
                case keepAlive = "keep_alive"
            }
        }
    }

    struct PartialAlerts: Decodable {
        var enabled: Bool?
        /// The single-endpoint form from before `webhooks:`; read as one webhook named `default`.
        var webhook: PartialWebhook?
        var webhooks: [PartialWebhook]?
        var minSeverity: String?
        var cooldownSeconds: Int?
        var notifyOnResolve: Bool?

        struct PartialWebhook: Decodable {
            var name: String?
            var url: String?
            var format: String?
            var headersKeychain: String?
            var minSeverity: String?
            var events: [String]?
            var notifyOnResolve: Bool?

            enum CodingKeys: String, CodingKey, CaseIterable {
                case name, url, format, events
                case headersKeychain = "headers_keychain"
                case minSeverity = "min_severity"
                case notifyOnResolve = "notify_on_resolve"
            }
        }

        enum CodingKeys: String, CodingKey, CaseIterable {
            case enabled, webhook, webhooks
            case minSeverity = "min_severity"
            case cooldownSeconds = "cooldown_seconds"
            case notifyOnResolve = "notify_on_resolve"
        }
    }

    struct PartialTelemetry: Decodable {
        var enabled: Bool?
        var endpoint: String?
        var otlpProtocol: String?
        var exportInterval: Int?
        var exportIntervalAlias: Int?
        var jobAttributes: [String]?
        var signals: [String]?
        var resourceAttributes: [String: String]?
        var prometheusListen: String?
        var logFormat: String?
        var samplingRatio: Double?
        var logLevel: String?
        var headersKeychain: String?
        var caFile: String?
        var persist: Bool?

        enum CodingKeys: String, CodingKey, CaseIterable {
            case enabled, endpoint, signals, persist
            case otlpProtocol = "protocol"
            case exportInterval = "export_interval_seconds"
            case exportIntervalAlias = "export_interval"
            case jobAttributes = "job_attributes"
            case resourceAttributes = "resource_attributes"
            case prometheusListen = "prometheus_listen"
            case logFormat = "log_format"
            case samplingRatio = "sampling_ratio"
            case logLevel = "log_level"
            case headersKeychain = "headers_keychain"
            case caFile = "ca_file"
        }
    }
}
