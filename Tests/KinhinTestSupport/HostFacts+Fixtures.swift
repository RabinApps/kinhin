import Foundation
import KinhinKit

/// Host fixtures. A test names the host it describes, so its result does not depend on the machine it runs on.
extension HostFacts {
    /// A Mac: Apple silicon with 16 GB unless told otherwise.
    public static func macOS(_ major: Int = 26, arm64: Bool = true, memoryGB: Int = 16) -> HostFacts {
        HostFacts(
            os: .macOS, arch: arm64 ? .arm64 : .x86_64, memoryGB: memoryGB,
            osVersion: OperatingSystemVersion(majorVersion: major, minorVersion: 0, patchVersion: 0))
    }

    /// An x86_64 Linux host with 16 GB.
    public static var linux: HostFacts {
        HostFacts(
            os: .linux, arch: .x86_64, memoryGB: 16,
            osVersion: OperatingSystemVersion(majorVersion: 6, minorVersion: 8, patchVersion: 0))
    }
}
