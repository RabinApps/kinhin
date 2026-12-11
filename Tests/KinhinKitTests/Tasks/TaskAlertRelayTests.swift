import XCTest

@testable import KinhinKit

final class TaskAlertRelayTests: XCTestCase {
    private final class RecordingSink: AlertSink {
        let events = Locked<[AlertEvent]>([])
        func send(_ event: AlertEvent) async throws { events.withLock { $0.append(event) } }
    }

    private static func config(enabled: Bool = true, events: Set<AlertEventKind>? = nil) -> KinhinConfig.AlertsConfig {
        KinhinConfig.AlertsConfig(
            enabled: enabled, webhooks: [.init(name: "w", url: "https://example.com/hook", events: events)],
            cooldownSeconds: 60)
    }

    func testAFailingTaskFiresOnceThenResolves() async throws {
        let sink = RecordingSink()
        let relay = TaskAlertRelay(alerts: { Self.config() }, makeSink: { _ in sink }, host: "mac")
        let failing = [FleetStatusAlert(source: "task:backup", message: "task backup: exited with code 2")]
        let start = Date(timeIntervalSince1970: 1_000)
        await relay.observe(failing, now: start)
        await relay.observe(failing, now: start.addingTimeInterval(10))
        XCTAssertEqual(sink.events.withLock { $0.map(\.state) }, [.firing])
        XCTAssertEqual(sink.events.withLock { $0.first?.source }, "task:backup")
        XCTAssertEqual(sink.events.withLock { $0.first?.severity }, .critical)
        await relay.observe([], now: start.addingTimeInterval(20))
        XCTAssertEqual(sink.events.withLock { $0.map(\.state) }, [.firing, .resolved])
    }

    func testNothingIsSentWhileAlertsAreOff() async throws {
        let sink = RecordingSink()
        let relay = TaskAlertRelay(alerts: { Self.config(enabled: false) }, makeSink: { _ in sink }, host: "mac")
        await relay.observe([FleetStatusAlert(source: "task:x", message: "m")], now: Date())
        XCTAssertTrue(sink.events.withLock { $0.isEmpty })
    }

    func testAWebhookThatFiltersByEventKindDoesNotGetTaskAlerts() async throws {
        let sink = RecordingSink()
        let relay = TaskAlertRelay(alerts: { Self.config(events: [.disk]) }, makeSink: { _ in sink }, host: "mac")
        await relay.observe([FleetStatusAlert(source: "task:x", message: "m")], now: Date())
        XCTAssertTrue(sink.events.withLock { $0.isEmpty })
    }

    func testABrokenWebhookIsRetriedLater() async throws {
        let sink = RecordingSink()
        let available = Locked(false)
        let relay = TaskAlertRelay(
            alerts: { Self.config() },
            makeSink: { _ in
                if !available.withLock({ $0 }) { throw AlertError.missingToken("w") }
                return sink
            }, host: "mac")
        let alert = [FleetStatusAlert(source: "task:x", message: "m")]
        let start = Date(timeIntervalSince1970: 5_000)
        await relay.observe(alert, now: start)
        XCTAssertTrue(sink.events.withLock { $0.isEmpty })
        available.withLock { $0 = true }
        await relay.observe(alert, now: start.addingTimeInterval(TaskAlertRelay.retryAfter + 1))
        XCTAssertEqual(sink.events.withLock { $0.count }, 1)
    }
}
