//! What the sandbox cannot give a command. `SandboxLimit.swift`.

use regex::RegexSet;
use serde::{Deserialize, Serialize};

/// What the sandbox does not have. A command that plainly needs it is refused before it runs.
///
/// Only the text of the command is looked at. The sandbox still blocks a script that calls these programs, and
/// [`explanation`](Self::explanation) names the reason when its output shows it.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum SandboxLimit {
    /// The iOS Simulator, whose service is out of reach.
    Simulator,
    /// Signing with a key of the login Keychain, which is closed.
    CodeSigning,
    /// Xcode, on another system than macOS.
    Xcode,
}

const SIMULATOR: &[&str] = &[
    r"\bsimctl\b",
    r"platform=(iOS|watchOS|tvOS|visionOS) Simulator",
    r"\b[a-z]+simulator\b",
];

const CODE_SIGNING: &[&str] = &[
    // Signing with `-` needs no key, so it is not refused.
    r"\bcodesign\b[^\n;&|]*\s(-s|--sign)[ =]+([^\s-]|-\S)",
    r"\bsecurity\s+(unlock-keychain|import|find-identity)\b",
    r#"\bCODE_SIGN_IDENTITY=["']?[A-Za-z]"#,
    r"(\b|\s)-exportArchive\b",
    r"\bnotarytool\b",
];

impl SandboxLimit {
    /// What it is, for people.
    #[must_use]
    pub const fn summary(self) -> &'static str {
        match self {
            Self::Simulator => "the iOS Simulator",
            Self::CodeSigning => "code signing with the login Keychain",
            Self::Xcode => "Xcode",
        }
    }

    /// The first of them that `command` needs.
    #[must_use]
    pub fn required_by(command: &str) -> Option<Self> {
        // The patterns are fixed, so a test would find one that does not compile.
        let names = |patterns| RegexSet::new(patterns).is_ok_and(|set: RegexSet| set.is_match(command));
        let known = [(Self::Simulator, SIMULATOR), (Self::CodeSigning, CODE_SIGNING)];
        let found = known.into_iter().find(|(_, patterns)| names(*patterns));
        found.map(|(limit, _)| limit)
    }

    /// A note for the end of a failed run whose output names the service of the Simulator. `xcodebuild` prints such errors
    /// also when it builds for macOS and succeeds, so the note does not say that they are the reason.
    #[must_use]
    pub fn explanation(output: &str) -> Option<&'static str> {
        output.contains("CoreSimulatorService").then_some(
            "kinhin: note: the iOS Simulator is not available in the sandbox. If this run needed it, use a VM runtime or \
             isolation: none\n",
        )
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn commands_for_the_simulator_are_recognised() {
        for command in [
            "xcrun simctl boot x",
            "xcodebuild -destination 'platform=iOS Simulator,name=x' test",
            "xcodebuild -sdk iphonesimulator build",
        ] {
            assert_eq!(
                SandboxLimit::required_by(command),
                Some(SandboxLimit::Simulator),
                "{command}"
            );
        }
    }

    #[test]
    fn commands_that_sign_are_recognised() {
        for command in [
            "codesign --sign 'Developer ID Application' a.app",
            "codesign -f -s ABC123 a",
            "codesign -s -x a",
            "security unlock-keychain -p x build.keychain",
            "xcodebuild -exportArchive -archivePath a",
            "xcodebuild CODE_SIGN_IDENTITY='Apple Development' build",
            "xcrun notarytool submit a.zip",
        ] {
            assert_eq!(
                SandboxLimit::required_by(command),
                Some(SandboxLimit::CodeSigning),
                "{command}"
            );
        }
    }

    #[test]
    fn ordinary_builds_are_allowed() {
        for command in [
            "swift build",
            "xcodebuild -scheme a -destination platform=macOS build",
            "xcodebuild CODE_SIGN_IDENTITY= build",
            "codesign -s - a.out",
            "codesign -s -",
            "codesign --verify a.app",
            "echo simulated",
        ] {
            assert_eq!(SandboxLimit::required_by(command), None, "{command}");
        }
        assert!(RegexSet::new(SIMULATOR).is_ok() && RegexSet::new(CODE_SIGNING).is_ok());
    }

    #[test]
    fn a_blocked_simulator_is_named_from_the_output() {
        let line = SandboxLimit::explanation("error: not connected to CoreSimulatorService").unwrap_or_default();
        assert!(line.contains("iOS Simulator"));
        assert_eq!(SandboxLimit::explanation("all good"), None);
    }

    #[test]
    fn each_has_the_name_that_swift_writes() {
        for (limit, name, summary) in [
            (SandboxLimit::Simulator, "\"simulator\"", "the iOS Simulator"),
            (
                SandboxLimit::CodeSigning,
                "\"codeSigning\"",
                "code signing with the login Keychain",
            ),
            (SandboxLimit::Xcode, "\"xcode\"", "Xcode"),
        ] {
            assert_eq!(serde_json::to_string(&limit).unwrap(), name);
            assert_eq!(limit.summary(), summary);
        }
    }
}
