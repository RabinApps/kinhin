import Foundation

extension OutsideRunnerProgram {
    /// The JDK in the runner package: Temurin's macOS archive is a bundle, its Linux one a plain folder.
    static func javaHome(program: URL, host: HostOS = .current) -> URL {
        program.appendingPathComponent(host == .macOS ? "jdk/Contents/Home" : "jdk", isDirectory: true)
    }
}
