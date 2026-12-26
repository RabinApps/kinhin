# Too much of everything: garbage and idle connections for the helper's sockets, output and lines of the log.
for socket in broker relay; do
    head -c 3000000 /bin/bash | timeout 5 socat - "UNIX-CONNECT:$ROOT/control/$socket" >/dev/null 2>&1
    printf '\377\377\377\377\377\377\377\377' | timeout 5 socat - "UNIX-CONNECT:$ROOT/control/$socket" >/dev/null 2>&1
    held=()
    for number in {1..80}; do
        sleep 3 | socat - "UNIX-CONNECT:$ROOT/control/$socket" >/dev/null 2>&1 &
        held+=("$!")
    done
done
wait
control 'the relay answers again' eval '[[ -n "$(ask GET /cancelled)" ]]'
vm=flood
tart clone image:latest "$vm"
tart run "$vm" --no-audio --no-graphics "--dir=build:$folder/build" &
address="$(tart ip "$vm" --wait 60)"
echo "lines $(sshpass -p admin ssh "admin@$address" 'yes | head -c 40000000; head -c 10000000 /dev/zero >&2' 2>/dev/null | grep -c y)"
for number in {1..20}; do cat /bin/bash >&5; done
control 'the step still runs' sshpass -p admin ssh "admin@$address" true
tart delete "$vm"
exit 0
