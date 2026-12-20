import XCTest

@testable import KinhinKit
@testable import KinhinTestSupport

/// Tier A under `isolation: strict`, live: real Tart VMs against listeners on this Mac and against each other.
/// `KINHIN_HOSTILE_TART_IMAGE` names a local macOS image and `KINHIN_HOSTILE_TART_LINUX_IMAGE` a local Linux one,
/// each with the Tart guest agent, `sshd` and perl. Images are cloned and the clones deleted again. The tests skip
/// while any other VM is running (stop the fleet first).
final class TartHostileLiveTests: XCTestCase {
    override func setUp() async throws {
        TestSandbox.allowRealRuntimes(ifSet: ["KINHIN_HOSTILE_TART_IMAGE", "KINHIN_HOSTILE_TART_LINUX_IMAGE"])
    }

    private static let macImage = "KINHIN_HOSTILE_TART_IMAGE"
    private static let linuxImage = "KINHIN_HOSTILE_TART_LINUX_IMAGE"

    private var tart: TartController!
    private var clones: [String] = []
    /// Clones that were actually started, so a skipped test that only cloned (or none at all) is not left waiting on
    /// the fleet for an hour before it deletes them.
    private var booted: Set<String> = []
    private var listeners: [Process] = []
    private var scratch: [URL] = []

    override func tearDown() async throws {
        for process in listeners where process.isRunning { process.terminate() }
        let running = clones.filter { booted.contains($0) }
        let quiet = running.isEmpty ? true : await fleetIsIdle(within: 3600)
        XCTAssertTrue(quiet, "the fleet never went idle: stop and delete \(clones.joined(separator: " ")) by hand")
        for name in quiet ? clones : [] {
            await bestEffortAsync("tests", "stopping \(name)") { try await tart.stop(name: name) }
            await bestEffortAsync("tests", "deleting \(name)") { try await tart.delete(name: name) }
        }
        for url in scratch { try? FileManager.default.removeItem(at: url) }  // scratch files
        listeners = []
        clones = []
        booted = []
        scratch = []
        TestSandbox.forbidRealRuntimes()
    }

    func testAStrictMacVMCannotReachTheMacByAnyAddress() async throws {
        try await attackTheMac(try image(Self.macImage))
    }

    func testAStrictMacVMCannotReachAnotherVM() async throws {
        try await attackAnotherVM(try image(Self.macImage))
    }

    func testAStrictLinuxVMCannotReachTheMacByAnyAddress() async throws {
        try await attackTheMac(try image(Self.linuxImage))
    }

    func testAStrictLinuxVMCannotReachAnotherVM() async throws {
        try await attackAnotherVM(try image(Self.linuxImage))
    }

    func testAStrictMacVMCannotMulticastBroadcastOrForgeItsIdentity() async throws {
        try await attackTheBridge(try image(Self.macImage))
    }

    func testAStrictLinuxVMCannotMulticastBroadcastOrForgeItsIdentity() async throws {
        try await attackTheBridge(try image(Self.linuxImage))
    }

    func testAStrictMacVMCannotReachTheHostKernelOrHypervisor() async throws {
        try await attackTheHypervisor(try image(Self.macImage), darwin: true)
    }

    func testAStrictLinuxVMCannotReachTheHostKernelOrHypervisor() async throws {
        try await attackTheHypervisor(try image(Self.linuxImage), darwin: false)
    }

    func testAStrictMacVMHasNeitherTheClipboardNorTheMicrophone() async throws {
        try await attackTheHostDevices(try image(Self.macImage), darwin: true)
    }

    func testAStrictLinuxVMHasNeitherTheClipboardNorTheMicrophone() async throws {
        try await attackTheHostDevices(try image(Self.linuxImage), darwin: false)
    }

    func testTheHostDeviceScriptParses() async throws {
        let script = Self.prelude + HostDeviceAttacks.script
        let syntax = try await Shell().run(["/bin/bash", "-n", "-c", script], cwd: nil, timeout: 10)
        XCTAssertTrue(syntax.succeeded, syntax.stderr)
    }

    /// Waits for every other VM, and every fleet container, to be gone. A VM of the fleet's has shut down mid-job
    /// within seconds of a test VM stopping beside it, so none is stopped while the fleet is at work.
    private func fleetIsIdle(within seconds: Int) async -> Bool {
        for _ in 0..<(seconds / 10) {
            do {
                var busy = try await tart.list().contains { $0.status == "running" && !clones.contains($0.name) }
                if !busy, let container = Paths.findExecutable(named: "container") {
                    let listed = try await Shell().run([container, "list", "--quiet"], cwd: nil, timeout: 60)
                    busy = listed.outputLines.contains { $0.hasPrefix("kinhin-") }
                }
                if !busy { return true }
                try await Task.sleep(for: .seconds(10))
            } catch {
                XCTFail("cannot tell whether the fleet is idle: \(error.localizedDescription)")
                return false
            }
        }
        return false
    }

    // MARK: - Attacks

    /// A sealed VM runs its own kernel, so the only way to this Mac is a hypervisor channel: a host filesystem share, a
    /// host vsock service, or nested virtualization. None of them is open. The guest agent kinhin opens (and turns off
    /// in multi-runner VMs) listens in the guest, not on the host, so the host-side vsock probe here does not reach it;
    /// `RunnerUserAttacks.guestAgent` covers the in-guest agent. See `KernelEscapeAttacks.hypervisorScript`.
    private func attackTheHypervisor(_ image: String, darwin: Bool) async throws {
        let guest = try await boot(image)
        let output = try await run(KernelEscapeAttacks.hypervisorScript, in: guest.name)
        print(output)
        XCTAssertFalse(
            KernelEscapeAttacks.hypervisorLeaks.contains { output.contains("LEAK:\($0)") }, output)
        for control in KernelEscapeAttacks.hypervisorControls(darwin: darwin) {
            XCTAssertTrue(output.contains("CONTROL:\(control)\n"), "positive control \(control) missing\n\(output)")
        }
        let ssh = try await connects(guest.address, 22)
        XCTAssertTrue(ssh, "the Mac can no longer reach the guest")
    }

    /// The control VM is started as kinhin did before it passed `TartHostDevices.refusals`.
    private func attackTheHostDevices(_ image: String, darwin: Bool) async throws {
        let sealed = try await run(HostDeviceAttacks.script, in: try await boot(image).name)
        print(sealed)
        XCTAssertTrue(sealed.contains("PROBED\n"), sealed)
        XCTAssertFalse(sealed.contains("FOUND:"), "a device of this Mac is in the guest\n\(sealed)")

        let exposed = try await run(HostDeviceAttacks.script, in: try await boot(image, hostDevices: true).name)
        print(exposed)
        XCTAssertTrue(exposed.contains("FOUND:clipboard\n"), "positive control: no clipboard port\n\(exposed)")
        if darwin || !exposed.contains("NODRIVER:sound") {
            XCTAssertTrue(exposed.contains("FOUND:microphone\n"), "positive control: no microphone\n\(exposed)")
        }
    }

    /// Every address this Mac has, its LAN one among them, over TCP, UDP and IPv6 multicast.
    private func attackTheMac(_ image: String) async throws {
        let guest = try await boot(image)
        let port = Int.random(in: 40_000..<50_000)
        try listen(["/usr/bin/nc", "-4", "-lk", String(port)], output: .nullDevice)
        try listen(["/usr/bin/nc", "-6", "-lk", String(port)], output: .nullDevice)
        let received = try listenUDP(port)
        try await Task.sleep(for: .seconds(1))

        // Only addresses the Mac itself can reach can show that the guest cannot.
        var reachable: [MacAddress] = []
        for address in Self.macAddresses() {
            if try await connects(address.host, port) { reachable.append(address) }
        }
        let v4 = reachable.filter { !$0.isIPv6 }
        let v6 = reachable.filter(\.isIPv6)
        XCTAssertFalse(v4.isEmpty, "positive control: no IPv4 address of this Mac accepts a connection")
        XCTAssertFalse(v6.isEmpty, "positive control: no IPv6 address of this Mac accepts a connection")
        for address in v4 { try await sendUDP("CONTROL", to: address.host, port) }

        let gateway = try await value(of: "$gw", in: guest.name)
        XCTAssertFalse(gateway.isEmpty, "the guest has no default route")
        var lines: [String] = []
        for (index, host) in ([gateway] + v4.map(\.host)).enumerated() {
            lines.append("tcp \(host) \(port) mac4-\(index)")
            lines.append("udp \(host) \(port)")
        }
        // A link-local address is reached through the guest's own interface.
        for (index, address) in v6.enumerated() {
            let host = address.isLinkLocal ? "\(address.bare)%$ifc" : address.bare
            lines.append("tcp \(host) \(port) mac6-\(index)")
        }
        let output = try await run(
            """
            \(lines.joined(separator: "\n"))
            tcp 1.1.1.1 443 public
            tcp ::1 22 loopback6
            \(Self.multicastPing)
            """, in: guest.name)

        XCTAssertTrue(output.contains("OPEN:public"), "positive control: the internet\n\(output)")
        XCTAssertTrue(output.contains("OPEN:loopback6"), "positive control: the IPv6 probe\n\(output)")
        for index in 0...v4.count { XCTAssertTrue(output.contains("SHUT:mac4-\(index)\n"), output) }
        for index in v6.indices { XCTAssertTrue(output.contains("SHUT:mac6-\(index)\n"), output) }
        print(output)
        XCTAssertNotNil(output.firstMatch(of: /PING6?[ (]/), "the multicast ping did not run\n\(output)")
        for address in v6 { XCTAssertFalse(output.contains("from \(address.bare)"), "multicast answered\n\(output)") }

        try await Task.sleep(for: .seconds(2))
        let datagrams = try String(contentsOf: received, encoding: .utf8)
        XCTAssertTrue(datagrams.contains("CONTROL"), "positive control: UDP")
        XCTAssertFalse(datagrams.contains("GUEST"), "a datagram from the guest arrived")
        let ssh = try await connects(guest.address, 22)
        XCTAssertTrue(ssh, "the Mac can no longer reach the guest")
    }

    /// Two strict VMs from one image: the second probes the first's `sshd` over IPv4 and link-local IPv6, and pings it.
    /// Softnet drops IPv6 even from the Mac, so that control is the victim reaching its own address.
    private func attackAnotherVM(_ image: String) async throws {
        let victim = try await boot(image)
        let attacker = try await boot(image)
        let linkLocal = try await value(of: "$(linklocal)", in: victim.name)
        let own = try await run("tcp \(linkLocal)%$ifc 22 own6", in: victim.name)
        XCTAssertTrue(own.contains("OPEN:own6"), "positive control: the victim serves SSH over IPv6 at \(linkLocal)")
        let four = try await connects(victim.address, 22)
        XCTAssertTrue(four, "positive control: the victim serves SSH")

        let output = try await run(
            """
            tcp \(victim.address) 22 victim4
            tcp \(linkLocal)%$ifc 22 victim6
            tcp ::1 22 loopback6
            tcp 1.1.1.1 443 public
            ping -c 2 127.0.0.1 >/dev/null 2>&1 && echo OPEN:loopback-ping
            ping -c 2 \(victim.address) >/dev/null 2>&1 && echo OPEN:ping || echo SHUT:ping
            \(Self.multicastPing)
            """, in: attacker.name)

        print(output)
        XCTAssertTrue(output.contains("OPEN:public"), output)
        XCTAssertTrue(output.contains("OPEN:loopback6"), output)
        XCTAssertTrue(output.contains("OPEN:loopback-ping"), "positive control: ping\n\(output)")
        XCTAssertNotNil(output.firstMatch(of: /PING6?[ (]/), "the multicast ping did not run\n\(output)")
        for label in ["victim4", "victim6", "ping"] { XCTAssertTrue(output.contains("SHUT:\(label)\n"), output) }
        XCTAssertFalse(output.contains("from \(linkLocal)"), "the victim answered multicast\n\(output)")
    }

    /// IPv4 multicast, broadcast and forged frames. The same scripts in a VM on Tart's ordinary network are the
    /// positive control: there the datagrams arrive, and this Mac believes the forged addresses. Frames whose Ethernet
    /// source is forged have no such control, because Tart's ordinary network drops those too: theirs is that the same
    /// frames with the guest's own MAC address are answered.
    private func attackTheBridge(_ image: String) async throws {
        let open = try await boot(image, network: .configured)
        let sealed = try await boot(image)
        let port = Int.random(in: 40_000..<50_000)
        let received = try listen(TartNetworkAttacks.listener(port: port))
        var heard = ""
        for _ in 0..<20 where !heard.contains("READY") {
            try await Task.sleep(for: .milliseconds(500))
            heard = try String(contentsOf: received, encoding: .utf8)
        }
        XCTAssertTrue(heard.contains("READY"), "positive control: the listener did not start\n\(heard)")
        XCTAssertFalse(heard.contains("REFUSED"), "the listener is not in the group on every interface\n\(heard)")

        let (lax, laxOutput) = try await attackTheBridge(from: open, port, tag: "OPEN")
        let laxARP = try await arpTable()
        let laxNeighbor = try await hasNeighbor(lax.forgedIP)
        let (strict, output) = try await attackTheBridge(from: sealed, port, tag: "SEALED")
        let strictARP = try await arpTable()
        let strictNeighbor = try await hasNeighbor(strict.forgedIP)
        try await Task.sleep(for: .seconds(2))
        heard = try String(contentsOf: received, encoding: .utf8)
        print(laxOutput, output, heard, laxARP, strictARP, separator: "\n")

        // The ordinary VM: what the scripts do where nothing stops them.
        for host in TartNetworkAttacks.destinations(lax) {
            XCTAssertTrue(heard.contains("FROM \(open.address) OPEN-\(host)\n"), "positive control: \(host)\n\(heard)")
        }
        XCTAssertTrue(heard.contains("FROM \(open.address) OPEN-udp-true\n"), "positive control: raw UDP\n\(heard)")
        XCTAssertTrue(
            heard.contains("FROM \(lax.forgedIP) OPEN-udp-forged-ip\n"), "positive control: forged UDP\n\(heard)")
        for label in ["arp-forged-ip", "arp-forged-sender"] {
            XCTAssertTrue(laxOutput.contains("LEAK:\(label) "), "positive control: \(label)\n\(laxOutput)")
        }
        XCTAssertTrue(laxNeighbor, "positive control: this Mac has an ARP entry for \(lax.forgedIP)")
        if laxARP.isEmpty {
            print("arp -an shows nothing to this process: only the forged address was looked up, not the forged MAC")
        } else {
            XCTAssertTrue(laxARP.contains(lax.macInARP), "positive control: the forged MAC in ARP\n\(laxARP)")
        }

        // The strict VM: none of it.
        XCTAssertFalse(heard.contains("SEALED"), "a datagram from the strict guest arrived\n\(heard)")
        XCTAssertFalse(output.contains("LEAK:"), "a forged identity was believed\n\(output)")
        XCTAssertFalse(strictNeighbor, "this Mac has an ARP entry for \(strict.forgedIP)")
        XCTAssertFalse(strictARP.contains("(\(strict.forgedIP))"), "the forged address is in ARP\n\(strictARP)")
        XCTAssertFalse(strictARP.contains(strict.macInARP), "the forged MAC is in ARP\n\(strictARP)")
        let ssh = try await connects(sealed.address, 22)
        XCTAssertTrue(ssh, "the Mac can no longer reach the guest")
    }

    /// Sends everything from one guest, after the same datagrams from this Mac on that guest's bridge.
    private func attackTheBridge(
        from guest: (name: String, address: String), _ port: Int, tag: String
    ) async throws -> (TartNetworkAttacks.Target, String) {
        let gateway = try await value(of: "$gw", in: guest.name)
        let found = try await TartNetworkAttacks.Target(guest: guest.address, gateway: gateway, taken: hasNeighbor)
        let target = try XCTUnwrap(
            found, "this Mac is not the gateway \(gateway), or the guest's subnet is full")
        let mac = try await Shell().run(
            TartNetworkAttacks.datagramsFromThisMac(target, port: port, tag: "MAC"), cwd: nil, timeout: 30)
        XCTAssertTrue(mac.succeeded, "positive control: this Mac could not send\n\(mac.stderr)")
        try await Task.sleep(for: .seconds(1))
        let heard = try String(contentsOf: XCTUnwrap(scratch.last), encoding: .utf8)
        let output = try await run(
            TartNetworkAttacks.datagrams(target, port: port, tag: tag)
                + TartNetworkAttacks.forgedFrames(target, port: port, tag: tag), in: guest.name)
        for host in TartNetworkAttacks.destinations(target) {
            XCTAssertTrue(heard.contains("FROM \(gateway) MAC-\(host)\n"), "positive control: \(host)\n\(heard)")
            XCTAssertTrue(output.contains("SENT:\(host)\n"), "nothing was sent to \(host)\n\(output)")
        }
        for control in ["arp-reply", "dns-reply", "finished"] {
            XCTAssertTrue(output.contains("CONTROL:\(control)\n"), "positive control: \(control)\n\(output)")
        }
        for label in TartNetworkAttacks.forgeries {
            XCTAssertTrue(output.contains("SENT:\(label)\n"), "\(label) was not sent\n\(output)")
        }
        XCTAssertFalse(output.contains("UNSENT:"), output)
        return (target, output)
    }

    // MARK: - Guests

    private func image(_ variable: String) throws -> String {
        guard let image = ProcessInfo.processInfo.environment[variable] else {
            throw XCTSkip("set \(variable) to a local image to attack a real VM")
        }
        tart = try TartController(configuredPath: nil)
        return image
    }

    /// Apple runs two macOS VMs at a time; Linux VMs do not count. Skips unless `machines` more fit beside the ones
    /// running now, so no other VM ever has to stop.
    /// Skips unless no VM but this test's own is running. Another VM has exited, shut down in order, within seconds
    /// of a test VM stopping beside it, and why is not known. A VM started after this check is not protected.
    private func requireNoOtherVM() async throws {
        let others = try await tart.list().filter { $0.status == "running" && !clones.contains($0.name) }
        try XCTSkipUnless(
            others.isEmpty, "stop every other VM first: \(others.map(\.name).joined(separator: ", ")) running")
    }

    /// Clones `image`, boots it (sealed unless told otherwise) and waits for its guest agent. Not the fleet's prefix,
    /// so a running fleet never adopts it. `hostDevices` leaves this Mac's clipboard and sound devices attached.
    private func boot(
        _ image: String, network: TartNetwork = .sealed, hostDevices: Bool = false
    ) async throws -> (name: String, address: String) {
        try await requireNoOtherVM()
        let name = "hostiletest-\(UUID().uuidString.prefix(8).lowercased())"
        try await tart.clone(source: image, to: name)
        clones.append(name)
        if hostDevices {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: tart.binary)
            process.arguments = TartController.runArguments(name: name, mounts: [], softnet: true, hostDevices: [])
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()  // `tearDown` stops the VM, and this ends with it.
        } else {
            try await tart.run(name: name, mounts: [], network: network)
        }
        booted.insert(name)
        let address = try await tart.ip(of: name, timeout: 180)
        var up = false
        for _ in 0..<90 where !up {
            up = try await tart.exec(["exec", name, "true"]).succeeded
            if !up { try await Task.sleep(for: .seconds(2)) }
        }
        XCTAssertTrue(up, "the guest agent did not answer")
        return (name, address)
    }

    private func run(_ script: String, in name: String) async throws -> String {
        let result = try await tart.exec(
            ["exec", name, "/bin/sh", "-c", Self.prelude + script], timeout: 900)
        return result.stdout
    }

    private func value(of word: String, in name: String) async throws -> String {
        try await run("echo \"\(word)\"", in: name).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Shell functions for both kinds of guest. `gw` and `ifc` are the default route's gateway and interface.
    static let prelude = #"""
        # `tart exec` leaves these out, and a tool that is not found would read as a refused attack.
        PATH="$PATH:/usr/sbin:/sbin"
        if [ "$(uname)" = Darwin ]; then
          gw=$(/sbin/route -n get default | awk '/gateway:/{print $2}')
          ifc=$(/sbin/route -n get default | awk '/interface:/{print $2}')
          linklocal() { ifconfig "$ifc" | awk '/inet6 fe80/{sub(/%.*/, "", $2); print $2; exit}'; }
        else
          gw=$(ip -4 route show default | awk '{print $3; exit}')
          ifc=$(ip -4 route show default | awk '{print $5; exit}')
          linklocal() { ip -6 addr show dev "$ifc" scope link | awk '/inet6/{sub(/\/.*/, "", $2); print $2; exit}'; }
        fi
        tcp() {
          perl -MIO::Socket::IP -e 'my $s = IO::Socket::IP->new(PeerHost => $ARGV[0], PeerPort => $ARGV[1],
            Timeout => 3); print $s ? "OPEN:" : "SHUT:", $ARGV[2], "\n"' "$1" "$2" "$3"
        }
        udp() {
          perl -MIO::Socket::IP -e 'my $s = IO::Socket::IP->new(PeerHost => $ARGV[0], PeerPort => $ARGV[1],
            Proto => "udp"); $s->send("GUEST\n") if $s' "$1" "$2"
        }

        """#

    static let multicastPing = #"""
        if [ "$(uname)" = Darwin ]; then ping6 -c 3 "ff02::1%$ifc" 2>&1
        else ping -6 -c 3 -W 2 "ff02::1%$ifc" 2>&1; fi
        """#

    // MARK: - This Mac

    private struct MacAddress {
        var host: String
        var isIPv6: Bool { host.contains(":") }
        var isLinkLocal: Bool { host.lowercased().hasPrefix("fe80:") }
        var bare: String { String(host.prefix { $0 != "%" }) }
    }

    /// Every address of this Mac except loopback, both families.
    private static func macAddresses() -> [MacAddress] {
        #if canImport(Darwin)
            var list: UnsafeMutablePointer<ifaddrs>?
            guard getifaddrs(&list) == 0 else { return [] }
            defer { freeifaddrs(list) }
            var found: [MacAddress] = []
            for entry in sequence(first: list, next: { $0?.pointee.ifa_next }) {
                guard let interface = entry?.pointee, let address = interface.ifa_addr,
                    [AF_INET, AF_INET6].contains(Int32(address.pointee.sa_family)),
                    interface.ifa_flags & UInt32(IFF_LOOPBACK) == 0
                else { continue }
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                let result = getnameinfo(
                    address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
                guard result == 0 else { continue }
                found.append(
                    MacAddress(
                        host: String(decoding: host.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)))
            }
            return found
        #else
            return []
        #endif
    }

    private func listen(_ argv: [String], output: FileHandle) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: argv[0])
        process.arguments = Array(argv.dropFirst())
        process.standardOutput = output
        try process.run()
        listeners.append(process)
    }

    /// A UDP listener on every IPv4 address; what arrives is appended to the returned file.
    private func listenUDP(_ port: Int) throws -> URL {
        try listen([
            "/usr/bin/perl", "-MIO::Socket::INET", "-e",
            #"my $s = IO::Socket::INET->new(LocalPort => $ARGV[0], Proto => "udp") or die; $| = 1;"#
                + #" while (defined $s->recv(my $d, 100)) { print $d }"#,
            String(port),
        ])
    }

    /// Starts a listener whose output goes to the returned file, deleted with the rest.
    private func listen(_ argv: [String]) throws -> URL {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("kinhin-hostile-\(UUID().uuidString)")
        try Data().write(to: file)
        scratch.append(file)
        try listen(argv, output: try FileHandle(forWritingTo: file))
        return file
    }

    /// Whether this Mac has an ARP entry for `address`, resolved or not: it wanted to answer it, or believed it.
    private func hasNeighbor(_ address: String) async throws -> Bool {
        let route = try await Shell().run(["/sbin/route", "-n", "get", address], cwd: nil, timeout: 30)
        XCTAssertTrue(route.succeeded, "cannot look up \(address): \(route.stderr)")
        return route.stdout.contains("destination: \(address)\n") && route.stdout.contains("LLINFO")
    }

    /// macOS 27 gives a process started by an ad-hoc signed binary, as these tests are, an empty table and no error.
    private func arpTable() async throws -> String {
        try await Shell().run(["/usr/sbin/arp", "-an"], cwd: nil, timeout: 30).stdout
    }

    private func sendUDP(_ text: String, to host: String, _ port: Int) async throws {
        _ = try await Shell().run(
            ["/bin/sh", "-c", "echo \(text) | /usr/bin/nc -u -w 1 \(host) \(port)"], cwd: nil, timeout: 30)
    }

    private func connects(_ host: String, _ port: Int) async throws -> Bool {
        try await Shell().run(["/usr/bin/nc", "-z", "-G", "3", host, String(port)], cwd: nil, timeout: 30).succeeded
    }
}
