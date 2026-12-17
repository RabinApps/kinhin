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
        do {
            if FileManager.default.fileExists(atPath: argument) {
                let analysis = try await analyzer.analyze(TaskSource.inspect(URL(fileURLWithPath: argument)))
                task = try analysis.definition()
                printError("analyzed \(analysis.source): \(analysis.languages.joined(separator: ", "))")
                for warning in analysis.warnings { printError("warning: \(warning)") }
            } else {
                let tasks = try ConfigLoader.load(from: configURL).tasks
                guard let saved = tasks.first(where: { $0.name == argument }) else {
                    fail(TaskError.unknownTask(argument))
                }
                task = saved
            }
        } catch {
            fail(error)
        }
        guard task.runMode != .unavailable else {
            switch task.runtime {
            case .sandboxed: fail(TaskError.sandbox(.usersNeedMac))
            case .docker: fail(TaskError.checkUnavailable(.dockerRuntime))
            case nil, .tart, .container:
                fail(TaskError.isolationUnavailable(task.isolation, isMacOSHost: HostOS.current == .macOS))
            }
        }
        let report = await checks.run(task, timeout: timeout)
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
