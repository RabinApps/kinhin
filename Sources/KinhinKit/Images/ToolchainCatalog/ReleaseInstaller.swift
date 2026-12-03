import Foundation

/// The shell step that installs one binary from a release archive, for the Linux bakes, the Tart VM bakes and the per-job helper.
///
/// The script picks the asset from the guest's own `uname -sm`, verifies its SHA-256 when the config pins one,
/// unpacks it and installs the binary in `/usr/local/bin`. It runs in a subshell, so its trap and variables stay out of the surrounding
/// toolchain script; a failure there still fails that script.
enum ReleaseInstaller {
    /// Where release binaries go (`PATH` for root and for the macOS `admin` user).
    static let installDirectory = "/usr/local/bin"

    static func script(for release: ResolvedRelease) -> String {
        var lines = ["# \(release.id) from its releases", "("]
        lines.append(
            """
            os="$(uname -s)"
            arch="$(uname -m)"
            case "$os" in
              Darwin) platform="apple-darwin" ;;
              Linux) platform="unknown-linux-gnu" ;;
              *) echo "\(release.id): unsupported guest OS $os" >&2; exit 1 ;;
            esac
            case "$arch" in
              arm64|aarch64) arch="aarch64" ;;
              x86_64|amd64) arch="x86_64" ;;
              *) echo "\(release.id): unsupported architecture $arch" >&2; exit 1 ;;
            esac
            asset="\(release.id)-${arch}-${platform}.tar.gz"
            """)
        // The prefix is configuration, so it is quoted as literal data: a mirror path containing `$` or `'` must
        // reach curl untouched. The asset is expanded by the shell.
        let base = (release.baseURL ?? "https://github.com/\(release.repository)/releases")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let latest = RunnerBootstrap.shellQuote("\(base)/latest/download")
        if release.version == ResolvedRelease.latest {
            lines.append("url=\(latest)/${asset}")
        } else {
            lines.append("url=\(RunnerBootstrap.shellQuote("\(base)/download/\(release.version)"))/${asset}")
            // The per-job helper substitutes the version at run time, and `latest` has a path of its own.
            if release.version == ToolchainHelperEntry.versionSentinel {
                lines.append(
                    "if [ \(RunnerBootstrap.shellQuote(release.version)) = latest ]; then url=\(latest)/${asset}; fi")
            }
        }
        lines.append("tmp=\"$(mktemp -d)\"")
        lines.append("trap 'rm -rf \"$tmp\"' EXIT")
        lines.append("echo \"\(release.id): downloading ${url}\"")
        lines.append("curl --proto-redir '=https' --tlsv1.2 -fsSL \"$url\" -o \"$tmp/$asset\"")
        if let checksum = release.checksum, checksum.hasPrefix("sha256:") {
            let hex = checksum.dropFirst("sha256:".count)
            lines.append(
                """
                if command -v sha256sum >/dev/null 2>&1; then
                  printf '%s  %s\\n' '\(hex)' "$tmp/$asset" | sha256sum -c -
                else
                  printf '%s  %s\\n' '\(hex)' "$tmp/$asset" | shasum -a 256 -c -
                fi
                """)
        } else {
            lines.append("echo \"\(release.id): no checksum configured, so this download is not verified\"")
        }
        lines.append("mkdir \"$tmp/out\"")
        lines.append("tar -xzf \"$tmp/$asset\" -C \"$tmp/out\"")
        lines.append("binary=\"$(find \"$tmp/out\" -type f -name '\(release.id)')\"")
        let missing = "\(release.id): ${asset} holds no single '\(release.id)' file"
        lines.append("[ -f \"$binary\" ] || { echo \"\(missing)\" >&2; exit 1; }")
        // `/usr/local/bin` is root-owned on the Tart guests; the container bakes already run as root.
        lines.append("SUDO=\"\"")
        lines.append("if [ \"$(id -u)\" -ne 0 ]; then SUDO=sudo; fi")
        lines.append("$SUDO install -d -m 0755 \"\(installDirectory)\"")
        lines.append("$SUDO install -m 0755 \"$binary\" \"\(installDirectory)/\(release.id)\"")
        lines.append(")")
        return lines.joined(separator: "\n")
    }
}
