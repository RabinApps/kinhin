/// The shapes of the tokens that services hand out, as regular expressions. `LogRedactor` masks them in logs, and
/// `RecipeSecretScan` looks for them in what is about to be uploaded: one list, so a format added here is known to both.
enum CredentialPatterns {
    /// Header and payload both start `eyJ`.
    static let jwt = #"\beyJ[A-Za-z0-9_-]{5,}\.eyJ[A-Za-z0-9_-]{5,}(?:\.[A-Za-z0-9_-]+)?"#
    static let awsAccessKeyID = #"\b(?:AKIA|ASIA)[0-9A-Z]{16}\b"#
    /// `sk-` API keys (OpenAI, Anthropic).
    static let modelAPIKey = #"\bsk-[A-Za-z0-9_-]{20,}"#
    static let stripeKey = #"\b[sr]k_(?:live|test)_[A-Za-z0-9]{16,}"#
    static let npmToken = #"\bnpm_[A-Za-z0-9]{30,}"#
    static let slackToken = #"\bxox[abposr]-[A-Za-z0-9-]{10,}"#
    /// ghp_, gho_, ghu_, ghs_ and ghr_.
    static let gitHubToken = #"\bgh[pousr]_[A-Za-z0-9]{20,}"#
    static let gitHubFineGrainedToken = #"\bgithub_pat_[A-Za-z0-9_]{20,}"#
    /// Personal, runner, CI build, trigger and OAuth tokens.
    static let gitLabToken = #"\bgl(?:pat|rt|cbt|ptt|oas)-[A-Za-z0-9_-]{10,}"#
    static let gitLabRegistrationToken = #"\bGR1[0-9a-f]{20,}"#
    static let atlassianToken = #"\bAT(?:CTT|ATT)[A-Za-z0-9_=.-]{20,}"#
    static let bitbucketAppPassword = #"\bATBB[A-Za-z0-9]{20,}"#
    static let buildkiteToken = #"\bbkua_[A-Za-z0-9]{20,}"#
}
