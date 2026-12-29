import Foundation
import KinhinKit

// MARK: - kinhin recipe use

extension RecipeCommand {
    func use(_ args: [String]) async throws {
        let name = try name(in: args, for: "use")
        let version = try Self.version(in: args)
        let builds = hasFlag("--build", in: args)
        let downloads = hasFlag("--download", in: args)
        if builds, downloads {
            throw CLIError("--build and --download are two ways to get the image; use one of them", exit: .usage)
        }
        let session = try session(args)
        let workspace = try await session.workspace(named: flag("--workspace", in: args))
        let download = try await session.client.download(name, version: version, in: workspace)
        history.record(download.version.version, of: name, workspace: workspace, server: session.server)

        let installer = RecipeInstaller(configURL: configURL, stateDirectory: stateDirectory, host: host)
        let plan = try installer.plan(download.recipe, as: flag("--as", in: args) ?? download.version.name)

        let image =
            downloads
            ? try await downloadPlan(download, install: plan, session: session, workspace: workspace) : nil

        // The whole recipe, always, also with --yes: a log should say what was agreed to.
        for line in Self.heading(download.version) + RecipeText.full(download.recipe) { out(line) }
        out("")
        for line in Self.effects(of: plan) { out(line) }
        if let image { out(Self.effect(of: image)) }
        for text in plan.notes { note(text) }
        let getsImage = image.map { $0.change != .none } ?? false
        if getsImage {
            note(
                "the finished image was built on another machine, and kinhin can't show what is in it. Download it only "
                    + "if you trust everybody who can save to this workspace")
        }

        if plan.writesSomething || builds || getsImage {
            let question =
                plan.replacesSomething || image?.change == .replace
                ? "Replace what is there, as listed above, and trust this recipe on this machine?"
                : "Trust this recipe on this machine?"
            guard try confirm(question, args: args, action: "written") else { return out("nothing was written") }
        }
        // Before the config names it: a running fleet starts using a new entry at once.
        if let image { try await downloadImage(image, session: session, workspace: workspace, args: args) }
        try installer.apply(plan)
        if let image {
            return out("the image \(image.localName) is ready" + (plan.writesSomething ? " and in the config" : ""))
        }
        try await finish(plan, builds: builds, downloads: downloads)
    }

    private func finish(_ plan: RecipeInstallPlan, builds: Bool, downloads: Bool) async throws {
        if plan.writesSomething { out("done") }
        let command = "kinhin " + plan.prepareArguments.joined(separator: " ")
        if case .byHand(let text) = plan.config {
            out("kinhin can't add this image to \(plan.configURL.path) without changing something else in it.")
            out(
                "Put this there yourself, in place of the \(plan.entry.replacingOccurrences(of: ":", with: "")) you have:"
            )
            out("")
            out(text)
            out("")
            if builds { note("nothing was built, because the config doesn't have the image yet") }
            if downloads {
                note("nothing was downloaded, because the config doesn't have the image yet")
                return out("then run the same command again")
            }
            return out("then build the image with: \(command)")
        }
        guard builds else { return out("build the image with: \(command)") }
        out("building: \(command)")
        try await build(plan.prepareArguments)
    }

    /// What carrying out `plan` does, one line per file.
    static func effects(of plan: RecipeInstallPlan) -> [String] {
        var lines = ["On this machine:"]
        if let url = plan.scriptURL {
            switch plan.script {
            case .none: break
            case .add: lines.append("  adds      \(url.path)")
            case .replace: lines.append("  REPLACES  \(url.path), which holds another script")
            case .unchanged: lines.append("  keeps     \(url.path), which holds this script")
            }
        }
        switch plan.config {
        case .add: lines.append("  adds      the \(plan.entry) to \(plan.configURL.path)")
        case .replace: lines.append("  REPLACES  the \(plan.entry) in \(plan.configURL.path)")
        case .none: lines.append("  keeps     the \(plan.entry) in \(plan.configURL.path), which says the same")
        case .byHand: lines.append("  leaves    \(plan.configURL.path) alone; you get the text to add")
        }
        return lines
    }
}
