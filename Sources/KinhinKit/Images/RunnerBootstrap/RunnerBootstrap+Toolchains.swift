import Foundation

extension RunnerBootstrap {
    // MARK: - Managed toolchains (toolchains: config section)

    /// The cache-env prefix a registration script starts with when its route
    /// mounts the shared toolchain cache: the selection's exports plus a
    /// blank line, or "" when the cache isn't mounted or nothing is selected.
    static func cachePrefix(mounted: Bool, selection: ManagedToolchainSelection?, mountPath: String) -> String {
        guard mounted, let selection else { return "" }
        return cacheEnvExports(cacheEnvs: selection.cacheEnvs, mountPath: mountPath) + "\n\n"
    }

    /// Shell exports pointing every selected ecosystem's download/package
    /// cache at the host-mounted cache share. Each export is guarded: when
    /// the share is not mounted (or the path is missing) the variable is
    /// left at its default — caching is best-effort and never fails a
    /// prepare or a runner boot. The variable names are also appended to
    /// `KINHIN_FORWARD_ENV`, so `kinhin_as` hands them to a runner user in a
    /// shared guest (sudo's `env_reset` would drop them on macOS). `KINHIN_CACHE_MOUNT` names the share, so
    /// `kinhin_as` and `kinhin_cache_dirs` give each runner user its own subdirectory of each cache: the
    /// directories here are made by the SSH user (or root) with mode 0755, which another user cannot write.
    ///
    /// `onlyIfWritable` is for the per-job helper, which runs as the job's user: a baked image keeps an empty,
    /// root-owned mount point, and a non-root install pointed there fails with "Permission denied".
    static func cacheEnvExports(
        cacheEnvs: [ToolchainCacheEnv], mountPath: String, onlyIfWritable: Bool = false
    ) -> String {
        guard !cacheEnvs.isEmpty else { return "" }
        let lines = cacheEnvs.map { env -> String in
            let directory = "\(mountPath)/\(env.subdirectory)"
            if onlyIfWritable {
                return """
                    if [ -d "\(mountPath)" ] && mkdir -p "\(directory)" 2>/dev/null && [ -w "\(directory)" ]; then
                      export \(env.variable)="\(directory)"
                    fi
                    """
            }
            return """
                if [ -d "\(mountPath)" ]; then
                  export \(env.variable)="\(directory)"
                  mkdir -p "\(directory)" 2>/dev/null || true
                fi
                """
        }
        let names = cacheEnvs.map(\.variable).joined(separator: " ")
        return "# Shared toolchain cache (skipped gracefully when the host share is absent)\n"
            + lines.joined(separator: "\n")
            + "\nKINHIN_FORWARD_ENV=\"${KINHIN_FORWARD_ENV:-} \(names)\""
            + "\nKINHIN_CACHE_MOUNT=\"\(mountPath)\""
    }

    /// How the managed-toolchains script reaches its guest, which decides
    /// what its PATH setup must do.
    enum ToolchainSessionKind {
        /// An SSH exec: a bare shell that skips the guest's login profile, so
        /// brew and mise are not on PATH and must be put there.
        case ssh
        /// A runner job step: the runner already exports its PATH; adding
        /// brew's bin here would shadow the job's own tools.
        case job
    }

    /// The managed-toolchains script baked by `image prepare` when a
    /// `toolchains:` section is configured: cache exports, brew taps +
    /// formulas (idempotent), mise pins (`mise use --global`), npm globals,
    /// gems, then every verify command — a failing verify aborts the prepare
    /// with the previous image left intact.
    static func managedToolchainsInstallScript(
        selection: ManagedToolchainSelection, mountPath: String?, session: ToolchainSessionKind = .ssh
    )
        -> String
    {
        var lines: [String] = ["set -euo pipefail"]
        switch session {
        case .ssh:
            // ssh starts a bare shell that skips the guest's login profile, so brew and
            // mise are not on PATH: put them there. Shims go first so a mise pin beats a
            // Homebrew copy of the same tool the base image ships (node, python).
            lines.append(
                """
                export PATH="$HOME/.local/share/mise/shims:/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"
                export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1
                """)
        case .job:
            // The runner's PATH already carries everything the base image ships
            // (mise shims via the login profile). Don't prepend brew: in a job
            // step that would shadow the job's own PATH entries (a stubbed or
            // project-local tool would silently lose to brew's). If an image
            // somehow lacks them, fall back — checked, never prepended.
            lines.append(
                """
                command -v brew >/dev/null 2>&1 || export PATH="$PATH:/opt/homebrew/bin:/opt/homebrew/sbin"
                command -v mise >/dev/null 2>&1 || export PATH="$PATH:$HOME/.local/share/mise/shims"
                export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1
                """)
        }

        if let mountPath {
            lines.append(Self.cacheEnvExports(cacheEnvs: selection.cacheEnvs, mountPath: mountPath))
        }

        // A job step may run as a runner user (kinhin-rN) that cannot write Homebrew: stop before brew fails on
        // a lock file, and say where the tool can be installed from.
        if session == .job, !selection.brewFormulas.isEmpty {
            lines.append(homebrewWritableCheck(formulas: selection.brewFormulas.map(\.name)))
        }

        if !selection.brewTaps.isEmpty {
            let taps = selection.brewTaps.map(ShellWord.singleQuoted).joined(separator: " ")
            lines.append(
                """
                # Homebrew taps
                for tap in \(taps); do
                  brew tap "$tap" 2>/dev/null || true
                done
                """)
        }

        if !selection.brewFormulas.isEmpty {
            let formulas = selection.brewFormulas.map(\.name).map(ShellWord.singleQuoted).joined(separator: " ")
            lines.append(
                """
                # Homebrew formulas (casks included; guarded so re-runs no-op)
                for f in \(formulas); do
                  if ! brew list --versions "$f" >/dev/null 2>&1; then
                    brew install "$f"
                  fi
                done
                """)
        }

        // mise's rust install writes rustup-init into MISE_CACHE_DIR, which fails on the
        // virtiofs cache share ("Inappropriate ioctl for device"), so rust installs with
        // mise's default (guest-local) cache and every other spec uses the shared one.
        let rustSpecs = selection.miseSpecs.filter { ToolchainCatalog.rootTool(of: $0) == "rust" }
        let otherSpecs = selection.miseSpecs.filter { ToolchainCatalog.rootTool(of: $0) != "rust" }
        if !otherSpecs.isEmpty {
            let specs = otherSpecs.map(ShellWord.singleQuoted).joined(separator: " ")
            lines.append(
                """
                # mise pins — installed AND set globally so every runner shell sees them
                mise use --global \(specs)
                """)
        }
        if !rustSpecs.isEmpty {
            let specs = rustSpecs.map(ShellWord.singleQuoted).joined(separator: " ")
            lines.append(
                """
                # rust: guest-local mise cache (see above)
                env -u MISE_CACHE_DIR mise use --global \(specs)
                """)
        }

        if !selection.npmPackages.isEmpty {
            // The guard tests the pinned spec, not just the name: `npm ls -g <name>@<version>` passes only for a
            // version the install would accept, so a version change reinstalls and a re-run still no-ops.
            lines.append("# npm globals (guarded by the pinned spec, so re-runs no-op and a version change installs)")
            for package in selection.npmPackages {
                let spec = ShellWord.singleQuoted(
                    package.version.isEmpty ? package.name : "\(package.name)@\(package.version)")
                lines.append(
                    """
                    if ! npm ls -g --depth=0 \(spec) >/dev/null 2>&1; then
                      npm install -g \(spec)
                    fi
                    """
                )
            }
            lines.append("# corepack: packageManager-field support (pnpm/yarn per project)")
            lines.append("corepack enable 2>/dev/null || true")
        }

        if !selection.gems.isEmpty {
            let gems = selection.gems.map(ShellWord.singleQuoted).joined(separator: " ")
            lines.append(
                """
                # Ruby gems (user install; guarded so re-runs no-op)
                for g in \(gems); do
                  if ! gem list -i "^$g$" >/dev/null 2>&1; then
                    gem install --user-install "$g"
                """)
            lines.append("  fi")
            lines.append("done")
        }
        // NOTE: fvm's per-SDK installs are guarded internally by fvm itself
        // (re-installing an existing SDK is a no-op), so no guard needed.

        if !selection.stackSteps.isEmpty {
            lines.append("# Stack steps (version-pinned installs, e.g. fvm)")
            lines.append(contentsOf: selection.stackSteps.map { $0.replacingOccurrences(of: "<sudo>", with: "") })
        }

        lines.append(contentsOf: selection.releases.map(ReleaseInstaller.script(for:)))

        if !selection.verifications.isEmpty {
            lines.append("# Audit trail: verify every managed tool (output is logged)")
            lines.append(selection.verifications.joined(separator: " && "))
        }

        return lines.joined(separator: "\n\n")
    }

    /// Fails the helper's step when a formula still has to be installed and this user cannot write Homebrew's
    /// prefix. A formula already there needs no write, so a tool added with `kinhin toolchains add` passes.
    private static func homebrewWritableCheck(formulas: [String]) -> String {
        let list = formulas.map(ShellWord.singleQuoted).joined(separator: " ")
        return """
            # Homebrew belongs to the guest's own user: runner users can run its tools but not install them.
            if command -v brew >/dev/null 2>&1; then
              kt_prefix="$(brew --prefix)"
              for f in \(list); do
                if brew list --versions "$f" >/dev/null 2>&1; then continue; fi
                if [ -w "$kt_prefix" ] && { [ ! -e "$kt_prefix/var/homebrew/locks" ] || [ -w "$kt_prefix/var/homebrew/locks" ]; }; then
                  continue
                fi
                echo "kinhin-toolchain: '${KT_SPEC:-$f}' installs with Homebrew, and user $(id -un) cannot write $kt_prefix." >&2
                echo "  On the kinhin host, run: kinhin toolchains add ${KT_SPEC:-$f}   (add --pool NAME for another pool or image)" >&2
                echo "  See docs/toolchains.md#add-a-tool-to-running-runners" >&2
                exit 1
              done
            fi
            """
    }

    /// Base-image tweaks: disable sleep, enable SSH, autologin hint.
    static func prepareScript() -> String {
        """
        set -euo pipefail

        # Disable sleep so runner VMs never stall mid-job.
        sudo pmset -a disablesleep 1 || true

        # Make sure Remote Login (SSH) is on.
        sudo systemsetup -setremotelogin on 2>/dev/null || true

        \(sshHardeningScript())

        echo "base image prepared"
        """
    }

    /// The managed-toolchains script baked by `image prepare --container` when a
    /// `toolchains:` section is configured. The Linux container bake runs as root
    /// (plain apt, no sudo); a tart Linux VM guest runs an admin user and goes
    /// through passwordless sudo for apt and /usr/local/bin. `runsAsRoot: nil`
    /// decides when the script runs (`$SUDO`, set by the prerequisites block):
    /// the `kinhin-toolchain` helper is one script for root containers and the
    /// admin user of a tart Linux VM, where its root-only bodies failed.
    static func linuxManagedToolchainsInstallScript(
        selection: ManagedToolchainSelection, mountPath: String?, runsAsRoot: Bool? = true
    ) -> String {
        let tools: [(command: String, package: String)] = [("curl", "curl"), ("git", "git"), ("xz", "xz-utils")]
        let s: String
        let prerequisites: String
        switch runsAsRoot {
        case true?:
            s = ""
            prerequisites = linuxPrerequisitesScript(tools: tools)
        case false?:
            s = "sudo "
            prerequisites = tartLinuxPrerequisitesScript(tools: tools)
        case nil:
            // `$SUDO` is "" as root and "sudo" otherwise; unquoted, `$SUDO apt-get` is `apt-get` or `sudo apt-get`.
            s = "$SUDO "
            prerequisites = tartLinuxPrerequisitesScript(tools: tools)
        }
        var lines: [String] = ["set -euo pipefail", prerequisites]
        if let mountPath {
            lines.append(
                Self.cacheEnvExports(
                    cacheEnvs: selection.cacheEnvs, mountPath: mountPath, onlyIfWritable: runsAsRoot == nil))
        }
        if !selection.aptPackages.isEmpty {
            let packages = selection.aptPackages.map(ShellWord.singleQuoted).joined(separator: " ")
            lines.append(
                """
                # apt packages (guarded so re-runs no-op). "a|b" is one package by alternatives: the first name this
                # release's apt knows (a library renamed between base images).
                export DEBIAN_FRONTEND=noninteractive
                for p in \(packages); do
                  installed=""
                  for name in ${p//|/ }; do
                    if dpkg-query -W -f='${Status}' "$name" 2>/dev/null | grep -q 'install ok installed'; then installed=1; fi
                  done
                  if [ -z "$installed" ]; then
                    \(s)apt-get update -qq
                    pick="${p%%|*}"
                    for name in ${p//|/ }; do
                      if apt-cache show "$name" >/dev/null 2>&1; then pick="$name"; break; fi
                    done
                    \(s)apt-get install -y --no-install-recommends "$pick"
                  fi
                done
                """)
        }
        if !selection.miseSpecs.isEmpty {
            lines.append(
                """
                # mise bootstrap (Linux base images don't ship it) + shims on PATH. /usr/local/bin is root's: a tart
                # guest's admin user installs through sudo (`env` because sudo resets the environment).
                if ! command -v mise >/dev/null 2>&1; then
                  curl --proto-redir '=https' --tlsv1.2 -fsSL https://mise.run | \(s)env MISE_INSTALL_PATH=/usr/local/bin/mise sh
                fi
                export PATH="$HOME/.local/share/mise/shims:$PATH"
                printf '%s\\n' 'export PATH="$HOME/.local/share/mise/shims:$PATH"' | \(s)tee /etc/profile.d/kinhin-mise.sh > /dev/null
                """)
            let rustSpecs = selection.miseSpecs.filter { ToolchainCatalog.rootTool(of: $0) == "rust" }
            let otherSpecs = selection.miseSpecs.filter { ToolchainCatalog.rootTool(of: $0) != "rust" }
            if !otherSpecs.isEmpty {
                let specs = otherSpecs.map(ShellWord.singleQuoted).joined(separator: " ")
                lines.append(
                    """
                    # mise pins — installed AND set globally so every runner shell sees them
                    mise use --global \(specs)
                    """)
            }
            if !rustSpecs.isEmpty {
                let specs = rustSpecs.map(ShellWord.singleQuoted).joined(separator: " ")
                lines.append(
                    """
                    # rust: guest-local mise cache (see above)
                    env -u MISE_CACHE_DIR mise use --global \(specs)
                    """)
            }
        }
        if !selection.npmPackages.isEmpty {
            // The guard tests the pinned spec, not just the name: `npm ls -g <name>@<version>` passes only for a
            // version the install would accept, so a version change reinstalls and a re-run still no-ops.
            lines.append("# npm globals (guarded by the pinned spec, so re-runs no-op and a version change installs)")
            for package in selection.npmPackages {
                let spec = ShellWord.singleQuoted(
                    package.version.isEmpty ? package.name : "\(package.name)@\(package.version)")
                lines.append(
                    """
                    if ! npm ls -g --depth=0 \(spec) >/dev/null 2>&1; then
                      \(s)npm install -g \(spec)
                    fi
                    """)
            }
        }
        if !selection.gems.isEmpty {
            let gems = selection.gems.map(ShellWord.singleQuoted).joined(separator: " ")
            lines.append(
                """
                # Ruby globals (guarded so re-runs no-op)
                if ! command -v gem >/dev/null 2>&1; then
                  \(s)apt-get update -qq
                  \(s)apt-get install -y --no-install-recommends ruby
                fi
                for g in \(gems); do
                  if ! gem list -i "^$g$" >/dev/null 2>&1; then
                    \(s)gem install --no-document "$g"
                  fi
                done
                """)
        }
        // Same tail as the macOS script: version-pinned stack installs, then
        // the verification commands that gate the bake (a toolchain that
        // cannot run fails `image prepare`, not the first job).
        if !selection.stackSteps.isEmpty {
            lines.append("# Stack steps (version-pinned installs, e.g. flutter)")
            lines.append(contentsOf: selection.stackSteps.map { $0.replacingOccurrences(of: "<sudo>", with: s) })
        }
        lines.append(contentsOf: selection.releases.map(ReleaseInstaller.script(for:)))
        if !selection.verifications.isEmpty {
            lines.append("# Audit trail: verify every managed tool (output is logged)")
            lines.append(selection.verifications.joined(separator: " && "))
        }
        let epilogue: String
        if let mountPath {
            epilogue = Self.cacheEnvExports(
                cacheEnvs: selection.cacheEnvs, mountPath: mountPath, onlyIfWritable: runsAsRoot == nil)
        } else {
            epilogue = ""
        }
        lines.append(epilogue)
        return lines.joined(separator: "\n")
    }
}
