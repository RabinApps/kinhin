import XCTest

@testable import KinhinKit

/// The procfs parsers behind the Linux host probes; pure, so they run on macOS too.
final class LinuxHostParsingTests: XCTestCase {
    func testProcStatCountsIdleAndIOWaitAsIdle() {
        let stat = "cpu  100 5 50 800 20 3 2 10 0 0\ncpu0 50 2 25 400 10 1 1 5 0 0\n"
        XCTAssertEqual(HostUsageProbe.ticks(procStat: stat), CPUTicks(busy: 170, total: 990))
        XCTAssertNil(HostUsageProbe.ticks(procStat: "intr 12345\n"))
    }

    func testProcMeminfoUsesAvailableMemory() throws {
        let meminfo = "MemTotal:       1000 kB\nMemFree:         100 kB\nMemAvailable:    400 kB\n"
        let memory = try XCTUnwrap(HostUsageProbe.memory(procMeminfo: meminfo))
        XCTAssertEqual(memory.totalBytes, 1_024_000)
        XCTAssertEqual(memory.usedBytes, 614_400)
        XCTAssertNil(HostUsageProbe.memory(procMeminfo: "MemTotal: 1000 kB\n"))
    }

    func testMountPointIsTheLongestMatch() {
        let mounts = """
            overlay / overlay rw 0 0
            /dev/sda1 /srv ext4 rw 0 0
            /dev/sdb1 /srv/build\\040disk ext4 rw 0 0
            """
        XCTAssertEqual(StoragePreflight.mountPoint(holding: "/srv/build disk/cache", mounts: mounts), "/srv/build disk")
        XCTAssertEqual(StoragePreflight.mountPoint(holding: "/srvother", mounts: mounts), "/")
    }
}
