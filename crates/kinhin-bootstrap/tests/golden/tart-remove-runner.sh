# runners_per_vm: kinhin-r2's job is over; nothing of it stays beside its siblings.
sudo -n sh -c 'u="$1"
if [ "$(uname -s)" != Darwin ]; then
  echo "kinhin: only a macOS guest is shared by strict runners; $u is not removed" >&2
  exit 1
fi
id "$u" >/dev/null 2>&1 || exit 0
uid="$(id -u "$u")"
[ -n "$uid" ] || exit 1
alive() { pgrep -U "$uid" >/dev/null 2>&1; }
# System V shared memory, semaphores and queues outlive their creator and are not files. ipcs names each
# owner, so this lists `KIND ID` of those owned by $1 (a name before the account is gone, the uid after).
ipc_ids() {
  for k in m s q; do
    ipcs "-$k" 2>/dev/null | awk -v k="$k" -v o="$1" '\''$5 == o && $2 ~ /^[0-9]+$/ { print k, $2 }'\''
  done
}
# What starts a process for the user without one of its own: its launchd domain and its crontab.
unschedule() {
  launchctl bootout "user/$uid" >/dev/null 2>&1 || true
  crontab -r -u "$u" >/dev/null 2>&1 || true
}
unschedule
n=0
while [ "$n" -lt 30 ]; do
  if ! alive; then
    # Until it was killed, a process could put a job or a crontab back. Now none is left to do that.
    unschedule
    alive || break
  fi
  sudo -n -u "$u" kill -9 -1 >/dev/null 2>&1 || true
  pkill -9 -U "$uid" >/dev/null 2>&1 || true
  pkill -9 -u "$uid" >/dev/null 2>&1 || true
  n=$((n + 1))
  sleep 1
done
alive && exit 1
# Every place a runner user could write that a live attack found on macOS 26.6.2, `/private/var/protected`,
# the asset locks and `OOPJit` (system daemons'\'' own directories) included.
dirs="/private/tmp /private/var/tmp /private/var/folders /Users/Shared /Library /private/var/at /private/var/db /private/var/protected /private/var/OOPJit /System/Library/AssetsV2 /opt /usr/local"
for d in $dirs; do
  [ -d "$d" ] || continue
  # A user can lock its own files. `find -delete` as root unlocks each one as it gets to it, but that is a
  # directory'\''s contents before the directory, so what is in a locked one would stay.
  find "$d" -xdev -uid "$uid" -exec chflags -h nouchg,nouappnd {} + >/dev/null 2>&1
  find "$d" -xdev -uid "$uid" -delete >/dev/null 2>&1
done
rm -f "/etc/sudoers.d/$u"
ipc_ids "$u" | while read -r k id; do ipcrm "-$k" "$id" >/dev/null 2>&1; done
home="$(dscl . -read "/Users/$u" NFSHomeDirectory 2>/dev/null | sed -n '\''s/^NFSHomeDirectory: //p'\'')"
dscl . -delete "/Users/$u" >/dev/null 2>&1 || true
dscl . -delete "/Groups/$u" >/dev/null 2>&1 || true
if [ "$home" = "/Users/$u" ]; then
  chflags -R -P nouchg,nouappnd "$home" >/dev/null 2>&1
  rm -rf "$home"
fi
id "$u" >/dev/null 2>&1 && exit 1
dscl . -read "/Groups/$u" >/dev/null 2>&1 && exit 1
alive && exit 1
# Its IPC, which the check of the files cannot see.
[ -z "$(ipc_ids "$uid")" ] || exit 1
# The same places the deletion covered, so what it sweeps and what it checks cannot drift apart.
# shellcheck disable=SC2086
[ -z "$(find /Users $dirs -xdev -uid "$uid" -print -quit 2>/dev/null)" ]' sh kinhin-r2 || exit 1