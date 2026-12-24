import Foundation

extension KinhinConfig {
    /// The `tart:` section: what is baked into the Tart VM images, per guest OS.
    public struct TartConfig: Sendable, Equatable {
        /// Host path of a script run as `admin` in every macOS Tart image after the runner agents install
        /// (`tart.macos.provision_script`); nil = none.
        public var macOSProvisionScript: String?
        /// The same for every Linux Tart image (`tart.linux.provision_script`); nil = none.
        public var linuxProvisionScript: String?

        public init(macOSProvisionScript: String? = nil, linuxProvisionScript: String? = nil) {
            self.macOSProvisionScript = macOSProvisionScript
            self.linuxProvisionScript = linuxProvisionScript
        }

        /// The script for a guest of `os`, nil when that OS has none.
        public func provisionScript(for os: GuestOS) -> String? {
            os == .macOS ? macOSProvisionScript : linuxProvisionScript
        }

        /// Every configured script with its config key, macOS first.
        public var provisionScripts: [(path: String, key: String, os: GuestOS)] {
            [
                macOSProvisionScript.map { ($0, Self.key(for: .macOS), GuestOS.macOS) },
                linuxProvisionScript.map { ($0, Self.key(for: .linux), GuestOS.linux) },
            ].compactMap { $0 }
        }

        /// `tart.macos.provision_script` or `tart.linux.provision_script`.
        public static func key(for os: GuestOS) -> String {
            "tart.\(os == .macOS ? "macos" : "linux").provision_script"
        }
    }
}
