import XCTest

@testable import KinhinKit

/// Reading `kinhin-cpu-<n>` and `kinhin-memory-<n>gb`, as every forge spells them.
final class JobResourcesTests: XCTestCase {
    private func request(_ labels: String...) -> JobResources.Request? { JobResources.read(labels).request }

    func testBothLabelsAreReadAndTakenOut() {
        let read = JobResources.read(["self-hosted", "kinhin-cpu-8", "linux", "kinhin-memory-16gb"])
        XCTAssertEqual(read.request, .valid(.init(cpus: 8, memoryGB: 16)))
        XCTAssertEqual(read.others, ["self-hosted", "linux"])
    }

    func testEitherLabelStandsAlone() {
        XCTAssertEqual(request("kinhin-cpu-1"), .valid(.init(cpus: 1)))
        XCTAssertEqual(request("kinhin-memory-1gb"), .valid(.init(memoryGB: 1)))
    }

    func testOtherLabelsAreLeftAlone() {
        let labels = ["self-hosted", "kinhin", "kinhin-linux", "kinhin-cpus", "kinhin-cpuless", "kinhin-memoryful-2gb"]
        let read = JobResources.read(labels)
        XCTAssertNil(read.request)
        XCTAssertEqual(read.others, labels)
    }

    func testEveryForgesSpellingIsRead() {
        XCTAssertEqual(request("kinhin.cpu.8", "kinhin.memory.16gb"), .valid(.init(cpus: 8, memoryGB: 16)), "Bitbucket")
        XCTAssertEqual(request("kinhin_cpu_8", "kinhin_memory_16gb"), .valid(.init(cpus: 8, memoryGB: 16)), "Azure")
        XCTAssertEqual(request("kinhin-cpu=8", "kinhin-memory=16gb"), .valid(.init(cpus: 8, memoryGB: 16)), "Buildkite")
        XCTAssertEqual(request("kinhin_cpu_8", "kinhin-cpu-8"), .valid(.init(cpus: 8)), "Azure lists both forms")
    }

    func testAMisspelledSizeNamesTheRightSpelling() {
        for label in [
            "kinhin-cpu", "kinhin-cpu-", "kinhin-cpu-0", "kinhin-cpu-08", "kinhin-cpu-four", "kinhin-cpu--1",
            "kinhin-cpu-1.5", "kinhin-cpu-8gb", "kinhin-cpu-99999999999999999999", "kinhin-cpu-٨", "Kinhin-CPU-8",
        ] {
            XCTAssertEqual(
                request(label), .invalid("'\(label)' is not a size: write it like kinhin-cpu-4"), label)
        }
        for label in [
            "kinhin-memory-16", "kinhin-memory-gb", "kinhin-memory-0gb", "kinhin-memory-16GB", "kinhin-memory-512mb",
        ] {
            XCTAssertEqual(
                request(label), .invalid("'\(label)' is not a size: write it like kinhin-memory-8gb"), label)
        }
    }

    func testOneBadLabelSpoilsTheRequest() {
        guard case .invalid = request("kinhin-cpu-8", "kinhin-memory-lots") else { return XCTFail("accepted") }
    }

    func testTwoDifferentSizesOfOneKindAreRefused() {
        XCTAssertEqual(
            request("kinhin-cpu-4", "kinhin-cpu-8"), .invalid("it asks for both kinhin-cpu-4 and kinhin-cpu-8"))
        XCTAssertEqual(request("kinhin-cpu-4", "kinhin-cpu-4"), .valid(.init(cpus: 4)))
    }

    func testALongLabelIsCutInTheMessage() {
        guard case .invalid(let reason) = request("kinhin-cpu-" + String(repeating: "x", count: 5000)) else {
            return XCTFail("accepted")
        }
        XCTAssertLessThan(reason.count, 200)
    }

    func testLabelsAndSummary() {
        XCTAssertEqual(JobResources(cpus: 8, memoryGB: 16).labels, ["kinhin-cpu-8", "kinhin-memory-16gb"])
        XCTAssertEqual(JobResources(memoryGB: 16).labels, ["kinhin-memory-16gb"])
        XCTAssertEqual(JobResources(cpus: 8, memoryGB: 16).summary, "8 CPUs and 16 GB of memory")
        XCTAssertEqual(JobResources(cpus: 1).summary, "1 CPU")
    }

    func testServedLabelsAreEverySizeUpTo64ThenStepsOf8() {
        let labels = JobResources.servedLabels(maxCPUs: 2, maxMemoryGB: 81)
        XCTAssertEqual(labels.prefix(3), ["kinhin-cpu-1", "kinhin-cpu-2", "kinhin-memory-1gb"])
        XCTAssertEqual(labels.suffix(3), ["kinhin-memory-64gb", "kinhin-memory-72gb", "kinhin-memory-80gb"])
        XCTAssertEqual(JobResources.servedLabels(maxCPUs: 0, maxMemoryGB: 0), [])
    }

    // MARK: - Jobs

    func testAJobKeepsItsOtherFieldsAndItsOwnKey() {
        let job = ForgeJob(
            name: "build", runnerName: nil, repository: "acme/web", labels: ["linux", "kinhin-cpu-8"], isFork: true,
            forkKnown: true)
        let read = job.readingResources()
        XCTAssertEqual(read.labels, ["linux"])
        XCTAssertEqual(read.resources, .valid(.init(cpus: 8)))
        XCTAssertTrue(read.isFork)
        XCTAssertEqual(read.placed(runtime: .docker, labels: ["x"]).resources, .valid(.init(cpus: 8)))
        let plain = ForgeJob(name: "build", runnerName: nil, repository: "acme/web", labels: ["linux"])
        XCTAssertNotEqual(read.queueKey(account: "a"), plain.queueKey(account: "a"))
        XCTAssertEqual(plain.readingResources(), plain)
    }

    func testAJobARunnerAlreadyTookIsNotRead() {
        let job = ForgeJob(name: "b", runnerName: nil, repository: nil, labels: ["kinhin-cpu-8"], isAssigned: true)
        XCTAssertNil(job.readingResources().resources)
    }

    // MARK: - Forges

    func testGitLabCountsAnUnservedSizeOnlyWhileSizesAreServed() throws {
        let off = try makeGitLab(served: ["linux"])
        let on = try makeGitLab(served: ["linux", "kinhin-cpu-1"])
        let job = GitLabJob(
            id: 1, name: "b", tags: ["linux", "kinhin-cpu-99"], project: "acme/web", runnerDescription: nil,
            projectID: 1)
        XCTAssertFalse(off.isOurs(job))
        XCTAssertTrue(on.isOurs(job), "so the queue can say why it waits")
    }

    private func makeGitLab(served: [String]) throws -> GitLabForge {
        GitLabForge(
            credentials: ForgeCredentials(forge: .gitlab, token: "t", scope: "acme/web"), labels: ["linux"],
            poolLabels: served, client: GitLabClient(credentials: GitLabCredentials(token: "t", scope: "acme/web")),
            scope: .project(id: 1, path: "acme/web"), account: "gitlab")
    }

    func testBuildkiteAgentsCarryTheSizeAsTags() {
        XCTAssertEqual(
            RunnerBootstrap.buildkiteTags(
                accountLabels: ["queue=kinhin"], poolLabels: ["kinhin-docker", "kinhin-cpu-8", "kinhin-memory-16gb"]),
            ["queue=kinhin", "kinhin-runtime=docker", "kinhin-cpu=8", "kinhin-memory=16gb"])
    }

    func testBitbucketAndAzureRunnersCarryTheSizeInTheirSpelling() {
        XCTAssertTrue(
            BitbucketForge.runnerLabels(accountLabels: [], poolLabels: ["kinhin-memory-16gb"], platform: "macos")
                .contains("kinhin.memory.16gb"))
        XCTAssertEqual(AzureDevOpsForge.capabilityEnvironment([], poolLabels: ["kinhin-cpu-8"]), ["kinhin_cpu_8=true"])
        XCTAssertEqual(
            JobResources.read(AzureDevOpsForge.routingLabels(["kinhin_cpu_8"])).request, .valid(.init(cpus: 8)))
    }

    func testASizeIsNoGeneralNameOnGitHub() {
        XCTAssertEqual(
            Placement.generalNames(in: ["kinhin", "kinhin-linux", "kinhin-large", "kinhin-cpu-8"]),
            ["kinhin", "kinhin-linux", "kinhin-large"])
    }
}
