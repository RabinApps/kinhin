import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

final class TelemetryConfigTests: XCTestCase {
    private let accounts = """
        accounts:
          - name: github
            forge: github
            scope: acme/widgets

        """

    func testOffByDefault() throws {
        let config = try ConfigLoader.parse(accounts, host: .macOS())
        XCTAssertEqual(config.telemetry, .default)
        XCTAssertFalse(config.telemetry.enabled)
        XCTAssertNil(config.telemetry.prometheusListen)
        XCTAssertEqual(config.telemetry.logFormat, .text)
        XCTAssertEqual(config.telemetry.signals, Set(KinhinConfig.TelemetryConfig.Signal.allCases))
    }

    func testEveryKeyParses() throws {
        let config = try ConfigLoader.parse(
            accounts + """
                telemetry:
                  enabled: true
                  endpoint: https://collector.example.com:4317
                  protocol: grpc
                  export_interval: 15
                  signals: [metrics, traces]
                  resource_attributes:
                    deployment.environment: lab
                  prometheus_listen: 127.0.0.1:9464
                  log_format: json
                """, host: .macOS())
        let telemetry = config.telemetry
        XCTAssertTrue(telemetry.enabled)
        XCTAssertEqual(telemetry.endpoint, "https://collector.example.com:4317")
        XCTAssertEqual(telemetry.otlpProtocol, .grpc)
        XCTAssertEqual(telemetry.exportIntervalSeconds, 15)
        XCTAssertEqual(telemetry.signals, [.metrics, .traces])
        XCTAssertEqual(telemetry.resourceAttributes, ["deployment.environment": "lab"])
        XCTAssertEqual(telemetry.prometheusListen, "127.0.0.1:9464")
        XCTAssertEqual(telemetry.logFormat, .json)
    }

    func testBadValuesAreRejectedByName() {
        let cases: [(String, String)] = [
            ("endpoint: not a url", "telemetry.endpoint"),
            ("endpoint: ftp://host", "telemetry.endpoint"),
            ("protocol: carrier-pigeon", "telemetry.protocol"),
            ("export_interval: 0", "telemetry.export_interval"),
            ("export_interval: 99999", "telemetry.export_interval"),
            ("signals: [metrics, spans]", "telemetry.signals"),
            ("prometheus_listen: nowhere", "telemetry.prometheus_listen"),
            ("prometheus_listen: 0.0.0.0:99999", "telemetry.prometheus_listen"),
            ("log_format: xml", "telemetry.log_format"),
            ("signals: [traces]\n  prometheus_listen: 9464", "telemetry.prometheus_listen"),
        ]
        for (body, key) in cases {
            XCTAssertThrowsError(
                try ConfigLoader.parse(
                    accounts + "telemetry:\n  \(body)\n",
                    host: .macOS()), body
            ) { error in
                XCTAssertTrue("\(error.localizedDescription)".contains(key), "\(body): \(error.localizedDescription)")
            }
        }
    }

    func testServiceIdentityCannotBeSetByConfig() {
        for key in ["service.name", "service.version", "telemetry.sdk.language"] {
            XCTAssertThrowsError(
                try ConfigLoader.parse(accounts + "telemetry:\n  resource_attributes:\n    \(key): x\n", host: .macOS())
            ) { error in
                XCTAssertTrue("\(error.localizedDescription)".contains(key), error.localizedDescription)
            }
        }
    }

    func testUnknownKeyIsReported() {
        XCTAssertThrowsError(
            try ConfigLoader.parse(
                accounts + "telemetry:\n  enable: true\n",
                host: .macOS())
        ) { error in
            XCTAssertTrue("\(error.localizedDescription)".contains("telemetry.enable"))
        }
    }

    func testBareListenPortBindsLoopback() throws {
        let address = try XCTUnwrap(TelemetryListenAddress(parsing: "9464"))
        XCTAssertEqual(address, TelemetryListenAddress(host: "127.0.0.1", port: 9464))
        XCTAssertTrue(address.isLoopback)
        XCTAssertEqual(TelemetryListenAddress(parsing: "[::1]:9000")?.host, "::1")
        XCTAssertFalse(try XCTUnwrap(TelemetryListenAddress(parsing: "0.0.0.0:9000")).isLoopback)
        XCTAssertNil(TelemetryListenAddress(parsing: ":9000"))
    }

    func testTemplateDocumentsTelemetryAndStillParses() throws {
        XCTAssertTrue(ConfigLoader.template(host: .macOS()).contains("telemetry:"))
        XCTAssertFalse(try ConfigLoader.parse(ConfigLoader.template(host: .macOS()), host: .macOS()).telemetry.enabled)
    }

    func testTelemetryChangeDoesNotRequireAnEngineRebuild() throws {
        let old = try ConfigLoader.parse(accounts, host: .macOS())
        let new = try ConfigLoader.parse(accounts + "telemetry:\n  enabled: true\n", host: .macOS())
        XCTAssertFalse(FleetEngine.restartRequired(from: old, to: new))
    }
}

final class TelemetryConfigKeyTests: XCTestCase {
    private let accounts = "accounts:\n  - name: github\n    forge: github\n    scope: acme/widgets\n"

    func testExportIntervalSecondsIsTheKeyAndExportIntervalIsAnAlias() throws {
        XCTAssertEqual(
            try ConfigLoader.parse(accounts + "telemetry:\n  export_interval_seconds: 30\n", host: .macOS()).telemetry
                .exportIntervalSeconds, 30)
        XCTAssertEqual(
            try ConfigLoader.parse(
                accounts + "telemetry:\n  export_interval: 45\n",
                host: .macOS()
            ).telemetry.exportIntervalSeconds, 45
        )
        XCTAssertEqual(
            try ConfigLoader.parse(
                accounts + "telemetry:\n  export_interval: 20\n  export_interval_seconds: 20\n",
                host: .macOS()
            )
            .telemetry.exportIntervalSeconds, 20)
        XCTAssertThrowsError(
            try ConfigLoader.parse(
                accounts + "telemetry:\n  export_interval: 20\n  export_interval_seconds: 30\n",
                host: .macOS()))
        XCTAssertThrowsError(
            try ConfigLoader.parse(
                accounts + "telemetry:\n  export_interval_seconds: 0\n",
                host: .macOS())
        ) {
            XCTAssertTrue("\($0.localizedDescription)".contains("export_interval_seconds"))
        }
    }

    func testJobAttributesParseAndValidate() throws {
        XCTAssertTrue(
            try ConfigLoader.parse(
                accounts,
                host: .macOS()
            ).telemetry.jobAttributes.isEmpty, "off by default")
        let config = try ConfigLoader.parse(
            accounts + "telemetry:\n  job_attributes: [repository, workflow]\n",
            host: .macOS())
        XCTAssertEqual(config.telemetry.jobAttributes, [.repository, .workflow])
        XCTAssertThrowsError(
            try ConfigLoader.parse(
                accounts + "telemetry:\n  job_attributes: [branch]\n",
                host: .macOS())
        ) {
            XCTAssertTrue("\($0.localizedDescription)".contains("telemetry.job_attributes"))
        }
        let settings = TelemetryResolver.resolve(
            config.telemetry.with(enabled: true), environment: [:],
            host: TelemetryHostInfo(hostName: "h", architecture: "arm64", osVersion: "1.0.0"))
        XCTAssertEqual(settings.jobAttributes, [.repository, .workflow])
    }
}

extension KinhinConfig.TelemetryConfig {
    fileprivate func with(enabled: Bool) -> Self {
        var copy = self
        copy.enabled = enabled
        return copy
    }
}
