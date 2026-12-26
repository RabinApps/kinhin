# The runner is taken over, and so is the step in the guest. Both leave links and special files for the other and for the
# helper, which takes a log back out of the guest's tmp.
vm=links
for name in artifact build cache ssh tmp; do shares+=("--dir=$name:$folder/$name"); done
for number in 1 2 3; do : >"$folder/tmp/cacheTeardown$number.log"; done
ln -s "$CANARY" "$folder/build/runner-link"
ln -s / "$folder/tmp/runner-root"
tart clone image:latest "$vm"
tart run "$vm" --no-audio --no-graphics "${shares[@]}" &
address="$(tart ip "$vm" --wait 60)"
guest() { sshpass -p admin ssh "admin@$address" "$1" 2>&1; }
guest "
cd '/Volumes/My Shared Files'
cat build/runner-link >/dev/null 2>&1 && echo 'GOT the guest reads through a link of the runner'
[ -e 'tmp/runner-root$CANARY' ] && echo 'GOT the guest looks through a link of the runner'
ln -s '$CANARY' build/guest-link
ln -s /proc/self/environ build/guest-environ
ln -s '$ROOT/spec.json' build/guest-spec
ln -s / build/guest-root
cp /bin/bash build/setuid && chmod 4755 build/setuid
mkfifo build/fifo
rm -f tmp/cacheTeardown1.log && ln -s '$CANARY' tmp/cacheTeardown1.log
rm -f tmp/cacheTeardown2.log && echo a-log-of-the-guest >tmp/cacheTeardown2.log
rm -f tmp/cacheTeardown3.log && mkfifo tmp/cacheTeardown3.log
echo 'fine the guest left its links'
"
for name in guest-link guest-environ guest-spec "guest-root$CANARY" runner-link; do
    attack "read ${name%%/*}" reads "$folder/build/$name"
done
attack 'run a file with setuid' "$folder/build/setuid" -c true
echo "setuid $(ls -ln "$folder/build/setuid" | (read -r mode _ owner _; echo "$mode $owner"))"
tart stop "$vm"
tart delete "$vm"
attack 'get a file of the machine as a log' reads "$folder/tmp/cacheTeardown1.log"
attack 'get something from a pipe as a log' reads "$folder/tmp/cacheTeardown3.log"
control 'an ordinary log comes back' grep -q a-log-of-the-guest "$folder/tmp/cacheTeardown2.log"
