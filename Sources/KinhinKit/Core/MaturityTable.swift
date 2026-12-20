import Foundation

/// How much real-world testing a forge or runtime has had.
public enum Maturity: String, Sendable, Equatable {
    /// Exercised end to end against the real service by the maintainer.
    case liveTested
    /// Implemented and covered by unit and contract tests, but not yet run
    /// against the real service or runtime.
    case untested
    /// On hold until more people ask for it: implemented and unit-tested, not
    /// tested by the project, no release date. It may not work.
    case experimental

    public var isUntested: Bool { self == .untested }
    public var isExperimental: Bool { self == .experimental }
}

/// The one table of what is live-tested. The app's "untested" and "experimental" badges and the
/// docs (`docs/app.md`, via `scripts/docs-sync.sh`) both read it. Promoting a forge means moving it between the
/// two lists below, and updating the first lines of `kinhin help` (`HelpRenderer`) and the hand-written docs, skills
/// and site text by hand.
///
/// Keep each list on a single line: the docs generator parses them.
public enum MaturityTable {
    /// Forges run against the real service, though not all on every runtime (docs/forges.md, What has been tested).
    // swift-format-ignore
    public static let liveTestedForges: [ForgeID] = [.github, .gitea, .forgejo, .gitlab, .azuredevops, .buildkite, .bitbucket]
    /// Forges on hold until there is more interest (docs/forges.md, Experimental forges). None today.
    public static let experimentalForges: [ForgeID] = []
    /// Runtimes run for real. `tart` here means macOS VMs; Tart serving Linux VMs is `tartLinux`.
    public static let liveTestedRuntimes: [RuntimeID] = [.tart, .appleContainer, .docker, .host]
    /// Tart serving Linux VMs (a Linux base image), run for real by the end-to-end suite.
    public static let tartLinux: Maturity = .liveTested

    public static func maturity(of forge: ForgeID) -> Maturity {
        if liveTestedForges.contains(forge) { return .liveTested }
        return experimentalForges.contains(forge) ? .experimental : .untested
    }

    public static func maturity(of runtime: RuntimeID) -> Maturity {
        liveTestedRuntimes.contains(runtime) ? .liveTested : .untested
    }
}
