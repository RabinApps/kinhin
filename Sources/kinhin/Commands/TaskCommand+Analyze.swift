import Foundation
import KinhinKit

/// `kinhin task analyze PATH` and `kinhin task check NAME|PATH`: build a task from a file or folder, and run it once
/// to prove the runner has the tools it needs.
extension TaskCommand {
    // MARK: - analyze

    /// Prints the suggested `tasks:` entry on stdout (so it pipes), and the tools it found and its warnings on
    /// stderr. Writes nothing.
    static func analyze(_ rest: [String], analyzer: TaskAnalyzer = .live()) async throws {
        guard let path = operands(rest).first else {
            fail("task analyze needs a FILE or FOLDER", exit: .usage)
        }
        let source: TaskSource
        let analysis: TaskAnalysis
        do {
            source = try TaskSource.inspect(URL(fileURLWithPath: path))
            analysis = try await analyzer.analyze(source)
        } catch {
            fail(error)
        }
        if hasFlag("--json", in: rest) {
            try emitJSON(analysis)
            return
        }
        print(analysis.yaml(), terminator: "")
        if !analysis.languages.isEmpty {
            printError("language: \(analysis.languages.joined(separator: ", "))")
        }
        for tool in analysis.tools {
            printError("tool: \(tool.command)\(tool.spec.map { " (\($0))" } ?? "") — \(tool.source)")
        }
        for warning in analysis.warnings { printError("warning: \(warning)") }
        printError(
            "review the entry, then add it: kinhin task add … or paste it under tasks: in config.yaml"
                + " (checked with `kinhin task check \(source.suggestedName)`)")
    }

    // MARK: - check

    /// Runs a saved task, or a task built from a path, once on its runner with a probe in front of its script.
    static func check(
        _ rest: [String], analyzer: TaskAnalyzer = .live(), checks: TaskCheck = .live(), configURL: URL = Paths.config
    ) async throws {
        guard let argument = operands(rest).first else {
            fail("task check needs a task NAME or a FILE or FOLDER", exit: .usage)
        }
        let timeout: TimeInterval
        do {
            timeout = try flag("--timeout", in: rest).map { try TaskDuration.parse($0) } ?? TaskCheck.defaultTimeout
        } catch {
            fail("\(error.localizedDescription)", exit: .usage)
        }
        let task: TaskDefinition
        let commands: [String]
        do {
            if FileManager.default.fileExists(atPath: argument) {
                let analysis = try await analyzer.analyze(TaskSource.inspect(URL(fileURLWithPath: argument)))
                task = try analysis.definition()
                commands = analysis.tools.map(\.command)
                printError("analyzed \(analysis.source): \(analysis.languages.joined(separator: ", "))")
                for warning in analysis.warnings { printError("warning: \(warning)") }
            } else {
                let tasks = try ConfigLoader.load(from: configURL).tasks
                guard let saved = tasks.first(where: { $0.name == argument }) else {
                    fail(TaskError.unknownTask(argument))
                }
                task = saved
                commands = TaskAnalyzer.toolCommands(in: saved.run)
            }
        } catch {
            fail(error)
        }
        guard task.runMode != .unavailable else {
            fail(
                TaskError.checkUnavailable(
                    "it asks for runtime docker, and tasks do not run in Docker. Use tart, container or sandboxed"))
        }
        let report = await checks.run(task, commands: commands, timeout: timeout)
        if hasFlag("--json", in: rest) {
            try emitJSON(report, dates: .iso8601)
        } else {
            print("check: \(task.name)")
            print(
                table(
                    ["TOOL", "STATE", "VERSION"],
                    report.tools.map { tool in
                        [tool.command, tool.state.rawValue, tool.version ?? "-"]
                    }))
            print("run \(report.runID): \(report.runStatus.rawValue)")
            if !report.succeeded, !report.logTail.isEmpty {
                printError("last lines of the run:")
                printError(report.logTail)
            }
            print(report.summary)
        }
        if report.exitCode != 0 { exit(report.exitCode) }
    }
}
