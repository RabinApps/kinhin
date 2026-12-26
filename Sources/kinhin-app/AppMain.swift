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
        // A sandboxed task's run starts through this program (`SandboxDetach.helper`): nothing but giving up launchd
        // and becoming the run, before anything here could read a config or open a window.
        let arguments = Array(CommandLine.arguments.dropFirst())
        if arguments.starts(with: SandboxDetach.arguments) {
            let reason = SandboxDetach.exec(Array(arguments.dropFirst(SandboxDetach.arguments.count)))
            FileHandle.standardError.write(Data("kinhin: \(reason)\n".utf8))
            exit(98)
        }
        ProcessHardening.markRestricted()
        if CommandLine.arguments.contains("--keychain-verify") {
            runKeychainVerify()
            return
        }
        NSSetUncaughtExceptionHandler { exception in
            RelayCrashReport().record(reason: exception.reason ?? exception.name.rawValue)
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
/// Delegates to the shared implementation in KinhinKit so the app binary
/// verifies exactly the way the CLI binary does: every item under kinhin's
/// service is read with the fail-fast path (no prompt) in a new process,
/// which distinguishes Always Allow from a one-time Allow. This entry
/// point writes the JSON document and handles the exit status; KinhinKit
/// only returns the rows. Environment mode has nothing to check and
/// listing failures print nothing; both exit 2 so the caller reports
/// unverified rather than restored.
private func runKeychainVerify() {
    if KeychainTokenStore.usesEnvironmentMode {
        fputs("environment mode: no Keychain to verify\n", stderr)
        Foundation.exit(2)
    }
    let rows: [KeychainVerifyRow]
    do {
        rows = try KeychainTokenStore.verifyRows()
    } catch {
        fputs("keychain enumerate failed: \(error.localizedDescription)\n", stderr)
        Foundation.exit(2)
    }
    if rows.isEmpty {
        fputs("environment mode: no Keychain to verify\n", stderr)
        Foundation.exit(2)
    }
    // Encoding these fixed-shape rows cannot fail in practice; if it
    // does, write nothing and let the exit status carry the result.
    if let data = try? JSONEncoder().encode(rows),
        let text = String(data: data, encoding: .utf8),
        let out = (text + "\n").data(using: .utf8)
    {
        FileHandle.standardOutput.write(out)
    }
    Foundation.exit(rows.allSatisfy { $0.ok } ? 0 : 1)
}
