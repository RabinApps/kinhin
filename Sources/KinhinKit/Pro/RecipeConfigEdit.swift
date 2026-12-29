import Foundation

/// The change to a config's text that makes it bake a recipe's image. It goes through the config editors, and is only
/// offered when everything else in the config still means what it did; otherwise the text to add is given instead.
struct RecipeConfigEdit {
    let recipe: Recipe
    let localName: String
    let scriptPath: String?

    struct Outcome {
        var entry: String
        var change: RecipeInstallPlan.ConfigChange
        var updated: String?
        var notes: [String] = []
        var prepareArguments: [String]
        /// The container image the entry runs.
        var imageName: String?
    }

    private typealias Container = GeneralConfigEditor.Snapshot.Container
    private typealias Docker = GeneralConfigEditor.Snapshot.Docker
    private typealias Pool = GeneralConfigEditor.Snapshot.ContainerPool

    /// The image a container recipe is baked into.
    private var imageName: String { "kinhin-\(localName)" }
    private var labels: [String]? { recipe.labels.isEmpty ? nil : recipe.labels }

    func outcome(in yaml: String, config: KinhinConfig, host: HostFacts) throws -> Outcome {
        switch recipe.runtime {
        case .tart: return try tart(in: yaml, config: config, host: host)
        case .container: return try container(in: yaml, config: config, host: host)
        case .docker: return try docker(in: yaml, config: config, host: host)
        }
    }

    // MARK: - Tart

    private func tart(in yaml: String, config: KinhinConfig, host: HostFacts) throws -> Outcome {
        // Names are compared without case: two that differ only in it are one folder on a Mac's disk.
        let wanted = localName.lowercased()
        guard config.image.lowercased() != wanted else {
            throw RecipeError.notUsable(
                "'\(localName)' is the name of your main Tart image, which kinhin doesn't replace. Pick another name "
                    + "with --as NAME")
        }
        var images = try ImagesConfigEditor.parsed(from: yaml)
        let index = images.firstIndex { $0.name.lowercased() == wanted }
        if let index, images[index].name != localName {
            throw RecipeError.notUsable(
                "the config has an image called '\(images[index].name)'. Use exactly that name to replace it, or "
                    + "another one, with --as NAME")
        }
        // An entry that is replaced keeps what a recipe says nothing about: warm VMs, idle runners, updates.
        var image = index.map { images[$0] } ?? KinhinConfig.ImageConfig(name: localName)
        image.baseImage = recipe.base.pinned
        image.labels = labels
        image.toolchains = recipe.toolchains
        image.provisionScript = scriptPath
        if let index { images[index] = image } else { images.append(image) }

        let name = localName
        var outcome = try finish(
            yaml, config: config, host: host, exists: index != nil,
            section: { ImagesConfigEditor.sectionText([image]) },
            edit: { try ImagesConfigEditor.replaceSection(in: $0, with: images) },
            settingAside: { $0.images.removeAll { $0.name == name } },
            isRight: { updated in
                updated.images.contains {
                    $0.name == name && $0.baseImage == image.baseImage && $0.labels == image.labels
                }
            })
        outcome.entry = "images: entry '\(localName)'"
        outcome.prepareArguments = ["image", "prepare", "--image", localName]
        let shared = config.tart.provisionScript(for: recipe.guest.os)
        if scriptPath == nil, shared != nil {
            outcome.notes.append(
                "The recipe has no setup script, but your own \(KinhinConfig.TartConfig.key(for: recipe.guest.os)) runs "
                    + "in every Tart image without one, so it will run in this one.")
        }
        return outcome
    }

    // MARK: - Apple container

    private func container(in yaml: String, config: KinhinConfig, host: HostFacts) throws -> Outcome {
        let current = try GeneralConfigEditor.snapshot(from: yaml).container
        guard let current, !current.pools.isEmpty else {
            var section = current ?? Container(image: imageName, cpus: 4, memoryGB: 8)
            // One unnamed pool, which runs one image: another image's settings are not overwritten.
            let isOurs = current == nil || section.image == imageName
            if !isOurs { section = Container(image: imageName, cpus: section.cpus, memoryGB: section.memoryGB) }
            section.baseImage = recipe.base.pinned
            section.labels = labels
            section.platform = recipe.platform?.rawValue
            section.docker = recipe.dockerInside ?? false
            section.toolchains = recipe.toolchains
            section.provisionScript = scriptPath
            let updated = section
            var outcome = try finish(
                yaml, config: config, host: host, exists: current != nil, byHand: !isOurs,
                section: { GeneralConfigEditor.sectionText(updated) },
                edit: { try GeneralConfigEditor.replace(field: .container(updated), in: $0) },
                settingAside: { $0.container = nil },
                isRight: { [pinned = recipe.base.pinned] in $0.container?.baseImage == pinned })
            outcome.entry = "container: section"
            outcome.prepareArguments = ["image", "prepare", "--container", "--target", imageName]
            outcome.imageName = imageName
            if !isOurs, let current { outcome.notes += Self.hint(image: current.image) }
            if current == nil {
                outcome.notes.append("The config has no container: section yet; adding one starts Linux runners in it.")
            }
            return outcome
        }

        let existing = current.pools.first { $0.name == localName }
        var pool = existing ?? Pool(name: localName)
        pool.image = existing?.image ?? imageName
        pool.baseImage = recipe.base.pinned
        pool.labels = labels
        // Written out where the recipe leaves them out, or the pool would take the section's.
        pool.platform = (recipe.platform ?? .native).rawValue
        pool.docker = recipe.dockerInside ?? false
        pool.toolchains = recipe.toolchains ?? .init()
        pool.provisionScript = scriptPath
        let updated = try ContainerPoolsConfigEditor.saving(pool, replacing: existing?.name, in: current)
        let name = localName
        var outcome = try finish(
            yaml, config: config, host: host, exists: existing != nil,
            section: { (["container:", "  pools:"] + pool.lines(indent: "    ")).joined(separator: "\n") },
            edit: { try GeneralConfigEditor.replace(field: .container(updated), in: $0) },
            settingAside: { $0.container?.pools.removeAll { $0.name == name } },
            isRight: { [pinned = recipe.base.pinned] in
                $0.container?.pools.first { $0.name == name }?.baseImage == pinned
            })
        outcome.entry = "container pool '\(localName)'"
        outcome.prepareArguments = ["image", "prepare", "--container", "--pool", localName]
        outcome.imageName = pool.image
        if scriptPath == nil, current.provisionScript != nil {
            outcome.notes.append(
                "The recipe has no setup script, but your own container.provision_script runs in every pool's image "
                    + "without one, so it will run in this one.")
        }
        return outcome
    }

    // MARK: - Docker

    private func docker(in yaml: String, config: KinhinConfig, host: HostFacts) throws -> Outcome {
        let current = try GeneralConfigEditor.snapshot(from: yaml).docker
        var section = current ?? Docker(image: imageName, cpus: 2, memoryGB: 4, maxSlots: 8)
        let isOurs = current == nil || section.image == imageName
        section.image = imageName
        section.baseImage = recipe.base.pinned
        section.platform = recipe.platform?.rawValue
        section.toolchains = recipe.toolchains
        section.provisionScript = scriptPath
        let updated = section
        var outcome = try finish(
            yaml, config: config, host: host, exists: current != nil, byHand: !isOurs,
            section: { GeneralConfigEditor.sectionText(updated) },
            edit: { try GeneralConfigEditor.replace(field: .docker(updated), in: $0) },
            settingAside: { $0.docker = nil },
            isRight: { [pinned = recipe.base.pinned] in $0.docker?.baseImage == pinned })
        outcome.entry = "docker: section"
        outcome.prepareArguments = ["image", "prepare", "--docker", "--target", imageName]
        outcome.imageName = imageName
        if !isOurs, let current { outcome.notes += Self.hint(image: current.image) }
        if current == nil {
            outcome.notes.append("The config has no docker: section yet; adding one starts Linux runners in it.")
        }
        if !recipe.labels.isEmpty {
            outcome.notes.append(
                "Docker runners take no labels of their own, so the recipe's are not used: "
                    + recipe.labels.joined(separator: ", "))
        }
        return outcome
    }

    /// How to have a section that runs one image changed after all: under the name it already has.
    private static func hint(image: String) -> [String] {
        let name = String(image.dropFirst("kinhin-".count))
        guard image.hasPrefix("kinhin-"), KinhinConfig.ContainerConfig.Pool.isValidName(name) else { return [] }
        return ["That section runs one image, \(image). To replace that image with this recipe, use --as \(name)."]
    }

    // MARK: - Checking an edit

    /// Runs `edit` in memory and keeps it only when the whole config is still valid, has the new entry, and is otherwise
    /// the same (compared with the entry set aside on both sides). A section written in a way the editors don't handle
    /// fails that, and `section` is then what to add by hand.
    private func finish(
        _ yaml: String, config before: KinhinConfig, host: HostFacts, exists: Bool, byHand: Bool = false,
        section: () -> String, edit: (String) throws -> String, settingAside: (inout KinhinConfig) -> Void,
        isRight: (KinhinConfig) -> Bool
    ) throws -> Outcome {
        let manual = Outcome(entry: "", change: .byHand(section()), prepareArguments: [])
        if byHand { return manual }
        let updated = try YAMLText.editing(yaml, edit)
        if updated == yaml { return Outcome(entry: "", change: .none, prepareArguments: []) }
        let after: KinhinConfig
        do {
            after = try ConfigLoader.parse(updated, host: host)
        } catch {
            throw RecipeError.notUsable(
                "with this recipe added, the config would not be valid, so nothing was written: "
                    + error.localizedDescription)
        }
        var (rest, previousRest) = (after, before)
        settingAside(&rest)
        settingAside(&previousRest)
        guard isRight(after), rest == previousRest else { return manual }
        var outcome = Outcome(entry: "", change: exists ? .replace : .add, updated: updated, prepareArguments: [])
        if Self.losesComments(yaml, updated) {
            outcome.notes.append("Comments inside the part of the config that is rewritten are lost.")
        }
        return outcome
    }

    private static func losesComments(_ before: String, _ after: String) -> Bool {
        func comments(_ yaml: String) -> [String] {
            yaml.components(separatedBy: "\n").filter {
                $0.trimmingCharacters(in: .whitespaces).hasPrefix("#") || $0.contains(" #")
            }
        }
        return comments(after).count < comments(before).count
    }
}
