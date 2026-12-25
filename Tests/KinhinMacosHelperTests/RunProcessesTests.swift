import Darwin
import Foundation
import XCTest

@testable import kinhin_macos_helper

/// Against real sandboxes made with `sandbox-exec`, and against a system that answers what a real one rarely does.
final class RunProcessesTests: XCTestCase {
    private var folder: URL!
    private var inside: URL { folder.appendingPathComponent("inside") }
    private var outside: URL { folder.appendingPathComponent("outside") }
    private var processes: [Process] = []
    private let sleeper = ["/bin/sh", "-c", "echo up; exec sleep 30"]

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    }

    override func tearDownWithError() throws {
        for process in processes where process.isRunning { kill(process.processIdentifier, SIGKILL) }
        processes = []
        try FileManager.default.removeItem(at: folder)
    }

    private func mark() throws {
        try Data().write(to: outside)
        try Data().write(to: inside)
    }

    private func looker(_ system: RunProcesses.System = .init(), limit: Duration = RunProcesses.limit) throws
        -> RunProcesses
    {
        try RunProcesses(readable: inside.path, unreadable: outside.path, system: system, limit: limit)
    }

    /// Starts `arguments` denied the reading of `denied`, and returns once they have printed their first line.
    private func spawn(denying denied: [URL], _ arguments: [String]) throws -> (Process, String) {
        let rules = try denied.map { url in
            let real = try XCTUnwrap(realpath(url.path, nil), url.path)
            defer { free(real) }
            return "(deny file-read-data (literal \"\(String(cString: real))\"))"
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sandbox-exec")
        process.arguments = ["-p", "(version 1)(allow default)\(rules.joined())"] + arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        processes.append(process)
        let line = String(decoding: pipe.fileHandleForReading.availableData, as: UTF8.self)
        return (process, line.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    func testAChildThatLeftTheRunIsFoundAndEnded() throws {
        try mark()
        let script = """
            $| = 1; if (my $c = fork) { print "$c\\n"; exit }
            POSIX::setsid(); close STDOUT; sleep 30
            """
        let (parent, line) = try spawn(denying: [outside], ["/usr/bin/perl", "-MPOSIX", "-e", script])
        parent.waitUntilExit()
        let child = try XCTUnwrap(pid_t(line), line)
        XCTAssertEqual(try looker().look(), .init(processes: [child]))
        XCTAssertEqual(kill(child, 0), 0, "a look changes nothing")
        XCTAssertEqual(try looker().end(), .init(processes: [child]))
        for _ in 0..<100 where kill(child, 0) == 0 { usleep(20_000) }
        XCTAssertNotEqual(kill(child, 0), 0, "the child survived")
    }

    func testARunThatKeepsForkingIsEnded() throws {
        try mark()
        let script =
            "$| = 1; print \"up\\n\"; close STDOUT; for (1..20000) { exit if fork; select(undef, undef, undef, 0.001) }"
        let (first, _) = try spawn(denying: [outside], ["/usr/bin/perl", "-e", script])
        first.waitUntilExit()
        let ended = try looker().end()
        XCTAssertTrue(ended.isComplete)
        XCTAssertFalse(ended.processes.isEmpty)
        usleep(200_000)
        XCTAssertEqual(try looker().look(), .init())
    }

    func testOtherProcessesAreLeftAlone() throws {
        try Data().write(to: outside)
        let (older, _) = try spawn(denying: [outside], sleeper)
        usleep(100_000)
        try Data().write(to: inside)
        let (plain, _) = try spawn(denying: [], sleeper)
        let (other, _) = try spawn(denying: [inside, outside], sleeper)
        XCTAssertEqual(try looker().end(), .init())
        for process in [older, plain, other] { XCTAssertTrue(process.isRunning) }
    }

    func testEveryFileHasToBeThere() throws {
        try Data().write(to: inside)
        XCTAssertThrowsError(try looker()) { XCTAssertEqual(($0 as? Rpc.Refusal)?.code, "noSuchFile") }
        XCTAssertThrowsError(try RunProcesses(readable: "inside", unreadable: inside.path))
    }

    /// The system says "denied" about a file that is gone, for every process, and those must not be taken for the run's.
    func testNothingIsEndedOnceTheFileIsGone() throws {
        try mark()
        let gone = try looker()
        let (plain, _) = try spawn(denying: [], sleeper)
        try FileManager.default.removeItem(at: outside)
        XCTAssertFalse(gone.look().processes.contains(plain.processIdentifier))
        var system = RunProcesses.System()
        system.processes = { _ in [plain.processIdentifier] }
        try mark()
        let limited = try looker(system, limit: .milliseconds(200))
        try FileManager.default.removeItem(at: outside)
        XCTAssertEqual(limited.end(), .init(isComplete: false))
        XCTAssertTrue(plain.isRunning)
    }

    // MARK: - A system that is hard to have

    private final class Signals {
        var sent: [[Int32]] = []
    }

    /// Process 7 belongs to the run, unless `answers` says something else in turn.
    private func system(_ signals: Signals, answers: [Int32] = [], error: Int32 = 0) -> RunProcesses.System {
        final class Turn { var answers: [Int32] = [] }
        let turn = Turn()
        turn.answers = answers
        return RunProcesses.System(
            mayRead: { [outside] pid, path in
                if pid == getpid() { return 1 }
                if !turn.answers.isEmpty { return turn.answers.removeFirst() }
                return path.hasSuffix(outside.lastPathComponent) ? 0 : 1
            },
            signal: { pid, signal in
                signals.sent.append([pid, signal])
                return signal == SIGKILL ? error : 0
            },
            processes: { _ in [7] })
    }

    func testAProcessThatWasStillEnteringItsSandboxGoesOn() throws {
        try mark()
        let signals = Signals()
        // Of the run at first. Standing still, it may read neither, and that stays so.
        let answers: [Int32] = [0, 1] + Array(repeating: 0, count: 200)
        XCTAssertEqual(try looker(system(signals, answers: answers)).end(), .init())
        XCTAssertEqual(signals.sent, [[7, SIGSTOP], [7, SIGCONT]])
    }

    func testAProcessThatCannotBeExaminedMakesItIncomplete() throws {
        try mark()
        for answers: [Int32] in [
            Array(repeating: -1, count: 200), Array(repeating: [0, -1], count: 100).flatMap { $0 },
        ] {
            let signals = Signals()
            XCTAssertEqual(try looker(system(signals, answers: answers)).end(), .init(isComplete: false))
            XCTAssertEqual(try looker(system(signals, answers: answers)).look(), .init(isComplete: false))
            XCTAssertEqual(signals.sent, [])
        }
    }

    func testAProcessThatCannotBeEndedMakesItIncomplete() throws {
        try mark()
        XCTAssertEqual(try looker(system(Signals(), error: EPERM)).end(), .init(processes: [7], isComplete: false))
        // It ended by itself.
        XCTAssertEqual(try looker(system(Signals(), error: ESRCH)).end(), .init(processes: [7]))
    }

    func testWithoutTimeOrAListItIsIncomplete() throws {
        try mark()
        XCTAssertEqual(try looker(system(Signals()), limit: .zero).end(), .init(isComplete: false))
        var blind = system(Signals())
        blind.processes = { _ in nil }
        XCTAssertEqual(try looker(blind).end(), .init(isComplete: false))
        XCTAssertEqual(try looker(blind).look(), .init(isComplete: false))
    }
}
