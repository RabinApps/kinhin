import KinhinKit
import SwiftUI

/// Settings for Kinhin Relay (design: Settings · relay, and its save-error variant): the failed-job notification,
/// then the machine settings the relay keeps for this Mac (caches and local network). Shown only with a Relay account.
struct RelaySettingsCards: View {
    @Bindable var model: RelayAccountModel
    @AppStorage(AppPreferences.notifyRelayFailuresKey) private var notifyFailures = true

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            Card(title: "Notifications", layout: .fill) {
                InsetRow(
                    content: {
                        RowLabel(
                            "Notify me when a relay job fails",
                            detail: "The notification names the job and the reason the relay gave.")
                    },
                    trailing: {
                        Toggle("Notify me when a relay job fails", isOn: $notifyFailures)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .accessibilityIdentifier("settings-relay-notify")
                    })
            }
            Card(
                title: "Kinhin Relay: caches and network",
                subtitle: "Machine settings, kept on the relay for this Mac.", layout: .fill
            ) {
                if let draft = model.draft {
                    form(draftBinding(draft))
                } else if case .failed(let why) = model.load {
                    StatusText(verbatim: why, style: .error)
                } else {
                    StatusText(text: "Loading the settings from the relay…")
                }
            }
            .accessibilityIdentifier("settings-relay")
        }
        .task {
            model.refreshCacheUsage()
            if model.settings == nil { await model.refresh() }
        }
        .alert("Clear the relay caches on this Mac?", isPresented: $model.confirmsClearCaches) {
            Button("Clear Caches", role: .destructive) { model.clearCaches() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "This deletes every repo's tool cache and Docker cache. Jobs running now keep theirs, and the next jobs start without one."
            )
        }
    }

    /// The form's binding to the draft. `Binding($model.draft)` traps when the draft becomes nil while the form is
    /// still on screen (the account was removed from the CLI or config.yaml), so this one reads the last shown value
    /// until SwiftUI takes the form away, and drops late writes.
    private func draftBinding(_ shown: RelayMachineSettings) -> Binding<RelayMachineSettings> {
        Binding(
            get: { model.draft ?? shown },
            set: { if model.draft != nil { model.draft = $0 } })
    }

    @ViewBuilder private func form(_ draft: Binding<RelayMachineSettings>) -> some View {
        HStack(alignment: .top, spacing: Spacing.lg) {
            StepperRow("Cache per repo (GB)", value: draft.cacheGb, in: 0...500)
            StepperRow(
                "Total cache (GB)", value: draft.cacheTotalGb, in: 1...2000,
                error: model.settingsError.map { Text(verbatim: $0) })
            StepperRow("Keep unused caches (days)", value: draft.cacheDays, in: 1...90)
            StepperRow("Docker cache (GB)", value: draft.dockerCacheGb, in: 0...500)
        }
        InsetRow(
            content: {
                RowLabel(
                    "Let jobs reach the local network",
                    detail:
                        "Off keeps jobs away from devices and services on your network. macOS VMs need softnet for that."
                )
            },
            trailing: {
                Toggle("Let jobs reach the local network", isOn: draft.localNetwork)
                    .labelsHidden()
                    .toggleStyle(.switch)
            })
        HStack(spacing: Spacing.sm) {
            if model.saving {
                StatusText(text: "Saving…")
            } else if let error = model.saveError {
                StatusText(verbatim: error, style: .error)
            } else if model.hasSettingsChanges {
                StatusText(text: "You have changes that aren't saved yet.", style: .warn)
            } else {
                StatusText(text: "Saved on the relay. The changes apply to the next job.")
            }
            Spacer()
            Button("Save") { model.saveSettings() }
                .disabled(!model.hasSettingsChanges || model.settingsError != nil || model.saving)
                .accessibilityIdentifier("settings-relay-save")
        }
        HStack(spacing: Spacing.sm) {
            if model.clearingCaches {
                StatusText(text: "Clearing the caches…")
            } else if let status = model.cacheStatus {
                StatusText(verbatim: status, style: .ok)
            } else if let summary = model.cacheSummary {
                StatusText(verbatim: summary)
            }
            Spacer()
            Button("Clear Caches…") { model.confirmsClearCaches = true }
                .disabled(model.clearingCaches || model.cacheUsage == nil)
                .accessibilityIdentifier("settings-relay-clear-caches")
        }
    }
}
