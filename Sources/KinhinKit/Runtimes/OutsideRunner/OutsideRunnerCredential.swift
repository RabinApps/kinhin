import Foundation

/// The Bitbucket credential of one runner: `workspaceUUID|repositoryUUID|runnerUUID|clientId|secret`, the repository
/// empty for a runner of the whole workspace.
struct OutsideRunnerCredential: Equatable, Sendable {
    let workspace: String
    let repository: String
    let runner: String
    let clientID: String
    let secret: String

    init(bundle: String) throws {
        let parts = bundle.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 5, let workspace = Self.uuid(parts[0]), let runner = Self.uuid(parts[2]),
            let repository = parts[1].isEmpty ? "" : Self.uuid(parts[1]),
            !parts[3].isEmpty, !parts[4].isEmpty,
            !(parts[3] + parts[4]).unicodeScalars.contains(where: { $0.value < 33 || $0.value > 126 })
        else { throw OutsideRunnerRequest.Refused(what: "a malformed Bitbucket runner credential") }
        self.workspace = workspace
        self.repository = repository
        self.runner = runner
        clientID = parts[3]
        secret = parts[4]
    }

    /// `{uuid}`, as the runner wants it.
    private static func uuid(_ value: String) -> String? {
        let bare = value.hasPrefix("{") && value.hasSuffix("}") ? String(value.dropFirst().dropLast()) : value
        guard bare.count == 36, UUID(uuidString: bare) != nil else { return nil }
        return "{\(bare)}"
    }

    /// The folder below the work directory that the runner keeps its files in.
    var folder: String { String(runner.dropFirst().dropLast()) }
}

/// How Atlassian's runner is started: what its own `start.sh` runs, without that script. It would put the secret among
/// Java's arguments, which every process of this user can read.
struct OutsideRunnerProgram: Sendable {
    let layout: OutsideRunnerLayout
    let program: URL
    let credential: OutsideRunnerCredential
    /// The relay every connection of the runner goes through (`OutsideRunnerTunnel`).
    let relayPort: UInt16

    /// The one argument that comes through the FIFO, in the quoting of a Java argument file.
    var secretArgument: String {
        let value = credential.secret.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"-Dbitbucket.pipelines.runner.oauth.client.secret=\(value)\"\n"
    }

    var arguments: [String] {
        let link = layout.link.path
        var settings = [
            ("account.uuid", credential.workspace), ("uuid", credential.runner),
            ("oauth.client.id", credential.clientID), ("directory.working", layout.linkedWork.path),
            ("environment", "PRODUCTION"), ("runtime", "macos-tart"), ("docker.uri", ""),
            ("scheduled.state.update.initial.delay.seconds", "0"),
            ("scheduled.state.update.period.seconds", "30"), ("cleanup.previous.folders", "false"),
            ("secret.provider.uri", ""), ("tart.concurrent.runners", "1"),
        ]
        if !credential.repository.isEmpty { settings.append(("repository.uuid", credential.repository)) }
        return [
            "-f", layout.profile.path, program.appendingPathComponent("jdk/Contents/Home/bin/java").path,
            "@\(link)/control/arguments", "-XX:-UsePerfData", "-XX:+DisableAttachMechanism",
            "-Djava.io.tmpdir=\(layout.linkedTemporary.path)", "-Duser.home=\(link)/home",
            "-Dlogback.configurationFile=\(link)/logback.xml", "-Dfile.encoding=UTF-8", "-Dsun.jnu.encoding=UTF-8",
        ] + proxy + settings.map { "-Dbitbucket.pipelines.runner.\($0.0)=\($0.1)" }
            + ["-jar", program.appendingPathComponent("bin/runner.jar").path]
    }

    /// Java's own proxy settings, which every client the runner makes follows (its REST and OAuth clients ask for
    /// them, its websocket and the AWS client read them by default). Properties, not `HTTPS_PROXY`: the runner would
    /// hand that variable on to each step, where this Mac's loopback address means nothing.
    private var proxy: [String] {
        ["http", "https"].flatMap { ["-D\($0).proxyHost=127.0.0.1", "-D\($0).proxyPort=\(relayPort)"] }
    }

    var environment: [String: String] {
        let link = layout.link.path
        return [
            "PATH": "\(link)/shims:/usr/bin:/bin:/usr/sbin:/sbin", "HOME": "\(link)/home",
            "TMPDIR": layout.linkedTemporary.path,
            "USER": NSUserName(), "LOGNAME": NSUserName(), "LANG": "en_US.UTF-8",
        ]
    }

    /// Atlassian's own configuration without its log file in the work directory, where a guest's link could have an
    /// earlier step's lines uploaded. The line format must stay: `BitbucketForge.guestJobs` reads it.
    static let logback = """
        <configuration>
          <appender name="STDOUT" class="ch.qos.logback.core.ConsoleAppender">
            <encoder>
              <pattern>[%date{ISO8601}]%replace([%X{buildLogName}]){'\\[\\]',''} %message%n%rootException</pattern>
            </encoder>
          </appender>
          <root level="INFO"><appender-ref ref="STDOUT" /></root>
          <logger name="com.atlassian.pipelines.runner" level="INFO" />
          <logger name="build" level="INFO" />
          <logger name="build.service.auth-proxy" level="OFF" />
          <logger name="com.netflix" level="OFF" />
          <logger name="com.atlassian.pipelines.stargate" level="OFF" />
          <logger name="com.github.dockerjava" level="OFF" />
        </configuration>

        """
}
