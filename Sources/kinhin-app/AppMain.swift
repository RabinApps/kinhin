import AppKit
import KinhinKit

// Menu bar app entry point. Uses AppKit directly so the bare SPM executable
// works without an app bundle; the Release DMG wraps it with an Info.plist.
// Declared with @main (not main.swift) so the target is importable from
// unit tests (Tests/KinhinAppTests).
//
// IMPORTANT: this main must stay *synchronous*. Entering app.run() from async
// top-level code parks the program's main task on the main actor forever, and
// every Task {} in the app (which inherits that actor) starves behind it —
// the setup checklist silently never computes, updates never check, etc.
// `MainActor.assumeIsolated` keeps that guarantee: the main() method is not
// async, so nothing parks the main task before app.run() takes the thread.

/// Crash visibility: if the app dies from an uncaught exception, the user
/// must see why — never a silent bounce-and-vanish. Runs on the main actor
/// (AppKit UI); callers hop there explicitly.
@MainActor
func kinhinPresentCrashAlert(reason: String) {
    let alert = NSAlert()
    alert.alertStyle = .critical
    alert.messageText = String(localized: "kinhin hit a problem", bundle: .l10n, comment: "Title of the crash alert")
    alert.informativeText =
        String(
            localized: "kinhin crashed unexpectedly:\n\n\(reason)\n\nLogs: ~/Library/Application Support/Kinhin/logs/",
            bundle: .l10n, comment: "Body of the crash alert; %@ is the exception reason; the logs path stays verbatim")
    alert.addButton(withTitle: String(localized: "OK", bundle: .l10n, comment: "Dismiss button of the crash alert"))
    alert.runModal()
}

@main
struct kinhinApp {
    static func main() {
        if CommandLine.arguments.contains("--keychain-verify") {
            runKeychainVerify()
            return
        }
        NSSetUncaughtExceptionHandler { exception in
            MainActor.assumeIsolated {
                kinhinPresentCrashAlert(reason: exception.reason ?? exception.name.rawValue)
            }
        }

        MainActor.assumeIsolated {
            let app = NSApplication.shared
            let delegate = AppDelegate()
            app.delegate = delegate
            app.setActivationPolicy(.accessory)
            Log.info("main", "entering app run loop")
            app.run()
        }
    }
}

/// Headless Keychain verification helper invoked by `--keychain-verify`.
/// Reads every item under kinhin's service with the fail-fast path (no
/// prompt) and prints a JSON array of results; exits 0 only when all are
/// readable. Used by "Restore Keychain access" to confirm a fresh process
/// can read without a prompt (distinguishing Always Allow from a one-time
/// Allow).
private func runKeychainVerify() {
    if ProcessInfo.processInfo.environment["KINHIN_TOKEN_STORE"] == "env" {
        print("[]")
        exit(0)
    }
    let rows: [KeychainVerifyRow]
    do {
        let accounts = try KeychainTokenStore.accounts()
        rows = accounts.map { account in
            do {
                _ = try KeychainTokenStore.load(account: account)
                return KeychainVerifyRow(account: account, ok: true, error: nil)
            } catch {
                return KeychainVerifyRow(account: account, ok: false, error: error.localizedDescription)
            }
        }
    } catch {
        fputs("keychain enumerate failed: \(error.localizedDescription)\n", stderr)
        exit(2)
    }
    // Encoding the result rows is infallible in practice; a failure just skips printing.
    if let data = try? JSONEncoder().encode(rows),
        let text = String(data: data, encoding: .utf8)
    {
        print(text)
    }
    let allOk = rows.allSatisfy { $0.ok }
    exit(allOk ? 0 : 1)
}
