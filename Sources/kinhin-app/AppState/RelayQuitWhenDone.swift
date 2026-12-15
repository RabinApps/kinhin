import AppKit
import KinhinKit

/// Quit When It's Done (design: Relay · quit alert, Relay · quitting when done). Quitting while a Kinhin Relay job
/// runs on the in-process fleet asks first: quit now (the job fails and Relay runs it elsewhere), quit once the job
/// ends, or cancel. Waiting, the fleet takes no new Relay job and hands back those still waiting; the menu says so and
/// offers to stop waiting or quit now.
@MainActor
final class RelayQuitWhenDone {
    enum Choice: Equatable { case whenDone, now, cancel }

    private(set) var isWaiting = false
    /// The next quit skips the question (Quit Now from the menu, or the wait ended).
    private(set) var skipsQuestion = false
    /// Called when `isWaiting` changes, to redraw the menu.
    var onChange: () -> Void = {}

    private let jobRunning: () async -> Bool
    private let setDraining: (Bool) async -> Void
    private let quit: () -> Void
    private let pollInterval: Duration
    private var task: Task<Void, Never>?

    init(
        jobRunning: @escaping () async -> Bool, setDraining: @escaping (Bool) async -> Void,
        quit: @escaping () -> Void = { NSApp.terminate(nil) }, pollInterval: Duration = .seconds(5)
    ) {
        self.jobRunning = jobRunning
        self.setDraining = setDraining
        self.quit = quit
        self.pollInterval = pollInterval
    }

    /// Whether quitting now should ask first.
    func shouldAsk() async -> Bool {
        guard !skipsQuestion else { return false }
        return await jobRunning()
    }

    /// Stops taking Relay jobs and quits once none runs.
    func start() {
        guard !isWaiting else { return }
        isWaiting = true
        onChange()
        Log.info("app", "quitting once the running Relay job ends")
        task = Task { [weak self] in
            guard let self else { return }
            await setDraining(true)
            while !Task.isCancelled {
                if await !jobRunning() {
                    finishWaiting()
                    return
                }
                try? await Task.sleep(for: pollInterval)  // cancelled: the loop ends
            }
        }
    }

    /// Don't Quit When It's Done: takes Relay jobs again.
    func cancel() {
        guard isWaiting else { return }
        task?.cancel()
        task = nil
        isWaiting = false
        onChange()
        Log.info("app", "no longer quitting when the Relay job ends")
        Task { await setDraining(false) }
    }

    /// Quit Now while waiting.
    func quitNow() {
        task?.cancel()
        task = nil
        skipsQuestion = true
        quit()
    }

    private func finishWaiting() {
        task = nil
        isWaiting = false
        skipsQuestion = true
        onChange()
        quit()
    }

    /// The question (design: Relay · quit alert).
    static func ask() -> Choice {
        let alert = NSAlert()
        alert.messageText = String(
            localized: "A relay job is running on this Mac", bundle: .l10n, comment: "Quit alert title")
        alert.informativeText = String(
            localized:
                "If you quit now, the job fails and the relay runs it again on another machine. Quit When It's Done takes no new relay jobs and quits once this one ends.",
            bundle: .l10n, comment: "Quit alert body")
        alert.addButton(
            withTitle: String(localized: "Quit When It's Done", bundle: .l10n, comment: "Quit alert default button"))
        let now = alert.addButton(
            withTitle: String(localized: "Quit Now", bundle: .l10n, comment: "Quit alert button that quits at once"))
        now.hasDestructiveAction = true
        alert.addButton(withTitle: String(localized: "Cancel", bundle: .l10n, comment: "Quit alert cancel button"))
        switch alert.runModal() {
        case .alertFirstButtonReturn: return .whenDone
        case .alertSecondButtonReturn: return .now
        default: return .cancel
        }
    }
}

/// The crash report offer (design: Relay · crash report offer).
@MainActor
enum RelayCrashReportOffer {
    /// Offers to send the report when a Relay account (with its token) exists; sends it on yes.
    static func offer(reason: String?, service: RelayService = .live()) {
        guard let account = (try? service.accounts())?.first,  // an unreadable config: no account to send through
            let token = try? service.token(account)  // no token: the account can't send
        else { return }
        let alert = NSAlert()
        alert.messageText = String(
            localized: "kinhin quit unexpectedly last time", bundle: .l10n, comment: "Crash report offer title")
        alert.informativeText = String(
            localized:
                "Send a crash report to your relay so the problem can be fixed? It has the error and the last lines of kinhin's log, with tokens removed.",
            bundle: .l10n, comment: "Crash report offer body")
        alert.addButton(
            withTitle: String(localized: "Send Report", bundle: .l10n, comment: "Crash report offer button"))
        alert.addButton(
            withTitle: String(
                localized: "Don't Send", bundle: .l10n, comment: "Crash report offer button that declines"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let message = RelayCrashReport.message(reason: reason, logTail: RelayCrashReport.logTail())
        Task {
            do {
                try await RelayMachineService(account: account, token: token).sendFeedback(message, category: "bug")
                Log.info("app", "sent the crash report to Kinhin Relay")
            } catch {
                Log.warn("app", "couldn't send the crash report to Kinhin Relay: \(error.localizedDescription)")
            }
        }
    }
}
