import E2ESupport
import Testing

/// Everything that starts real infrastructure (forge containers, runner guests, image bakes) nests under this suite.
/// `.serialized` applies to nested suites too, so they run one at a time: two forge stacks and a bake on one Mac
/// would fight over CPU, memory and the container runtimes, and make timeouts meaningless.
@Suite("Real infrastructure", .serialized, .enabled(if: E2E.enabled), ImageCleanup())
struct Infra {}

/// Removes every runner image the suites baked once the whole infrastructure suite has finished (or failed).
struct ImageCleanup: SuiteTrait, TestScoping {
    var isRecursive: Bool { false }

    func provideScope(
        for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void
    ) async throws {
        do {
            try await function()
        } catch {
            await ImageBaker.shared.removeAll()
            throw error
        }
        await ImageBaker.shared.removeAll()
    }
}

extension Tag {
    @Tag static var lifecycle: Self
    @Tag static var fleet: Self
    @Tag static var cli: Self
    @Tag static var security: Self
    @Tag static var toolchain: Self
    @Tag static var coverage: Self
    @Tag static var saas: Self
}

/// One cell of the forge × runtime matrix.
struct LifecycleCase: Sendable, CustomTestStringConvertible {
    let forge: ForgeKind
    let runtime: RuntimeKind
    var testDescription: String { "\(forge) on \(runtime)" }

    /// Every cell this machine can run, out of every `ForgeKind` × `RuntimeKind` pair (so a new forge or runtime
    /// joins the matrix by existing; `CoverageTests` fails if kinhin gains a runtime with no `RuntimeKind`).
    /// `KINHIN_E2E_FORGES` / `KINHIN_E2E_RUNTIMES` narrow it. GitLab CE is heavy (GBs, minutes to boot), so it runs
    /// only when asked for by name or with `KINHIN_E2E_HEAVY=1`. GitHub runs only when `KINHIN_E2E_GITHUB_TOKEN` and
    /// `KINHIN_E2E_GITHUB_REPO` are set, Buildkite only when `KINHIN_E2E_BUILDKITE_TOKEN` and
    /// `KINHIN_E2E_BUILDKITE_SCOPE` are, Bitbucket only when `KINHIN_E2E_BITBUCKET_TOKEN` and
    /// `KINHIN_E2E_BITBUCKET_SCOPE` are, Azure DevOps only when `KINHIN_E2E_AZURE_TOKEN`, `_ORG`, `_PROJECT` and
    /// `_POOL` are. Tart and host lanes are opt-in (see `RuntimeKind.isAvailable`).
    static let all: [LifecycleCase] = {
        let heavy = E2E.flag("KINHIN_E2E_HEAVY") != nil
        var cases: [LifecycleCase] = []
        for forge in ForgeKind.allCases {
            guard E2E.selected("KINHIN_E2E_FORGES", forge.rawValue) else { continue }
            if forge == .gitlab, !heavy, E2E.flag("KINHIN_E2E_FORGES") == nil { continue }
            if !forge.isConfigured { continue }
            for runtime in RuntimeKind.allCases {
                guard runtime.isAvailable, E2E.selected("KINHIN_E2E_RUNTIMES", runtime.rawValue) else { continue }
                // kinhin refuses a host route for an account that covers many repositories (docs/security.md).
                if runtime == .host, forge.coversManyRepositories { continue }
                cases.append(LifecycleCase(forge: forge, runtime: runtime))
            }
        }
        return cases
    }()
}
