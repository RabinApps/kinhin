import Foundation

/// The shell step that installs one trimtest release into an image being baked, for the Linux bakes (Apple container,
/// Docker) and the Tart VM bakes alike.
///
/// The script picks the release asset from the guest's own `uname -sm`, verifies its SHA-256 when the config pins one,
/// installs it at `TrimtestConfig.installPath`, and prints the version, so the bake log records what went in. It is
/// generated on the host and run verbatim: the guest needs `curl`, which every supported base image has.
struct TrimtestInstaller {
    /// The install script for `trimtest`. `latest` has no checksum by design (the asset changes with each release), so
    /// it is downloaded unverified and the log says so; a pinned release is verified or the bake fails.
    static func script(for trimtest: KinhinConfig.TrimtestConfig) -> String {
        var lines: [String] = []
        lines.append("set -euo pipefail")
        lines.append(
            """
            os="$(uname -s)"
            arch="$(uname -m)"
            case "$os" in
              Darwin) platform="darwin" ;;
              Linux) platform="linux" ;;
              *) echo "trimtest: unsupported guest OS $os" >&2; exit 1 ;;
            esac
            case "$arch" in
              arm64|aarch64) arch="arm64" ;;
              x86_64|amd64) arch="x86_64" ;;
              *) echo "trimtest: unsupported architecture $arch" >&2; exit 1 ;;
            esac
            asset="trimtest-${platform}-${arch}"
            """)
        // The prefix is configuration, so it is quoted as literal data: a mirror path containing `$` or `'` must
        // reach curl untouched. The asset is expanded by the shell.
        lines.append("url=\(RunnerBootstrap.shellQuote(trimtest.releaseURLPrefix))/${asset}")
        lines.append("tmp=\"$(mktemp -d)\"")
        lines.append("trap 'rm -rf \"$tmp\"' EXIT")
        lines.append("echo \"trimtest: downloading \\(trimtest.version) (${asset})\"")
        lines.append("curl -fsSL \"$url\" -o \"$tmp/$asset\"")
        if let hex = trimtest.checksumHex {
            lines.append(
                """
                if command -v sha256sum >/dev/null 2>&1; then
                  printf '%s  %s\\n' '\(hex)' "$tmp/$asset" | sha256sum -c -
                else
                  printf '%s  %s\\n' '\(hex)' "$tmp/$asset" | shasum -a 256 -c -
                fi
                """)
        } else {
            lines.append("echo \"trimtest: version: latest is not checksum-verified (pin a version to verify one)\"")
        }
        // `/usr/local/bin` is root-owned on the Tart guests (a Linux guest's admin user reaches it through sudo, and
        // so does a macOS guest's), while the container bakes already run as root.
        lines.append("SUDO=\"\"")
        lines.append("if [ \"$(id -u)\" -ne 0 ]; then SUDO=sudo; fi")
        lines.append("$SUDO install -d -m 0755 \"\(installDirectory)\"")
        lines.append("$SUDO install -m 0755 \"$tmp/$asset\" \"\(KinhinConfig.TrimtestConfig.installPath)\"")
        lines.append("\"\(KinhinConfig.TrimtestConfig.installPath)\" --version")
        return lines.joined(separator: "\n")
    }

    /// The directory the binary is installed into (`/usr/local/bin`).
    static var installDirectory: String {
        (KinhinConfig.TrimtestConfig.installPath as NSString).deletingLastPathComponent
    }
}
