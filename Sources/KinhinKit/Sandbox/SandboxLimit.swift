import Foundation

/// What the tier B sandbox does not provide: the iOS Simulator (CoreSimulatorService is unreachable) and code signing
/// with an identity in the login Keychain (the Keychain is unreadable). A command that plainly needs one is refused
/// before it runs.
///
/// This reads the command text only. A script file that calls these tools is not seen; the sandbox still blocks it,
/// and `explanation(forOutput:)` names the reason when the output shows it.
public enum SandboxLimit: String, Codable, Sendable, CaseIterable {
    case simulator
    case codeSigning
    /// The `xcode` profile on a Linux host.
    case xcode

    public var summary: String {
        switch self {
        case .simulator: return "the iOS Simulator"
        case .codeSigning: return "code signing with the login Keychain"
        case .xcode: return "Xcode"
        }
    }

    private var patterns: [String] {
        switch self {
        case .simulator:
            return [#"\bsimctl\b"#, #"platform=(iOS|watchOS|tvOS|visionOS) Simulator"#, #"\b[a-z]+simulator\b"#]
        case .codeSigning:
            return [
                // Ad-hoc signing (`-s -`) needs no identity, so it is not refused.
                #"\bcodesign\b[^\n;&|]*\s(-s|--sign)[ =]+(?!-(\s|$))\S"#,
                #"\bsecurity\s+(unlock-keychain|import|find-identity)\b"#,
                #"\bCODE_SIGN_IDENTITY=["']?[A-Za-z]"#, #"\b-exportArchive\b|\s-exportArchive\b"#,
                #"\bnotarytool\b"#,
            ]
        case .xcode: return []  // known from the profile, not from the command
        }
    }

    /// The first limit `command` runs into, nil when it names none of them.
    public static func required(by command: String) -> SandboxLimit? {
        allCases.first { limit in
            limit.patterns.contains { command.range(of: $0, options: .regularExpression) != nil }
        }
    }

    /// A note to add under a failed run whose output mentions the Simulator service, else nil. `xcodebuild` prints
    /// such errors in the sandbox even when a macOS build succeeds, so the note does not claim they caused the
    /// failure. What a failed signing prints has not been observed.
    public static func explanation(forOutput output: String) -> String? {
        guard output.contains("CoreSimulatorService") else { return nil }
        return "kinhin: note: the iOS Simulator is not available in the sandbox. If this run needed it, use a VM "
            + "runtime or isolation: none"
    }
}
