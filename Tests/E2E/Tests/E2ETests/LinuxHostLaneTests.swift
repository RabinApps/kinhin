import E2ESupport
import Testing

/// What the Linux host lane writes into its VM, decided without one. Pure: no VM, Tart or network is needed, so it runs
/// in the quick tier.
@Suite("Linux host lane")
struct LinuxHostLaneTests {
    private let account = FleetConfig.Account(name: "bitbucket", forge: "bitbucket", scope: "ws/repo")

    @Test func theConfigIsStrictDockerWithASmallStepDisk() {
        var options = LinuxHostLane.Options()
        options.diskGB = 3
        options.reserveDiskGB = 7
        let yaml = LinuxHostLane.configYAML(account: account, image: "step-image", options: options)
        let lines = yaml.split(separator: "\n").map(String.init)
        #expect(lines.contains("isolation: strict"))
        #expect(lines.contains("  default: docker"))
        #expect(lines.contains("  image: \"step-image\""))
        #expect(lines.contains("  disk_gb: 3"))
        #expect(lines.contains("  disk_gb: 7"))
        #expect(lines.contains("min_runners: 1"))
        #expect(lines.contains("max_runners: 1"))
        #expect(!lines.contains("isolation: shared"))
    }

    @Test func theTrialSwitchIsOnByDefault() {
        #expect(LinuxHostLane.Options().environment["KINHIN_TRIAL_BITBUCKET_DOCKER"] == "1")
    }

    @Test func theTokenIsReadFromStdinNeverWrittenIntoTheScript() {
        let script = LinuxHostLane.environmentScript(
            supportDirectory: "/home/admin/ke2e-abc", binDirectory: "/home/admin/ke2e-bin",
            tokenVariable: "KINHIN_TOKEN_BITBUCKET", environment: ["KINHIN_TRIAL_BITBUCKET_DOCKER": "1"])
        let lines = script.split(separator: "\n").map(String.init)
        #expect(lines.first == "IFS= read -r ke2e_token || true")
        #expect(lines.contains("export KINHIN_TOKEN_BITBUCKET=\"$ke2e_token\""))
        #expect(lines.contains("unset ke2e_token"))
        #expect(lines.contains("export KINHIN_TOKEN_STORE=env"))
        #expect(lines.contains("export KINHIN_SUPPORT_DIR='/home/admin/ke2e-abc'"))
        #expect(lines.contains("export KINHIN_INSTANCE_PREFIX='\(Instances.ownPrefix)'"))
        #expect(lines.contains("export KINHIN_TRIAL_BITBUCKET_DOCKER='1'"))
    }

    @Test func quotingSurvivesSingleQuotes() {
        #expect(LinuxHostVM.quote("it's") == "'it'\\''s'")
        #expect(LinuxHostVM.quote("a b") == "'a b'")
    }
}
