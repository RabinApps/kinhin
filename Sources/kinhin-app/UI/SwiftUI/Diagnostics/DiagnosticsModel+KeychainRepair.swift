import Foundation
import KinhinKit

extension DiagnosticsModel {
    /// Default implementation of the Keychain repair: enumerate every item,
    /// read each with the prompt allowed, then verify in a fresh process.
    nonisolated static func defaultRepairKeychainAccess() async -> String {
        if KeychainTokenStore.usesEnvironmentMode {
            return String(
                localized: "Environment mode: no Keychain access to repair.", bundle: .l10n,
                comment: "Diagnostics Keychain repair status")
        }
        let targets: [KeychainVerifyRow]
        do {
            targets = try KeychainTokenStore.repairAccounts()
        } catch {
            return String(
                localized: "Could not list Keychain items: \(error.localizedDescription)", bundle: .l10n,
                comment: "Diagnostics Keychain repair status; %@ is the error")
        }
        if targets.isEmpty {
            return String(
                localized: "No Keychain items found.", bundle: .l10n, comment: "Diagnostics Keychain repair status")
        }
        let accounts = targets.map(\.displayAccount)
        var restored = 0
        var blocked: [String] = []
        for target in targets {
            do {
                _ = try KeychainTokenStore.loadAllowingPrompt(account: target.account, legacy: target.legacy)
                restored += 1
            } catch {
                blocked.append(target.displayAccount)
            }
        }
        // macOS remembers a prompt answer for the process that asked, so
        // only a new process shows whether Always Allow (not a one-time
        // Allow) was clicked. The count must come from its rows, not the
        // prompt reads: a prompt read can say "restored" here and still be
        // blocked in a new process.
        let rows: [KeychainVerifyRow]?
        if let executable = Bundle.main.executablePath {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = ["--keychain-verify"]
            let out = Pipe()
            process.standardOutput = out
            process.standardError = FileHandle.nullDevice
            do {
                try process.run()
                let data = out.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                // Bad or empty output means "could not verify"; the line below
                // falls back to the unverified message instead of guessing.
                rows = try? JSONDecoder().decode([KeychainVerifyRow].self, from: data)
            } catch {
                rows = nil
                if blocked.isEmpty {
                    return String(
                        localized:
                            "Prompt read \(restored) of \(accounts.count) item(s). Could not verify in a new process: \(error.localizedDescription)",
                        bundle: .l10n,
                        comment: "Diagnostics Keychain repair status; counts and verification error")
                }
                return String(
                    localized:
                        "Prompt read \(restored) of \(accounts.count) item(s); still blocked: \(blocked.joined(separator: ", ")). Could not verify in a new process: \(error.localizedDescription)",
                    bundle: .l10n,
                    comment: "Diagnostics Keychain repair status; counts, blocked accounts and verification error")
            }
        } else {
            rows = nil
        }
        return keychainRepairLine(
            accounts: accounts, promptRestored: restored, promptBlocked: blocked, verifyRows: rows)
    }

    /// The status line after a repair. When the fresh-process rows parse,
    /// they supply both counts and the blocked list, so the line can never
    /// say "restored" and "still blocked" about the same item. Unparseable
    /// or empty output proves nothing: fall back to the prompt-read counts
    /// without the verified claim.
    nonisolated static func keychainRepairLine(
        accounts: [String], promptRestored: Int, promptBlocked: [String], verifyRows: [KeychainVerifyRow]?
    ) -> String {
        guard let verifyRows, !verifyRows.isEmpty else {
            if promptBlocked.isEmpty {
                return String(
                    localized:
                        "Prompt read \(promptRestored) of \(accounts.count) item(s). Could not verify in a new process.",
                    bundle: .l10n,
                    comment: "Diagnostics Keychain repair status; counts and verification result")
            }
            return String(
                localized:
                    "Prompt read \(promptRestored) of \(accounts.count); still blocked: \(promptBlocked.joined(separator: ", ")). Click Always Allow on each prompt.",
                bundle: .l10n, comment: "Diagnostics Keychain repair status; counts and blocked accounts")
        }
        // Count only accounts from the original targets: a later action may
        // have added items the fresh process also returns, and counting
        // those would report more than the denominator.
        let accountSet = Set(accounts)
        let scoped = verifyRows.filter { accountSet.contains($0.displayAccount) }
        let restored = scoped.filter(\.ok).count
        let stillBlocked = scoped.filter { !$0.ok }.map(\.displayAccount)
        if scoped.count == accountSet.count && stillBlocked.isEmpty {
            return String(
                localized: "Restored access to \(restored) of \(accounts.count) item(s). Verified in a new process.",
                bundle: .l10n,
                comment: "Diagnostics Keychain repair status; verified counts")
        }
        // Items the fresh process did not report count as not verified.
        let covered = Set(scoped.map(\.displayAccount))
        let missing = accounts.filter { !covered.contains($0) }
        let allBlocked = stillBlocked + missing
        if allBlocked.isEmpty {
            return String(
                localized: "Restored access to \(restored) of \(accounts.count) item(s). Verified in a new process.",
                bundle: .l10n,
                comment: "Diagnostics Keychain repair status; verified counts")
        }
        return String(
            localized:
                "Restored \(restored) of \(accounts.count); still blocked: \(allBlocked.joined(separator: ", ")). Click Always Allow on each prompt and run again.",
            bundle: .l10n, comment: "Diagnostics Keychain repair status; verified counts and blocked accounts")
    }

}
