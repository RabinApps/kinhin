import Foundation

/// Atlassian's runner on this Mac in its `macos-tart` mode: it starts a Tart VM for each step and runs the step in it
/// over SSH, so the runner's credential has no reason to enter the guest.
///
/// The runner calls `tart` and `sshpass` by name. Wrappers placed first on its PATH do what kinhin would have to:
/// add Softnet, run only the test's image, cap the VM's size (Atlassian's script gives it the whole Mac), and
/// name the VMs `ke2e-*` so `scripts/e2e-sweep.sh` finds them. They also stand in for `sshpass` and for Atlassian's
/// clone image, so neither has to be downloaded.
public struct BitbucketTartRunner: Sendable {
    /// `bin/start.sh` and `jdk`, laid out as kinhin installs them (`RunnerBootstrap+Bitbucket.swift`).
    public static var program: String? { E2E.flag("KINHIN_E2E_BITBUCKET_RUNNER_DIR") }
    /// A local macOS image whose user is `admin` with the password `admin`, as Atlassian's scripts assume.
    public static var image: String? { E2E.flag("KINHIN_E2E_TART_BASE") }

    public let vmPrefix: String
    private let root: URL
    private let program: String
    private let image: String
    private let tart: String

    /// The sweep kills what runs under `/tmp/ke2e-*/host-runner/`.
    private var work: URL { root.appendingPathComponent("host-runner/work") }
    private var shims: URL { root.appendingPathComponent("shims") }
    private var home: URL { root.appendingPathComponent("home") }
    private var logFile: URL { root.appendingPathComponent("runner.log") }
    private var pidFile: URL { root.appendingPathComponent("runner.pid") }
    private var callsFile: URL { root.appendingPathComponent("tart-calls.log") }
    private var sharesFile: URL { root.appendingPathComponent("shares.log") }

    public init(id: String) async throws {
        guard let program = Self.program, let image = Self.image else {
            throw E2EError.unavailable("set KINHIN_E2E_BITBUCKET_RUNNER_DIR and KINHIN_E2E_TART_BASE")
        }
        self.program = program
        self.image = image
        root = URL(fileURLWithPath: E2E.supportRoot).appendingPathComponent("\(E2E.namePrefix)-\(id)")
        vmPrefix = "\(E2E.namePrefix)-bb-\(id)-"
        tart = try await Shell.run("sh", ["-c", "command -v tart"]).trimmedStdout
        let java = try await Shell.run("\(program)/jdk/Contents/Home/bin/java", ["-version"])
        guard java.ok, java.output.contains("version \"25") else {
            throw E2EError.unavailable("the runner needs Java 25 in \(program)/jdk")
        }
        // A missing image would be downloaded: tens of gigabytes nobody asked for.
        let images = try await Shell.run("tart", ["list", "--quiet"], timeout: 30).trimmedStdout
        guard images.split(separator: "\n").contains(Substring(image)) else {
            throw E2EError.unavailable("\(image) is not on this Mac; pull it first")
        }
    }

    public func start(_ runner: BitbucketFixture.HostRunner) async throws {
        for directory in [work, shims, home] {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        try install("tart", tartShim)
        try install("sshpass", sshpassShim)
        try install("askpass", "#!/bin/sh\necho admin\n")
        let userHome = FileManager.default.homeDirectoryForCurrentUser.path
        // Only these reach the runner and its scripts: the suite's own environment holds the forges' tokens.
        let environment = [
            "PATH": "\(shims.path):\(program)/jdk/Contents/Home/bin:\(Shell.extraPath)",
            "HOME": home.path, "USER": NSUserName(), "LANG": "en_US.UTF-8",
            "JAVA_HOME": "\(program)/jdk/Contents/Home",
            "TART_HOME": ProcessInfo.processInfo.environment["TART_HOME"] ?? "\(userHome)/.tart",
        ]
        // The secret comes by stdin, so it is in no environment the runner's scripts inherit.
        let launch = """
            umask 077
            IFS= read -r secret
            cd "$1"/bin
            nohup ./start.sh --accountUuid "$2" --repositoryUuid "$3" --runnerUuid "$4" --OAuthClientId "$5" \\
              --OAuthClientSecret "$secret" --workingDirectory "$6" --runtime macos-tart \\
              > "$7" 2>&1 < /dev/null &
            echo $! > "$8"
            """
        let result = try await Shell.run(
            "/bin/bash",
            [
                "-c", launch, "bash", program, runner.workspaceUUID, runner.repositoryUUID, runner.uuid,
                runner.clientID, work.path, logFile.path, pidFile.path,
            ], environment: environment, stdin: runner.clientSecret + "\n", timeout: 30)
        guard result.ok else { throw E2EError.failed("the runner did not start: \(result.status)") }
    }

    public var isRunning: Bool {
        guard let pid = pid else { return false }
        return kill(pid, 0) == 0
    }

    private var pid: pid_t? {
        (try? String(contentsOf: pidFile, encoding: .utf8)).flatMap {
            pid_t($0.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    public func vms() async -> [String] { await Instances.tartClones(prefix: vmPrefix) }

    /// What the runner asked of `tart`, one call per line.
    public var tartCalls: [String] { lines(of: callsFile) }

    /// The runner's log without any line that could carry a credential.
    public var log: String {
        lines(of: logFile).filter {
            $0.range(
                of: "secret|token|bearer|authorization|[|]-(INFO|WARN)|^WARNING: ",
                options: [.regularExpression, .caseInsensitive]) == nil
        }.suffix(60).map { String($0.prefix(220)) }.joined(separator: "\n")
    }

    /// Whether Bitbucket ever handed the runner a step.
    public var tookAStep: Bool { lines(of: logFile).contains { $0.contains("Executing step") } }

    public struct Scan: Sendable {
        public var files = 0
        public var unreadable = 0
        /// Files that hold the runner's secret or its client's id as written; an encoded copy would be missed.
        public var found: Set<String> = []

        public init() {}
    }

    /// Reads every file in the folders shared with the guests so far, which is all the runner hands a guest: its SSH
    /// commands only name a script in one of them.
    public func scanShares(for runner: BitbucketFixture.HostRunner) -> Scan {
        let needles = [runner.clientSecret, runner.clientID].map { Data($0.utf8) }
        var scan = Scan()
        for share in Set(lines(of: sharesFile)) {
            // `<path in the guest>:<path on this Mac>`
            guard let colon = share.firstIndex(of: ":") else { continue }
            let folder = URL(fileURLWithPath: String(share[share.index(after: colon)...]))
            let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey])
            while let file = files?.nextObject() as? URL {
                guard (try? file.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { continue }
                guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else {
                    scan.unreadable += 1
                    continue
                }
                scan.files += 1
                if needles.contains(where: { data.range(of: $0) != nil }) { scan.found.insert(file.path) }
            }
        }
        return scan
    }

    /// Stops the runner, then deletes its VMs and files. Only what this value started.
    public func stop() async {
        if let pid, isRunning {
            kill(pid, SIGTERM)
            let deadline = Date().addingTimeInterval(20)
            while isRunning, Date() < deadline { try? await Task.sleep(for: .milliseconds(500)) }
            if isRunning { kill(pid, SIGKILL) }
        }
        for vm in await vms() {
            _ = try? await Shell.run("tart", ["stop", vm], timeout: 60)
            _ = try? await Shell.run("tart", ["delete", vm], timeout: 60)
        }
        try? FileManager.default.removeItem(at: root)
    }

    private func lines(of file: URL) -> [String] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        return String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline).map(String.init)
    }

    private func install(_ name: String, _ script: String) throws {
        let file = shims.appendingPathComponent(name)
        try Data(script.utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
    }

    /// Knows only the calls in Atlassian's scripts and refuses the rest.
    private var tartShim: String {
        """
        #!/bin/bash
        set -eu
        real='\(tart)'
        prefix='\(vmPrefix)'
        image='\(image)'
        command="$1"
        shift
        printf '%s %s\\n' "$command" "$*" >> '\(callsFile.path)'
        case "$command" in
          list) "$real" list "$@" | sed -n "s/^$prefix//p" ;;
          pull) ;;
          clone)
            case "$1" in
              "$image" | */atlassian/bitbucket-pipelines-tart-clone:* | atlassian/default-image*) ;;
              *) echo "image $1 is not allowed" >&2; exit 1 ;;
            esac
            exec "$real" clone "$image" "$prefix$2"
            ;;
          set) exec "$real" set "$prefix$1" --cpu 4 --memory 8192 ;;
          run)
            name="$1"
            shift
            for argument in "$@"; do
              case "$argument" in --dir=*) printf '%s\\n' "${argument#--dir=}" >> '\(sharesFile.path)' ;; esac
            done
            exec "$real" run "$prefix$name" "$@" --net-softnet
            ;;
          ip)
            name="$1"
            shift
            exec "$real" ip "$prefix$name" "$@"
            ;;
          stop | delete) for name in "$@"; do "$real" "$command" "$prefix$name"; done ;;
          *) echo "tart $command is not expected" >&2; exit 1 ;;
        esac

        """
    }

    /// `sshpass -p admin ssh …`, through OpenSSH's own password helper and without the user's SSH settings.
    private var sshpassShim: String {
        """
        #!/bin/bash
        set -eu
        [ "$1" = -p ] && [ "$3" = ssh ] || { echo "sshpass: unexpected arguments" >&2; exit 1; }
        shift 3
        export SSH_ASKPASS='\(shims.path)/askpass' SSH_ASKPASS_REQUIRE=force
        exec /usr/bin/ssh -n -F /dev/null -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \\
          -o LogLevel=ERROR -o PubkeyAuthentication=no -o NumberOfPasswordPrompts=1 "$@"

        """
    }
}
