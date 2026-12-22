import Foundation

/// What a Linux step VM needs before Atlassian's runner sends it anything.
///
/// The runner's `macos-tart` mode was written for macOS guests. In runner 6.0.8 it runs each step with
/// `cd <folder> && source ~/.zprofile && /bin/zsh <script>`, finds the step's folders at `/Volumes/My Shared Files/<name>`,
/// where macOS mounts Tart's shares by itself, copies the build with `rsync`, clones with `git`, and adds the step's
/// variables to `/etc/zshenv` with `sudo`. Nothing in it asks which system the guest runs, and the runner tells Bitbucket
/// nothing about its mode, so a runner created with the `linux.shell` label takes Linux steps in it.
///
/// So the helper gives a fresh Linux guest what macOS has by itself, once, before the step's first command: the shares
/// where the runner looks (mounted by the environment, `StepEnvironment.mountCommands`), a `chmod` that lets the
/// clone's `chmod 777` of a share's top folder pass (`chmodWrapper`), zsh reading `/etc/zshenv`, an empty `~/.zprofile`. It checks the tools the runner uses, so a step fails with a message instead of in the middle of
/// the runner's script. The same holds in a Tart VM and in an Apple container.
enum OutsideRunnerLinuxGuest {
    /// Where the runner's scripts look for the step's folders.
    static let shares = TartStepEnvironment.shareRoot
    /// Has zsh read `/etc/zshenv` where it reads `/etc/zsh/zshenv` instead (Debian, Ubuntu).
    static let zshenvLine = "[ -r /etc/zshenv ] && . /etc/zshenv # kinhin: Atlassian's runner writes /etc/zshenv"
    /// What the runner's scripts call in the guest.
    static let tools = ["git", "rsync"]

    /// Where the `chmod` wrapper goes, ahead of the real one on the guest's `PATH`.
    static let chmodWrapperPath = "/usr/local/bin/chmod"

    /// Neither environment lets a Linux guest change the mode of a share's top folder (`Operation not permitted`; a
    /// folder below it is fine): an Apple container refuses it on a bind mount's top folder (checked by hand with
    /// `container` 1.7), and Tart's virtiofs on each share below its mount (first live run, 2026-12-21). Atlassian's
    /// clone script runs `chmod 777` on the build folder, which then fails the step. The folder is the step's root's already,
    /// so the wrapper drops only that refusal: for an argument that is a folder right below `shares`, the real `chmod`'s
    /// `…: changing permissions of '<argument>': Operation not permitted` line. Any other error still fails it.
    static func chmodWrapper(shares: String) -> String {
        """
        #!/bin/bash
        # kinhin: a share's top folder refuses chmod in the step's guest; that one refusal is dropped.
        real=""
        for candidate in /usr/bin/chmod /bin/chmod; do
          [ -x "$candidate" ] && [ "$candidate" != "$0" ] && { real=$candidate; break; }
        done
        [ -n "$real" ] || { echo "chmod: kinhin found no real chmod" >&2; exit 127; }
        shares=\(RunnerBootstrap.shellQuote(shares))
        tops=()
        for arg in "$@"; do
          [ -d "$arg" ] || continue
          dir=$(cd -P -- "$arg" 2>/dev/null && pwd) || continue
          [ "${dir%/*}" = "$shares" ] && tops+=("$arg")
        done
        [ ${#tops[@]} -eq 0 ] && exec "$real" "$@"
        exec 3>&1
        err=$("$real" "$@" 2>&1 1>&3)
        status=$?
        exec 3>&-
        [ $status -eq 0 ] && exit 0
        left=$(printf '%s\\n' "$err" | while IFS= read -r line; do
          dropped=""
          for top in "${tops[@]}"; do
            [[ "$line" == *": changing permissions of '$top': Operation not permitted" ]] && dropped=1
          done
          [ -n "$dropped" ] || printf '%s\\n' "$line"
        done)
        [ -z "$left" ] && exit 0
        printf '%s\\n' "$left" >&2
        exit $status

        """
    }

    /// What the guest prints for `uname -s` when it is one.
    static func isLinux(_ uname: String) -> Bool {
        uname.trimmingCharacters(in: .whitespacesAndNewlines) == "Linux"
    }

    /// Where the runner finds the step's folder `name`.
    static func guestPath(of name: String) -> String { "\(shares)/\(name)" }

    /// Runs in the guest before the step, as the user the runner's commands run as. `mounting` is what the environment
    /// needs to put the shares at `$shares` (`StepEnvironment.mountCommands`).
    static func script(mounting: String) -> String {
        """
        failed() { echo "kinhin: $1" >&2; exit 1; }
        [ "$(uname -s)" = Linux ] || failed "the step's VM is not Linux"
        [ -x /bin/zsh ] || failed "the image has no /bin/zsh, which Atlassian's runner runs each step with: add zsh to it"
        missing=""
        for tool in \(tools.joined(separator: " ")); do
          command -v "$tool" >/dev/null 2>&1 || missing="$missing $tool"
        done
        [ -z "$missing" ] || failed "the image lacks$missing, which Atlassian's runner uses in a step: add it to the image"
        sudo -n true 2>/dev/null || failed "the image gives the step's user no sudo without a password"
        shares=\(RunnerBootstrap.shellQuote(shares))
        \(mounting)printf '%s' \(RunnerBootstrap.shellQuote(chmodWrapper(shares: shares))) \\
          | sudo -n tee \(chmodWrapperPath) >/dev/null && sudo -n /bin/chmod 755 \(chmodWrapperPath) && hash -r \\
          && [ "$(command -v chmod)" = \(chmodWrapperPath) ] \\
          || failed "putting kinhin's chmod for the step's folders in the guest failed"
        if [ -d "$shares/build" ]; then
          probe="$shares/build/.kinhin-write-$$"
          { : >"$probe" && rm -f "$probe"; } 2>/dev/null || failed "the step's build folder cannot be written in the VM"
        fi
        line=\(RunnerBootstrap.shellQuote(zshenvLine))
        if [ -d /etc/zsh ] && ! grep -qsxF "$line" /etc/zsh/zshenv; then
          printf '%s\\n' "$line" | sudo -n tee -a /etc/zsh/zshenv >/dev/null \\
            || failed "pointing zsh at /etc/zshenv failed"
        fi
        sudo -n touch /etc/zshenv && touch "$HOME/.zprofile" || failed "preparing zsh's files failed"

        """
    }
}
