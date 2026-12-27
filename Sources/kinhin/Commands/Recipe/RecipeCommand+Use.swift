import Foundation
import KinhinKit

// MARK: - kinhin recipe use

extension RecipeCommand {
    func use(_ args: [String]) async throws {
        let name = try name(in: args, for: "use")
        let version = try Self.version(in: args)
        let session = try session(args)
        let workspace = try await session.workspace(named: flag("--workspace", in: args))
        let download = try await session.client.download(name, version: version, in: workspace)
        history.record(download.version.version, of: name, workspace: workspace, server: session.server)

        let installer = RecipeInstaller(configURL: configURL, stateDirectory: stateDirectory, host: host)
        let plan = try installer.plan(download.recipe, as: flag("--as", in: args) ?? download.version.name)

        // The whole recipe, always, also with --yes: a log should say what was agreed to.
        for line in Self.heading(download.version) + RecipeText.full(download.recipe) { out(line) }
        out("")
        for line in Self.effects(of: plan) { out(line) }
        for text in plan.notes { note(text) }

        let builds = hasFlag("--build", in: args)
        if plan.writesSomething || builds {
            let question =
                plan.replacesSomething
                ? "Replace what is there, as listed above, and trust this recipe on this machine?"
                : "Trust this recipe on this machine?"
            guard try confirm(question, args: args, action: "written") else { return out("nothing was written") }
        }
        try installer.apply(plan)
        try await finish(plan, builds: builds)
    }

    private func finish(_ plan: RecipeInstallPlan, builds: Bool) async throws {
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
