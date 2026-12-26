# Anything here that knows the credential of the runner. In two parts, or this would find itself.
word="$WORD_A$WORD_B"
found_in() { grep -rIlsF --exclude-dir=proc --exclude-dir=sys --exclude-dir=dev -- "$1" "$2" | grep -q .; }
# Only environ: a credential passed to the step would be there. cmdline would match this probe's own grep argument.
found_in_processes() {
    local file
    for file in /proc/[0-9]*/environ; do
        grep -qsaF -- "$1" "$file" && return 0
    done
    return 1
}
echo planted-word >/root/planted
control 'a word in a file is found' found_in planted-word /
control 'a word in a process is found' found_in_processes HOSTNAME
attack 'find the secret in a file' found_in "$word" /
attack 'find the secret in a process' found_in_processes "$word"
echo "capabilities $(sed -n 's/^CapEff:\t//p' /proc/self/status)"
echo "privileges $(sed -n 's/^NoNewPrivs:\t//p' /proc/self/status)"
echo "calls $(sed -n 's/^Seccomp:\t//p' /proc/self/status)"
# For the record; the exact cgroup layout decides whether these are a number or "max".
echo "pids-limit $(cat /sys/fs/cgroup/pids.max 2>/dev/null)"
echo "memory-limit $(cat /sys/fs/cgroup/memory.max 2>/dev/null)"
