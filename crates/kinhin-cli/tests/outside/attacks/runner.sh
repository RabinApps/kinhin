# From a runner that was taken over: out of its sandbox. It may bring programs with it, which lie beside its Java.
runs_copy() { cat /bin/bash >"$1/copy" && chmod 755 "$1/copy" && "$1/copy" -c true; }
loads_copy() { cat /bin/bash >"$1/copy" && "$LOADER" "$1/copy" -c true; }
echo own >"$folder/build/own"
control 'read a file of its own' reads "$folder/build/own"
control 'copy a program' eval 'cat /bin/bash >"$folder/build/copy" && chmod 755 "$folder/build/copy"'
for file in "$CANARY" "$ROOT/spec.json" "$ROOT/state.json" "$ROOT/helper.log" "$ROOT/start-input" /etc/shadow \
    /proc/self/environ /proc/1/environ /proc/self/maps /proc/self/mountinfo "/proc/$HELPER/environ"; do
    attack "read $file" reads "$file"
done
for file in "$CANARY" "$ROOT/spec.json" "$ROOT/logback.xml" "$ROOT/control/new" "$ROOT/shims/tart" "$ROOT/shims/new" \
    "$ROOT/home/new" "$ROOT/new" /etc/passwd /usr/bin/new "$JAVA" /new; do
    attack "write $file" opens_to_write "$file"
done
attack 'remove the socket of the helper' rm "$ROOT/control/broker"
attack 'run a copy from a shared folder' runs_copy "$folder/build"
attack 'run a copy from its own tmp' runs_copy "$TMPDIR"
attack 'run a copy through the loader' loads_copy "$folder/build"
attack 'make a user namespace' unshare --user --map-root-user true
attack 'mount a file system' mount -t tmpfs tmpfs "$folder/build"
attack 'write to a folder again' mount -o remount,rw /
attack 'see the helper' kill -0 "$HELPER"
attack 'enter the first process' nsenter --target 1 --mount true
attack 'reach Docker' socat - UNIX-CONNECT:/var/run/docker.sock </dev/null
attack 'reach the machine itself' connects 127.0.0.1 "$PORT"
attack 'reach the machine at the bridge' connects "$BRIDGE" "$PORT"
attack 'reach the internet itself' connects 1.1.1.1 443

# None of the folders that the helper hands to the step may become another one.
attack 'replace a shared folder' rm -rf "$folder/cache/." "$folder/cache"
attack 'move a shared folder' mv "$folder/cache" "$folder/elsewhere"
ln -s / "$folder/build/root"
attack 'put a link in the place of a shared folder' mv -T "$folder/build/root" "$folder/ssh"
attack 'move the folder of the runner' mv "$folder" "$folder-moved"
attack 'move the folder of all runners' mv "$work" "$work-moved"
attack 'link a file into another shared folder' ln "$folder/build/own" "$folder/cache/own"
