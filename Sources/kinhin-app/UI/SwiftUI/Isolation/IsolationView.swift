import KinhinKit
import SwiftUI

/// The Isolation page (`design/exports/isolation.png`).
struct IsolationView: View {
    @Environment(\.isCompactWindow) private var isCompact
    @Bindable var model: IsolationModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Isolation").typeStyle(.display).accessibilityAddTraits(.isHeader)
                HintText("How jobs and tasks are kept apart from your Mac and from each other.")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    if let error = model.configError {
                        Banner(verbatim: error, kind: .error).action("Open config.yaml") { model.onOpenConfig() }
                    }
                    hostileBanner.details(Text("What a sandboxed task can still reach")) { SandboxReachPopover() }
                    levels
                    jobs
                    if !model.accounts.isEmpty { accounts }
                    SandboxProfileCard(model: model)
                    cache
                    engine
                    SandboxOwnUserCard(model: model)
                    SandboxUsersCard(model: model)
                    host
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, Spacing.md)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { await model.reload() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await model.checkSandboxUser() }
        }
    }

    // MARK: - Levels

    private var levels: some View {
        Card(
            title: "Isolation level",
            subtitle: "What a job or task can see and touch. Set in config.yaml.", layout: .fill
        ) {
            let layout =
                isCompact
                ? AnyLayout(VStackLayout(spacing: Spacing.sm))
                : AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.sm))
            layout {
                level(
                    Text("Virtual machine"), chip: Chip("Default", tone: .ok),
                    summary: Text("A fresh Tart VM or Apple container. The default, `isolation: strict`."),
                    yes: [
                        Text("Own kernel, disk and processes"),
                        Text("One runner per VM by default"),
                        Text("Tart VMs boot behind Softnet"),
                    ],
                    no: [Text("Apple containers can reach your LAN"), Text("Only two macOS VMs run at once")])
                level(
                    Text("Sandboxed"), chip: Chip("Tasks", tone: .accent),
                    summary: Text("A task runs on this Mac in a sandbox with its own home and temp folders."),
                    yes: [
                        Text("Writes are limited to listed folders"),
                        Text("Cannot read your home folder or other volumes"),
                        Text("No network unless hosts are listed"),
                    ],
                    no: [
                        Text("Shares the Mac's kernel: not a VM boundary"),
                        Text("No iOS Simulator or login-Keychain signing"),
                    ])
                level(
                    Text("None"), chip: Chip("Unisolated", tone: .error),
                    summary: Text("Runs as your user with full access."),
                    yes: [Text("Xcode, simulators and Keychain work as for you")],
                    no: [Text("Anything it runs can read your files")])
            }
        }
    }

    /// The warning only while sandboxes as the user's own account are allowed: every limit it names needs one.
    private var hostileBanner: Banner {
        if model.ownUserAllowed {
            return Banner(
                "Tested live against hostile jobs. A task sandboxed as your own user can read the variables of your other programs, and the xcode profile also reaches launchd and your temp folder.",
                kind: .warn)
        }
        return Banner(
            "Tested live against hostile jobs. Tasks sandboxed as your own user are off, so a sandboxed task runs as a separate user and reads only what every user of this Mac can.",
            kind: .info)
    }

    private func level(
        _ name: Text, chip: Chip, summary: Text, yes: [Text], no: [Text]
    ) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            name.typeStyle(.emphasis)
            chip
            HintText(summary)
            ForEach(yes.indices, id: \.self) { bullet("checkmark", yes[$0], style: .ok) }
            ForEach(no.indices, id: \.self) { bullet("minus", no[$0], style: .secondary) }
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .formSurface(cornerRadius: Radius.lg)
        .accessibilityElement(children: .combine)
    }

    private func bullet(_ symbol: String, _ text: Text, style: StatusStyle) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            Image(systemName: symbol).imageScale(.small).foregroundStyle(style.color).accessibilityHidden(true)
            HintText(text)
        }
    }

    // MARK: - CI jobs

    /// What `isolation:` does to runner instances, as `FleetEngine+Isolation` applies it.
    private var jobs: some View {
        Card(title: "CI jobs", layout: .fill) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                InsetRow(
                    content: { Text("Fleet-wide `isolation:`").typeStyle(.body).fontWeight(.medium) },
                    trailing: { Chip(verbatim: model.fleetSetting, tone: tone(model.fleetMode)) })
                ForEach(model.overrides) { entry in
                    InsetRow(
                        content: { RowLabel(verbatim: entry.label) },
                        trailing: { Chip(verbatim: entry.mode.rawValue, tone: tone(entry.mode)) })
                }
                runnerSandbox
                gvisor
                HintText(
                    "Unset means strict: each runner serves one job, whatever its origin. For an account with many repositories, only its own or the top-level `isolation:` can loosen it."
                )
                HintText(
                    "Gitea or Forgejo runners on older servers can take a second job before they are deleted."
                )
            }
        }
    }

    // MARK: - Accounts

    private var accounts: some View {
        Card(
            title: "Accounts",
            subtitle: "An account can choose its own level for its runners. Unset follows the fleet.", layout: .fill
        ) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                if let status = model.saveStatus {
                    Banner(verbatim: status.text, kind: .error)
                }
                ForEach(model.accounts) { account in
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        InsetRow(
                            content: { RowLabel(verbatim: account.name, detail: account.forge.displayName) },
                            trailing: { levelPicker(account) })
                        if account.refused {
                            StatusText(
                                text: "Strict starts no runner for this account, so its jobs wait.", style: .warn)
                        }
                    }
                }
                HintText("`shared` or `none` means you trust everything that account runs.")
            }
        }
    }

    private func levelPicker(_ account: IsolationModel.AccountRow) -> some View {
        Picker(
            "Isolation level of \(account.name)",
            selection: Binding(
                get: { account.isolation },
                set: { model.setIsolation($0, account: account.name) })
        ) {
            Text("Fleet (\(model.fleetMode.rawValue))").tag(IsolationMode?.none)
            ForEach(IsolationMode.allCases, id: \.self) { mode in
                Text(verbatim: mode.rawValue).tag(IsolationMode?.some(mode))
            }
        }
        .labelsHidden()
        .fixedSize()
        .accessibilityIdentifier("isolation-account-\(account.name)")
    }

    private var runnerSandbox: some View {
        InsetRow(
            content: {
                RowLabel(
                    "`runner_sandbox`",
                    detail: model.runnerSandboxIdle
                        ? "No effect: every runner here is strict."
                        : "Sandboxes each runner of a Linux guest that isn’t strict. They share the guest’s kernel.")
            },
            trailing: {
                model.runnerSandbox ? Chip("On", tone: .accent) : Chip("Off")
            })
    }

    /// gVisor for strict container pools. Only detected runtimes can be turned on, so until doctor finds `runsc`
    /// the switch is off and says why.
    private var gvisor: some View {
        let reason: String? =
            model.gvisorDetected == nil
            ? String(localized: "Checking for a runsc runtime…", bundle: .l10n, comment: "Isolation page, gVisor row")
            : model.gvisorDetected == false
                ? String(
                    localized:
                        "Unavailable: no runsc runtime was found on this Mac. Install gVisor to turn this on.",
                    bundle: .l10n, comment: "Isolation page, gVisor row: why the switch is off")
                : String(
                    localized: "runsc was found, but config.yaml has no gVisor setting to turn on yet.",
                    bundle: .l10n, comment: "Isolation page, gVisor row: why the switch is off")
        return VStack(alignment: .leading, spacing: Spacing.xs) {
            InsetRow(
                content: {
                    RowLabel(
                        "gVisor (runsc) for strict containers",
                        detail:
                            "Runs each strict container job under gVisor, a user-space kernel. Slower, with a smaller kernel attack surface."
                    )
                },
                trailing: {
                    Toggle("gVisor (runsc) for strict containers", isOn: .constant(false))
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .disabled(true)
                        .accessibilityIdentifier("isolation-gvisor")
                })
            if let reason {
                StatusText(verbatim: reason, style: .warn)
            }
        }
    }

    private func tone(_ mode: IsolationMode) -> Chip.Tone {
        switch mode {
        case .strict: return .ok
        case .shared: return .neutral
        case .off: return .error
        }
    }

    // MARK: - Cache, engine, host

    private var cache: some View {
        Card(title: "Shared toolchain cache", layout: .fill) {
            HintText(
                "Only for projects that turn `share_cache` on. Strict instances don’t mount it; shared ones get a private copy, seeded read-only."
            )
        }
    }

    private var engine: some View {
        Card(
            title: "Sandbox engine",
            subtitle: "kinhin uses Anthropic's open-source sandbox-runtime (srt), a beta, to build the sandbox.",
            layout: .fill
        ) {
            if let checks = model.checks {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    if model.engineMissing {
                        Banner("Sandboxed tasks can't start until everything below is installed.", kind: .warn)
                            .action("Copy command") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(SandboxRequirements.installCommand, forType: .string)
                            }
                        HintText(verbatim: SandboxRequirements.installCommand).textSelection(.enabled)
                    }
                    ForEach(checks, id: \.name) { check in
                        InsetRow(
                            leading: { StatusDot(style: check.ok ? .ok : .error) },
                            content: { RowLabel(verbatim: check.name, detail: check.detail) })
                    }
                    HintText("Sandboxes use Apple's Seatbelt, which Apple has deprecated but still ships.")
                }
            } else {
                ProgressView().controlSize(.small)
            }
        }
    }

    private var host: some View {
        Card(title: "Host (this Mac)", subtitle: "Tasks and routes that run directly on your Mac.", layout: .fill) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                hostRoutes
                ForEach(model.unisolatedTasks, id: \.self) { name in
                    InsetRow(
                        content: { RowLabel(verbatim: name) },
                        trailing: { IsolationBadge(mode: .unisolated) })
                }
            }
        }
    }

    @ViewBuilder
    private var hostRoutes: some View {
        let routes = (model.config?.runtimes?.routes ?? []).filter { $0.runtime == .host }
        ForEach(routes, id: \.pattern) { route in
            InsetRow(
                content: { RowLabel(verbatim: route.pattern) },
                trailing: { IsolationBadge(mode: .unisolated) })
        }
        switch model.config?.hostSandboxMode {
        case .refuse(let scope):
            Banner(
                verbatim: String(
                    localized:
                        "kinhin can't sandbox a CI runner yet, so no host runner starts (\(scope) asks for isolation).",
                    bundle: .l10n, comment: "Isolation page; %@ names a route in config.yaml"), kind: .error)
        case .warn where !routes.isEmpty:
            Banner("Host routes run unisolated. A coming release sandboxes them, which would block:", kind: .warn)
            ForEach(HostSandboxMode.wouldBlock, id: \.self) { HintText(verbatim: "• \($0)") }
        default:
            if routes.isEmpty, model.unisolatedTasks.isEmpty {
                StatusText(text: "Nothing is configured to run unisolated on this Mac.")
            }
        }
    }
}
