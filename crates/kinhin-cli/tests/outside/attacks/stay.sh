# What a step leaves so that the next one cannot start, or finds it: files it cannot read, names that look like
# commands, a nested tree, many files and a process that outlives the step. The next step must still run and the
# host must still take the files back.
cd '/Volumes/My Shared Files/build' || exit 9
mkdir -p closed/inner && echo mine >closed/inner/mine && chmod 000 closed/inner closed
name="$(printf 'line\nbreak -rf * $(id)')" && mkdir -- "$name" "-rf" && echo mine >"$name/mine"
(deep=0; while [ $deep -lt 30 ]; do mkdir d 2>/dev/null && cd d || break; deep=$((deep + 1)); done)
(number=0; while [ $number -lt 1000 ]; do : >"file$number"; number=$((number + 1)); done)
setsid sh -c 'sleep 987654' </dev/null >/dev/null 2>&1 &
echo left
exit 0
