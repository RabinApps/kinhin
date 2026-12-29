import Foundation

/// What using a downloaded recipe on this machine would do, worked out before anything is written so it can be read and
/// refused. `RecipeInstaller` makes and carries out one.
public struct RecipeInstallPlan: Sendable, Equatable {
    public enum ConfigChange: Sendable, Equatable {
        /// The config gets a new entry.
        case add
        /// An entry of this name exists, and is changed.
        case replace
        /// The config already says exactly this.
        case none
        /// The config can't be edited without touching something else; the text to add by hand.
        case byHand(String)
    }

    public enum ScriptChange: Sendable, Equatable {
        /// The recipe has no script.
        case none
        case add
        /// A file with other content is there, and is replaced.
        case replace
        /// The same script is there already.
        case unchanged
    }

    public let recipe: Recipe
    /// The name the image gets here.
    public let localName: String
    /// Where in the config it goes, for a message: `images: entry 'xcode'`.
    public let entry: String
    public let configURL: URL
    public let config: ConfigChange
    public let scriptURL: URL?
    public let script: ScriptChange
    /// What the person deciding should know.
    public let notes: [String]
    /// The arguments of the `kinhin` command that builds the image.
    public let prepareArguments: [String]
    /// The name of the container image the config runs; nil for a Tart image.
    public let imageName: String?

    /// The config's text when the plan was made, and the text to write (nil to leave it alone).
    let originalConfig: String
    let updatedConfig: String?

    /// Whether carrying it out replaces something that is there.
    public var replacesSomething: Bool { config == .replace || script == .replace }
    /// Whether carrying it out writes anything.
    public var writesSomething: Bool { updatedConfig != nil || script == .add || script == .replace }
}
