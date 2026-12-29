import Foundation

/// Sets up a downloaded recipe on this machine: its script goes into a private file in kinhin's state directory, and the
/// config gets an entry that bakes from the recipe's base. `plan` only reads; `apply` writes what a plan says.
public struct RecipeInstaller: Sendable {
    let configURL: URL
    let stateDirectory: URL
    let host: HostFacts

    public init(
        configURL: URL = Paths.config, stateDirectory: URL = Paths.stateDirectory, host: HostFacts = .current()
    ) {
        self.configURL = configURL
        self.stateDirectory = stateDirectory
        self.host = host
    }

    // MARK: - Plan

    /// Works out how to use `recipe` under `localName`. Throws when it can't be used here.
    public func plan(_ recipe: Recipe, as localName: String) throws -> RecipeInstallPlan {
        try RecipeDocument.validate(recipe)
        try checkHost(recipe)
        try checkLocalName(localName, for: recipe.runtime)
        let original = try ConfigFileEdit.read(configURL)
        let before = try ConfigLoader.parse(original, host: host)

        let scriptText = recipe.provisionScript.flatMap {
            // A bake refuses a blank script, and a blank one does nothing.
            $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0
        }
        let scriptURL = scriptText == nil ? nil : scriptFile(for: localName, runtime: recipe.runtime)
        let edit = RecipeConfigEdit(recipe: recipe, localName: localName, scriptPath: scriptURL?.path)
        let outcome = try edit.outcome(in: original, config: before, host: host)

        var notes = outcome.notes
        if recipe.base.digest == nil {
            notes.append(
                "The recipe doesn't pin an exact version of its base, so this image may differ from the original.")
        }
        if let platform = recipe.platform, platform.isEmulated {
            notes.append(
                recipe.runtime == .container ? LinuxPlatform.containerEmulationNotice : LinuxPlatform.emulationNotice)
        }
        return RecipeInstallPlan(
            recipe: recipe, localName: localName, entry: outcome.entry, configURL: configURL, config: outcome.change,
            scriptURL: scriptURL, script: try scriptChange(scriptText, at: scriptURL), notes: notes,
            prepareArguments: outcome.prepareArguments, imageName: outcome.imageName, originalConfig: original,
            updatedConfig: outcome.updated)
    }

    private func checkHost(_ recipe: Recipe) throws {
        guard !recipe.runtime.runtimeID.isAvailable(on: host) else { return }
        let noun = HostPlatform.noun(isMacOSHost: host.os == .macOS)
        let what =
            recipe.guest == .macOS
            ? "this recipe makes a macOS image"
            : "this recipe is for \(recipe.runtime == .tart ? "Tart" : "Apple container")"
        throw RecipeError.notUsable("\(what), which only a Mac can build and run, and this is a \(noun)")
    }

    /// The name becomes a file's name, an image's name and, for a container pool, part of a runner label.
    private func checkLocalName(_ name: String, for runtime: Recipe.Runtime) throws {
        try RecipeName.validate(name)
        switch runtime {
        case .tart:
            guard !InstanceNaming.isOurs(name) else {
                throw RecipeError.invalidName(
                    "a Tart image can't be called '\(name)': names like that are kept for runner VMs. Pick another "
                        + "with --as NAME")
            }
        case .container, .docker:
            guard KinhinConfig.ContainerConfig.Pool.isValidName(name) else {
                throw RecipeError.invalidName(
                    "'\(name)' can't name a container image here: use lowercase letters, digits and inner '-', at "
                        + "most 32 characters. Pick such a name with --as NAME")
            }
        }
    }

    // MARK: - The script

    /// Built from two checked parts, neither of which can hold a `/` or start with a `.`.
    private func scriptFile(for localName: String, runtime: Recipe.Runtime) -> URL {
        scriptDirectory(runtime).appendingPathComponent("\(localName).sh", isDirectory: false)
    }

    private func scriptDirectory(_ runtime: Recipe.Runtime) -> URL {
        stateDirectory.appendingPathComponent("recipes", isDirectory: true)
            .appendingPathComponent(runtime.rawValue, isDirectory: true)
    }

    private func scriptChange(_ text: String?, at url: URL?) throws -> RecipeInstallPlan.ScriptChange {
        guard let text, let url else { return .none }
        guard let existing = try existingScript(at: url) else { return .add }
        return existing == Data(text.utf8) ? .unchanged : .replace
    }

    /// The bytes of the file at `url`, nil when there is none. Anything but a plain file is refused.
    private func existingScript(at url: URL) throws -> Data? {
        var entry = stat()
        guard lstat(url.path, &entry) == 0 else {
            if errno == ENOENT { return nil }
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        guard (entry.st_mode & S_IFMT) == S_IFREG else {
            throw RecipeError.notUsable(
                "\(url.path) is not a plain file, so the script can't go there. Move it away first")
        }
        return try StateFile.readBounded(url)
    }

    // MARK: - Apply

    /// Writes what `plan` says: the script first, then the config that names it. Nothing is written when either changed
    /// since the plan was made, and a config that can't be written takes the script back.
    public func apply(_ plan: RecipeInstallPlan) throws {
        guard try ConfigFileEdit.read(configURL) == plan.originalConfig else {
            throw RecipeError.changedDuringReview("the config")
        }
        let text = plan.recipe.provisionScript
        guard try scriptChange(plan.scriptURL == nil ? nil : text, at: plan.scriptURL) == plan.script else {
            throw RecipeError.changedDuringReview("the setup script's file")
        }
        var previous: Data?
        let writesScript = plan.script == .add || plan.script == .replace
        if writesScript, let url = plan.scriptURL, let text {
            previous = try existingScript(at: url)
            try Paths.createPrivateDirectory(url.deletingLastPathComponent().deletingLastPathComponent())
            try Paths.createPrivateDirectory(url.deletingLastPathComponent())
            try Paths.writePrivateFile(Data(text.utf8), to: url)
        }
        guard let updated = plan.updatedConfig else { return }
        do {
            try ConfigFileEdit.apply(to: configURL, host: host) { _ in updated }
        } catch {
            if writesScript, let url = plan.scriptURL {
                bestEffort("recipes", "putting the setup script back") {
                    if let previous {
                        try Paths.writePrivateFile(previous, to: url)
                    } else {
                        try FileManager.default.removeItem(at: url)
                    }
                }
            }
            throw error
        }
    }
}
