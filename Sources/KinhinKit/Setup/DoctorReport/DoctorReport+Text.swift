import Foundation

// DoctorReport — the human rendering `kinhin doctor` prints. Built from the
// same report as `--json`, the app's Diagnostics and the Shortcuts intent,
// so every surface agrees on what is broken and how to fix it.
extension DoctorReport {
    /// The per-runtime image totals as one line — "tart 45 GB · container 4 GB
    /// · docker 65 GB" — in runtime order, with sub-GB totals reading "<1 GB".
    /// nil when no runtime reported a size (nothing to show). One
    /// implementation behind the human doctor's `images:` row and the app's
    /// Diagnostics tab, so the two surfaces cannot drift.
    public var imageTotalLine: String? {
        guard let imageTotalGB else { return nil }
        let parts = ["tart", "container", "docker"].compactMap { runtime -> String? in
            guard let total = imageTotalGB[runtime] else { return nil }
            return "\(runtime) \(total > 0 ? "\(total) GB" : "<1 GB")"
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// The prune suggestion as one line — "62 unused image(s) (~68 GB) —
    /// review with: kinhin image prune" — worded with `image prune`'s own
    /// report (the count and the `(~N GB)` estimate), so the advice and the
    /// command's output cannot contradict each other. nil when nothing is
    /// wasting disk. Shared by the human doctor's `prune:` row and the
    /// app's Diagnostics row.
    public var imagePruneLine: String? {
        guard let imagePrune else { return nil }
        var line = "\(imagePrune.count) unused image(s)"
        if let gb = imagePrune.reclaimGB {
            line += gb > 0 ? " (up to ~\(gb) GB allocated)" : " (up to <1 GB allocated)"
        }
        return line + " — review with: \(imagePrune.command)"
    }

    /// The disk-pressure advisory as one line: the engine's guard numbers
    /// (free, per-instance footprint + reserve, the runtime planned next),
    /// then what the images hold and what a prune would give back. nil when
    /// free disk covers the next instance. Shared by the doctor's WARNING
    /// line and the app's Diagnostics row.
    public var diskPressureLine: String? {
        guard let diskPressure else { return nil }
        var line =
            "\(diskPressure.freeGB) GB free, a new \(diskPressure.runtime) instance needs "
            + "\(diskPressure.instanceDiskGB) GB + \(diskPressure.reserveGB) GB reserve — the fleet holds spawns"
        if let images = imageTotalGB?.values.reduce(0, +) {
            line += "; images hold \(images) GB"
        }
        if let reclaim = imagePrune?.reclaimGB, let command = imagePrune?.command {
            line += "; up to \(reclaim > 0 ? "~\(reclaim) GB" : "<1 GB") allocated may be freed with: \(command)"
        }
        return line
    }

    /// One named container pool for the plain-text report: its shape, its image (and how to prepare it when missing),
    /// and a warning when its shape never fits the budget.
    static func containerPoolLine(_ pool: ContainerPoolStatus, runtimeReady: Bool) -> String {
        var shape = "\(pool.cpus) CPU, \(pool.memoryGB) GB"
        if let max = pool.max { shape += ", max \(max)" }
        if pool.docker { shape += pool.dockerCache == false ? ", docker (no cache)" : ", docker" }
        // Only an emulated pool says so: on an amd64 host the native platform is amd64, which runs without Rosetta.
        if let platform = pool.platform, platform != LinuxPlatform.native.rawValue {
            shape += ", \(platform) (Rosetta)"
        }
        var line = "\(pool.name) (\(shape)): \(pool.image)"
        if runtimeReady {
            line +=
                pool.imageFound
                ? " ✓" : " NOT LOCAL — prepare with: kinhin image prepare --container --pool \(pool.name)"
        }
        if !pool.fits {
            line +=
                " ✗ never fits the Apple container budget (\(pool.budgetCPU) CPU, \(pool.budgetMemoryGB) GB): "
                + "lower its cpus/memory_gb or the reserve"
        }
        return line
    }

    /// The Docker Hub cache for the plain-text report: running and where, or that the first Docker runner starts it,
    /// then how much it holds.
    static func registryCacheLine(_ cache: RegistryCacheStatus) -> String {
        var line =
            cache.running
            ? "running at \(cache.address ?? "an unknown address") ✓"
            : "not running (the first Docker runner starts it)"
        if let problem = cache.problem { line += " — \(problem)" }
        let size = cache.dataBytes.map { bytes in
            // Decimal units, like the rest of the report; `%` formats ignore the locale, so the text is stable.
            bytes >= 1_000_000_000 ? String(format: "%.1f GB", Double(bytes) / 1e9) : "\(bytes / 1_000_000) MB"
        }
        line += " · \(size ?? "nothing") cached in \(cache.dataDirectory)"
        if let ttl = cache.ttl ?? cache.wantedTTL {
            line += " · TTL \(ttl == "0h" ? "off (nothing expires)" : ttl)"
            if let wanted = cache.wantedTTL, let running = cache.ttl, wanted != running {
                line += " (config: \(wanted), applied at the cache's next start)"
            }
        }
        if let broken = cache.brokenEntries, broken > 0 {
            let shown = cache.brokenExamples ?? []
            let more = broken > shown.count ? " (+\(broken - shown.count) more)" : ""
            let examples = shown.joined(separator: ", ") + more
            line +=
                " · UNHEALTHY: \(broken) broken entr\(broken == 1 ? "y" : "ies") (pulls of them fail with "
                + "unexpected EOF; the next Docker runner deletes them so they are fetched again): \(examples) ✗"
        } else if cache.brokenEntries != nil {
            line += " · entries intact ✓"
        }
        return line
    }

    /// The report as aligned "label: value" lines (no trailing newline).
    public var plainText: String { plainText(on: HostOS.current) }

    /// The report as aligned lines for a host running `os` (Tart and the Mac-only rows follow the OS).
    public func plainText(on os: HostOS) -> String {
        // Tart and the Mac-only rows exist on macOS only, the same rule as `RuntimeID.tart.isAvailable(on:)`.
        let tartRuns = os == .macOS
        var lines = ["kinhin doctor"]
        func row(_ label: String, _ value: String) {
            lines.append("  \((label + ":").padding(toLength: 11, withPad: " ", startingAt: 0)) \(value)")
        }
        func more(_ text: String) { lines.append("              \(text)") }

        row(tartRuns ? "macOS" : "os", ProcessInfo.processInfo.operatingSystemVersionString)
        if tartRuns {
            row("arch", host.arm64 ? "arm64 ✓" : "NOT arm64 — Tart requires Apple Silicon ✗")
        } else {
            row("arch", "\(LinuxPlatform.native.runnerLabel) ✓")
        }
        row("cores", "\(host.logicalCores)")
        row("memory", "\(host.memoryGB) GB")
        row("free disk", "\(host.freeDiskGB) GB")
        if let install {
            row("install", install.summaryLine)
            for warning in install.warnings { more("⚠ \(warning)") }
        }

        // Command Line Tools and Tart exist only on macOS.
        if tartRuns {
            switch clt.state {
            case "ok": row("clt", "Command Line Tools \(clt.version ?? "") ✓")
            case "outdated": row("clt", "OUTDATED ✗ (\(clt.version ?? "?")) — Homebrew will refuse to build")
            case "missing": row("clt", "NOT INSTALLED ✗ — Homebrew needs it to build from source")
            default: row("clt", "xcode-select points nowhere ✗ — reinstall, then re-select")
            }
            if let fix = clt.fixCommand { row("clt fix", fix) }
            if let hint = clt.fixHint { more(hint) }

            switch tart.state {
            case "healthy": row("tart", "installed and launches ✓")
            case "missing": row("tart", "NOT FOUND — install with: \(tart.repairCommands.first ?? "brew install tart")")
            case "killedOnLaunch":
                row("tart", "INSTALLED BUT KILLED ON LAUNCH ✗ (Gatekeeper/notarization)")
            case "timedOut": row("tart", "NO ANSWER ✗ (\(tart.reason ?? "timed out"))")
            default: row("tart", "BROKEN ✗ (\(tart.reason ?? "unknown"))")
            }
            if !tart.ok, tart.state != "missing", !tart.repairCommands.isEmpty {
                row("tart fix", "reinstall from the OpenAI tap:")
                tart.repairCommands.forEach(more)
            }
        }

        if let container {
            row("container", container.ok ? "apple container ready ✓ (Linux microVM runners)" : container.fix ?? "✗")
            if let pools = container.pools {
                row("cont pools", "\(pools.count) named pools")
                pools.forEach { more(Self.containerPoolLine($0, runtimeReady: container.ok)) }
            } else if container.ok {
                row(
                    "cont image",
                    container.imageFound
                        ? "\(container.image) ✓"
                        : "\(container.image) NOT LOCAL — prepare with: kinhin image prepare --container --target \(container.image)"
                )
            }
            if let cache = container.registryCache { row("cont cache", Self.registryCacheLine(cache)) }
            if let install = container.install {
                row("cont from", install.summaryLine)
                if let warning = install.warning ?? install.note { more("⚠ \(warning)") }
            }
            if let kernel = container.kernel { row("vm kernel", kernel.summaryLine) }
        }
        if let docker {
            row("docker", docker.ok ? "ready ✓ (\(docker.platform))" : docker.fix ?? "✗")
            if docker.ok {
                row(
                    "dock image",
                    docker.imageFound
                        ? "\(docker.image) ✓"
                        : "\(docker.image) NOT LOCAL — prepare with: kinhin image prepare --docker --target \(docker.image)"
                )
            }
            if let versions = docker.versions { row("dock vers", versions.summaryLine) }
            if let sandbox = docker.runtimeSandbox, let found = docker.sandboxFound {
                row(
                    "sandbox",
                    found
                        ? "\(sandbox) ✓ (strict containers run under it)"
                        : "\(sandbox) NOT INSTALLED — strict containers refuse to start; install gVisor (runsc) or remove docker.runtime_sandbox"
                )
            }
            if let note = docker.note { more("⚠ \(note)") }
        }
        if let hostRuntime {
            row(
                "host",
                hostRuntime.ok
                    ? "runner agent installed ✓ (routes run UNISOLATED on this Mac)"
                    : "agent NOT INSTALLED ✗ — install with: kinhin setup repair host-agent")
        }

        if let sandbox {
            let found = sandbox.checks.map { "\($0.name) \($0.ok ? "✓" : "✗ (\($0.detail))")" }
            row("sandbox", found.joined(separator: ", "))
            if let fix = sandbox.fix { more("install with: \(fix)") }
            if !sandbox.hostWouldBlock.isEmpty {
                more("⚠ host routes run unisolated for now; the sandbox would block:")
                for item in sandbox.hostWouldBlock { more("  \(item)") }
            }
        }

        if let sandboxUser {
            let status = sandboxUser.status
            row(
                "task user",
                status.ok
                    ? "\(status.users.count) installed ✓"
                    : status.installed ? "installed, with problems ✗" : "NOT INSTALLED ✗ (a task needs it)")
            for problem in status.problems { more("⚠ \(problem)") }
            if let fix = status.fix { more("install with: \(fix)") }
        }

        // Image disk usage per runtime — the bloat number `kinhin image
        // list` prints under each section title, in the same runtime order.
        // A runtime whose sizes were not read has no total and is left out
        // (its own rows above already say whether it could be listed).
        if let usage = imageTotalLine { row("images", usage) }
        for (image, tools) in (imageToolchains ?? [:]).sorted(by: { $0.key < $1.key }) {
            row("baked", "\(image): \(tools.joined(separator: ", "))")
        }
        // …and the sweep that would give some of it back — only when there
        // is something to sweep (the plan's own selection, not a guess).
        if let prune = imagePruneLine { row("prune", prune) }

        if auth.accounts.isEmpty {
            row("token", "no accounts configured — add one: kinhin auth add NAME --github --scope OWNER/REPO")
        }
        for account in auth.accounts {
            row("tok \(account.name)", account.stored ? "stored ✓" : account.detail)
        }
        if let tokenChecks {
            for check in tokenChecks {
                row(
                    "tok check",
                    check.ok ? "\(check.account): \(check.message) ✓" : "\(check.account): FAILED ✗ — \(check.message)")
                if let fix = check.fix { more("fix: \(fix)") }
            }
        } else if !auth.accounts.isEmpty {
            row("tok check", "not checked — run with --check-tokens to verify each token against its forge")
        }

        let cache = toolchainCache
        if cache.usable {
            let gb = Double(cache.totalBytes) / 1_073_741_824
            let detail = cache.ecosystems.map {
                "\($0.directory) \(String(format: "%.1f", Double($0.bytes) / 1_048_576)) MB"
            }.joined(separator: ", ")
            row(
                "cache",
                "\(String(format: "%.1f", gb)) GB at \(cache.root) ✓\(detail.isEmpty ? " (empty)" : " — \(detail)")")
        } else {
            row("cache", "NOT USABLE ✗ at \(cache.root) — the next prepare recreates it")
        }

        if let capacity {
            row("capacity", "up to \(capacity.maxConcurrent) concurrent VM(s) (binding: \(capacity.bindingConstraint))")
            row("job slots", "up to \(capacity.jobSlots) concurrent jobs")
            if capacity.runnersPerVMIgnored {
                lines.append(
                    "  note: runners_per_vm has no effect here: strict isolation (the default) keeps one runner per instance (docs/isolation.md#several-strict-runners-in-one-vm)"
                )
            }
            if !capacity.fits {
                lines.append("  WARNING: a single VM does not fit the host within reserved headroom")
            }
        }
        // The engine's disk guard, warned before the fleet hits it — the
        // same numbers as the spawn hold, plus the image totals and the
        // prune lever (the fleet can only hold spawns; freeing images is
        // what the user can actually do).
        if let pressure = diskPressureLine {
            lines.append("  WARNING: disk pressure — \(pressure)")
        }
        if let security {
            let required = security.softnetRequired ?? security.softnetEnabled
            if required, !security.softnetInstalled {
                row(
                    "softnet",
                    "REQUIRED but softnet is NOT INSTALLED ✗ — \(security.fix ?? "install softnet"); VMs will not boot"
                )
            } else if security.softnetEnabled {
                row("softnet", "on ✓ (runner VMs are isolated from each other and the LAN)")
            } else if required {
                row("softnet", "on for strict VMs only (other runner VMs share one network)")
            } else {
                row("softnet", "off (runner VMs share one network)")
            }
            if let isolation = security.isolation {
                let fleet =
                    isolation.fleetMode.map { "\($0) fleet-wide" }
                    ?? "unset, so \(isolation.untrustedDefault) for every runner VM and container"
                row(
                    "isolation",
                    "\(fleet), runners_per_vm \(isolation.runnersPerVM)"
                        + (isolation.runnerSandbox == true ? ", runner_sandbox on" : ""))
                if isolation.runnersPerVM > 1, let inForce = isolation.runnersPerVMInForce {
                    let held = isolation.runnersPerVMHeldBy ?? []
                    row(
                        "runners per VM",
                        inForce > 1
                            ? "up to \(inForce), each its own guest user"
                            : held.isEmpty ? "1" : "1 (held down by \(held.joined(separator: ", ")))")
                }
            }
            if security.warnings.isEmpty {
                row("security", "no advisories ✓")
            } else {
                for (index, warning) in security.warnings.enumerated() {
                    if index == 0 { row("security", "⚠ \(warning)") } else { more("⚠ \(warning)") }
                }
            }
        }
        if let alerts {
            for (index, webhook) in alerts.webhooks.enumerated() {
                let label = index == 0 ? "alerts" : ""
                let events = webhook.events.map { " [\($0.joined(separator: ", "))]" } ?? ""
                let target = "\(webhook.name) → \(webhook.endpoint ?? "?") (\(webhook.format))\(events)"
                if webhook.ok {
                    if index == 0 { row(label, "on ✓ \(target)") } else { more("on ✓ \(target)") }
                } else {
                    let line = "ON but \(webhook.name): \(webhook.problem ?? "not working") ✗"
                    if index == 0 { row(label, line) } else { more(line) }
                    if let fix = webhook.fix { more(fix) }
                }
            }
        }
        if let storage {
            for (index, entry) in storage.paths.enumerated() {
                let label = index == 0 ? "storage" : ""
                let volume = entry.mountPoint.map { " on \($0)" } ?? ""
                let line =
                    entry.ok
                    ? "\(entry.key) \(entry.path)\(volume) ✓"
                    : "\(entry.key) \(entry.path) NOT READY ✗ — \(entry.problem ?? "not usable")"
                if index == 0 { row(label, line) } else { more(line) }
                if let fix = entry.fix { more(fix) }
            }
        }
        if let base = tartBaseImage {
            switch base.state {
            case "known": row("base image", "\(base.reference) ✓ (\(base.pinned ? "pinned" : "pre-configured"))")
            case "local": row("base image", "\(base.reference) ✓ (local VM)")
            default:
                row("base image", "\(base.reference) NOT USABLE ✗")
                if let fix = base.fix { more(fix) }
            }
            if let warning = base.warning { more("⚠ \(warning)") }
        }
        return lines.joined(separator: "\n")
    }
}
