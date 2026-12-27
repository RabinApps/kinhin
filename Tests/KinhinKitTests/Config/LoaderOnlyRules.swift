import Foundation

/// The loader's rules a JSON Schema cannot express, each with the errors it produces. `docs/schema/README.md`
/// describes them under the same names.
enum LoaderOnlyRules {
    static let all: [String: [String]] = [
        "unique-names": [
            "duplicate ", "is used twice", "is already used by", "clashes with image:", "is the same as image",
            "duplicate another image's labels", "duplicate the labels",
        ],
        "cross-field-limits": [
            "must be <= max_runners", "max_runners \\(.*\\) must be >= min_runners",
            "must be <= container[^ ]*\\.max \\(", "must be <= docker\\.max_slots", "weights sum to",
            "at most \\d+ macOS VMs", "must be a different model",
            "eta\\.max_samples .* must be >= eta\\.min_samples",
        ],
        "runtime-references": [
            "runtimes routes reference", "routes or default reference", "every pool is disabled",
        ],
        "host-scope": ["would expose host mode"],
        "forge-and-vm": ["vm\\.ephemeral must be true", "does not keep runners apart"],
        "pool-sharing": ["same labels and platform", "both run image", "are marked default: true"],
        "derived-labels": ["kinhin adds it from this target's toolchains", "not already in the fleet labels"],
        "linux-base": ["must not include 'macos'"],
        "urls": [
            "instance must be", "uses plain http", "url must be an https URL", "healing\\.ollama\\.host",
            "telemetry\\.endpoint must be", "telemetry\\.prometheus_listen must be",
        ],
        "toolchain-selection": [
            "duplicate entry", "requires .* add it", "names a version that", "twice: an image",
            "no matching release tool", "is not a release tag", "is required for a pinned version",
            "cannot be set with the latest",
        ],
        "storage-paths": [
            "must not contain '\\.' or '\\.\\.'", "must not be the root", "not the volume itself",
            "are the same directory", "is inside", "must not contain ':'", "must be a single-line path",
        ],
        "host-files": ["telemetry\\.ca_file"],
        "task-values": [
            "\\.cron: ", "is not an IANA", "\\.every(:| must)", "\\.timeout(:| must)", "both env and secrets",
            "env: true needs isolation strict", "allow_read applies", "inspect_tls (applies|needs)",
            "needs runtime tart", "private and local",
            "needs a port", "use a host name", "\\.allow_read has", "must not contain NUL",
        ],
        "image-bake-timeout": ["image_bake_timeout must be a duration"],
        "image-digest": ["base_image .*(digest|sha256)"],
        "run-flags": ["flags must not set "],
        "quoted-boolean": ["must be Bool", "must be true, false or a mapping such as"],
    ]

    /// Whether the loader's message is one of the documented rules (`rule`, or any of them).
    static func covers(_ message: String, rule: String? = nil) -> Bool {
        let patterns = rule.map { all[$0] ?? [] } ?? all.values.flatMap { $0 }
        return patterns.contains { message.range(of: $0, options: .regularExpression) != nil }
    }
}
