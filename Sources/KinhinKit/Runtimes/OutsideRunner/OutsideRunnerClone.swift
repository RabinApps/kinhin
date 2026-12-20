import Foundation

/// Runs the clone of a step on the VM's own disk.
///
/// Atlassian's runner clones straight into the folder shared with the Mac. A macOS guest sometimes does not find a file
/// there that was just renamed into place, and goes on not finding it. Git replaces its configuration that way, so about
/// one clone in a few hundred failed at a `git config`. A repeated command is no cure: git takes a missing configuration
/// for an empty one, and writes it anew without the rest.
///
/// So a disk image on the VM's disk is mounted over the folder while Atlassian's script runs, and what it made is copied
/// into the folder afterwards. Nothing in the guest opens those files again: the build gets a new VM.
enum OutsideRunnerClone {
    /// Where the guest finds the `build` share.
    static let folder = "/Volumes/My Shared Files/build"

    /// `command` as sshd would run it, between making the disk and copying from it.
    static func script(command: String) -> String {
        """
        shared=\(RunnerBootstrap.shellQuote(folder))
        failed() { echo "kinhin: $1" >&2; exit 1; }
        disk="$(/usr/bin/mktemp -d /private/tmp/kinhin-clone.XXXXXX)" || failed "no folder for the clone in the VM"
        attach() {
          sudo -n /usr/bin/hdiutil attach "$disk/clone.sparseimage" -mountpoint "$1" -nobrowse -owners on \\
            </dev/null >/dev/null
        }
        /usr/bin/hdiutil create -size 500g -type SPARSE -fs APFS -volname kinhin-clone "$disk/clone" \\
          </dev/null >/dev/null || failed "making a disk for the clone in the VM failed"
        attach "$shared" || failed "mounting a disk for the clone in the VM failed"
        sudo -n /usr/sbin/chown "$(id -u):$(id -g)" "$shared" && chmod 777 "$shared" \\
          || failed "preparing the disk for the clone in the VM failed"
        /bin/zsh -c \(RunnerBootstrap.shellQuote(command)) </dev/null
        status=$?
        [ "$status" -eq 0 ] || exit "$status"
        # Git may still tidy up in the background.
        sudo -n /usr/bin/hdiutil detach "$shared" </dev/null >/dev/null 2>&1 \\
          || sudo -n /usr/bin/hdiutil detach "$shared" -force </dev/null >/dev/null \\
          || failed "unmounting the clone's disk in the VM failed"
        mkdir "$disk/mount" && attach "$disk/mount" || failed "mounting the clone to copy it failed"
        umask 000
        # As Atlassian's own copy: the shared folder refuses changes of permissions and times.
        /usr/bin/rsync -Dglor --exclude=/.fseventsd --exclude=/.Spotlight-V100 --exclude=/.Trashes \\
          "$disk/mount/" "$shared" </dev/null || failed "copying the clone out of the VM failed"

        """
    }
}
