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
        // Deleted since the listing: nothing was read and nothing is blocked.
        var gone: [String] = []
        for target in targets {
            do {
                if try KeychainTokenStore.loadAllowingPrompt(account: target.account, legacy: target.legacy) != nil {
                    restored += 1
                } else {
                    gone.append(target.displayAccount)
                }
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
                    return appendingMissing(
                        String(
                            localized:
                                "Prompt read \(restored) of \(accounts.count) item(s). Could not verify in a new process: \(error.localizedDescription)",
                            bundle: .l10n,
                            comment: "Diagnostics Keychain repair status; counts and verification error"),
                        gone)
                }
                return appendingMissing(
                    String(
                        localized:
                            "Prompt read \(restored) of \(accounts.count) item(s); prompt failed for: \(blocked.joined(separator: ", ")). Could not verify in a new process: \(error.localizedDescription)",
                        bundle: .l10n,
                        comment: "Diagnostics Keychain repair status; counts, failed accounts and verification error"),
                    gone)
            }
        } else {
            rows = nil
        }
        return keychainRepairLine(
            accounts: accounts, promptRestored: restored, promptBlocked: blocked, promptMissing: gone,
            verifyRows: rows)
    }

    /// The status line after a repair. When the fresh-process rows parse,
    /// they supply both counts and the blocked list, so the line can never
    /// say "restored" and "still blocked" about the same item. An item the
    /// rows leave out is gone from the Keychain, not blocked. Unparseable
    /// or empty output proves nothing: fall back to the prompt-read counts
    /// without the verified claim.
    nonisolated static func keychainRepairLine(
        accounts: [String], promptRestored: Int, promptBlocked: [String], promptMissing: [String] = [],
        verifyRows: [KeychainVerifyRow]?
    ) -> String {
        guard let verifyRows, !verifyRows.isEmpty else {
            if promptBlocked.isEmpty {
                return appendingMissing(
                    String(
                        localized:
                            "Prompt read \(promptRestored) of \(accounts.count) item(s). Could not verify in a new process.",
                        bundle: .l10n,
                        comment: "Diagnostics Keychain repair status; counts and verification result"),
                    promptMissing)
            }
            return appendingMissing(
                String(
                    localized:
                        "Prompt read \(promptRestored) of \(accounts.count) item(s); prompt failed for: \(promptBlocked.joined(separator: ", ")). Could not verify in a new process. Click Always Allow on each prompt and run again.",
                    bundle: .l10n, comment: "Diagnostics Keychain repair status; counts and failed accounts"),
                promptMissing)
        }
        // Count only accounts from the original targets: a later action may
        // have added items the fresh process also returns, and counting
        // those would report more than the denominator.
        let accountSet = Set(accounts)
        let scoped = verifyRows.filter { accountSet.contains($0.displayAccount) }
        let restored = scoped.filter(\.ok).count
        let stillBlocked = scoped.filter { !$0.ok }.map(\.displayAccount)
        let covered = Set(scoped.map(\.displayAccount))
        let missing = accounts.filter { !covered.contains($0) }
        if stillBlocked.isEmpty {
            return appendingMissing(
                String(
                    localized:
                        "Restored access to \(restored) of \(accounts.count) item(s). Verified in a new process.",
                    bundle: .l10n,
                    comment: "Diagnostics Keychain repair status; verified counts"),
                missing)
        }
        return appendingMissing(
            String(
                localized:
                    "Restored \(restored) of \(accounts.count); still blocked: \(stillBlocked.joined(separator: ", ")). Click Always Allow on each prompt and run again.",
                bundle: .l10n, comment: "Diagnostics Keychain repair status; verified counts and blocked accounts"),
            missing)
    }

    /// `line`, followed by the items that are no longer stored, if any.
    private nonisolated static func appendingMissing(_ line: String, _ missing: [String]) -> String {
        if missing.isEmpty { return line }
        let note = String(
            localized: "No longer in the Keychain: \(missing.joined(separator: ", ")).", bundle: .l10n,
            comment: "Diagnostics Keychain repair status; %@ lists deleted accounts")
        return line + " " + note
    }
}
