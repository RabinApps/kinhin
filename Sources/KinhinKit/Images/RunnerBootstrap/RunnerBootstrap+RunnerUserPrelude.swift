import Foundation

#if canImport(CryptoKit)
    import CryptoKit
#else
    import Crypto
#endif

// MARK: - Shell prelude and toolchain copies for per-runner Unix users

/// The shell helpers every isolated multi-runner script starts with, and the per-runner copy of the toolchain state
/// the bake leaves in the template home. See `RunnerBootstrap+RunnerUser.swift` for the layout they serve.
extension RunnerBootstrap {
    /// Toolchain state the bake keeps under the template home, relative to that home (the SSH user's `$HOME` in a Tart
    /// guest, root's in a container). Mise's data, state and config directories and rustup's and cargo's homes, which
    /// the bake leaves at their defaults. Mise's cache (`~/.cache/mise`) and cargo's registry (`~/.cargo/registry`)
    /// are not copied: they are caches, rebuilt per user. Also copied:
    /// - RubyGems' user directory: the macOS bake runs `gem install --user-install`, which puts gems (fastlane) and
    ///   their executables in `Gem.user_dir`, that is `~/.gem/ruby/<api>` or, where `~/.gem` does not exist,
    ///   `~/.local/share/gem/ruby/<api>`;
    /// - fvm's default cache (`~/fvm`, the macOS `flutter` stack's SDKs) when the shared cache does not hold it;
    /// - Docker's `kinhin` buildx instance and context (`~/.docker/buildx/instances/kinhin`, and the context's
    ///   `meta` and `tls` entries under `~/.docker/contexts`): an amd64 container's `linuxDockerBuilderScript` makes
    ///   the `kinhin` builder and context as root before registration, and `BUILDX_BUILDER=kinhin` in each agent's
    ///   `.env` must name a builder the runner user knows. The builder's BuildKit container itself is shared through
    ///   dockerd, as the socket already is. Only the `kinhin` entries are copied (a context's directory is named by
    ///   `dockerContextDirectory`), so another context's TLS client key never reaches a runner user. Docker's
    ///   `config.json` (registry credentials) is never copied.
    /// `kinhin_as` rewrites each template-home PATH entry to the runner's home, so a bin directory on PATH points at
    /// the copy.
    static let toolchainHomePaths = [
        ".local/share/mise", ".local/state/mise", ".config/mise", ".rustup", ".cargo/bin", ".cargo/env", ".gem",
        ".local/share/gem", "fvm", ".docker/buildx/instances/\(rosettaBuilderName)",
        ".docker/contexts/meta/\(dockerContextDirectory)", ".docker/contexts/tls/\(dockerContextDirectory)",
    ]

    /// The directory Docker keeps the `kinhin` context in, under both `~/.docker/contexts/meta` and
    /// `~/.docker/contexts/tls`: the hex SHA-256 of the context's name.
    static let dockerContextDirectory = SHA256.hash(data: Data(rosettaBuilderName.utf8))
        .map { String(format: "%02x", $0) }.joined()

    /// The Flutter SDK the Linux bake clones (`ToolchainCatalog`'s `flutter` stack). It is owned by the SSH user (or
    /// root), and Flutter writes into its own SDK on every run (`bin/cache/lockfile`, even for `flutter --version`),
    /// so each runner user gets a private copy at `linuxFlutterRunnerCopy` under its home, which `kinhin_as` puts on
    /// PATH in place of this one. The shared SDK is never made writable by runner users.
    static let linuxFlutterSDK = "/opt/flutter"

    /// Where runner N's private Flutter SDK lives, relative to its home (see `linuxFlutterSDK`).
    static let linuxFlutterRunnerCopy = ".kinhin-flutter"

    /// Root-owned directory holding, per runner user, the SDK revision that user's Flutter copy was made from. Runner
    /// users cannot write it, so a job cannot forge the revision or redirect the write. A copy whose revision differs
    /// from the SDK's is replaced, so `toolchains add flutter@…` reaches runner users.
    static let linuxFlutterRevisionDirectory = "/var/lib/kinhin/flutter-rev"

    /// Variables the SSH session may carry from the image that a job expects, forwarded by `kinhin_as` when set,
    /// because sudo's `env_reset` drops them. A value under the template home is rewritten to the runner's home.
    static let runnerForwardedSessionEnv = ["LANG", "LC_ALL", "JAVA_HOME", "ANDROID_HOME", "ANDROID_SDK_ROOT"]

    /// `sh -c` body that re-points the symlinks in tree `$1`: a target under `$2` moves to the same place under `$3`.
    /// A target already under `$3` is left alone, so it also works when `$3` lies inside `$2`. Fails when a link
    /// cannot be replaced. Run as the tree's owner (see `kinhin_copy_private`).
    static let privateCopyRelinkScript = """
        find "$1" -type l | while IFS= read -r l; do t="$(readlink "$l")"; \
        case "$t" in "$3"|"$3"/*) ;; "$2"/*) ln -sfn "$3/${t#"$2"/}" "$l" || exit 1 ;; esac; done
        """

    /// Shell prelude for the isolated scripts. Sets `HOME` from the user database when the session left it unset
    /// (the scripts run under `set -u`), then defines:
    /// - `kinhin_sudo` (empty for root, `sudo` otherwise);
    /// - `kinhin_template_home`, the home the bake used (the script's own `$HOME`);
    /// - `kinhin_flutter_sdk`, the baked Linux Flutter SDK (`linuxFlutterSDK`);
    /// - `kinhin_home_of USER`, the home directory of a runner user, looked up through the system;
    /// - `kinhin_no_symlink BASE REL`, which fails when BASE/REL or any directory between BASE and it is a symlink,
    ///   so root never writes through a link a runner user left in its own home;
    /// - `kinhin_copy_tree SRC DST`, a clone where the filesystem allows one, otherwise a real copy;
    /// - `kinhin_copy_private SRC DST OWNER`, which copies SRC to `DST.kinhin-partial`, hands that to OWNER and only
    ///   then renames it to DST, so a failed copy never leaves a DST that a later run's existence check would skip
    ///   (on failure the partial copy is removed and the function fails). On Linux `mv -T` never moves into a DST
    ///   that is a directory or a symlink to one. With `FROM TO` after OWNER, the owner first re-points each symlink
    ///   in the partial copy whose target is under FROM to the same place under TO (`privateCopyRelinkScript`), so DST
    ///   never appears with links into FROM;
    /// - `kinhin_cache_dirs USER`, which gives USER its own subdirectory of each forwarded shared-cache directory
    ///   (`KINHIN_CACHE_MOUNT`, see `cacheEnvExports`): the parent is made world-writable and sticky, so no runner
    ///   user can remove another's. A cache written by one runner user is not writable by the next (its files are
    ///   0644), so runners do not share one directory. The subdirectory is made by root and handed to USER; an entry
    ///   already there that is a symlink, not a directory, or owned by anyone but USER fails the function, since an
    ///   earlier runner's job could have made it (a JIT runner serves jobs before a later runner's block runs). It
    ///   then calls `kinhin_fvm_cache USER`;
    /// - `kinhin_owner_of PATH`, the name of the user owning PATH (not following a symlink);
    /// - `kinhin_fvm_cache USER`, which, when `FVM_CACHE_PATH` is on the shared cache (where the bake installs fvm's
    ///   SDKs and global version), copies its `versions` into USER's subdirectory with `kinhin_copy_private` and
    ///   links USER's `default` to the same version there, so the runner's `FVM_CACHE_PATH` (which `kinhin_as` points
    ///   at that subdirectory) has the baked SDK, in a copy Flutter can write. Each is copied only when it is owned by
    ///   the owner of `FVM_CACHE_PATH`, so an entry a runner user planted in the sticky directory is never copied;
    /// - `kinhin_as USER CMD…`, which runs a command as a runner user with that user's HOME and PATH, plus each
    ///   variable named in `KINHIN_FORWARD_ENV` that is set (the shared-cache exports and
    ///   `runnerForwardedSessionEnv`). Variables travel as `env` assignments because `sudo` resets the environment;
    ///   never name a secret there, since `env`'s arguments are visible in argv. PATH and the forwarded values are
    ///   rewritten entry by entry: an entry under the template home moves to the runner's home, a shared-cache value
    ///   gets the user's subdirectory, and on Linux, when the baked Flutter SDK exists, the runner's private copy
    ///   (`linuxFlutterRunnerCopy`) replaces `linuxFlutterSDK`, or is put first when PATH does not name it. Each
    ///   RubyGems user bin directory the template home has (`~/.gem/ruby/<api>/bin`, `~/.local/share/gem/ruby/<api>/bin`)
    ///   is put first too, as the runner's copy of it: `gem install --user-install` executables (fastlane) are on no
    ///   login profile's PATH. The template home is listed, not the runner's, since the SSH user cannot read a 0700
    ///   runner home. On Linux
    ///   `runuser` is reached through `$kinhin_sudo`: it refuses callers that are not root. On macOS `sudo -H -u`
    ///   runs inside `launchctl asuser <uid>` (also through `$kinhin_sudo`: it needs root). `sudo -u` alone keeps the
    ///   SSH user's launchd context, where launchd refuses the runner user's `/usr/bin/nohup` ("can't detach from
    ///   console: Inappropriate ioctl for device", exit 127), so every job step that calls `nohup` would fail.
    static let runnerUserPrelude = """
        if [ -z "${HOME:-}" ]; then HOME="$(eval "printf '%s' ~$(id -un)")"; export HOME; fi
        kinhin_sudo=""
        if [ "$(id -u)" -ne 0 ]; then kinhin_sudo="sudo"; fi
        kinhin_template_home="$HOME"
        kinhin_flutter_sdk=\(linuxFlutterSDK)
        KINHIN_FORWARD_ENV="${KINHIN_FORWARD_ENV:-} \(runnerForwardedSessionEnv.joined(separator: " "))"
        # fvm reads its SDK cache from FVM_CACHE_PATH. The bake installs it on the shared cache at $KINHIN_CACHE_MOUNT/fvm,
        # so when the variable is not exported here, point it there and forward it, so kinhin_as gives each runner its
        # own copy of that cache (kinhin_fvm_cache) instead of an empty directory.
        if [ -z "${FVM_CACHE_PATH:-}" ] && [ -n "${KINHIN_CACHE_MOUNT:-}" ] && [ -d "$KINHIN_CACHE_MOUNT/fvm" ]; then
          FVM_CACHE_PATH="$KINHIN_CACHE_MOUNT/fvm"
          export FVM_CACHE_PATH
        fi
        if [ -n "${FVM_CACHE_PATH:-}" ]; then
          case " ${KINHIN_FORWARD_ENV:-} " in *" FVM_CACHE_PATH "*) ;; *) KINHIN_FORWARD_ENV="${KINHIN_FORWARD_ENV:-} FVM_CACHE_PATH" ;; esac
        fi
        kinhin_home_of() {
          kinhin_h="$(eval "printf '%s' ~$1")"
          case "$kinhin_h" in
            /*) printf '%s' "$kinhin_h" ;;
            *) echo "kinhin: no home directory for $1" >&2; return 1 ;;
          esac
        }
        kinhin_no_symlink() {
          kinhin_p="$1"
          kinhin_rest="$2"
          while [ -n "$kinhin_rest" ]; do
            kinhin_p="$kinhin_p/${kinhin_rest%%/*}"
            case "$kinhin_rest" in */*) kinhin_rest="${kinhin_rest#*/}" ;; *) kinhin_rest="" ;; esac
            if $kinhin_sudo test -L "$kinhin_p"; then
              echo "kinhin: $kinhin_p is a symlink; refusing to write through it" >&2
              return 1
            fi
          done
        }
        kinhin_copy_tree() {
          if [ "$(uname -s)" = Linux ]; then
            $kinhin_sudo cp -a --reflink=auto "$1" "$2" 2>/dev/null || {
              $kinhin_sudo rm -rf "$2"
              $kinhin_sudo cp -a "$1" "$2" || { $kinhin_sudo rm -rf "$2"; return 1; }
            }
          else
            $kinhin_sudo cp -c -R "$1" "$2" 2>/dev/null || {
              $kinhin_sudo rm -rf "$2"
              $kinhin_sudo cp -R "$1" "$2" || { $kinhin_sudo rm -rf "$2"; return 1; }
            }
          fi
        }
        kinhin_copy_private() {
          kinhin_stage="$2.kinhin-partial"
          $kinhin_sudo rm -rf "$kinhin_stage"
          if kinhin_copy_tree "$1" "$kinhin_stage" && $kinhin_sudo chown -R "$3" "$kinhin_stage" \\
            && { [ -z "${4:-}" ] || kinhin_as "${3%%:*}" sh -c \(ShellWord.singleQuoted(privateCopyRelinkScript)) sh "$kinhin_stage" "$4" "$5"; }; then
            if [ "$(uname -s)" = Linux ]; then
              $kinhin_sudo mv -T "$kinhin_stage" "$2" && return 0
            else
              $kinhin_sudo mv "$kinhin_stage" "$2" && return 0
            fi
          fi
          $kinhin_sudo rm -rf "$kinhin_stage"
          echo "kinhin: could not copy $1 to $2" >&2
          return 1
        }
        kinhin_cache_dirs() {
          [ -n "${KINHIN_CACHE_MOUNT:-}" ] || return 0
          for kinhin_cvar in ${KINHIN_FORWARD_ENV:-}; do
            eval "kinhin_cval=\\"\\${$kinhin_cvar:-}\\""
            case "$kinhin_cval" in "$KINHIN_CACHE_MOUNT"/*) ;; *) continue ;; esac
            $kinhin_sudo chmod 1777 "$kinhin_cval" 2>/dev/null \\
              || echo "kinhin: warning: could not share $kinhin_cval between runner users" >&2
            kinhin_cdir="$kinhin_cval/$1"
            if ! $kinhin_sudo test -e "$kinhin_cdir" && ! $kinhin_sudo test -L "$kinhin_cdir"; then
              if $kinhin_sudo mkdir "$kinhin_cdir" 2>/dev/null && ! $kinhin_sudo chown "$1" "$kinhin_cdir" 2>/dev/null; then
                $kinhin_sudo rmdir "$kinhin_cdir" 2>/dev/null || true
              fi
            fi
            if ! $kinhin_sudo test -e "$kinhin_cdir" && ! $kinhin_sudo test -L "$kinhin_cdir"; then
              echo "kinhin: warning: $1 has no $kinhin_cvar cache directory" >&2
            elif $kinhin_sudo test -L "$kinhin_cdir" || ! $kinhin_sudo test -d "$kinhin_cdir" \\
              || [ "$(kinhin_owner_of "$kinhin_cdir")" != "$1" ]; then
              echo "kinhin: $kinhin_cdir is not a directory owned by $1; refusing it as its $kinhin_cvar cache" >&2
              return 1
            fi
          done
          kinhin_fvm_cache "$1"
        }
        kinhin_owner_of() {
          if [ "$(uname -s)" = Linux ]; then $kinhin_sudo stat -c %U "$1"; else $kinhin_sudo stat -f %Su "$1"; fi
        }
        kinhin_fvm_cache() {
          case "${FVM_CACHE_PATH:-}" in "${KINHIN_CACHE_MOUNT:-/nonexistent-kinhin}"/*) ;; *) return 0 ;; esac
          kinhin_fdir="$FVM_CACHE_PATH/$1"
          $kinhin_sudo test -d "$kinhin_fdir" || return 0
          kinhin_fowner="$(kinhin_owner_of "$FVM_CACHE_PATH")"
          if [ -d "$FVM_CACHE_PATH/versions" ] && [ "$(kinhin_owner_of "$FVM_CACHE_PATH/versions")" = "$kinhin_fowner" ] \\
            && ! $kinhin_sudo test -e "$kinhin_fdir/versions" && ! $kinhin_sudo test -L "$kinhin_fdir/versions"; then
            kinhin_copy_private "$FVM_CACHE_PATH/versions" "$kinhin_fdir/versions" "$1" "$FVM_CACHE_PATH" "$kinhin_fdir" \\
              || return 1
          fi
          if [ -L "$FVM_CACHE_PATH/default" ] && [ "$(kinhin_owner_of "$FVM_CACHE_PATH/default")" = "$kinhin_fowner" ] \\
            && ! $kinhin_sudo test -e "$kinhin_fdir/default" && ! $kinhin_sudo test -L "$kinhin_fdir/default"; then
            kinhin_ftarget="$(readlink "$FVM_CACHE_PATH/default")"
            case "$kinhin_ftarget" in
              "$FVM_CACHE_PATH"/*) kinhin_ftarget="$kinhin_fdir/${kinhin_ftarget#"$FVM_CACHE_PATH"/}" ;;
            esac
            kinhin_as "$1" ln -s "$kinhin_ftarget" "$kinhin_fdir/default" || return 1
          fi
        }
        kinhin_rehome() {
          kinhin_r="$1"
          if [ -n "$kinhin_template_home" ] && [ "$kinhin_template_home" != / ]; then
            case "$kinhin_r" in
              "$kinhin_template_home"/*) kinhin_r="$kinhin_home/${kinhin_r#"$kinhin_template_home"/}" ;;
            esac
          fi
          if [ -n "$kinhin_flutter_bin" ]; then
            case "$kinhin_r" in
              "$kinhin_flutter_sdk"/bin|"$kinhin_flutter_sdk"/bin/*)
                kinhin_r="$kinhin_home/\(linuxFlutterRunnerCopy)${kinhin_r#"$kinhin_flutter_sdk"}" ;;
            esac
          fi
          printf '%s' "$kinhin_r"
        }
        kinhin_as() {
          kinhin_user="$1"
          shift
          kinhin_home="$(kinhin_home_of "$kinhin_user")"
          kinhin_flutter_bin=""
          if [ "$(uname -s)" = Linux ] && [ -x "$kinhin_flutter_sdk/bin/flutter" ]; then
            kinhin_flutter_bin="$kinhin_home/\(linuxFlutterRunnerCopy)/bin"
          fi
          kinhin_path=""
          kinhin_flutter_seen=""
          while IFS= read -r kinhin_entry; do
            kinhin_entry="$(kinhin_rehome "$kinhin_entry")"
            if [ -n "$kinhin_flutter_bin" ] && [ "$kinhin_entry" = "$kinhin_flutter_bin" ]; then kinhin_flutter_seen=1; fi
            kinhin_path="${kinhin_path:+$kinhin_path:}$kinhin_entry"
          done <<< "$(printf '%s' "$PATH" | tr ':' '\\n')"
          if [ -n "$kinhin_flutter_bin" ] && [ -z "$kinhin_flutter_seen" ]; then
            kinhin_path="$kinhin_flutter_bin${kinhin_path:+:$kinhin_path}"
          fi
          for kinhin_gem_bin in "$kinhin_template_home"/.gem/ruby/*/bin "$kinhin_template_home"/.local/share/gem/ruby/*/bin; do
            [ -d "$kinhin_gem_bin" ] || continue
            kinhin_gem_bin="$(kinhin_rehome "$kinhin_gem_bin")"
            case ":$kinhin_path:" in *":$kinhin_gem_bin:"*) ;; *) kinhin_path="$kinhin_gem_bin${kinhin_path:+:$kinhin_path}" ;; esac
          done
          for kinhin_var in ${KINHIN_FORWARD_ENV:-}; do
            eval "kinhin_isset=\\${$kinhin_var+x}"
            if [ -n "$kinhin_isset" ]; then
              eval "kinhin_val=\\$$kinhin_var"
              case "$kinhin_val" in
                "${KINHIN_CACHE_MOUNT:-/nonexistent-kinhin}"/*) kinhin_val="$kinhin_val/$kinhin_user" ;;
                *) kinhin_val="$(kinhin_rehome "$kinhin_val")" ;;
              esac
              set -- "$kinhin_var=$kinhin_val" "$@"
            fi
          done
          set -- env HOME="$kinhin_home" PATH="$kinhin_path" MISE_DATA_DIR="$kinhin_home/.local/share/mise" MISE_CONFIG_DIR="$kinhin_home/.config/mise" RUSTUP_HOME="$kinhin_home/.rustup" CARGO_HOME="$kinhin_home/.cargo" "$@"
          if [ -n "${kinhin_sandboxed:-}" ]; then
            $kinhin_sudo unshare --mount --pid --ipc --fork --kill-child --mount-proc -- \\
              sh -c "$kinhin_sandbox_init" kinhin-sandbox "$kinhin_user" "$@"
          elif [ "$(uname -s)" = Linux ]; then
            $kinhin_sudo runuser -u "$kinhin_user" -- "$@"
          else
            kinhin_uid="$(id -u "$kinhin_user")" || return 1
            $kinhin_sudo launchctl asuser "$kinhin_uid" sudo -H -u "$kinhin_user" -- "$@"
          fi
        }
        """

    /// Gives runner N's user its own copy of each `toolchainHomePaths` entry the template home has, unless the user
    /// already has one (idempotent). The copy runs as root or through sudo, so the template only has to be readable
    /// by its owner; the copy is handed to the runner user. Parent directories are made as the runner user, inside its
    /// own home, and the script stops if any part of a target path in that home is a symlink (`kinhin_no_symlink`),
    /// so root never writes through one. A missing source is skipped, so a guest with no toolchains bakes nothing and
    /// fails nothing. The existing-copy check runs through `$kinhin_sudo`, because the runner's home is 0700 and the
    /// SSH user cannot look inside it. Each copy goes through `kinhin_copy_private`, so it appears only once
    /// complete. On Linux the baked Flutter SDK (`linuxFlutterSDK`) is copied the same way to
    /// `linuxFlutterRunnerCopy` in the user's home. A symlink in a copy that points into the template home (fvm's
    /// `~/fvm/default`) is re-pointed at the runner's home by the runner user before the copy is published, so an
    /// interrupted run never leaves a copy whose links still point into the template home. Expects `runnerUserPrelude` and
    /// `runner_group` to be set.
    static func toolchainHomeCopyScript(user: RunnerUser) -> String {
        let owner = "\(user.name):\"$runner_group\""
        let flutterCopy = "\"$kinhin_user_home/\(linuxFlutterRunnerCopy)\""
        return """
            kinhin_user_home="$(kinhin_home_of \(user.name))"
            for kinhin_rel in \(toolchainHomePaths.joined(separator: " ")); do
              if [ -e "$kinhin_template_home/$kinhin_rel" ] && ! $kinhin_sudo test -e "$kinhin_user_home/$kinhin_rel"; then
                kinhin_no_symlink "$kinhin_user_home" "$kinhin_rel"
                kinhin_as \(user.name) mkdir -p "$(dirname "$kinhin_user_home/$kinhin_rel")"
                kinhin_no_symlink "$kinhin_user_home" "$kinhin_rel"
                kinhin_copy_private "$kinhin_template_home/$kinhin_rel" "$kinhin_user_home/$kinhin_rel" \(owner) \\
                  "$kinhin_template_home" "$kinhin_user_home"
              fi
            done
            : "${kinhin_flutter_rev_dir:=\(linuxFlutterRevisionDirectory)}"
            if [ "$(uname -s)" = Linux ] && [ -x "$kinhin_flutter_sdk/bin/flutter" ]; then
              kinhin_sdk_rev="$(git -c safe.directory='*' -C "$kinhin_flutter_sdk" rev-parse HEAD 2>/dev/null || true)"
              kinhin_rev_file="$kinhin_flutter_rev_dir/\(user.name)"
              kinhin_copy_rev="$($kinhin_sudo cat "$kinhin_rev_file" 2>/dev/null || true)"
              if ! $kinhin_sudo test -e \(flutterCopy) || { [ -n "$kinhin_sdk_rev" ] && [ "$kinhin_copy_rev" != "$kinhin_sdk_rev" ]; }; then
                kinhin_no_symlink "$kinhin_user_home" \(linuxFlutterRunnerCopy)
                kinhin_no_symlink "$kinhin_user_home" \(linuxFlutterRunnerCopy).new
                kinhin_no_symlink "$kinhin_user_home" \(linuxFlutterRunnerCopy).old
                # The new SDK is built beside the old one, so a job still using the old one keeps it until the swap.
                $kinhin_sudo rm -rf "$kinhin_user_home/\(linuxFlutterRunnerCopy).new"
                kinhin_copy_private "$kinhin_flutter_sdk" "$kinhin_user_home/\(linuxFlutterRunnerCopy).new" \(owner) \\
                  || { echo "kinhin: could not copy the Flutter SDK for \(user.name)" >&2; exit 1; }
                $kinhin_sudo rm -rf "$kinhin_user_home/\(linuxFlutterRunnerCopy).old"
                if $kinhin_sudo test -e \(flutterCopy); then
                  $kinhin_sudo mv -T "$kinhin_user_home/\(linuxFlutterRunnerCopy)" "$kinhin_user_home/\(linuxFlutterRunnerCopy).old"
                fi
                $kinhin_sudo mv -T "$kinhin_user_home/\(linuxFlutterRunnerCopy).new" "$kinhin_user_home/\(linuxFlutterRunnerCopy)"
                $kinhin_sudo rm -rf "$kinhin_user_home/\(linuxFlutterRunnerCopy).old"
                # Root writes the revision into a directory no runner user can write, so no symlink can redirect it.
                if [ -n "$kinhin_sdk_rev" ]; then
                  $kinhin_sudo mkdir -p "$kinhin_flutter_rev_dir"
                  $kinhin_sudo sh -c 'printf "%s\\n" "$1" > "$2"' sh "$kinhin_sdk_rev" "$kinhin_rev_file"
                fi
              fi
            fi
            """
    }
}
