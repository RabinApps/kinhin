import Foundation
import KinhinKit
@preconcurrency import UserNotifications

/// Something worth interrupting the user for.
struct FleetAlert: Equatable {
    let title: String
    let body: String
}

protocol FleetAlertPosting {
    func post(_ alert: FleetAlert)
}

/// Turns fleet poll results into notifications, once per change: a CI Mac nobody
/// is watching should still tell its owner that a token was rejected, the disk
/// is full or the daemon stopped answering, without anyone opening the app.
@MainActor
final class FleetAlerts {
    private let poster: any FleetAlertPosting
    private var lastError: String?
    private var wasReachable = false
    /// Ids of the healing fixes already known to have succeeded. Nil until the
    /// first snapshot that reports healing, whose successes are history, not
    /// news (no burst on launch).
    private var knownHealingSuccesses: Set<String>?
    /// Ids of the Relay jobs already known to have failed, per account. Nil until the first snapshot, whose
    /// failures are history (no burst on launch).
    private var knownRelayFailures: [String: Set<Int>]?
    private let defaults: UserDefaults

    init(poster: any FleetAlertPosting = UserNotificationPoster(), defaults: UserDefaults = .standard) {
        self.poster = poster
        self.defaults = defaults
    }

    /// Call after every poll. `status` is nil when the fleet could not be read;
    /// `unreachableReason` says why (nil while setup is unfinished or polls work).
    func observe(status: FleetStatus?, unreachableReason: String?) {
        if let status {
            wasReachable = true
            let error = status.lastError
            if let error, error != lastError {
                poster.post(
                    FleetAlert(
                        title: String(
                            localized: "kinhin needs attention", bundle: .l10n,
                            comment: "Notification title when the fleet reports an error"), body: error))
            }
            lastError = error
            if let healing = status.healing { observe(healing) }
            if let relay = status.relay { observe(relay) }
        } else if let unreachableReason {
            // Only the reachable → unreachable edge: polls repeat every few seconds.
            if wasReachable {
                poster.post(
                    FleetAlert(
                        title: String(
                            localized: "kinhin fleet not responding", bundle: .l10n,
                            comment: "Notification title when the fleet stops answering"), body: unreachableReason))
            }
            wasReachable = false
        }
    }

    /// One notification per Relay job that newly failed here, unless turned off in Settings.
    private func observe(_ relay: [RelayAccountStatus]) {
        var seen: [String: Set<Int>] = [:]
        for account in relay {
            let failed = account.failedJobs ?? []
            seen[account.account] = Set(failed.map(\.jobID))
            guard let known = knownRelayFailures, AppPreferences.notifyRelayFailures(in: defaults) else { continue }
            for job in failed where !(known[account.account]?.contains(job.jobID) ?? false) {
                poster.post(
                    FleetAlert(
                        title: String(
                            localized: "A relay job failed on this Mac", bundle: .l10n,
                            comment: "Notification title when a Kinhin Relay job that ran here failed"),
                        body: job.message.isEmpty
                            ? String(
                                localized: "Job \(job.jobID) failed.", bundle: .l10n,
                                comment: "Notification body; the number is the GitHub job id")
                            : job.message))
            }
        }
        knownRelayFailures = seen
    }

    /// One notification per fix that newly succeeded. The ids kept are only
    /// the ones still in the journal: the journal is bounded, and an id that
    /// left it never comes back.
    private func observe(_ healing: HealingSnapshot) {
        let succeeded = healing.events.filter { $0.outcome == .succeeded }
        if let known = knownHealingSuccesses {
            // Oldest first, so a burst reads in the order the fixes ran.
            for event in succeeded.reversed() where !known.contains(event.id) {
                poster.post(
                    FleetAlert(
                        title: String(
                            localized: "kinhin fixed a problem", bundle: .l10n,
                            comment: "Notification title when the healing agent's fix worked; kinhin stays verbatim"),
                        body: event.detail))
            }
        }
        knownHealingSuccesses = Set(succeeded.map(\.id))
    }
}

/// Posts through UserNotifications. Does nothing outside a real `.app` bundle
/// (debug binaries, tests), where the framework would raise.
final class UserNotificationPoster: FleetAlertPosting {
    func post(_ alert: FleetAlert) {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, error in
            if let error { Log.warn("app", "notification permission failed: \(error.localizedDescription)") }
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = alert.title
            content.body = alert.body
            let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
            center.add(request) { error in
                if let error { Log.warn("app", "could not post notification: \(error.localizedDescription)") }
            }
        }
    }
}

/// Keeps the Mac from idle-sleeping while the fleet is running: a sleeping Mac
/// drops its runners mid-job. The display may still sleep.
@MainActor
final class SleepPreventer {
    private var activity: NSObjectProtocol?
    private let begin: (String) -> NSObjectProtocol
    private let end: (NSObjectProtocol) -> Void

    init(
        begin: @escaping (String) -> NSObjectProtocol = {
            ProcessInfo.processInfo.beginActivity(
                options: [.idleSystemSleepDisabled, .suddenTerminationDisabled], reason: $0)
        },
        end: @escaping (NSObjectProtocol) -> Void = { ProcessInfo.processInfo.endActivity($0) }
    ) {
        self.begin = begin
        self.end = end
    }

    var isHolding: Bool { activity != nil }

    func update(fleetRunning: Bool, paused: Bool) {
        let shouldHold = fleetRunning && !paused
        if shouldHold, activity == nil {
            activity = begin(
                String(
                    localized: "kinhin is serving CI jobs", bundle: .l10n,
                    comment: "Reason shown by macOS for keeping the Mac awake while CI jobs run"))
        } else if !shouldHold, let held = activity {
            end(held)
            activity = nil
        }
    }
}
