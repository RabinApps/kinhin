import Foundation

extension KinhinConfig {
    /// One bake target's `trimtest:` setting: the release baked into its image, where the asset comes from, and how it
    /// is verified. Set on `container:`, a `container.pools:` entry, `docker:` or an `images:` entry, and at the top
    /// level for the default `image:`.
    ///
    /// A baked target advertises the derived `runs-on:` labels (`labels`) so a workflow pins the release it needs:
    /// `runs-on: [self-hosted, linux, trimtest-v1-2-3]`. Nothing else has to be written by hand.
    public struct TrimtestConfig: Sendable, Equatable {
        /// The version that follows the newest release instead of naming one (`version: latest`).
        public static let latest = "latest"
        /// Where releases come from when `repository` is left out.
        public static let defaultRepository = "trimtest/trimtest"
        /// Where the binary is installed in the guest (`/usr/local/bin` is on `PATH` for root and for the macOS
        /// `admin` user).
        public static let installPath = "/usr/local/bin/trimtest"
        /// The label every target that bakes trimtest advertises, whatever its version.
        public static let anyVersionLabel = "trimtest"

        /// The release tag to bake (`v1.2.3`), or `latest`.
        public var version: String
        /// `sha256:` plus 64 hex characters of the asset the bake downloads; required for a pinned `version` and
        /// never set with `latest`, whose asset changes with each release.
        public var checksum: String?
        /// The GitHub repository releases come from (`owner/name`).
        public var repository: String
        /// The release URL prefix, through `/releases`; nil = GitHub's. A mirror must keep the same layout:
        /// `<base>/download/<tag>/<asset>` for a pinned version, `<base>/latest/download/<asset>` for `latest`.
        public var baseURL: String?

        public init(
            version: String, checksum: String? = nil, repository: String = TrimtestConfig.defaultRepository,
            baseURL: String? = nil
        ) {
            self.version = version
            self.checksum = checksum
            self.repository = repository
            self.baseURL = baseURL
        }

        /// The block as written, for the config editors (which carry it through a section rewrite): nil when the file
        /// has none or names no version. `auto_update: true` alone reads as `latest`, as the loader reads it.
        init?(raw: PartialConfig.PartialTrimtest?) {
            guard let raw else { return nil }
            var version = raw.version
            if version == nil || version?.isEmpty == true, raw.autoUpdate == true { version = Self.latest }
            guard let version, !version.isEmpty else { return nil }
            self.init(
                version: version, checksum: raw.checksum,
                repository: raw.repository ?? Self.defaultRepository, baseURL: raw.baseURL)
        }

        /// Whether this follows the newest release rather than naming one.
        public var isLatest: Bool { version == Self.latest }

        /// The checksum without its `sha256:` prefix, as `sha256sum` prints it.
        public var checksumHex: String? {
            guard let checksum, checksum.hasPrefix("sha256:") else { return nil }
            return String(checksum.dropFirst("sha256:".count))
        }

        /// The version as a label component: `v1.2.3` → `v1-2-3`, `1.2.3-rc.1` → `1-2-3-rc-1`.
        public var versionLabel: String {
            var out = ""
            for character in version.lowercased() {
                if character.isLetter || character.isNumber {
                    out.append(character)
                } else if !out.hasSuffix("-") {
                    out.append("-")
                }
            }
            while out.hasSuffix("-") { out.removeLast() }
            return out
        }

        /// Every `runs-on:` label a target baking this release advertises, most general first: `trimtest`, then
        /// `trimtest-<version>` (`trimtest-latest` when it follows releases).
        public var labels: [String] {
            [Self.anyVersionLabel, Self.anyVersionLabel + "-" + (isLatest ? "latest" : versionLabel)]
        }

        /// The release path under `baseURL`: `<base>/download/<version>` or `<base>/latest/download`.
        public var releaseURLPrefix: String {
            let base = (baseURL ?? "https://github.com/\(repository)/releases")
                .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            return isLatest ? "\(base)/latest/download" : "\(base)/download/\(version)"
        }

        /// Whether `raw` is `sha256:` and 64 hex characters, the value a release's `.sha256` file holds.
        public static func isValidChecksum(_ raw: String) -> Bool {
            raw.range(of: #"^sha256:[0-9a-fA-F]{64}\z"#, options: .regularExpression) != nil
        }
    }
}
