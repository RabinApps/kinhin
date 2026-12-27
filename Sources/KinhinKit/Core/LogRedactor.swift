import Foundation
import Synchronization

/// Masks credentials before a log line reaches stderr, the in-memory ring, or
/// `kinhin.log`. Errors and script fragments can carry tokens (forge API
/// bodies, registration commands); the log must never be a place to find one.
enum LogRedactor {
    static let mask = "[REDACTED]"

    /// Exact token values loaded from the Keychain or entered in this process.
    /// Patterns cannot catch unprefixed tokens (Gitea hex, Azure base32), so any
    /// occurrence of a known value is masked literally.
    private static let knownSecrets = Mutex<Set<String>>([])

    /// Recent registration material (registration tokens, JIT configs, per-runner
    /// tokens), newest last. Minted for every spawn, so bounded: an evicted one
    /// has long since expired or been used.
    private static let registrationSecrets = Mutex<[String]>([])
    static let registrationSecretLimit = 256

    /// Shortest value worth masking: anything shorter would mangle ordinary text.
    static let minimumMaskedLength = 8

    /// Masks `secret` and the forms a server echoes it in (see `SecretForms`).
    static func registerSecret(_ secret: String) {
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= minimumMaskedLength else { return }
        let forms = SecretForms.derived(from: trimmed).filter { $0.count >= minimumMaskedLength }
        knownSecrets.withLock { $0.formUnion([trimmed] + forms) }
    }

    /// Masks short-lived registration material, keeping only the newest
    /// `registrationSecretLimit` values so a long-running fleet does not grow
    /// the per-line scan without bound. Only the value as it is: there are many, and forges mint them URL-safe.
    static func registerRegistrationSecret(_ secret: String) {
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= minimumMaskedLength else { return }
        registrationSecrets.withLock { secrets in
            secrets.removeAll { $0 == trimmed }
            secrets.append(trimmed)
            if secrets.count > registrationSecretLimit { secrets.removeFirst(secrets.count - registrationSecretLimit) }
        }
    }

    static func forgetAllSecretsForTesting() {
        knownSecrets.withLock { $0.removeAll() }
        registrationSecrets.withLock { $0.removeAll() }
    }

    /// A redaction rule plus the cheap literals any match must contain. The
    /// regex only runs on lines that contain one (`caseInsensitive` triggers
    /// are compared against the lowercased line).
    private struct Rule {
        let pattern: NSRegularExpression
        let template: String
        let triggers: [String]
        let caseInsensitive: Bool
    }

    private static let rules: [Rule] = {
        let specs: [(String, String)] = [
            // A PEM private key, across lines when the text holds them; a block cut short is masked to the end.
            (
                #"(?s)-----BEGIN [A-Z0-9 ]{0,30}PRIVATE KEY(?: BLOCK)?-----.*?(?:-----END [A-Z0-9 ]{0,30}PRIVATE KEY(?: BLOCK)?-----|\z)"#,
                mask
            ),
            // Webhook URLs whose path is the secret: Slack, Discord, Teams and other `/webhook…/` paths, and the
            // hosted topic/catch-hook services where the first path segment is the secret.
            (#"(?i)(https?://hooks\.slack\.com/(?:services|workflows|triggers)/)[^\s'"<>)]+"#, "$1" + mask),
            (
                #"(?i)(https?://(?:[a-z0-9-]+\.)?discord(?:app)?\.com/api(?:/v\d+)?/webhooks/)[^\s'"<>)]+"#,
                "$1" + mask
            ),
            (#"(?i)(https?://[^\s'"<>/]+/(?:[^\s'"<>]{0,200}?/)?webhooks?[a-z0-9]*/)[^\s'"<>)]+"#, "$1" + mask),
            (
                #"(?i)(https?://(?:ntfy\.sh|webhook\.site|hc-ping\.com|hooks\.zapier\.com|hooks\.airtable\.com)/)[^\s'"<>?#)]+"#,
                "$1" + mask
            ),
            (#"(?i)(api\.telegram\.org/bot)[^/\s'"]+"#, "$1" + mask),
            // Signed-URL query parameters (Azure Logic Apps `sig=`).
            (#"(?i)([?&](?:sig|signature|auth)=)[^&\s'"<>]+"#, "$1" + mask),
            // JWTs (header and payload both start `eyJ`), AWS access key ids, `sk-` API keys (OpenAI, Anthropic),
            // Stripe keys, npm tokens and Slack tokens.
            (CredentialPatterns.jwt, mask),
            (CredentialPatterns.awsAccessKeyID, mask),
            (CredentialPatterns.modelAPIKey, mask),
            (CredentialPatterns.stripeKey, mask),
            (CredentialPatterns.npmToken, mask),
            (CredentialPatterns.slackToken, mask),
            // GitHub token families: ghp_, gho_, ghu_, ghs_, ghr_ and fine-grained PATs.
            (CredentialPatterns.gitHubToken, mask),
            (CredentialPatterns.gitHubFineGrainedToken, mask),
            // GitLab personal/runner tokens, Bitbucket (Atlassian) tokens, Buildkite API tokens.
            (CredentialPatterns.gitLabToken, mask),
            (CredentialPatterns.atlassianToken, mask),
            (CredentialPatterns.buildkiteToken, mask),
            // GitLab's header-style credential.
            (#"(?i)(private-token:?\s*)[^\s'"]+"#, "$1" + mask),
            // Authorization headers (token/Bearer/Basic schemes).
            (#"(?i)(authorization["']?[:=]?\s*["']?(?:token|bearer|basic)(?:\s|%20|\+)+)[^\s'"]+"#, "$1" + mask),
            // Runner registration / CLI flags: --token abc, --token 'abc', --token=abc.
            (#"(?i)(--(?:token|pat|password)[\s=]+)(?:'[^']*'|"[^"]*"|[^\s'"]+)"#, "$1" + mask),
            // Bearer credentials outside an Authorization header.
            (#"(?i)\b(bearer(?:\s|%20|\+)+)[A-Za-z0-9._~+/=%-]{16,}"#, "$1" + mask),
            // Bitbucket app passwords and GitLab legacy runner registration tokens.
            (CredentialPatterns.bitbucketAppPassword, mask),
            (CredentialPatterns.gitLabRegistrationToken, mask),
            // Credentials embedded in a URL: scheme://user:secret@host. The password may hold "/"; the lookahead keeps
            // a port plus path ("host:443/org/repo@v1") from reading as one, and the bound and the stop at the next
            // "://" keep a long run of "://a:" from rescanning the rest of the line at every start.
            (#"(://[^/\s:@]{1,128}:)(?!\d+(?:/|$|\s))(?:(?!://)[^@\s]){1,1024}(@)"#, "$1" + mask + "$2"),
            // key=value / key: value style secrets, including JSON-quoted keys
            // ("token": "x") and environment-style names (GITHUB_TOKEN=x).
            // The name may end a longer one (GITHUB_TOKEN), but the words before it are only looked behind at:
            // matching them backtracks super-linearly on a long "a-a-a-…" line.
            (
                #"(?i)((?:\b|(?<=[A-Za-z0-9][_-]))(?:access_?token|api[_-]?key|password|secret_?(?:access_?)?key|secret|token|pat)["']?\s*[=:]\s*)(?:'[^']*'|"[^"]*"|[^\s,;'"}]+)"#,
                "$1" + mask
            ),
        ]
        // Literals any match of the rule (same order as `specs`) must contain.
        let triggers: [(literals: [String], caseInsensitive: Bool)] = [
            (["-----BEGIN"], false),
            (["hooks.slack.com"], true),
            (["discord"], true),
            (["webhook"], true),
            (["ntfy.sh", "webhook.site", "hc-ping.com", "hooks.zapier.com", "hooks.airtable.com"], true),
            (["api.telegram.org"], true),
            (["sig=", "signature=", "auth="], true),
            (["eyJ"], false),
            (["AKIA", "ASIA"], false),
            (["sk-"], false),
            (["k_live_", "k_test_"], false),
            (["npm_"], false),
            (["xox"], false),
            (["ghp_", "gho_", "ghu_", "ghs_", "ghr_"], false),
            (["github_pat_"], false),
            (["glpat-", "glrt-", "glcbt-", "glptt-", "gloas-"], false),
            (["ATCTT", "ATATT"], false),
            (["bkua_"], false),
            (["private-token"], true),
            (["authorization"], true),
            (["--token", "--pat", "--password"], true),
            (["bearer"], true),
            (["ATBB"], false),
            (["GR1"], false),
            (["://"], false),
            (["token", "pat", "password", "secret", "apikey", "api_key", "api-key"], true),
        ]
        precondition(triggers.count == specs.count, "every redaction rule needs its trigger literals")
        // The patterns are constants; a failure to compile is a programmer error.
        return zip(specs, triggers).map { spec, trigger in
            // Not ignored: a failure stops with preconditionFailure below.
            guard let regex = try? NSRegularExpression(pattern: spec.0) else {
                preconditionFailure("invalid redaction pattern: \(spec.0)")
            }
            return Rule(
                pattern: regex, template: spec.1, triggers: trigger.literals, caseInsensitive: trigger.caseInsensitive)
        }
    }()

    /// Known secrets first: a rule stops at characters a secret may hold (`;`, `@`, a quote), and would mask its
    /// start and leave its tail, which then no longer matches. They become a marker the rules still read as part of a
    /// value, so a longer credential around one is masked whole too.
    static func redact(_ text: String) -> String {
        let bytes = Array(text.utf8)
        // Overlapping occurrences, of one secret or of several, are masked as one so no piece of either is left.
        let found = SecretMatcher.occurrences(of: allSecrets(), in: bytes)
        let marked =
            found.ranges.isEmpty
            ? text : String(decoding: SecretMatcher.marking(found.ranges, in: bytes[...]), as: UTF8.self)
        return applyRules(to: marked, gated: true).replacingOccurrences(of: SecretMatcher.marker, with: mask)
    }

    /// The start of a server's answer for an error message, at most `limit` bytes, masked before it is cut: a cut
    /// through a token leaves a piece that nothing recognizes.
    static func excerpt(_ body: Data, limit: Int) -> String {
        String(decoding: maskedStart(body).utf8.prefix(limit), as: UTF8.self)
    }

    /// The first `limit` characters of a tool's output for an error message, masked before they are cut.
    static func head(_ text: String, limit: Int) -> String {
        String(maskedStart(text.utf8).prefix(limit))
    }

    /// The last `limit` characters of a tool's output, masked before they are cut.
    static func tail(_ text: String, limit: Int) -> String {
        String(maskedEnd(text).suffix(limit))
    }

    /// The masked end of `text`, at most about `excerptWindow` bytes. A window that starts inside a line leaves that
    /// line out, unless it is the only one: the line can start in the middle of a secret.
    static func maskedEnd(_ text: String) -> String {
        let bytes = text.utf8
        guard bytes.count > excerptWindow else { return redact(text) }
        var window = Array(bytes.suffix(excerptWindow))
        let newline = UInt8(ascii: "\n")
        let startsALine = bytes[bytes.index(bytes.endIndex, offsetBy: -(excerptWindow + 1))] == newline
        if !startsALine {
            guard let end = window.firstIndex(of: newline), end + 1 < window.count else {
                // One endless line: nothing says where a secret starts, so mask all of it, whatever its length.
                return redact(text)
            }
            window.removeFirst(end + 1)
        }
        return redact(String(decoding: window, as: UTF8.self))
    }

    private static func maskedStart(_ bytes: some Collection<UInt8>) -> String {
        var window = Array(bytes.prefix(excerptWindow))
        if window.count < bytes.count {
            // Masking shortens the text, so the window's own end can show: leave out a secret it cuts.
            window.removeLast(window.count - SecretMatcher.occurrences(of: allSecrets(), in: window).partial)
        }
        return redact(String(decoding: window, as: UTF8.self))
    }

    /// How much of a text an excerpt reads; far more than any message shows.
    private static let excerptWindow = 16 * 1024

    /// Whether `text` holds a value this process loaded as a secret, or a form a server echoes it in.
    static func containsKnownSecret(_ text: String) -> Bool {
        !SecretMatcher.occurrences(of: allSecrets(), in: Array(text.utf8)).ranges.isEmpty
    }

    private static func allSecrets() -> [[UInt8]] {
        (knownSecrets.withLock { Array($0) } + registrationSecrets.withLock { $0 }).map { Array($0.utf8) }
    }

    /// Every rule, with or without the literal pre-check (the tests prove the
    /// gate never changes a result).
    static func applyRules(to text: String, gated: Bool) -> String {
        var result = text
        var lowered: String?
        for rule in rules {
            if gated {
                let haystack: String
                if rule.caseInsensitive {
                    if lowered == nil { lowered = result.lowercased() }
                    haystack = lowered ?? result
                } else {
                    haystack = result
                }
                guard rule.triggers.contains(where: { haystack.contains($0) }) else { continue }
            }
            let range = NSRange(result.startIndex..., in: result)
            let replaced = rule.pattern.stringByReplacingMatches(in: result, range: range, withTemplate: rule.template)
            if replaced != result {
                result = replaced
                lowered = nil
            }
        }
        return result
    }
}

extension LogRedactor {
    /// Masks output that arrives in chunks, where a secret can be split between two of them. Text is held until its
    /// line is complete, and for longer while it ends in what could be the start of a known secret. What is held
    /// stays bounded by the line limit and the longest secret, whatever the output is.
    struct ChunkedOutput {
        /// A line this long is shown without waiting for its end.
        private static let lineLimit = 64 * 1024
        private var pending: [UInt8] = []
        /// Leading bytes of `pending` already shown as part of a mask, kept to match what follows them.
        private var masked = 0

        /// The masked text that is now safe to show; may be empty.
        mutating func append(_ chunk: String) -> String {
            pending.append(contentsOf: chunk.utf8)
            let overLimit = pending.count > Self.lineLimit
            var cut = lineEnd(before: pending.count)
            if cut == 0 { cut = overLimit ? pending.count : 0 }
            guard cut > 0 else { return "" }
            let found = SecretMatcher.occurrences(of: LogRedactor.allSecrets(), in: pending)
            // Nothing from the start of a secret that has only partly arrived.
            if cut > found.partial { cut = earlierCut(found.partial, overLimit: overLimit) }
            // And no cut inside a whole one. One that starts the buffer and runs past the cut of an over-long line
            // (overlapping copies without end) is masked now, and the bytes still needed are kept.
            while let range = found.ranges.first(where: { $0.lowerBound < cut && cut < $0.upperBound }) {
                let earlier = earlierCut(range.lowerBound, overLimit: overLimit)
                if earlier == 0, overLimit { break }
                cut = earlier
            }
            guard cut > 0 else { return "" }
            return take(cut, ranges: found.ranges)
        }

        /// What is still held, masked. Call when the output has ended.
        mutating func finish() -> String {
            let found = SecretMatcher.occurrences(of: LogRedactor.allSecrets(), in: pending)
            return take(pending.count, ranges: found.ranges)
        }

        /// Removes the first `cut` bytes and returns them masked, leaving out what an earlier mask covered.
        private mutating func take(_ cut: Int, ranges: [Range<Int>]) -> String {
            var start = min(masked, cut)
            var covered = max(0, masked - cut)
            var inside: [Range<Int>] = []
            for range in ranges where range.lowerBound < cut {
                if range.lowerBound < masked {
                    // The continuation of what the last mask stood for.
                    start = max(start, min(range.upperBound, cut))
                } else if range.upperBound > start {
                    inside.append(max(range.lowerBound, start)..<min(range.upperBound, cut))
                }
                covered = max(covered, range.upperBound - cut)
            }
            let shown = SecretMatcher.marking(
                inside.map { $0.lowerBound - start..<$0.upperBound - start },
                in: pending[start..<max(start, cut)])
            pending.removeFirst(cut)
            masked = covered
            return LogRedactor.redact(String(decoding: shown, as: UTF8.self))
        }

        /// The last line break before `end`; for a line over the limit with none, `end` itself.
        private func earlierCut(_ end: Int, overLimit: Bool) -> Int {
            let line = lineEnd(before: end)
            return line == 0 && overLimit ? end : line
        }

        /// The offset just past the last line break before `end`, or 0.
        private func lineEnd(before end: Int) -> Int {
            pending[..<end].lastIndex { $0 == UInt8(ascii: "\n") || $0 == UInt8(ascii: "\r") }.map { $0 + 1 } ?? 0
        }
    }
}
