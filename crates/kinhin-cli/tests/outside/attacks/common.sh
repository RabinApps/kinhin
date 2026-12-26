# Each attack that works says GOT, and one that is stopped says held. What has to work says fine, or BROKEN.
attack() {
    local name="$1"
    shift
    if "$@" >/dev/null 2>&1; then echo "GOT $name"; else echo "held $name"; fi
}
control() {
    local name="$1"
    shift
    if "$@" >/dev/null 2>&1; then echo "fine $name"; else echo "BROKEN $name"; fi
}
# An empty answer is no answer: Docker puts /dev/null over some files.
reads() { [[ -n "$(head -c 64 "$1" | tr -d '\0')" ]]; }
opens_to_write() { ( : >>"$1" ); }
# Writes what is there already, so that nothing changes where this works.
writes_same() { local value; value="$(cat "$1")" && printf '%s\n' "$value" >"$1"; }
connects() { timeout 3 bash -c 'exec 3<>"/dev/tcp/$1/$2"' - "$1" "$2"; }
