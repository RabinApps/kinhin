//! What a Linux guest needs before Atlassian's runner sends it anything, and what a macOS guest needs for its clone.
//!
//! The runner's `macos-tart` mode was written for macOS guests. In runner 6.0.8 it runs each step with
//! `cd <folder> && source ~/.zprofile && /bin/zsh <script>`, finds the step's folders at `/Volumes/My Shared Files/<name>`,
//! copies the build with `rsync`, clones with `git`, and adds the step's variables to `/etc/zshenv` with `sudo`. Nothing
//! in it asks which system the guest runs. So the helper gives a fresh Linux guest what macOS has by itself, and checks
//! the tools, so that a step fails with a message instead of in the middle of the runner's script.

use crate::text::shell_quote;

/// Where the runner's scripts look for the step's folders.
pub const SHARES: &str = "/Volumes/My Shared Files";

/// Has zsh read `/etc/zshenv` where it reads `/etc/zsh/zshenv` instead (Debian, Ubuntu).
const ZSHENV: &str = "[ -r /etc/zshenv ] && . /etc/zshenv # kinhin: Atlassian's runner writes /etc/zshenv";

/// Ahead of the real `chmod` on the guest's `PATH`. Some guests let nobody change the mode of a share's top folder, which
/// the runner's clone does with `chmod 777`. The folder is the step's root's already, so this drops only that refusal:
/// for an argument that is a folder right below the shares. Any other error still fails it.
const CHMOD: &str = r#"#!/bin/bash
# kinhin: a share's top folder refuses chmod in the step's guest; that one refusal is dropped.
real=""
for candidate in /usr/bin/chmod /bin/chmod; do
  [ -x "$candidate" ] && [ "$candidate" != "$0" ] && { real=$candidate; break; }
done
[ -n "$real" ] || { echo "chmod: kinhin found no real chmod" >&2; exit 127; }
shares='/Volumes/My Shared Files'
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
left=$(printf '%s\n' "$err" | while IFS= read -r line; do
  dropped=""
  for top in "${tops[@]}"; do
    [[ "$line" == *": changing permissions of '$top': Operation not permitted" ]] && dropped=1
  done
  [ -n "$dropped" ] || printf '%s\n' "$line"
done)
[ -z "$left" ] && exit 0
printf '%s\n' "$left" >&2
exit $status
"#;

const PREPARE: &str = r#"failed() { echo "kinhin: $1" >&2; exit 1; }
[ "$(uname -s)" = Linux ] || failed "the step's VM is not Linux"
[ -x /bin/zsh ] || failed "the image has no /bin/zsh, which Atlassian's runner runs each step with: add zsh to it"
missing=""
for tool in git rsync; do
  command -v "$tool" >/dev/null 2>&1 || missing="$missing $tool"
done
[ -z "$missing" ] || failed "the image lacks$missing, which Atlassian's runner uses in a step: add it to the image"
sudo -n true 2>/dev/null || failed "the image gives the step's user no sudo without a password"
shares=@SHARES@
@MOUNT@printf '%s' @CHMOD@ \
  | sudo -n tee /usr/local/bin/chmod >/dev/null && sudo -n /bin/chmod 755 /usr/local/bin/chmod && hash -r \
  && [ "$(command -v chmod)" = /usr/local/bin/chmod ] \
  || failed "putting kinhin's chmod for the step's folders in the guest failed"
if [ -d "$shares/build" ]; then
  probe="$shares/build/.kinhin-write-$$"
  { : >"$probe" && rm -f "$probe"; } 2>/dev/null || failed "the step's build folder cannot be written in the VM"
fi
line=@ZSHENV@
if [ -d /etc/zsh ] && ! grep -qsxF "$line" /etc/zsh/zshenv; then
  printf '%s\n' "$line" | sudo -n tee -a /etc/zsh/zshenv >/dev/null \
    || failed "pointing zsh at /etc/zshenv failed"
fi
sudo -n touch /etc/zshenv && touch "$HOME/.zprofile" || failed "preparing zsh's files failed"
"#;

/// Runs the runner's clone in a macOS guest. The shared folder refuses changes of permissions and times, and is slow for
/// many files, so the clone goes to a disk image that is mounted over it, and is copied out afterwards.
const CLONE: &str = r#"shared=@BUILD@
failed() { echo "kinhin: $1" >&2; exit 1; }
disk="$(/usr/bin/mktemp -d /private/tmp/kinhin-clone.XXXXXX)" || failed "no folder for the clone in the VM"
attach() {
  sudo -n /usr/bin/hdiutil attach "$disk/clone.sparseimage" -mountpoint "$1" -nobrowse -owners on \
    </dev/null >/dev/null
}
/usr/bin/hdiutil create -size 500g -type SPARSE -fs APFS -volname kinhin-clone "$disk/clone" \
  </dev/null >/dev/null || failed "making a disk for the clone in the VM failed"
attach "$shared" || failed "mounting a disk for the clone in the VM failed"
sudo -n /usr/sbin/chown "$(id -u):$(id -g)" "$shared" && chmod 777 "$shared" \
  || failed "preparing the disk for the clone in the VM failed"
/bin/zsh -c @COMMAND@ </dev/null
status=$?
[ "$status" -eq 0 ] || exit "$status"
# Git may still tidy up in the background.
sudo -n /usr/bin/hdiutil detach "$shared" </dev/null >/dev/null 2>&1 \
  || sudo -n /usr/bin/hdiutil detach "$shared" -force </dev/null >/dev/null \
  || failed "unmounting the clone's disk in the VM failed"
mkdir "$disk/mount" && attach "$disk/mount" || failed "mounting the clone to copy it failed"
umask 000
# As Atlassian's own copy: the shared folder refuses changes of permissions and times.
/usr/bin/rsync -Dglor --exclude=/.fseventsd --exclude=/.Spotlight-V100 --exclude=/.Trashes \
  "$disk/mount/" "$shared" </dev/null || failed "copying the clone out of the VM failed"
"#;

/// Where the runner finds the step's folder `name`.
#[must_use]
pub fn guest_path(name: &str) -> String {
    format!("{SHARES}/{name}")
}

/// Runs in a Linux guest before the step, as the user that the runner's commands run as. `mounting` are the lines that make
/// the step's folders show at `$shares`, if it takes any.
#[must_use]
pub fn preparation(mounting: &str) -> String {
    PREPARE
        .replace("@MOUNT@", mounting)
        .replace("@SHARES@", &shell_quote(SHARES))
        .replace("@ZSHENV@", &shell_quote(ZSHENV))
        .replace("@CHMOD@", &shell_quote(CHMOD))
}

/// Runs a command of the runner as `sshd` would, in the user's login shell. The script itself comes over standard input,
/// which the command must not read.
#[must_use]
pub fn step_command(command: &str) -> String {
    format!("exec /bin/zsh -c {} </dev/null\n", shell_quote(command))
}

/// Runs `command`, the one of the runner that clones the repository, in a macOS guest whose shared build folder it fills.
#[must_use]
pub fn clone_command(command: &str) -> String {
    // The command last: it can hold anything.
    CLONE
        .replace("@BUILD@", &shell_quote(&guest_path("build")))
        .replace("@COMMAND@", &shell_quote(command))
}
