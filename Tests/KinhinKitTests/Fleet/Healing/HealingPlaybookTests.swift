import XCTest

@testable import KinhinKit

/// The rules: which fixes answer which problem, and what the advisor may pick from.
final class HealingPlaybookTests: XCTestCase {
    private let pruning = HealingPlaybook.Context(cacheAutoPrune: true)
    private let noPruning = HealingPlaybook.Context(cacheAutoPrune: false)

    private func fixes(_ signal: HealingSignal, _ context: HealingPlaybook.Context? = nil) -> [Remediation] {
        HealingPlaybook.remediations(for: signal, context: context ?? pruning)
    }

    func testHostPressureReclaimsIdleInstancesAutomatically() {
        let signal = HealingSignal(kind: .hostPressure, subject: "memory", detail: "over 90%")
        // The pressured resource is the subject, so the reclaim can record what triggered it.
        XCTAssertEqual(fixes(signal), [Remediation(.reclaimIdleInstances, subject: "memory")])
        XCTAssertEqual(fixes(signal).first?.tier, .automatic)
        XCTAssertEqual(HealingPlaybook.candidates(for: signal, context: pruning), [])
    }

    func testAnIdleFleetReclaimsUnlessTheUserTurnedItOff() {
        let signal = HealingSignal(kind: .fleetIdle, detail: "idle for 10 minutes")
        XCTAssertEqual(fixes(signal), [Remediation(.reclaimIdleInstances)])
        XCTAssertEqual(fixes(signal).first?.tier, .automatic)
        var off = pruning
        off.idleReclaim = .off
        XCTAssertEqual(fixes(signal, off), [])
        XCTAssertEqual(fixes(HealingSignal(kind: .hostPressure, subject: "cpu", detail: "x"), off), [])
    }

    func testAVanishedInstanceIsRecycled() {
        let signal = HealingSignal(kind: .instanceGone, subject: "kinhin-1-a", detail: "gone")
        XCTAssertEqual(fixes(signal), [Remediation(.recycleInstance, subject: "kinhin-1-a")])
        XCTAssertEqual(fixes(signal).first?.tier, .automatic)
    }

    func testAStuckTeardownIsTheUsersToFinish() {
        let signal = HealingSignal(kind: .teardownStuck, subject: "kinhin-1-a", detail: "failed")
        XCTAssertEqual(fixes(signal).map(\.tier), [.manual])
    }

    func testDiskPressurePrunesTheCacheFirstThenAsksToPruneImages() {
        let signal = HealingSignal(kind: .diskPressure, detail: "full")
        XCTAssertEqual(fixes(signal).map(\.kind), [.pruneToolchainCache, .pruneImages])
        XCTAssertEqual(fixes(signal).map(\.tier), [.automatic, .approval])
    }

    func testDiskPressureLeavesACacheTheUserOptedOutOfPruning() {
        let signal = HealingSignal(kind: .diskPressure, detail: "full")
        XCTAssertEqual(fixes(signal, noPruning).map(\.kind), [.pruneImages])
    }

    func testDiskPressurePrunesTartsCacheWhenItIsBoundedEvenWithoutToolchainAutoPrune() {
        let signal = HealingSignal(kind: .diskPressure, detail: "full")
        let bounded = HealingPlaybook.Context(cacheAutoPrune: false, tartCacheBounded: true)
        XCTAssertEqual(fixes(signal, bounded).map(\.kind), [.pruneTartCache, .pruneImages])
        XCTAssertEqual(fixes(signal, bounded).map(\.tier), [.automatic, .approval])
    }

    func testDiskPressureOrdersBothCachesBeforeImages() {
        let signal = HealingSignal(kind: .diskPressure, detail: "full")
        let both = HealingPlaybook.Context(cacheAutoPrune: true, tartCacheBounded: true)
        XCTAssertEqual(fixes(signal, both).map(\.kind), [.pruneToolchainCache, .pruneTartCache, .pruneImages])
    }

    func testDiskPressureOffersNoTartPruneWhenTartsCacheIsUnbounded() {
        let signal = HealingSignal(kind: .diskPressure, detail: "full")
        let unbounded = HealingPlaybook.Context(cacheAutoPrune: false, tartCacheBounded: false)
        XCTAssertEqual(fixes(signal, unbounded).map(\.kind), [.pruneImages])
    }

    func testTheAdvisorMayChooseTartsCacheWhenItIsBounded() {
        let signal = HealingSignal(kind: .diskPressure, detail: "full")
        let bounded = HealingPlaybook.Context(cacheAutoPrune: false, tartCacheBounded: true)
        XCTAssertEqual(
            HealingPlaybook.candidates(for: signal, context: bounded).map(\.kind), [.pruneTartCache, .pruneImages])
        let unbounded = HealingPlaybook.Context(cacheAutoPrune: false, tartCacheBounded: false)
        XCTAssertEqual(HealingPlaybook.candidates(for: signal, context: unbounded).map(\.kind), [.pruneImages])
    }

    func testSpawnFailuresFollowTheHealthProbe() {
        func kinds(_ runtime: RuntimeID, _ evidence: HealingSignal.Evidence?) -> [Remediation.Kind] {
            fixes(HealingSignal(kind: .spawnFailures, subject: runtime.rawValue, detail: "x", evidence: evidence))
                .map(\.kind)
        }
        XCTAssertEqual(kinds(.docker, .runtimeMissing), [.repairRuntime])
        XCTAssertEqual(kinds(.appleContainer, .containerSystemStopped), [.startContainerSystem])
        XCTAssertEqual(kinds(.tart, .tartKilledOnLaunch), [.repairTart])
        XCTAssertEqual(kinds(.tart, .tartBroken), [.repairTart])
        XCTAssertEqual(kinds(.docker, nil), [], "a healthy runtime that keeps failing has no rule")
        XCTAssertEqual(kinds(.docker, .runtimeBroken), [])
    }

    func testTartIsNotRepairedWhereItCannotBeInstalled() {
        let old = HealingPlaybook.Context(cacheAutoPrune: false, tartInstallable: false)
        let spawn = HealingSignal(kind: .spawnFailures, subject: "tart", detail: "x", evidence: .tartBroken)
        XCTAssertEqual(fixes(spawn, old), [])
        XCTAssertFalse(HealingPlaybook.candidates(for: spawn, context: old).contains(Remediation(.repairTart)))
        let setup = HealingSignal(kind: .setupCheck, subject: "tart", detail: "x", setupAction: "reinstall_tart")
        XCTAssertEqual(fixes(setup, old), [])
    }

    /// On Linux installing Docker needs sudo, so neither an approval nor the advisor can start it.
    func testDockerIsTheUsersToInstallWhereItNeedsSudo() {
        let linux = HealingPlaybook.Context(cacheAutoPrune: false, dockerInstallable: false)
        let theirs = Remediation(.reviewSetup, subject: "install_docker")
        let setup = HealingSignal(kind: .setupCheck, subject: "docker-cli", detail: "x", setupAction: "install_docker")
        XCTAssertEqual(fixes(setup, linux), [theirs])
        let spawn = HealingSignal(kind: .spawnFailures, subject: "docker", detail: "x", evidence: .runtimeMissing)
        XCTAssertEqual(fixes(spawn, linux), [theirs])
        XCTAssertEqual(theirs.tier, .manual)
        XCTAssertEqual(HealingPlaybook.candidates(for: spawn, context: linux).map(\.kind), [.pruneImages])
        let text = HealingAgent.instructions(for: theirs, signal: setup)
        XCTAssertTrue(text.contains("kinhin setup repair docker"), text)
        XCTAssertTrue(text.contains("terminal"), text)
    }

    func testADetachedAccountIsRetriedUnlessItsTokenWasRejected() {
        let transient = HealingSignal(kind: .accountDetached, subject: "gitea", detail: "timed out")
        XCTAssertEqual(fixes(transient), [Remediation(.retryForgeAttach, subject: "gitea")])
        let rejected = HealingSignal(kind: .accountDetached, subject: "gitea", detail: "401", evidence: .authRejected)
        XCTAssertEqual(fixes(rejected), [Remediation(.replaceToken, subject: "gitea")])
        XCTAssertEqual(fixes(rejected).first?.tier, .manual, "tokens are never handled on their own")
    }

    func testUnreadableQueuesAndReconcileFailuresHaveNoRule() {
        XCTAssertEqual(fixes(HealingSignal(kind: .queueUnreadable, subject: "gitea", detail: "x")), [])
        XCTAssertEqual(fixes(HealingSignal(kind: .reconcileFailing, detail: "x")), [])
    }

    func testSetupChecksMapByTheirActionIDs() {
        func fix(_ id: String, _ action: String) -> Remediation? {
            fixes(HealingSignal(kind: .setupCheck, subject: id, detail: "x", setupAction: action)).first
        }
        XCTAssertEqual(fix("container-cli", "start_container_system"), Remediation(.startContainerSystem))
        XCTAssertEqual(fix("tart", "install_tart"), Remediation(.repairRuntime, subject: "tart"))
        XCTAssertEqual(fix("tart-rollback", "rollback_tart"), Remediation(.repairTart))
        XCTAssertEqual(fix("docker-cli", "install_docker"), Remediation(.repairRuntime, subject: "docker"))
        XCTAssertEqual(fix("host-agent", "install_host_agent"), Remediation(.repairRuntime, subject: "host"))
        XCTAssertEqual(
            fix("account-token-work", "replace_account_token"), Remediation(.replaceToken, subject: "work"))
        XCTAssertEqual(fix("image", "prepare_image")?.kind, .prepareImage)
        XCTAssertEqual(fix("container-kernel", "install_container_kernel")?.kind, .reviewSetup)
    }

    func testSlowHealingProblemsWaitBeforeAnythingActs() {
        XCTAssertEqual(HealingPlaybook.minimumAge(of: .instanceGone), 0)
        XCTAssertGreaterThan(HealingPlaybook.minimumAge(of: .queueUnreadable), 0)
        XCTAssertGreaterThan(
            HealingPlaybook.minimumAge(of: .teardownStuck), HealingPlaybook.minimumAge(of: .queueUnreadable))
    }

    // MARK: - Advisor candidates

    func testCandidatesFitTheSubject() {
        let spawn = HealingSignal(kind: .spawnFailures, subject: "appleContainer", detail: "x")
        XCTAssertEqual(
            HealingPlaybook.candidates(for: spawn, context: pruning).map(\.kind),
            [.repairRuntime, .startContainerSystem, .pruneImages])
        let queue = HealingSignal(kind: .queueUnreadable, subject: "gitea", detail: "x")
        XCTAssertEqual(
            HealingPlaybook.candidates(for: queue, context: pruning), [Remediation(.retryForgeAttach, subject: "gitea")]
        )
    }

    func testTokensAndSetupAreNeverOfferedToTheAdvisor() {
        XCTAssertEqual(
            HealingPlaybook.candidates(for: HealingSignal(kind: .credentials, detail: "x"), context: pruning), [])
        let setup = HealingSignal(kind: .setupCheck, subject: "tart", detail: "x", setupAction: "install_tart")
        XCTAssertEqual(HealingPlaybook.candidates(for: setup, context: pruning), [])
        let stuck = HealingSignal(kind: .teardownStuck, subject: "kinhin-1-a", detail: "x")
        XCTAssertEqual(HealingPlaybook.candidates(for: stuck, context: pruning), [], "a stuck teardown is the user's")
    }

    func testNoCandidateIsEverManual() {
        for kind in HealingSignal.Kind.allCases {
            let signal = HealingSignal(kind: kind, subject: "docker", detail: "x")
            for fix in HealingPlaybook.candidates(for: signal, context: pruning) {
                XCTAssertNotEqual(fix.tier, .manual, "\(kind) offers \(fix.kind)")
            }
        }
    }
}
