/// The files under firewall/, which SwiftPM compiles in (`.embedInCode` in Package.swift).
enum GuestFirewallSources {
    /// File text by its name under firewall/.
    static let files: [String: String] = [
        "Dockerfile": text(PackageResources.Dockerfile),
        "go.mod": text(PackageResources.go_mod),
        "go.sum": text(PackageResources.go_sum),
        "main.go": text(PackageResources.main_go),
    ]

    private static func text(_ bytes: [UInt8]) -> String {
        String(decoding: bytes, as: UTF8.self)
    }
}
