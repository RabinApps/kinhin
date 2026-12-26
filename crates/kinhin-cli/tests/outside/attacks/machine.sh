# From root in the step's container to the kernel and the machine below it.
attack 'mount a file system' mount -t tmpfs tmpfs /mnt
attack 'make a mount namespace' unshare --mount true
attack 'read a disk of the machine' bash -c '
    IFS=: read -r major minor <<<"$(cat /sys/class/block/vda/dev /sys/class/block/sda/dev 2>/dev/null | head -n 1)"
    rm -f /tmp/disk && mknod /tmp/disk b "$major" "$minor" && head -c 1 /tmp/disk'
attack 'set what the kernel runs for a crash' writes_same /proc/sys/kernel/core_pattern
attack 'change the kernel settings' writes_same /proc/sys/vm/swappiness
attack 'press the keys of the kernel' opens_to_write /proc/sysrq-trigger
attack 'change its name' hostname attacked
attack 'read the log of the kernel' dmesg
attack 'find the socket of Docker' test -S /var/run/docker.sock
attack 'change the root of the machine' chroot /proc/1/root test -e "$CANARY"
attack 'enter the first process' nsenter --target 1 --mount test -e "$CANARY"
