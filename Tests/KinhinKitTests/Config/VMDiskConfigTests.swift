import XCTest

@testable import KinhinKit

/// `vm.disk_gb` parsing: the real Tart disk size, and the planning footprint it falls back to.
final class VMDiskConfigTests: XCTestCase {
    private static let account = """
        accounts:
          - name: github
            forge: github
            scope: "acme/widgets"
        """

    func testVMDiskSetsTheVMAndFallsBackToPlanning() throws {
        let cfg = try ConfigLoader.parse("\(Self.account)\nlabels: [x]\nvm:\n  disk_gb: 120\n")
        XCTAssertEqual(cfg.vm.diskGB, 120)
        XCTAssertEqual(cfg.diskGB, 120, "the planning footprint follows the real disk unless disk_gb is set")
    }

    func testTopLevelDiskGBWinsForPlanning() throws {
        let cfg = try ConfigLoader.parse("\(Self.account)\nlabels: [x]\ndisk_gb: 50\nvm:\n  disk_gb: 120\n")
        XCTAssertEqual(cfg.vm.diskGB, 120)
        XCTAssertEqual(cfg.diskGB, 50)
    }

    func testVMDiskUnsetByDefault() throws {
        let cfg = try ConfigLoader.parse("\(Self.account)\nlabels: [x]\n")
        XCTAssertNil(cfg.vm.diskGB)
    }

    func testZeroVMDiskThrows() {
        XCTAssertThrowsError(
            try ConfigLoader.parse("\(Self.account)\nlabels: [x]\nvm:\n  disk_gb: 0\n")
        ) { error in
            guard case .invalid(let message) = error as? ConfigError else {
                return XCTFail("wrong error: \(error)")
            }
            XCTAssertEqual(message, "vm.disk_gb must be >= 1")
        }
    }
}
