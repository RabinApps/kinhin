import Foundation

/// The part of the secret scan that goes by names: a long literal given to something called TOKEN or PASSWORD, an option
/// such as `--password`, and a URL with a password in it. The value is only judged, and never leaves this type.
enum RecipeSecretAssignments {
    /// Shorter values are settings and test passwords far more often than secrets.
    private static let minimumLength = 12
    private static let minimumWordLength = 20

    private static let names =
        #"(?:auth|access|refresh|bearer|deploy|api)?_?token|secret|passwd|password|passphrase|credentials?"#
        + #"|(?:api|access|secret|private|signing|encryption|auth|account|license)[_-]?key|key[_-]?base|pat|pwd"#
    /// The name, then `=`, `:`, `:=`, or the `:-` of a shell default. What stands before the name is only looked behind
    /// at: matching it would backtrack over a long line. `==` compares, and assigns nothing.
    private static let assignment = RecipeSecretScan.regex(
        #"(?i)(?:\b_{0,3}|(?<=[A-Za-z0-9][_-]))(?:"# + names + #")["']?\s{0,8}(:-|:=|=(?!=)|:)\s{0,8}"#)
    private static let option = RecipeSecretScan.regex(
        #"(?i)(?:^|\s)--(?:[a-z]+-)?(?:token|password|passphrase|secret|pat|api-key)(?:\s{1,8}|=)"#)
    private static let curlUser = RecipeSecretScan.regex(#"(?:\s-u\s{0,8}|\s--user[\s=]{1,8})["']?[^\s"':]{1,128}:"#)
    private static let loginPassword = RecipeSecretScan.regex(
        #"(?:\bsshpass|\b(?:docker|podman)\s{1,8}login\b.{0,256}?)\s-p\s{0,8}"#)
    private static let bearer = RecipeSecretScan.regex(#"(?i)\b(?:bearer|basic)\s{1,8}(?=[A-Za-z0-9._~+/=-]{16})"#)
    /// From `://` on, so a long run of letters is not rescanned at every start.
    private static let userInfo = RecipeSecretScan.regex(#"://([^/\s"'@:]{0,256}):([^/\s"'@]{1,512})@"#)
    private static let userOnly = RecipeSecretScan.regex(#"://([^/\s"'@:]{16,512})@"#)
    private static let reference = RecipeSecretScan.regex(
        #"\$\{[^}]*\}|\$\([^)]*\)|`[^`]*`|\$[A-Za-z0-9_@*#?!]+|\{\{[^}]*\}\}|%[A-Za-z0-9_]+%|\$[({].*"#)

    static func kind(in line: String) -> String? {
        for match in matches(assignment, in: line) {
            guard let separator = Range(match.range(at: 1), in: line) else { continue }
            let value = value(after: match, in: line)
            if line[separator] == "=", value.quoted, isPassphrase(value.text) {
                return "a value given to something named like a secret"
            }
            // After a colon comes prose as often as a value, so there it must look like one.
            if isSecret(value.text) && (value.quoted || line[separator] != ":" || isMixed(value.text)) {
                return "a value given to something named like a secret"
            }
        }
        for match in matches(option, in: line) + matches(loginPassword, in: line) {
            let value = value(after: match, in: line).text
            // `--secret id=npm,src=/run/npm` and `--env-secret NAME=item` say where one is; `assignment` judges those.
            let isPair = value.range(of: #"^[A-Za-z_][A-Za-z0-9_-]*=[^=]"#, options: .regularExpression) != nil
            if !isPair, isSecret(value) { return "a password or token given as an option" }
        }
        if line.contains("curl") {
            for match in matches(curlUser, in: line) where isSecret(value(after: match, in: line).text) {
                return "a user name and password for curl"
            }
        }
        for match in matches(bearer, in: line) where isMixed(value(after: match, in: line).text) {
            if isSecret(value(after: match, in: line).text) { return "an authorization header" }
        }
        return nil
    }

    static func urlHasCredentials(_ line: String) -> Bool {
        if matches(userInfo, in: line).contains(where: { match in
            guard let password = Range(match.range(at: 2), in: line) else { return false }
            let literal = withoutReferences(String(line[password]))
            return !literal.isEmpty && !isStandIn(literal)
        }) {
            return true
        }
        // A token as the user name, with nothing after it.
        return matches(userOnly, in: line).contains { match in
            guard let user = Range(match.range(at: 1), in: line) else { return false }
            let literal = withoutReferences(String(line[user]))
            return isMixed(literal) && isSecret(literal)
        }
    }

    // MARK: - Judging a value

    /// The shell word or quoted string that starts where `match` ends.
    private static func value(after match: NSTextCheckingResult, in line: String) -> (text: String, quoted: Bool) {
        guard let start = Range(match.range, in: line)?.upperBound else { return ("", false) }
        var rest = line[start...]
        if rest.hasPrefix("$'") || rest.hasPrefix("$\"") { rest = rest.dropFirst() }
        if let quote = rest.first, quote == "\"" || quote == "'" {
            var text = ""
            var escaped = false
            for character in rest.dropFirst() {
                if escaped {
                    escaped = false
                } else if character == "\\", quote == "\"" {
                    escaped = true
                    continue
                } else if character == quote {
                    break
                }
                text.append(character)
            }
            // Nothing is replaced between single quotes, so a `$` there belongs to the value, unless a reference is all
            // there is: that is a script inside the script.
            let filled = withoutReferences(text)
            return (quote == "'" && !filled.isEmpty ? text : filled, true)
        }
        // References first: `$(cat "$file")` has spaces and quotes of its own.
        let bare = withoutReferences(String(rest.prefix(4096)))
        return (String(bare.prefix { !$0.isWhitespace && !"\"';|&)<>,}".contains($0) }), false)
    }

    /// `text` without what the shell, a template or a CI system fills in later.
    private static func withoutReferences(_ text: String) -> String {
        reference.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "")
    }

    private static func isSecret(_ value: String) -> Bool {
        guard value.count >= minimumLength, !value.contains(where: \.isWhitespace) else { return false }
        // Where a secret is, not the secret: a path or an address. `urlHasCredentials` looks inside addresses.
        if ["/", "~", "./", "../", "@", "-"].contains(where: value.hasPrefix) || value.contains("://") { return false }
        // Without a digit, a short one is a name (`--env-secret API_TOKEN=report-token`) far more often than a secret.
        guard isMixed(value) || value.count >= minimumWordLength else { return false }
        return !isStandIn(value)
    }

    /// Several words, which `isSecret` takes for a sentence: a passphrase when it has a digit too.
    private static func isPassphrase(_ value: String) -> Bool {
        value.contains(where: \.isWhitespace) && value.count >= minimumLength && isMixed(value) && !isStandIn(value)
    }

    /// `<your-token>`, `changeme-please`, `ghp_…`, `xxxxxxxxxxxx`: something to be replaced.
    private static func isStandIn(_ value: String) -> Bool {
        let lower = value.lowercased()
        let words = ["<", "[", "your", "change", "replace", "placeholder", "example", "dummy", "redacted", "insert"]
        if words.contains(where: lower.hasPrefix) || lower.contains("…") || lower.contains("...") { return true }
        if Set(lower).isSubset(of: ["x", "*", "."]) { return true }
        return value.count >= minimumLength && RecipeSecretScan.isPlaceholder(value)
    }

    private static func isMixed(_ value: String) -> Bool {
        value.contains(where: \.isNumber) && value.contains(where: \.isLetter)
    }

    private static func matches(_ regex: NSRegularExpression, in line: String) -> [NSTextCheckingResult] {
        regex.matches(in: line, range: NSRange(line.startIndex..., in: line))
    }
}
