import Foundation
import KinhinKit

/// Localized text for the New task sheet's analysis: where each tool came from and the warnings before adding it.
enum TaskAnalysisText {
    static func source(_ source: TaskAnalysis.Tool.Source) -> String {
        switch source {
        case .detected:
            return String(
                localized: "detected", bundle: .l10n,
                comment: "Task tool source: the analyzer found the tool in the folder")
        case .script(let command):
            return String(
                localized: "the script calls \(command)", bundle: .l10n,
                comment: "Task tool source: %@ is the command the script calls")
        case .legacy(let text):
            return text
        }
    }

    static func warning(_ warning: TaskAnalysis.Warning) -> String {
        switch warning {
        case .noCommandInFolder:
            return String(
                localized: "No build or test command was found in the folder; edit run before adding the task.",
                bundle: .l10n,
                comment: "Task analysis warning: no command was detected in the folder. Keep run verbatim.")
        case .unmatchedTools(let names):
            let list = names.formatted(.list(type: .and))
            return String(
                localized: "Not in the catalog, so no task can install them: \(list)", bundle: .l10n,
                comment: "Task analysis warning: %@ is a list of tool names the catalog cannot install")
        case .noRemoteFolder:
            return String(
                localized:
                    "A runner VM cannot see a folder on this Mac, so this task runs here with no isolation. Give the folder a git remote to run it in a VM.",
                bundle: .l10n,
                comment:
                    "Task analysis warning: the folder has no git remote, so the task runs on this Mac. Keep VM, Mac and git verbatim."
            )
        case .noLanguageOrToolInFile:
            return String(
                localized: "No language or tool was detected in the file; edit run before adding the task.",
                bundle: .l10n,
                comment: "Task analysis warning: no tool was detected in the file. Keep run verbatim.")
        case .configUnreadable:
            return String(
                localized:
                    "kinhin could not read config.yaml, so it does not know what the image bakes. The check shows which tools are missing.",
                bundle: .l10n,
                comment: "Task analysis warning: config.yaml could not be read. Keep kinhin and config.yaml verbatim.")
        case .needsFullXcode(let image):
            return String(
                localized:
                    "This needs full Xcode: prepare the image from a base that includes it, such as \(image).",
                bundle: .l10n,
                comment: "Task analysis warning: %@ is a suggested image name. Keep Xcode verbatim.")
        case .environmentVariables(let names):
            let list = names.joined(separator: ", ")
            return String(
                localized:
                    "The run references environment variables (\(list)). A runner VM does not inherit this Mac's environment: put non-sensitive values in env: and secrets in secrets:, read as $KINHIN_SECRETS_DIR/NAME or, with env: true, as $NAME.",
                bundle: .l10n,
                comment:
                    "Task analysis warning: %@ is a list of variable names. Keep VM, Mac, env:, secrets:, env: true, $KINHIN_SECRETS_DIR/NAME and $NAME verbatim."
            )
        case .fullXcodeNeeded(let image, let pinnedVersion):
            if let version = pinnedVersion {
                return String(
                    localized:
                        "Full Xcode is needed (pins Xcode \(version)) and cannot be installed as a toolchain: set base_image: (or `image prepare --source`) to an image that includes it, such as \(image)",
                    bundle: .l10n,
                    comment:
                        "Task analysis warning: %@ is the pinned Xcode version; the last %@ is the suggested image. Keep Xcode, base_image:, `image prepare --source` and backticks verbatim."
                )
            }
            return String(
                localized:
                    "Full Xcode is needed and cannot be installed as a toolchain: set base_image: (or `image prepare --source`) to an image that includes it, such as \(image)",
                bundle: .l10n,
                comment:
                    "Task analysis warning: %@ is the suggested image. Keep Xcode, base_image:, `image prepare --source` and backticks verbatim."
            )
        case .legacy(let text):
            return text
        }
    }
}
