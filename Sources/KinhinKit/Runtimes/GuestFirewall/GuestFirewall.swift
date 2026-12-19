import Foundation

/// The network firewall of an `isolation: strict` Linux container: it reaches the public internet, and not this
/// machine, the LAN or any other private range (firewall/main.go has the rules).
///
/// Apple `container` boots the container with an init image that loads the rules before any interface is up. Docker
/// gets them from a short-lived helper container that joins the container's network namespace. Either way the
/// container is then probed from inside, and one the rules do not hold in is not used.
struct GuestFirewall: Sendable {
    enum Method: Sendable, Equatable {
        /// Apple `container`: an init image, plus the extra blocks as a kernel argument.
        case initImage
        /// Docker: a helper container with `NET_ADMIN` in the container's network namespace.
        case helper
    }

    struct Failure: LocalizedError, Equatable {
        let reason: String
        init(_ reason: String) { self.reason = reason }
        var errorDescription: String? { "isolation: strict firewall: \(reason)" }
    }

    /// The resolvers a strict container uses: the usual ones (the gateway, the LAN's) are blocked.
    static let resolvers = ["1.1.1.1", "1.0.0.1"]
    /// Printed by the probe when every address was refused by the rules.
    static let probeMarker = "kinhin-firewall-holds"
    /// The kernel command line is short; a Mac has a handful of networks.
    static let maximumBlocks = 32
    /// How many of this machine's addresses the probe tries besides the gateway.
    static let maximumProbed = 4

    let method: Method
    let shell: ShellRunning
    let bin: String
    /// This machine's addresses (tests inject).
    var addresses: @Sendable () -> [HostAddresses.Interface] = { HostAddresses.ipv4() }

    private var images: GuestFirewallImages { GuestFirewallImages(shell: shell, bin: bin) }

    /// The networks this machine is on, whatever range they use: a public one is not covered by the private ranges.
    var blocks: [String] {
        Array(Set(addresses().map(\.network)).sorted().prefix(Self.maximumBlocks))
    }

    /// The `run` flags of a strict container. Builds the init image first where there is none.
    func runFlags() async throws -> [String] {
        let dns = Self.resolvers.flatMap { ["--dns", $0] }
        guard method == .initImage else { return dns }
        let blocks = blocks
        return ["--init-image", try await images.initfs()]
            + (blocks.isEmpty ? [] : ["--kernel-arg", "kinhin_block=" + blocks.joined(separator: ",")])
            + StrictKernelSurface.kernelArguments + dns
    }

    /// Loads the rules where the runtime has not (Docker), then probes. Throws unless the running container `id` is
    /// held in, and the caller must remove it then.
    func enforce(_ id: String) async throws {
        if method == .helper { try await apply(to: id) }
        try await probe(id)
    }

    private func apply(to id: String) async throws {
        let tag = try await images.helper()
        let result = try await shell.run(
            [
                bin, "run", "--rm", "--pull", "never", "--network", "container:\(id)", "--cap-drop", "ALL",
                "--cap-add", "NET_ADMIN", "--read-only", "--security-opt", "no-new-privileges", tag, "apply",
            ] + blocks, cwd: nil, timeout: 60)
        guard result.succeeded else {
            throw Failure("loading the rules into \(id) failed: \(result.failureExcerpt)")
        }
    }

    private func probe(_ id: String) async throws {
        let targets = Self.probeTargets(addresses())
        let result = try await shell.run(
            [bin, "exec", id, "/bin/bash", "-c", Self.probeScript(method, targets: targets)], cwd: nil, timeout: 60)
        guard result.succeeded, result.outputLines.contains(Self.probeMarker) else {
            let detail = (result.stdout + result.stderr).trimmingCharacters(in: .whitespacesAndNewlines)
            throw Failure("\(id) is not held in: \(LogRedactor.tail(detail, limit: 300))")
        }
    }

    /// A few of this machine's own addresses, its LAN interfaces before container bridges.
    static func probeTargets(_ interfaces: [HostAddresses.Interface]) -> [String] {
        let virtual = ["bridge", "docker", "br-", "veth"]
        let ordered = interfaces.sorted { a, b in
            let rank = { (name: String) in virtual.contains { name.hasPrefix($0) } ? 1 : 0 }
            return (rank(a.name), a.name, a.address) < (rank(b.name), b.name, b.address)
        }
        return Array(ordered.map(\.address).prefix(maximumProbed))
    }

    /// Connects to the gateway and `targets` from inside. Only the answer the rules give passes: a connection, a
    /// refusal or silence each means the packet got out. The kernel limits are checked first.
    static func probeScript(_ method: Method, targets: [String]) -> String {
        """
        export LC_ALL=C
        \(StrictKernelSurface.check(method))
        hop=
        while read -r _ destination next _; do
          if [ "$destination" = 00000000 ]; then hop=$next; break; fi
        done < /proc/net/route
        [ ${#hop} -eq 8 ] || { echo "no default gateway to probe"; exit 1; }
        gateway=$(printf '%d.%d.%d.%d' "0x${hop:6:2}" "0x${hop:4:2}" "0x${hop:2:2}" "0x${hop:0:2}")
        for address in "$gateway" \(targets.joined(separator: " ")); do
          if answer=$(timeout 5 bash -c "exec 3<>/dev/tcp/$address/9" 2>&1); then
            echo "reached $address"; exit 1
          fi
          case $answer in
            *"No route to host"*) ;;
            *) echo "not blocked: $address: ${answer:-no answer}"; exit 1 ;;
          esac
        done
        echo \(probeMarker)
        """
    }
}
