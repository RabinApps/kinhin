@testable import KinhinKit

extension ScriptedResponse {
    /// What a fake shell must answer for an `isolation: strict` container to start: the init image the `container`
    /// release uses, and a firewall probe that holds. (Everything else, `image inspect` included, succeeds by default.)
    static var guestFirewall: [ScriptedResponse] {
        [
            ScriptedResponse(
                whenContainsAll: ["system", "property", "list"],
                ShellResult(
                    exitCode: 0, stdout: #"{"vminit":{"image":"ghcr.io/apple/containerization/vminit:0.54.0"}}"#,
                    stderr: "")),
            ScriptedResponse(
                whenContains: "kinhin-firewall-holds",
                ShellResult(exitCode: 0, stdout: "kinhin-firewall-holds\n", stderr: "")),
        ]
    }
}
