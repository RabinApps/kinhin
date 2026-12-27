import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport
@testable import kinhin_app

/// The redesigned Fleet page's display state: header chip, banners, status block, notes, queued work.
@MainActor
final class FleetPageModelTests: MainWindowTestCase {
    private func running(_ configure: (inout FleetStatus) -> Void = { _ in }) -> FleetStatus {
        var status = FleetStatus()
        status.running = true
        status.queueDepth = 3
        status.desired = 4
        status.capacityCap = 6
        status.jobCapacity = 8
        configure(&status)
        return status
    }

    func testHeadlineMatchesTheDesign() {
        fleet.status = running()
        XCTAssertEqual(models.fleetModel.statusLines.first, "Queue 3 · Desired 4 · Cap 6 · 8 job slots")
        XCTAssertTrue(models.fleetModel.showsStatusBlock)
    }

    func testHeadlineOmitsJobSlotsWhenUnknown() {
        fleet.status = running { $0.jobCapacity = 0 }
        XCTAssertEqual(models.fleetModel.statusLines.first, "Queue 3 · Desired 4 · Cap 6")
    }

    func testStatusBlockIsCappedAtFiveLinesAndExcludesTheAutoResumeLine() {
        fleet.status = running {
            $0.paused = true
            $0.autoResume = true
            $0.queueByRepo = ["acme/api": 2, "acme/web": 1]
        }
        let lines = models.fleetModel.statusLines
        XCTAssertLessThanOrEqual(lines.count, 5)
        XCTAssertFalse(lines.contains { $0.hasPrefix("⏳") }, "the auto-resume line is the note above the block")
        XCTAssertTrue(lines.contains { $0.contains("acme/api ×2") }, "\(lines)")
        XCTAssertNotNil(models.fleetModel.pausedAutoResumeNote)
    }

    func testStateChipTracksTheState() {
        fleet.status = running()
        XCTAssertEqual(models.fleetModel.stateChip.text, "Running")
        XCTAssertEqual(models.fleetModel.stateChip.tone, .ok)
        fleet.status = running { $0.paused = true }
        XCTAssertEqual(models.fleetModel.stateChip.text, "Paused")
        XCTAssertEqual(models.fleetModel.stateChip.tone, .warn)
        fleet.status = FleetStatus()
        XCTAssertEqual(models.fleetModel.stateChip.text, "Stopped")
        XCTAssertNotNil(models.fleetModel.stoppedNote)
        XCTAssertFalse(models.fleetModel.showsStatusBlock)
    }

    func testNeedsSetupShowsOnlyTheNote() {
        fleet.service = nil
        fleet.status = nil
        let model = models.fleetModel
        XCTAssertEqual(model.stateChip.text, "Needs setup")
        XCTAssertTrue(model.showsOnlyNote)
        XCTAssertTrue(model.pageNote?.hasPrefix("Needs setup — finish the first-run wizard") == true)
    }

    func testBannersAreOrderedDiskThenProblemsThenStaleDaemon() {
        fleet.status = running {
            $0.diskPressureNotice = "Disk is almost full — new VMs are held until space frees up."
        }
        fleet.staleDaemonPlist = "Stale daemon LaunchAgent"
        let rows = models.fleetModel.bannerRows
        XCTAssertEqual(rows.map(\.kind), [.diskPressure, .staleDaemon])
        XCTAssertEqual(rows.map(\.banner), [.warn, .warn])
    }

    func testNoBannersWhenThereIsNothingToSay() {
        fleet.status = running()
        XCTAssertTrue(models.fleetModel.bannerRows.isEmpty)
    }

    func testImageNoticeIsSurfaced() {
        fleet.status = running { $0.imageNotice = "Baking image for acme/api" }
        XCTAssertEqual(models.fleetModel.imageNotice, "Baking image for acme/api")
    }

    func testJobRowsSplitTitleAndLocation() {
        let model = models.fleetModel
        let solo = FleetModel.JobRow(
            vmID: "runner-a1", runner: "runner-a1", job: "build", repo: "acme/web", phase: .busy, showsRunner: false)
        XCTAssertEqual(model.jobTitle(for: solo), "build — acme/web")
        XCTAssertEqual(model.jobLocation(for: solo), "runner-a1 · busy")
        let multi = FleetModel.JobRow(
            vmID: "vm-b1", runner: "runner 1", job: "test", repo: nil, phase: .busy, showsRunner: true)
        XCTAssertEqual(model.jobTitle(for: multi), "test")
        XCTAssertEqual(model.jobLocation(for: multi), "vm-b1 · runner 1 · busy")
    }

    func testBusyVMWithoutAttributionStillListsARow() {
        var busy = VMRecord(id: "kinhin-1", phase: .busy)
        busy.runningJobs = nil
        fleet.status = running { $0.records = [busy] }
        let rows = models.fleetModel.working
        XCTAssertEqual(rows.map(\.vmID), ["kinhin-1"])
        XCTAssertEqual(rows.first?.job, "Running a job")
        var idle = VMRecord(id: "kinhin-2", phase: .ready)
        idle.runningJobs = nil
        fleet.status = running { $0.records = [idle] }
        XCTAssertTrue(models.fleetModel.working.isEmpty)
    }

    func testQueueRowsListTheOldestJobsFirstAndCountTheRest() {
        fleet.status = running {
            $0.queuedJobs = (1...10).map { (number: Int) in
                FleetJobsReport.Entry(name: "job \(number)", repo: "acme/api", forge: "github", position: number)
            }
        }
        let rows = models.fleetModel.queueRows
        XCTAssertEqual(rows.count, FleetModel.queueRowsShown)
        XCTAssertEqual(rows.first?.title, "job 1 — acme/api")
        XCTAssertEqual(rows.first?.detail, "github")
        XCTAssertEqual(models.fleetModel.queueOverflow, 2)
        // The status lists at most 200 jobs; the overflow counts from the per-forge totals instead.
        fleet.status = running {
            $0.queuedJobs = Array(repeating: FleetJobsReport.Entry(name: "j", forge: "github"), count: 200)
            $0.queueByForge = ["github": 201]
        }
        XCTAssertEqual(models.fleetModel.queueOverflow, 201 - FleetModel.queueRowsShown)
        fleet.status = running()
        XCTAssertTrue(models.fleetModel.queueRows.isEmpty, "an older daemon sends no list")
    }

    func testQueueRowsShowJobETAWhenAvailable() {
        fleet.status = running {
            $0.queuedJobs = [
                FleetJobsReport.Entry(
                    name: "build", repo: "acme/api", forge: "github", position: 1, id: "github#1", pool: "tart")
            ]
        }
        fleet.etaStatus = ETAStatus(
            enabled: true, storeBuilt: true,
            queueClear: QueueClearETA(
                samples: 20, typicalDurationSeconds: 78, medianDurationSeconds: 72, queueDepth: 1,
                effectiveJobCapacity: 8, estimatedClearSeconds: 78 / 8, confidence: .high,
                jobEstimates: [QueueJobETA(id: "github#1", estimatedFinishSeconds: 78)]),
            samples: 20, minSamples: 20, lookbackDays: 30)

        let row = models.fleetModel.queueRows.first

        let expected = ETAFormat.remaining(78)
        XCTAssertEqual(row?.eta, expected)
        XCTAssertEqual(row?.detail, "github")
    }

    func testCurrentJobRowsShowRemainingETA() {
        var busy = VMRecord(id: "kinhin-1", phase: .busy)
        busy.runningJobs = [RunningJobStamp(runner: "kinhin-1", job: "build", repo: "acme/api")]
        fleet.status = running { $0.records = [busy] }
        fleet.etaStatus = ETAStatus(
            enabled: true, storeBuilt: true, queueClear: nil, samples: 20, minSamples: 20, lookbackDays: 30,
            runningJobEstimates: [
                RunningJobETA(vm: "kinhin-1", runner: "kinhin-1", estimatedRemainingSeconds: 45)
            ])

        let row = models.fleetModel.working.first
        let expected = ETAFormat.remaining(45)

        XCTAssertEqual(row?.eta, expected)
        XCTAssertEqual(models.fleetModel.jobLocation(for: row!), "kinhin-1 · busy")
    }

    func testCurrentJobRowsHideExpiredETA() {
        var busy = VMRecord(id: "kinhin-1", phase: .busy)
        busy.runningJobs = [RunningJobStamp(runner: "kinhin-1", job: "build", repo: "acme/api")]
        fleet.status = running { $0.records = [busy] }
        fleet.etaStatus = ETAStatus(
            enabled: true, storeBuilt: true, queueClear: nil, samples: 20, minSamples: 20, lookbackDays: 30,
            runningJobEstimates: [
                RunningJobETA(vm: "kinhin-1", runner: "kinhin-1", estimatedRemainingSeconds: 0)
            ])

        XCTAssertNil(models.fleetModel.working.first?.eta)
    }

    func testQueueSummaryCountsAndSplitsByRepo() {
        fleet.status = running {
            $0.queueDepth = 3
            $0.queueByRepo = ["acme/api": 2, "acme/web": 1]
        }
        XCTAssertEqual(models.fleetModel.queueSummary, "3 queued · acme/api ×2, acme/web ×1")
        fleet.status = running { $0.queueDepth = 0 }
        XCTAssertEqual(models.fleetModel.queueSummary, "0 queued")
    }

    func testNoForgeRowsWithoutAnEngine() {
        fleet.status = running()
        XCTAssertTrue(models.fleetModel.forgeRows.isEmpty)
    }

    // MARK: - Run next

    private func entries(_ count: Int, pinned: Int? = nil) -> [FleetJobsReport.Entry] {
        (0..<count).map {
            FleetJobsReport.Entry(
                name: "job \($0)", repo: "acme/api", forge: "github", position: $0 + 1, id: "github#\($0)",
                pool: "tart", pinned: $0 == pinned ? true : nil)
        }
    }

    func testAPinnedRowIsMarkedAndKeepsItsPosition() {
        fleet.status = running {
            let list = self.entries(3, pinned: 2)
            $0.queuedJobs = list.filter { $0.pinned == true } + list.filter { $0.pinned != true }
        }
        let model = models.fleetModel
        XCTAssertEqual(model.queueRows.first?.pinned, true)
        XCTAssertEqual(model.queueRows.first?.position, 3, "a pin keeps its first-in, first-out place")
        XCTAssertEqual(model.queueRows.first?.entryID, "github#2")
        XCTAssertTrue(model.hasPinnedJob)
    }

    func testRowsKeepUniqueIDsAndRenumberBehindAPin() {
        fleet.status = running {
            let list = self.entries(5, pinned: 3)
            $0.queuedJobs = list.filter { $0.pinned == true } + list.filter { $0.pinned != true }
        }
        let rows = models.fleetModel.queueRows
        XCTAssertEqual(Set(rows.map(\.id)).count, rows.count, "a repeated id would make the list draw a row twice")
        XCTAssertEqual(rows.filter { !$0.pinned }.map(\.position), [1, 2, 3, 4], "no gap where the pin left")
    }

    func testNoPinFieldsFromAnOlderDaemonMeansNoButtons() {
        fleet.status = running {
            $0.queuedJobs = [FleetJobsReport.Entry(name: "build", forge: "github", position: 1)]
        }
        XCTAssertNil(models.fleetModel.queueRows.first?.entryID)
        XCTAssertFalse(models.fleetModel.hasPinnedJob)
    }

    func testRunNextAndClearCallTheService() async {
        fleet.status = running { $0.queuedJobs = self.entries(2) }
        let row = models.fleetModel.queueRows[1]
        models.fleetModel.runNext(row)
        await waitUntil("pin sent") { fake.calls.contains("pinQueuedJob(github#1)") }
        models.fleetModel.clearPin(row)
        await waitUntil("unpin sent") { fake.calls.contains("unpinQueuedJob(github#1)") }
        XCTAssertNil(models.fleetModel.queueNote)
    }

    func testAFailedPinExplainsThatTheJobAlreadyStarted() async {
        fleet.status = running { $0.queuedJobs = self.entries(1) }
        fake.commandError = EngineError.unknownQueuedJob("github#0")
        models.fleetModel.runNext(models.fleetModel.queueRows[0])
        await waitUntil("note set") { models.fleetModel.queueNote != nil }
        XCTAssertEqual(models.fleetModel.queueNote, "Couldn't pin job 0 — acme/api — it is no longer queued.")
    }

    // MARK: - Drag to order

    private func twoPins() {
        fleet.status = running {
            var list = self.entries(5)
            list[3].pinned = true
            list[1].pinned = true
            // Pin order: job 3 first, then job 1.
            $0.queuedJobs = [list[3], list[1], list[0], list[2], list[4]]
        }
    }

    func testPinnedRowsKnowTheirPlaceAmongThePins() {
        twoPins()
        let rows = models.fleetModel.queueRows
        XCTAssertEqual(rows.map(\.pinPlace), [1, 2, nil, nil, nil])
        XCTAssertEqual(models.fleetModel.pinCount, 2)
    }

    func testDroppingAPinnedJobOntoAnotherPinnedRowMovesItThere() async {
        twoPins()
        let rows = models.fleetModel.queueRows
        models.fleetModel.drop(entryID: "github#1", onto: rows[0])  // job 1 dragged onto the first pin's row
        await waitUntil("move sent") { fake.calls.contains("pinQueuedJob(github#1, at: 0)") }
    }

    func testDroppingAnUnpinnedJobOntoAPinnedRowPinsItThere() async {
        twoPins()
        models.fleetModel.drop(entryID: "github#4", onto: models.fleetModel.queueRows[1])
        await waitUntil("pin sent") { fake.calls.contains("pinQueuedJob(github#4, at: 1)") }
    }

    func testDroppingAJobOntoItselfOrAnUnpinnedRowDoesNothing() async {
        twoPins()
        let rows = models.fleetModel.queueRows
        models.fleetModel.drop(entryID: "github#3", onto: rows[0])
        models.fleetModel.drop(entryID: "github#4", onto: rows[2])
        try? await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(fake.calls.filter { $0.hasPrefix("pinQueuedJob") }.isEmpty)
    }

    func testMoveUpAndDownStayWithinThePins() async {
        twoPins()
        let rows = models.fleetModel.queueRows
        models.fleetModel.movePin(rows[0], by: -1)  // already first: nothing
        models.fleetModel.movePin(rows[1], by: 1)  // already last: nothing
        try? await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(fake.calls.filter { $0.hasPrefix("pinQueuedJob") }.isEmpty)
        models.fleetModel.movePin(rows[1], by: -1)
        await waitUntil("moved up") { fake.calls.contains("pinQueuedJob(github#1, at: 0)") }
        twoPins()  // the refresh after a move replaces the status: set the fixture again
        models.fleetModel.movePin(models.fleetModel.queueRows[0], by: 1)
        await waitUntil("moved down") { fake.calls.contains("pinQueuedJob(github#3, at: 1)") }
    }

    func testForgeRowsComeFromTheDaemonsStatus() {
        XCTAssertTrue(models.fleetModel.forgeRows.isEmpty)
        fleet.status = FleetStatus(
            running: true,
            forges: [
                AttachedForge(account: "github", forge: .github, attributesByRepo: false),
                AttachedForge(account: "lab", forge: .gitlab, attributesByRepo: true),
            ])
        let rows = models.fleetModel.forgeRows
        XCTAssertEqual(rows.map(\.label), ["github", "lab"])
        XCTAssertEqual(rows.map(\.widens), [false, true])
    }
}
