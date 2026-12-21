import Foundation

/// What a Linux step VM needs before Atlassian's runner sends it anything.
///
/// The runner's `macos-tart` mode was written for macOS guests. In runner 6.0.8 it runs each step with
/// `cd <folder> && source ~/.zprofile && /bin/zsh <script>`, finds the step's folders at `/Volumes/My Shared Files/<name>`,
/// where macOS mounts Tart's shares by itself, copies the build with `rsync`, clones with `git`, and adds the step's
/// variables to `/etc/zshenv` with `sudo`. Nothing in it asks which system the guest runs, and the runner tells Bitbucket
/// nothing about its mode, so a runner created with the `linux.shell` label takes Linux steps in it.
///
/// So the helper gives a fresh Linux VM what macOS has by itself, once, before the step's first command: the shares
/// mounted where the runner looks, zsh reading `/etc/zshenv`, an empty `~/.zprofile`. It checks the tools the runner
/// uses, so a step fails with a message instead of in the middle of the runner's script.
enum OutsideRunnerLinuxGuest {
    /// Where the runner's scripts look for the step's folders.
    static let shares = "/Volumes/My Shared Files"
    /// The one virtiofs tag Tart gives all of a VM's shares; each is a folder below it.
    static let tag = "com.apple.virtio-fs.automount"
    /// Has zsh read `/etc/zshenv` where it reads `/etc/zsh/zshenv` instead (Debian, Ubuntu).
    static let zshenvLine = "[ -r /etc/zshenv ] && . /etc/zshenv # kinhin: Atlassian's runner writes /etc/zshenv"
    /// What the runner's scripts call in the guest.
    static let tools = ["git", "rsync"]

    /// What the guest prints for `uname -s` when it is one.
    static func isLinux(_ uname: String) -> Bool {
        uname.trimmingCharacters(in: .whitespacesAndNewlines) == "Linux"
    }

    /// Runs over the pinned SSH connection, as the image's `admin`.
    static var script: String {
        """
        failed() { echo "kinhin: $1" >&2; exit 1; }
        [ "$(uname -s)" = Linux ] || failed "the step's VM is not Linux"
        [ -x /bin/zsh ] || failed "the image has no /bin/zsh, which Atlassian's runner runs each step with: add zsh to it"
        missing=""
        for tool in \(tools.joined(separator: " ")); do
          command -v "$tool" >/dev/null 2>&1 || missing="$missing $tool"
        done
        [ -z "$missing" ] || failed "the image lacks$missing, which Atlassian's runner uses in a step: add it to the image"
        sudo -n true 2>/dev/null || failed "admin has no sudo without a password in the image"
        shares=\(RunnerBootstrap.shellQuote(shares))
        sudo -n mkdir -p "$shares" </dev/null \\
          && sudo -n mount -t virtiofs \(tag) "$shares" </dev/null \\
          || failed "mounting the step's folders in the VM failed"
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
