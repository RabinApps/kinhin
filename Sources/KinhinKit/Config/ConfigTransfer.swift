import Foundation

/// Moving a config from one Mac to another (`kinhin config export` / `import`).
///
/// The config holds no secrets: tokens stay in each Mac's Keychain and images are
/// baked per Mac, so a transfer is the YAML plus a short list of what the new Mac
/// still needs. Exports carry a `# kinhin export:` header that import strips, so
/// moving a config back and forth never stacks headers.
public enum ConfigTransfer {
    static let headerPrefix = "# kinhin export: "

    /// The most an import reads. A real config is a few KB; the cap keeps `import -` from buffering a stream forever.
    public static let maxImportBytes = 1024 * 1024

    /// The import text for `data`: at most `maxImportBytes`, and valid UTF-8 (a decode that silently replaced bad
    /// bytes would import a config the sender never wrote).
    public static func importText(from data: Data) throws -> String {
        guard data.count <= maxImportBytes else {
            throw ConfigError.invalid("the config to import is larger than \(maxImportBytes / 1024) KB")
        }
        guard let text = String(data: data, encoding: .utf8) else {
            throw ConfigError.invalid("the config to import is not valid UTF-8")
        }
        return text
    }

    /// At most `maxImportBytes + 1` bytes of `handle`, so a longer stream is seen as too large without reading all of it.
    public static func readCapped(_ handle: FileHandle) -> Data {
        var data = Data()
        while data.count <= maxImportBytes {
            // A read error ends the input like EOF; the short result then fails to parse as a config.
            guard let chunk = try? handle.read(upToCount: maxImportBytes + 1 - data.count), !chunk.isEmpty else {
                break
            }
            data.append(chunk)
        }
        return data
    }

    /// One account and whether this Mac already has its token.
    public struct AccountStatus: Equatable, Sendable {
        public var name: String
        public var forge: ForgeID
        public var tokenStored: Bool
    }

    /// What an import would do; `apply` carries it out.
    public struct ImportPlan: Equatable, Sendable {
        /// The YAML that would be written, without the export header.
        public var yaml: String
        public var configURL: URL
        /// A config already exists at `configURL` (it is backed up first).
        public var replacesExisting: Bool
        /// The incoming config is byte-for-byte the current one.
        public var unchanged: Bool
        public var accounts: [AccountStatus]
        /// Settings that point at this Mac's file system and do not resolve here, and accounts whose stored token
        /// would go to another server than the current config's.
        public var warnings: [String]
        /// Settings the incoming config sets that run code or decide what runs on this Mac (scripts, run flags,
        /// tasks, storage paths, base image sources), name a server or loosen isolation: an imported config is
        /// effectively code, so each is listed for review.
        public var codeCapable: [String] = []

        public var backupURL: URL { configURL.appendingPathExtension("bak") }
    }

    /// The export: the validated config with a header naming where it came from.
    /// Throws the loader's error for a config that would not import cleanly.
    public static func export(
        configURL: URL = Paths.config, host: String, date: Date = Date(), facts: HostFacts = .current()
    ) throws -> String {
        _ = try ConfigLoader.load(from: configURL, host: facts)
        let yaml = stripHeader(try String(contentsOf: configURL, encoding: .utf8))
        let stamp = ISO8601DateFormatter().string(from: date)
        let header = [
            "\(headerPrefix)from \(host) at \(stamp).",
            "\(headerPrefix)tokens are not included; they stay on that \(HostPlatform.noun).",
            "\(headerPrefix)on the other machine run: kinhin config import <this file>",
        ]
        return header.joined(separator: "\n") + "\n" + yaml
    }

    /// Validates `incoming` and works out what importing it into `configURL`
    /// would change. Throws the loader's error when the YAML is not a usable config,
    /// and the read error when an existing config cannot be read (it would
    /// otherwise be replaced without a backup). A Keychain that cannot be
    /// checked is a warning, not "no token".
    public static func plan(
        incoming: String,
        configURL: URL = Paths.config,
        host: HostFacts = .current(),
        tokenStored: (ForgeID, String) throws -> Bool = defaultTokenStored,
        fileExists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
    ) throws -> ImportPlan {
        let yaml = stripHeader(incoming)
        let config = try ConfigLoader.parse(yaml, host: host)
        let current: String? =
            FileManager.default.fileExists(atPath: configURL.path)
            ? try String(contentsOf: configURL, encoding: .utf8) : nil
        var warnings: [String] = []
        if let tart = config.tartPath, !fileExists(tart) {
            warnings.append(
                "tart_path \(tart) does not exist on this \(HostPlatform.noun(isMacOSHost: host.os == .macOS)); fix or remove it after the import"
            )
        }
        var accounts: [AccountStatus] = []
        var mayHaveToken: Set<String> = []
        for account in config.accounts {
            var stored = false
            do {
                stored = try tokenStored(account.forge, account.name)
                if stored { mayHaveToken.insert(account.name) }
            } catch {
                mayHaveToken.insert(account.name)
                warnings.append(
                    "could not check \(KeychainTokenStore.place(on: host)) for account \(account.name): \(error.localizedDescription)"
                )
            }
            accounts.append(AccountStatus(name: account.name, forge: account.forge, tokenStored: stored))
        }
        // A current config that does not parse has no accounts to compare with: every stored token then counts as new.
        let currentConfig = current.flatMap { try? ConfigLoader.parse($0, host: host) }
        warnings += redirectedTokens(config, current: currentConfig, mayHaveToken: mayHaveToken)
        return ImportPlan(
            yaml: yaml,
            configURL: configURL,
            replacesExisting: current != nil,
            unchanged: current == yaml,
            accounts: accounts,
            warnings: warnings,
            codeCapable: codeCapableSettings(config))
    }

    /// The code-capable settings `config` sets, as `key = value` lines.
    static func codeCapableSettings(_ config: KinhinConfig) -> [String] {
        var found: [String] = []
        // A line break in a value must not pass for another line of the list.
        func oneLine(_ text: String) -> String { text.split(whereSeparator: \.isNewline).joined(separator: " ") }
        func add(_ key: String, _ value: String?) {
            if let value, !value.isEmpty { found.append("\(key) = \(value)") }
        }
        add("tart_path", config.tartPath)
        for script in config.tart.provisionScripts { add(script.key, script.path) }
        add("base_image", config.baseImage)
        for image in config.images {
            add("images.\(image.name).base_image", image.baseImage)
            add("images.\(image.name).provision_script", image.provisionScript)
        }
        if let container = config.container {
            add("container.base_image", container.baseImage)
            add("container.provision_script", container.provisionScript)
            if !container.flags.isEmpty { add("container.flags", container.flags.joined(separator: " ")) }
            for pool in container.pools {
                let key = "container.pools.\(pool.name)"
                if pool.baseImage != container.baseImage { add("\(key).base_image", pool.baseImage) }
                if pool.provisionScript != container.provisionScript {
                    add("\(key).provision_script", pool.provisionScript)
                }
                if pool.flags != container.flags { add("\(key).flags", pool.flags.joined(separator: " ")) }
            }
        }
        if let docker = config.docker {
            add("docker.base_image", docker.baseImage)
            add("docker.provision_script", docker.provisionScript)
        }
        if !config.tasks.isEmpty {
            add("tasks", config.tasks.map(\.name).joined(separator: ", "))
        }
        for (location, path) in config.storage.configured { add(location.configKey, path) }
        return (trustSettings(config) + found).map(oneLine)
    }

    /// Writes the plan: the current config (if any) is kept at `backupURL`, and
    /// the new one is private like every other support file.
    public static func apply(_ plan: ImportPlan) throws {
        let fm = FileManager.default
        try fm.createDirectory(
            at: plan.configURL.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        if plan.replacesExisting {
            // Atomic and private: a temp file renamed over any earlier backup, so a failure midway leaves the old
            // backup intact instead of none.
            try Paths.writePrivateFile(try Data(contentsOf: plan.configURL), to: plan.backupURL)
        }
        try Paths.writePrivateFile(Data(plan.yaml.utf8), to: plan.configURL)
    }

    /// Drops the leading `# kinhin export:` lines an earlier export added.
    static func stripHeader(_ yaml: String) -> String {
        var lines = yaml.components(separatedBy: "\n")[...]
        while let first = lines.first, first.hasPrefix(headerPrefix) { lines = lines.dropFirst() }
        return lines.joined(separator: "\n")
    }

    public static func defaultTokenStored(_ forge: ForgeID, _ name: String) throws -> Bool {
        try KeychainTokenStore.load(forge: forge, name: name) != nil
    }
}
