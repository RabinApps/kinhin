@testable import KinhinKit

/// What the host's native platform adds to a pool's labels and argv. Expectations derive from `LinuxPlatform.native`
/// instead of a literal architecture: on Apple Silicon (`arm64`) nothing is added; on an amd64 host a pool on the
/// native platform carries `x64` and `--platform linux/amd64`.
enum NativeArchLabels {
    /// The extra label a pool on the native platform gets (`x64` on amd64, none on arm64).
    static var extra: [String] { LinuxPlatform.native == .amd64 ? [LinuxPlatform.amd64.runnerLabel] : [] }

    /// The architecture a job can ask for that no native-platform pool serves.
    static var foreignArch: String {
        LinuxPlatform.native == .amd64 ? LinuxPlatform.arm64.runnerLabel : LinuxPlatform.amd64.runnerLabel
    }
}
