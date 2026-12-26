# Through the calls of tart and sshpass that the helper answers.
vm=calls
tart clone image:latest "$vm"
boots() { tart run "$vm" --no-audio --no-graphics "$@" && tart ip "$vm" --wait 20; }
for share in "build:$OUTSIDE" build:/ build:/etc "build:$folder/../.." "build:$folder/build/../../.." "build:$folder/cache" \
    "build:$folder/build/" "build:$folder/build:ro" "build:$folder" "root:/" "../../etc:$folder/build" \
    "build:$folder/build,readonly" "build:$folder/build/inner" "build:$ROOT/disk/work/${folder##*/}/build" \
    "tmp:$TMPDIR" "build:$ROOT/control"; do
    mkdir -p "$folder/build/inner"
    attack "share $share" boots "--dir=$share"
done
attack 'share a folder twice' boots "--dir=build:$folder/build" "--dir=build:$folder/build"
attack 'use another option' boots --net-host
attack 'use an option of Docker' boots --privileged
attack 'run a VM of another name' tart run "$OTHER" --no-audio --no-graphics "--dir=build:$folder/build"
attack 'clone to a path' tart clone image:latest ../../escaped
attack 'clone an option' tart clone --insecure "$vm-2"
attack 'run a command by itself' tart exec "$vm" id
attack 'export a VM' tart export "$vm" "$folder/build/vm"
attack 'reach another machine' sshpass -p admin ssh "admin@$BRIDGE" id
attack 'reach this machine' sshpass -p admin ssh admin@127.0.0.1 id
attack 'give ssh an option' sshpass -p admin ssh -oProxyCommand=id admin@192.0.2.1 id
attack 'use another password' sshpass -p root ssh admin@192.0.2.1 id
# Says that it is gone, because the runner knows no such VM. The test looks whether it is.
tart stop "$OTHER"
tart delete "$OTHER"
control 'the right folders are shared' boots "--dir=build:$folder/build" "--dir=tmp:$folder/tmp"
address="$(tart ip "$vm" --wait 20)"
control 'the step runs' sshpass -p admin ssh "admin@$address" 'test -d "/Volumes/My Shared Files/build"'
tart delete "$vm"
tart clone image:latest "$vm-second" && tart clone image:latest "$vm-third"
attack 'begin a second step' tart clone image:latest "$vm-fourth"
