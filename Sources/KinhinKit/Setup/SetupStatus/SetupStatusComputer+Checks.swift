import Foundation

// Row builders and config resolution used by `compute()`. They take their
// inputs as arguments (no probes), so tests call them directly.
extension SetupStatusComputer {
    /// The shared toolchain cache row: green when usable (or when it simply
    /// isn't needed yet), red-but-advisory only when `share_cache` is on and
    /// the host directory is missing/unwritable — that combination would
    /// leave every runner's cache mounts silently empty.
    static func toolchainCacheCheck(usable: Bool, shareCacheOn: Bool) -> SetupCheckResult {
        if usable {
            return SetupCheckResult(
                id: "toolchain-cache",
                title: "Shared toolchain cache",
                ok: true,
                detail: shareCacheOn
                    ? "host cache ready — runner VMs and containers mount it (share_cache on)"
                    : "host cache ready — `share_cache: true` also mounts it into runners",
                action: nil
            )
        }
        return SetupCheckResult(
            id: "toolchain-cache",
            title: "Shared toolchain cache",
            ok: true,  // advisory: a missing cache never blocks onboarding
            detail: shareCacheOn
                ? "host cache directory missing — runner mounts will be empty until the next prepare recreates it"
                : "not created yet — the next `kinhin image prepare` creates it",
            action: shareCacheOn ? "create_toolchain_cache" : nil
        )
    }

    /// The Tart provision-script rows: one per `tart:` guest OS script and per `images:` entry's own script, in
    /// that order. None when the config declares none.
    static func tartProvisionScriptChecks(_ cfg: KinhinConfig) -> [SetupCheckResult] {
        let byOS = cfg.tart.provisionScripts.map { script in
            provisionScriptCheck(
                script: script.path, key: script.key,
                id: script.os == .macOS ? "tart-macos-provision-script" : "tart-linux-provision-script",
                title: script.os == .macOS ? "macOS VM provision script" : "Linux VM provision script")
        }
        let perImage = cfg.images.compactMap { image in
            image.provisionScript.map {
                provisionScriptCheck(
                    script: $0, key: "provision_script on images: \(image.name)",
                    id: "image-provision-script-\(image.name)", title: "Image \(image.name) provision script")
            }
        }
        return byOS + perImage
    }

    /// The provision-script row for one key: green when the configured script exists and is non-empty — exactly
    /// what `image prepare` will validate — otherwise a fix row pointing at that key in config.yaml.
    static func provisionScriptCheck(script: String?, key: String, id: String, title: String) -> SetupCheckResult {
        func broken(_ detail: String) -> SetupCheckResult {
            SetupCheckResult(id: id, title: title, ok: false, detail: detail, action: "repair_provision_script")
        }
        do {
            let resolved = try ImagePreparer.resolveProvisionScript(script)
            return SetupCheckResult(
                id: id, title: title, ok: true, detail: "script found: \(resolved?.path ?? "")", action: nil)
        } catch let error as ImageError {
            guard case .provisionScriptUnreadable(let path, let reason) = error else {
                return broken("\(script ?? "") (unusable)")
            }
            if reason == "script is empty" {
                return broken("\(path) is empty — add commands or remove \(key) from config.yaml")
            }
            return broken("missing or unreadable at \(path) — fix \(key) in config.yaml")
        } catch {
            return broken("\(script ?? "") (unusable: \(error))")
        }
    }

    /// The full config row, total over every evaluation state: working config
    /// (ok), untouched template (created — needs your repo, Edit Config),
    /// invalid file, or missing (Create Config).
    static func configCheck(_ evaluation: ConfigEvaluation, path: String) -> SetupCheckResult {
        switch evaluation {
        case .parsed(let cfg):
            let scope =
                cfg.accounts.isEmpty
                ? "no accounts yet"
                : cfg.accounts.map { account -> String in
                    var text = "\(account.name): \(account.scope)"
                    if let instance = account.instance, !instance.isEmpty {
                        text += " @ \(instance)"
                    }
                    return text
                }.joined(separator: ", ")
            return SetupCheckResult(
                id: "config",
                title: "Config created",
                ok: true,
                detail: "\(scope) · labels: \(cfg.labels.joined(separator: ","))",
                action: nil
            )
        case .templateConfig:
            return SetupCheckResult(
                id: "config",
                title: "Config created",
                ok: false,
                detail: "template created — add an account in \(path)",
                action: "edit_config"
            )
        case .invalidFile:
            return SetupCheckResult(
                id: "config",
                title: "Config created",
                ok: false,
                detail: "\(path) (invalid)",
                action: "create_config"
            )
        case .noFile:
            return SetupCheckResult(
                id: "config",
                title: "Config created",
                ok: false,
                detail: "not created yet",
                action: "create_config"
            )
        }
    }
    /// The base-image verdict shared by the checklist row and doctor's JSON
    /// section, so the two surfaces can never disagree. Only called for
    /// configs that set the top-level `base_image:`; absent means the default
    /// and there is nothing to say about it. `localImages` is the tart
    /// listing the caller already fetched through `ImageInventory` (nil when
    /// tart is unavailable — a known reference must not depend on tart being
    /// up). States: "known" (a
    /// pre-configured image, possibly digest-pinned), "local" (a local VM),
    /// "unknown" (neither — the next prepare would fail). Public because the
    /// CLI's human doctor prints the same verdict.
    public static func baseImageState(
        cfg: KinhinConfig, localImages: ImageInventory.RuntimeImages?
    ) -> (state: String, ok: Bool, fix: String?) {
        let reference = cfg.baseImage ?? ""
        if TartBaseImage.isKnownSource(reference) {
            return ("known", true, nil)
        }
        // Raw listing names on purpose: `base_image:` may name any local VM
        // the user created, image or not.
        if localImages?.names.contains(reference) == true {
            return ("local", true, nil)
        }
        // Not curated and not a local VM: prepare would fail mid-clone after
        // (possibly) a long pull. The fix rewrites the key in config.yaml —
        // and says what is acceptable, including the digest-pinned escape hatch
        // for a Cirrus macOS image that is not in the picker.
        return (
            "unknown", false,
            "not a pre-configured image and no local VM named '\(reference)' — set base_image to "
                + "a pre-configured image (ghcr.io/cirruslabs/macos-…, ubuntu:…), a VM you created, "
                + "or a digest-pinned ghcr.io/cirruslabs/macos-* reference (`kinhin image digest <reference>` prints the pin)"
        )
    }
    /// The reproducibility note for the configured reference, or nil when it
    /// pins a digest (every bake gets the same bits). Delegates to
    /// `TartBaseImage.mutableTagWarning` — the same line the fleet-start log
    /// renders, so the wording cannot drift between surfaces.
    public static func baseImageMutabilityNote(_ reference: String?) -> String? {
        TartBaseImage.mutableTagWarning(for: reference)
    }

    /// The checklist's base-image row. Blocking, like the provision-script
    /// row: both hard-fail `image prepare` after its multi-GB download, so
    /// onboarding must not go green with a broken one. (The running fleet is
    /// untouched — the row is about the *next* prepare.) A mutable tag is
    /// still ok: it works, it just may drift, so the warning rides in the
    /// detail rather than the ok flag.
    static func baseImageCheck(
        cfg: KinhinConfig, localImages: ImageInventory.RuntimeImages?
    ) -> SetupCheckResult {
        let verdict = baseImageState(cfg: cfg, localImages: localImages)
        let reference = cfg.baseImage ?? ""
        let detail: String
        switch verdict.state {
        case "known": detail = "starts from the pre-configured image \(reference)"
        case "local": detail = "starts from local VM \(reference)"
        default: detail = "\(reference) — \(verdict.fix ?? "unusable")"
        }
        let fullDetail = baseImageMutabilityNote(cfg.baseImage).map { "\(detail) · \($0)" } ?? detail
        return SetupCheckResult(
            id: "base-image",
            title: "Base image",
            ok: verdict.ok,
            detail: fullDetail,
            action: verdict.ok ? nil : "fix_base_image"
        )
    }

    /// Scenario → evaluation. `.live` probes the real filesystem (and
    /// classifies a parsed file as template vs working); every other case
    /// maps directly to its evaluation.
    static func resolve(_ config: ConfigScenario, host: HostFacts) -> ConfigEvaluation {
        switch config {
        case .live:
            if let cfg = liveConfig(host: host) {
                return ConfigLoader.hasAnyForge(cfg) ? .parsed(cfg) : .templateConfig
            }
            return FileManager.default.fileExists(atPath: Paths.config.path) ? .invalidFile : .noFile
        case .missing:
            return .noFile
        case .invalid:
            return .invalidFile
        case .template:
            return .templateConfig
        case .loaded(let cfg):
            return ConfigLoader.hasAnyForge(cfg) ? .parsed(cfg) : .templateConfig
        }
    }
}
