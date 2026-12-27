import Foundation

/// Looks through an image for what must not be uploaded. Apple's software is always refused: its license lets it run
/// only on Macs, and an image is a copy of it. Likely credentials are refused unless the person says otherwise.
///
/// Every layer is searched, because a file that a later step deletes is still in the layer that added it. Findings name
/// the file and what it looks like, never what is in it.
struct RecipeImageScan {
    /// Files larger than this are data, not settings somebody typed.
    private static let maxFileBytes: Int64 = 1 << 20

    private(set) var appleSoftware: [String] = []
    private(set) var secrets: [String] = []
    private var seen: Set<String> = []

    // MARK: - Layers

    /// Searches one uncompressed layer; `number` counts from 1.
    mutating func scan(layer: FileRange, number: Int) throws {
        var reader = TarReader(layer)
        do {
            while let entry = try reader.next() {
                try Task.checkCancellation()
                if let place = Self.appleSoftware(in: entry.path) {
                    add("/\(place)", to: \.appleSoftware)
                } else if entry.kind == .file, let kind = try Self.secret(in: entry) {
                    add("/\(entry.path): \(kind)", to: \.secrets, suffix: " (layer \(number))")
                }
            }
        } catch let error as TarReader.Malformed {
            throw RecipeImageError.unreadableLayer("layer \(number): \(error.reason)")
        }
    }

    private mutating func add(
        _ finding: String, to list: WritableKeyPath<RecipeImageScan, [String]>, suffix: String = ""
    ) {
        // Names in an image are somebody else's text.
        let line = VisibleText.render(finding)
        if seen.insert(line).inserted { self[keyPath: list].append(line + suffix) }
    }

    // MARK: - Config

    /// Searches the variables and the build steps, which everybody who has the image can read.
    mutating func scan(_ config: OCIImageConfig) {
        for variable in config.config?.Env ?? [] {
            let name = variable.prefix { $0 != "=" }
            for kind in Self.kinds(in: variable) { add("the variable \(name): \(kind)", to: \.secrets) }
        }
        for (key, value) in (config.config?.Labels ?? [:]).sorted(by: { $0.key < $1.key }) {
            for kind in Self.kinds(in: value) { add("the label \(key): \(kind)", to: \.secrets) }
        }
        for text in (config.config?.Cmd ?? []) + (config.config?.Entrypoint ?? []) {
            for kind in Self.kinds(in: text) { add("the image's command: \(kind)", to: \.secrets) }
        }
        for (index, step) in (config.history ?? []).enumerated() {
            for kind in Self.kinds(in: (step.created_by ?? "") + "\n" + (step.comment ?? "")) {
                add("build step \(index + 1): \(kind)", to: \.secrets)
            }
        }
    }

    private static func kinds(in text: String) -> [String] {
        var found: [String] = []
        for finding in RecipeSecretScan.scan(script: text) where !found.contains(finding.kind) {
            found.append(finding.kind)
        }
        return found
    }

    // MARK: - Apple's software

    private static let applePlatforms =
        "iphoneos|iphonesimulator|macosx|appletvos|appletvsimulator|watchos|watchsimulator|xros|xrsimulator|driverkit"
    /// SDKs as folders and as archives, Xcode and its parts, and what ships only with macOS.
    private static let apple = RecipeSecretScan.regex(
        #"(?i)(?:^|/)(?:"#
            + #"(?:"# + applePlatforms + #")[0-9.]*(?:\.internal)?\.(?:sdk|platform)(?:\.[^/]*)?"#
            + #"|xcode[^/]*\.(?:app|dmg)|[^/]*\.xip|xcodedefault\.xctoolchain"#
            + #"|darwin[^/]*\.artifactbundle(?:\.[^/]*)?|apple-?sdk[^/]*\.(?:tar|tgz|txz|zip)(?:\.[^/]*)?"#
            + #"|(?:command[ _]line[ _]tools|cltools)[^/]*\.(?:dmg|pkg)"#
            + #"|install macos [^/]*\.app|dyld_shared_cache_[^/]*|[^/]*\.(?:simruntime|ipsw)"#
            + #")(?=/|$)"#)
    /// One of these is in every path `apple` matches. Looking for them first makes a large image fast to search.
    private static let appleHints = [
        ".sdk", ".platform", "xcode", ".xip", "darwin", "apple", "tools", "macos", "dyld_", ".simruntime", ".ipsw",
    ]

    /// The part of `path` up to the first folder or file that is Apple's.
    static func appleSoftware(in path: String) -> String? {
        let lower = path.lowercased()
        guard appleHints.contains(where: lower.contains),
            let match = apple.firstMatch(in: path, range: NSRange(path.startIndex..., in: path)),
            let range = Range(match.range, in: path)
        else { return nil }
        return String(path[..<range.upperBound])
    }

    // MARK: - Secrets in files

    /// Where packages put their own files, which hold examples and test keys by the thousand.
    private static let packageRoots = [
        "bin/", "boot/", "dev/", "lib/", "lib32/", "lib64/", "libx32/", "proc/", "sbin/", "sys/", "usr/bin/",
        "usr/games/", "usr/include/", "usr/lib/", "usr/lib32/", "usr/lib64/", "usr/libexec/", "usr/libx32/",
        "usr/sbin/",
        "usr/share/", "usr/local/go/", "usr/local/include/", "usr/local/lib/", "usr/local/share/", "var/lib/dpkg/",
        "var/lib/apt/", "var/cache/", "etc/ssl/certs/", "etc/ssh/ssh_host_", "etc/ssl/private/ssl-cert-snakeoil.key",
    ]
    private static let packageFolders: Set<String> = [
        "node_modules", "site-packages", "dist-packages", "vendor", "gems", "testdata", "test", "tests", "__tests__",
        "examples", "docs", "doc", "man", "locale", "include", ".rustup", "registry", "mod", "sdk-manifests",
    ]

    /// What `entry` seems to hold, when that is a credential.
    private static func secret(in entry: TarReader.Entry) throws -> String? {
        guard entry.contents.count > 0, !packageRoots.contains(where: entry.path.hasPrefix) else { return nil }
        let parts = entry.path.split(separator: "/").map(String.init)
        guard let name = parts.last?.lowercased(), packageFolders.isDisjoint(with: parts.dropLast()) else { return nil }
        let parent = parts.dropLast().last?.lowercased() ?? ""
        if let kind = keyFile(name) { return kind }
        guard entry.contents.count <= maxFileBytes else { return nil }
        let data = try entry.contents.data()
        // A binary file has zero bytes near its start.
        guard !data.prefix(8192).contains(0) else { return nil }
        if let known = RecipeCredentialFile.named(name, in: parent) {
            let text = String(decoding: data, as: UTF8.self)
            if known.holdsCredential(text) { return known.kind }
        }
        let isSettings =
            name == ".env" || name.hasPrefix(".env.") || name.hasSuffix(".env") || name == "environment"
            || shellFiles.contains(name) || entry.path.hasPrefix("etc/profile.d/")
        guard isSettings || tokenHints.contains(where: { data.range(of: $0) != nil }) else { return nil }
        let text = String(decoding: data, as: UTF8.self)
        if isSettings { return RecipeSecretScan.scan(script: text).first?.kind }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        for index in lines.indices {
            let kinds = RecipeSecretScan.distinctKinds(in: lines[index], following: lines[(index + 1)...].prefix(3))
            if let kind = kinds.first { return kind }
        }
        return nil
    }

    private static let shellFiles: Set<String> = [
        ".bashrc", ".bash_profile", ".bash_history", ".profile", ".zshrc", ".zshenv", ".zprofile", ".zsh_history",
        ".history",
    ]

    /// Files that are a key whatever is in them.
    private static func keyFile(_ name: String) -> String? {
        if [".p12", ".pfx", ".p8", ".jks", ".keychain", ".keychain-db"].contains(where: name.hasSuffix) {
            return "a signing key or certificate"
        }
        // Android's tools make this one themselves, with a password everybody knows.
        if name.hasSuffix(".keystore"), name != "debug.keystore" { return "a signing key or certificate" }
        if ["msal_token_cache.json", "msal_token_cache.bin", "accesstokens.json"].contains(name) {
            return "a sign-in to Azure"
        }
        if ["application_default_credentials.json", "access_tokens.db"].contains(name) {
            return "a sign-in to Google Cloud"
        }
        return name == ".credentials_rsaparams" ? "the key of a registered runner" : nil
    }

    /// One of these is in every text `distinctKinds` finds something in.
    private static let tokenHints: [Data] = [
        "ghp_", "gho_", "ghu_", "ghs_", "ghr_", "github_pat_", "glpat-", "glrt-", "glcbt-", "glptt-", "gloas-", "GR1",
        "AKIA", "ASIA", "xox", "hooks.slack.com", "/webhooks/", "k_live_", "k_test_", "whsec_", "npm_", "sk-", "AIza",
        "pypi-", "dckr_", "hf_", "AGE-SECRET-KEY", "ATCTT", "ATATT", "ATBB", "bkua_", "eyJ", "PRIVATE KEY", "://",
    ].map { Data($0.utf8) }
}
