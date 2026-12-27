import Foundation

/// Looks for credentials in a recipe before it leaves this machine: everybody in the workspace can read it, and every
/// version is kept. It reports where something is and what it looks like, never the value.
///
/// It errs towards reporting. A reference to a secret (`"$TOKEN"`, `$(security …)`) is not one, and is left alone.
public enum RecipeSecretScan {
    public struct Finding: Sendable, Equatable, Codable, CustomStringConvertible {
        /// `setup script`, `labels` or `toolchains`.
        public let place: String
        /// The line of the script, or which value of the list, from 1.
        public let line: Int
        public let kind: String

        public var description: String {
            "\(place), \(place == RecipeSecretScan.scriptPlace ? "line" : "value") \(line): \(kind)"
        }
    }

    static let scriptPlace = "setup script"

    /// Every likely credential in `recipe`, in the order a reader meets them.
    public static func scan(_ recipe: Recipe) -> [Finding] {
        var findings = scan(script: recipe.provisionScript ?? "")
        findings += scan(values: recipe.labels, place: "labels")
        let tools = recipe.toolchains
        var values = (tools?.specs ?? []) + (tools?.brew ?? []) + (tools?.stacks ?? [])
        for (tool, release) in (tools?.releases ?? [:]).sorted(by: { $0.key < $1.key }) {
            // The checksum is left out: it is a long random-looking value, and public.
            values += [tool, release.repository, release.baseURL].compactMap { $0 }
        }
        return findings + scan(values: values, place: "toolchains")
    }

    static func scan(script: String) -> [Finding] {
        // Split on line feeds alone, as `VisibleText.numberedLines` does, so both name the same line.
        let lines = script.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        return lines.indices.flatMap { index in
            kinds(in: lines[index], following: lines[(index + 1)...].prefix(3)).map {
                Finding(place: scriptPlace, line: index + 1, kind: $0)
            }
        }
    }

    private static func scan(values: [String], place: String) -> [Finding] {
        values.enumerated().flatMap { index, value in
            kinds(in: value, following: []).map { Finding(place: place, line: index + 1, kind: $0) }
        }
    }

    /// What `line` seems to hold, each kind once. `following` is needed for a private key, whose first line says nothing.
    static func kinds(in line: String, following: ArraySlice<String>) -> [String] {
        var found: [String] = []
        for token in tokens where hasToken(token.pattern, in: line) { found.append(token.kind) }
        if holdsPrivateKey(line, following: following) { found.append("a private key") }
        // The more exact kinds win: a GitHub token assigned to GITHUB_TOKEN is one finding, not two.
        if found.isEmpty, RecipeSecretAssignments.urlHasCredentials(line) {
            found.append("a URL with a password in it")
        }
        if found.isEmpty, let kind = RecipeSecretAssignments.kind(in: line) { found.append(kind) }
        if found.isEmpty, LogRedactor.containsKnownSecret(line) { found.append("a token kinhin has stored") }
        return found
    }

    /// The kinds that look like nothing else: tokens of known shapes, private keys, and URLs with a password. For files
    /// other people wrote, where a name such as `password=` mostly stands before a setting.
    static func distinctKinds(in line: String, following: ArraySlice<String>) -> [String] {
        // `sk-` also starts the names of CSS classes, so a token has to have a digit in it.
        var found = tokens.filter { hasToken($0.pattern, in: line, withDigit: true) }.map(\.kind)
        if holdsPrivateKey(line, following: following) { found.append("a private key") }
        if found.isEmpty, RecipeSecretAssignments.urlHasCredentials(line) {
            found.append("a URL with a password in it")
        }
        return found
    }

    // MARK: - Tokens

    private struct Token {
        let kind: String
        let pattern: NSRegularExpression
    }

    private static let tokens: [Token] = [
        ("a GitHub token", CredentialPatterns.gitHubToken),
        ("a GitHub token", CredentialPatterns.gitHubFineGrainedToken),
        ("a GitLab token", CredentialPatterns.gitLabToken),
        ("a GitLab runner registration token", CredentialPatterns.gitLabRegistrationToken),
        ("an AWS access key", CredentialPatterns.awsAccessKeyID),
        ("a Slack token", CredentialPatterns.slackToken),
        (
            "a Slack webhook URL",
            #"(?i)hooks\.slack\.com/(?:services|workflows|triggers)/[A-Za-z0-9]{5,}/[A-Za-z0-9/]{8,}"#
        ),
        ("a Discord webhook URL", #"(?i)discord(?:app)?\.com/api(?:/v\d+)?/webhooks/\d{5,}/[A-Za-z0-9_-]{20,}"#),
        ("a Stripe key", CredentialPatterns.stripeKey),
        ("a Stripe webhook secret", #"\bwhsec_[A-Za-z0-9+/=]{20,}"#),
        ("an npm token", CredentialPatterns.npmToken),
        ("an API key", CredentialPatterns.modelAPIKey),
        ("a Google API key", #"\bAIza[A-Za-z0-9_-]{35}"#),
        ("a PyPI token", #"\bpypi-[A-Za-z0-9_-]{40,}"#),
        ("a Docker Hub token", #"\bdckr_[a-z]{3}_[A-Za-z0-9_-]{20,}"#),
        ("a Hugging Face token", #"\bhf_[A-Za-z0-9]{30,}"#),
        ("an age private key", #"\bAGE-SECRET-KEY-1[A-Z0-9]{50,}"#),
        ("an Atlassian token", CredentialPatterns.atlassianToken),
        ("a Bitbucket app password", CredentialPatterns.bitbucketAppPassword),
        ("a Buildkite token", CredentialPatterns.buildkiteToken),
        ("a signed web token (JWT)", CredentialPatterns.jwt),
    ].map { Token(kind: $0.0, pattern: regex($0.1)) }

    private static func hasToken(
        _ pattern: NSRegularExpression, in line: String, withDigit: Bool = false
    ) -> Bool {
        pattern.matches(in: line, range: NSRange(line.startIndex..., in: line)).contains { match in
            guard let range = Range(match.range, in: line) else { return false }
            return !isPlaceholder(line[range]) && (!withDigit || line[range].contains(where: \.isNumber))
        }
    }

    /// `ghp_xxxxxxxxxxxxxxxxxxxx`, `AKIAIOSFODNN7EXAMPLE`: written to show a shape. A real token of these lengths never
    /// has so few different characters.
    static func isPlaceholder(_ value: some StringProtocol) -> Bool {
        if value.lowercased().contains("example") { return true }
        return Set(value.suffix(12)).count <= 3
    }

    // MARK: - Private keys

    private static let keyHeader = regex(#"-----BEGIN [A-Z0-9 ]{0,30}PRIVATE KEY(?: BLOCK)?-----"#)
    private static let keyBody = regex(
        #"^(?:\\n|\\r|[\s"'#|>+-])*(?:[A-Za-z0-9+/=]{16,}|Proc-Type:|Comment:|Version:)"#)

    /// A header with key material after it. The header alone is what a script that checks or assembles a key has.
    private static func holdsPrivateKey(_ line: String, following: ArraySlice<String>) -> Bool {
        let range = NSRange(line.startIndex..., in: line)
        return keyHeader.matches(in: line, range: range).contains { match in
            guard let end = Range(match.range, in: line)?.upperBound else { return false }
            let next = following.first { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? ""
            return [String(line[end...]), next].contains {
                keyBody.firstMatch(in: $0, range: NSRange($0.startIndex..., in: $0)) != nil
            }
        }
    }

    /// The patterns are constants; one that doesn't compile is a programmer error.
    static func regex(_ pattern: String) -> NSRegularExpression {
        // Not ignored: a failure stops with preconditionFailure below.
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            preconditionFailure("invalid secret pattern: \(pattern)")
        }
        return regex
    }
}
