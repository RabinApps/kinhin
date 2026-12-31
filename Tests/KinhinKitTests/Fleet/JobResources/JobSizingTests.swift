import XCTest

@testable import KinhinKit

/// `job_resources:` in the config, and which requests it allows where.
final class JobSizingTests: XCTestCase {
    private let host = HostResources(logicalCores: 18, memoryGB: 72, freeDiskGB: 500, arm64: true)

    private static let head = """
        accounts:
          - { name: github, forge: github, scope: acme/web }
        vm: { cpu: 4, memory_gb: 8 }
        reserve: { cpu: 2, memory_gb: 8 }

        """
    private static let split = """
        runtimes:
          default: tart
          budget: { appleContainer: 0.5 }
        container: { image: linux, cpus: 2, memory_gb: 4 }

        """

    private func config(_ extra: String) throws -> KinhinConfig {
        try ConfigLoader.parse(Self.head + extra, host: .macOS())
    }

    private func sizing(_ extra: String, more: String = "") throws -> JobSizing {
        let config = try config("job_resources: { enabled: true\(more) }\n" + extra)
        return try XCTUnwrap(JobSizing.make(config: config, host: host))
    }

    private let macOS = JobSizing.Target(runtime: .tart, configured: .init(cpu: 4, memoryGB: 8), isMacOS: true)
    private let container = JobSizing.Target(runtime: .appleContainer, configured: .init(cpu: 2, memoryGB: 4))

    private func refusal(_ outcome: JobSizing.Outcome) -> String? {
        if case .refused(let reason) = outcome { return reason }
        return nil
    }

    // MARK: - Config

    func testItIsOffByDefaultAndWithoutEnabled() throws {
        XCTAssertEqual(try config("").jobResources, .off)
        XCTAssertFalse(try config("job_resources: { max_cpus: 4 }").jobResources.enabled)
        XCTAssertNil(JobSizing.make(config: try config("job_resources: { max_cpus: 4 }"), host: host))
    }

    func testBadLimitsAndUnknownKeysAreRejected() {
        for (yaml, key) in [
            ("job_resources: { max_cpus: 0 }", "job_resources.max_cpus"),
            ("job_resources: { max_memory_gb: -1 }", "job_resources.max_memory_gb"),
            ("job_resources: { max_cpu: 4 }", "max_cpu"),
            ("job_resources: { max_cpus: many }", "max_cpus"),
        ] {
            XCTAssertThrowsError(try config(yaml), yaml) {
                XCTAssertTrue($0.localizedDescription.contains(key), $0.localizedDescription)
            }
        }
    }

    func testNamesThatReadAsASizeAreRejectedOnlyWhileOn() throws {
        let sizes = "placement: { enabled: true, sizes: { cpu-big: { cpus: 8 } } }\n"
        XCTAssertNoThrow(try config(sizes))
        XCTAssertThrowsError(try config(sizes + "job_resources: { enabled: true }"))
        for labels in ["labels: [self-hosted, kinhin-cpu-8]\n", "image_labels: [kinhin-memory-8gb]\n"] {
            XCTAssertNoThrow(try config(labels))
            XCTAssertThrowsError(try config(labels + "job_resources: { enabled: true }")) {
                XCTAssertTrue($0.localizedDescription.contains("asks for a size"), $0.localizedDescription)
            }
        }
    }

    // MARK: - Budgets

    func testASinglePoolFleetGivesTheHostMinusTheReserve() throws {
        XCTAssertEqual(try sizing("").budgets, [.tart: .init(cpu: 16, memoryGB: 64)])
    }

    func testASplitFleetGivesEachRuntimeItsShareUnlessItBorrows() throws {
        let half = RuntimeCapacity.Budget(cpu: 8, memoryGB: 32)
        XCTAssertEqual(try sizing(Self.split).budgets, [.tart: half, .appleContainer: half])
        let borrowing = try sizing(
            Self.split.replacingOccurrences(of: "default: tart", with: "default: tart\n  borrow_idle: true"))
        XCTAssertEqual(borrowing.budgets, [.tart: half, .appleContainer: .init(cpu: 16, memoryGB: 64)])
        XCTAssertEqual(borrowing.shares, [.tart: half, .appleContainer: half])
    }

    func testTheForgesAreAskedAboutSizesUpToTheLimits() throws {
        let labels = try sizing("", more: ", max_cpus: 6").servedLabels
        XCTAssertTrue(labels.contains("kinhin-cpu-6"))
        XCTAssertFalse(labels.contains("kinhin-cpu-7"))
        XCTAssertTrue(labels.contains("kinhin-memory-64gb"))
        XCTAssertFalse(labels.contains("kinhin-memory-72gb"))
        let off = Router.Snapshot.make(config: try config(""), host: host)
        XCTAssertFalse(off.servedLabels.contains(where: JobResources.isSizeLabel))
    }

    // MARK: - Requests

    func testAMissingHalfTakesTheConfiguredValue() throws {
        let sizing = try sizing(Self.split)
        XCTAssertEqual(
            sizing.outcome(of: .valid(.init(cpus: 8)), on: macOS), .size(.init(cpu: 8, memoryGB: 8)))
        XCTAssertEqual(
            sizing.outcome(of: .valid(.init(memoryGB: 32)), on: container), .size(.init(cpu: 2, memoryGB: 32)))
        let large = JobSizing.Target(runtime: .tart, configured: .init(cpu: 12, memoryGB: 48), isMacOS: true)
        XCTAssertEqual(
            sizing.outcome(of: .valid(.init(cpus: 6)), on: large), .size(.init(cpu: 6, memoryGB: 32)),
            "the configured half never exceeds the share")
    }

    func testEveryRefusalSaysWhy() throws {
        let sizing = try sizing(Self.split, more: ", max_cpus: 6")
        let cases: [(JobResources.Request, JobSizing.Target, String)] = [
            (.invalid("no size"), macOS, "no size"),
            (.valid(.init(cpus: 2)), .init(runtime: .host, configured: .init(cpu: 0, memoryGB: 0)), "on host cannot"),
            (.valid(.init(cpus: 2)), macOS, "too few: a macOS VM needs 4"),
            (.valid(.init(memoryGB: 2)), macOS, "too little: a macOS VM needs 4"),
            (.valid(.init(memoryGB: 1)), container, "a runner on appleContainer needs 2"),
            (.valid(.init(cpus: 7)), macOS, "job_resources.max_cpus (6)"),
            (.valid(.init(memoryGB: 33)), macOS, "tart may use 32 GB here"),
        ]
        for (request, target, expected) in cases {
            let reason = refusal(sizing.outcome(of: request, on: target))
            XCTAssertTrue(reason?.contains(expected) == true, "\(request): \(reason ?? "allowed")")
        }
        let open = try self.sizing(Self.split, more: ", max_memory_gb: 16")
        XCTAssertTrue(refusal(open.outcome(of: .valid(.init(cpus: 9)), on: macOS))?.contains("may use 8") == true)
        XCTAssertTrue(
            refusal(open.outcome(of: .valid(.init(memoryGB: 17)), on: macOS))?.contains("max_memory_gb (16)") == true)
    }

    func testAMacOSVMConfiguredSmallerMayBeAskedForAsSmall() throws {
        let small = JobSizing.Target(runtime: .tart, configured: .init(cpu: 2, memoryGB: 4), isMacOS: true)
        XCTAssertEqual(
            try sizing("").outcome(of: .valid(.init(cpus: 2)), on: small), .size(.init(cpu: 2, memoryGB: 4)))
    }

    func testAOneGigabyteDockerContainerIsAllowed() throws {
        let sizing = JobSizing(budgets: [.docker: .init(cpu: 4, memoryGB: 8)], shares: [:])
        let docker = JobSizing.Target(runtime: .docker, configured: .init(cpu: 2, memoryGB: 4))
        XCTAssertEqual(
            sizing.outcome(of: .valid(.init(cpus: 1, memoryGB: 1)), on: docker), .size(.init(cpu: 1, memoryGB: 1)))
    }
}
