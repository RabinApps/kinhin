import Foundation
import KinhinKit

/// `kinhin mobile init [DIR] [--framework NAME] [--ci SYSTEM] [--force] [--dry-run]`: scaffolds fastlane lanes and the CI
/// release pipeline (GitHub, Gitea, Forgejo, GitLab, Bitbucket, Azure Pipelines or Buildkite) into an iOS, Android, Flutter,
/// React Native or Expo project. Files that already exist are kept unless `--force` is given,
/// so running it again is safe.
enum MobileCommand {
    /// What the arguments ask for, before anything touches the disk.
    struct Request: Equatable {
        var framework: MobileFramework
        /// nil = the CI system the repository uses.
        var ci: CISystem? = nil
        var directory: String
        var force: Bool
        var dryRun: Bool
    }

    /// An argument problem, reported with exit code 2.
    struct UsageError: Error, Equatable {
        var message: String
    }

    /// `args` are the arguments after `mobile init`.
    static func run(_ args: [String]) {
        let request: Request
        do {
            request = try parse(args)
        } catch let error as UsageError {
            fail(error.message, exit: .usage)
        } catch {
            fail(error.localizedDescription, exit: .usage)
        }

        let directory = URL(fileURLWithPath: request.directory).standardizedFileURL
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDirectory), isDirectory.boolValue
        else {
            fail("no such directory: \(directory.path)", exit: .usage)
        }

        do {
            let report = try MobileScaffold.run(
                in: directory, framework: request.framework, ci: request.ci, force: request.force,
                dryRun: request.dryRun)
            let platforms = report.platforms.isEmpty ? "none" : report.platforms.joined(separator: " ")
            let ci = report.ci.map { " ci=\($0.rawValue)" } ?? ""
            print(
                "mobile init: framework=\(report.framework.rawValue) platforms=\(platforms)\(ci) dir=\(directory.path)")
            if request.dryRun { print("mobile init: dry run, nothing will be written") }
            report.lines.forEach { print($0) }
            if request.dryRun {
                print("mobile init: dry run complete. Nothing was written.")
            } else if let pipeline = report.pipelinePath {
                print("mobile init: done. Add the secrets listed in \(pipeline), then run")
                print("             'bundle install' and 'bundle exec fastlane lanes' from each platform folder.")
            } else {
                print("mobile init: done.")
            }
        } catch let error as MobileScaffoldError {
            fail(error.localizedDescription, exit: exitCode(for: error))
        } catch {
            fail(error.localizedDescription)
        }
    }

    /// Reads the arguments. The value after `--framework` is not a directory, so it is skipped when looking for DIR.
    static func parse(_ args: [String]) throws -> Request {
        let frameworkName = flag("--framework", in: args) ?? MobileFramework.auto.rawValue
        guard let framework = MobileFramework(rawValue: frameworkName) else {
            throw UsageError(
                message:
                    "unknown framework '\(frameworkName)' (auto, ios, android, native, flutter, react-native, expo, capacitor, kmp, maui)"
            )
        }
        var ci: CISystem?
        if let name = flag("--ci", in: args), name != "auto" {
            guard let parsed = CISystem(rawValue: name) else {
                throw UsageError(message: "unknown CI system '\(name)' (auto, \(CISystem.names))")
            }
            ci = parsed
        }
        return Request(
            framework: framework,
            ci: ci,
            directory: positionals(in: args).first ?? ".",
            force: hasFlag("--force", in: args),
            dryRun: hasFlag("--dry-run", in: args))
    }

    /// Arguments that are not flags or the value of `--framework` or `--ci`.
    static func positionals(in args: [String]) -> [String] {
        var result: [String] = []
        var index = 0
        while index < args.count {
            let arg = args[index]
            if arg == "--framework" || arg == "--ci" {
                index += 2
                continue
            }
            if !arg.hasPrefix("--") { result.append(arg) }
            index += 1
        }
        return result
    }

    /// A folder that is not a mobile project, or whose name a pipeline cannot hold, is a usage problem; anything else is a general failure.
    static func exitCode(for error: MobileScaffoldError) -> CLIExit {
        switch error {
        case .noProject, .noPlatformFolder, .unsupportedPath: return .usage
        case .unreadableGemfile, .cannotWrite: return .general
        }
    }
}
