import Foundation
import KinhinKit

// `kinhin recipe`: image recipes kept in Kinhin Pro. Hidden while the service isn't live: it works, but no help overview
// lists it and no public document mentions it. In a file of its own because `CommandCatalog.swift` is over the length
// limit, and because `scripts/skills-lint.sh` reads the public command names out of that one.

extension CommandCatalog {
    private static let serverFlag = FlagSpec.value(
        "--server", "URL", "Another Kinhin Pro server (default: \(ProServer.defaultAddress))")
    private static let workspaceFlag = FlagSpec.value(
        "--workspace", "ID", "Which workspace; needed only when you belong to more than one")
    private static let relayFlag = FlagSpec.value(
        "--relay", "URL", "The Relay that signs people in to that server (default: \(ProSignIn.defaultRelay))")
    private static let recipePlaceFlags = [workspaceFlag, serverFlag]

    static let recipe = CommandSpec(
        name: "recipe",
        command: .recipe,
        group: .images,
        summary: "Share image recipes between your machines (experimental)",
        subcommands: [
            CommandSpec(
                name: "save",
                command: .recipe,
                summary: "Save what an image is made from (experimental)",
                positionals: "NAME",
                flags: [
                    .value("--image", "NAME", "The images: entry to save (default: the main Tart image)"),
                    .bool("--container", "Save the Apple container image"),
                    .value("--pool", "NAME", "With --container: which container pool's image"),
                    .bool("--docker", "Save the Docker image"),
                    .value("--guest", "macos|linux", "What a Tart base runs, when its name doesn't tell"),
                    .bool("--with-image", "Also upload the finished image (container and Docker only)"),
                    .bool("--allow-secrets", "Save even when the recipe or the image seems to hold secrets"),
                    .bool("--force", "Save over a newer version somebody else saved"),
                ] + recipePlaceFlags + [jsonFlag],
                details: [
                    "Saves the base image and its digest, the toolchains, the labels and the text of the setup script. "
                        + "Without --with-image no image is uploaded.",
                    "With --with-image it first searches every layer of the local image. One with Apple software, such "
                        + "as an iOS SDK or Xcode, is always refused.",
                    "Everybody in the workspace can read a recipe, so one that seems to hold a secret is refused.",
                ]),
            CommandSpec(
                name: "list",
                aliases: ["ls"],
                command: .recipe,
                summary: "List the recipes in a workspace (experimental)",
                flags: recipePlaceFlags + [jsonFlag]),
            CommandSpec(
                name: "show",
                command: .recipe,
                summary: "Print a recipe with its whole setup script (experimental)",
                positionals: "NAME",
                flags: [
                    .value("--version", "N", "A version other than the latest"),
                    .bool("--versions", "List the versions that are kept instead"),
                ] + recipePlaceFlags + [jsonFlag]),
            CommandSpec(
                name: "use",
                command: .recipe,
                summary: "Set up a recipe's image on this machine (experimental)",
                positionals: "NAME",
                flags: [
                    .value("--version", "N", "A version other than the latest"),
                    .value("--as", "LOCAL", "The image's name on this machine (default: the recipe's)"),
                    .bool("--yes", "Don't ask; the recipe is still printed"),
                    .bool("--build", "Build the image right away"),
                    .bool("--download", "Download the finished image instead of building it"),
                ] + recipePlaceFlags,
                details: [
                    "Prints the recipe and asks before it writes anything: its script runs with administrator rights "
                        + "in the image. Without a terminal it needs --yes (exit 2).",
                    "Then it stores the script and adds the image to the config.",
                ]),
            CommandSpec(
                name: "delete",
                aliases: ["rm"],
                command: .recipe,
                summary: "Delete a recipe or its finished image (experimental)",
                positionals: "NAME",
                flags: [
                    .bool("--image", "Delete only the finished image; the recipe stays"),
                    .value("--version", "N", "With --image: the image of a version other than the latest"),
                    .bool("--yes", "Don't ask"),
                ] + recipePlaceFlags,
                details: ["Images already built from it stay. Without a terminal it needs --yes (exit 2)."]),
            CommandSpec(
                name: "login",
                command: .recipe,
                summary: "Sign in to Kinhin Pro with your browser (experimental)",
                flags: [tokenStdinFlag, serverFlag, relayFlag],
                details: [
                    "Prints a link and a code. Approve it in a browser on any device; this also works over SSH. The "
                        + "sign-in lasts 7 days and is stored for that server only.",
                    "With --token-stdin it stores a token you already have, such as a machine's, after checking it.",
                    "A token in \(RecipeSession.tokenVariable) is used instead of a stored one, and is only ever sent "
                        + "to \(ProServer.defaultAddress) or to a server on this machine.",
                ]),
            CommandSpec(
                name: "logout",
                command: .recipe,
                summary: "Sign out of Kinhin Pro (experimental)",
                flags: [serverFlag, relayFlag]),
        ],
        hidden: true,
        details: ["Experimental: the service isn't open yet, and these commands may change."],
        requiresSubcommand: true)
}
