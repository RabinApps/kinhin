import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// What a `strict` VM's Softnet is told. Whether Softnet then holds is `TartHostileLiveTests`' job.
final class TartSoftnetRulesTests: XCTestCase {
    func testOnlyStrictSealsTheVMFromTheMac() {
        XCTAssertEqual(TartNetwork(.make(.strict, explicit: false)), .sealed)
        XCTAssertEqual(TartNetwork(.make(.shared, explicit: false)), .configured)
        XCTAssertEqual(TartNetwork(.make(.shared, explicit: false).requiringSoftnet()), .softnet)
        XCTAssertEqual(TartNetwork(.make(.off, explicit: true)), .configured)
    }

    func testASealedRunBlocksTheMacItsAddressesAndMulticast() throws {
        let arguments = TartController.runArguments(
            name: "kinhin-1", mounts: [], softnet: true, sealedFrom: ["203.0.113.7"])
        XCTAssertEqual(
            arguments,
            [
                "run", "--no-graphics", "--no-clipboard", "--no-audio", "--net-softnet",
                "--net-softnet-block=out @host,in 0.0.0.0/0,out 224.0.0.0/4,out 203.0.113.7/32",
                "--net-softnet-allow=out proto udp @host port 53,out proto tcp @host port 53,"
                    + "out proto udp @host port 67,in @host",
                "kinhin-1",
            ])
    }

    func testAnUnsealedRunAddsNoRules() {
        let arguments = TartController.runArguments(name: "kinhin-1", mounts: [], softnet: true)
        XCTAssertEqual(
            arguments, ["run", "--no-graphics", "--no-clipboard", "--no-audio", "--net-softnet", "kinhin-1"])
    }

    func testAStrictTartRuntimeAsksForASealedVM() async throws {
        let tart = FakeTart()
        let runtime = TartRuntime(tart: tart, bootTimeout: { 30 })
        try await runtime.provision(
            id: "kinhin-1",
            route: RepoRoute(
                repo: "acme/web", image: "img", ephemeral: true, bootTimeout: 30,
                isolation: .make(.strict, explicit: false, origin: .unknown)))
        XCTAssertEqual(tart.runNetworks, [.sealed])
    }

    func testDoctorAsksForANewerSoftnetOnlyWhereStrictVMsNeedItsRules() throws {
        var config = makeTestConfig()
        config.isolation = .strict
        let strict = try XCTUnwrap(
            DoctorReportBuilder.securitySection(
                config: config, softnetInstalled: true, softnetHasRules: false))
        XCTAssertFalse(strict.ok)
        XCTAssertTrue(strict.fix?.contains("brew upgrade") == true, strict.fix ?? "no fix")
        let containersOnly = try XCTUnwrap(
            DoctorReportBuilder.securitySection(
                config: config, softnetInstalled: true, usesTart: false, softnetHasRules: false))
        XCTAssertTrue(containersOnly.ok)
    }

    func testHostAddressesLeaveOutLoopback() {
        XCTAssertFalse(TartSoftnetRules.hostIPv4Addresses().contains { $0.hasPrefix("127.") })
    }
}
