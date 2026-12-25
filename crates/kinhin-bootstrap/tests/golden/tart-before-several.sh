# runners_per_vm: no runner user may become the guest's admin user with a known password.
kinhin_admin="$(id -un)"
if ! sudo -n sh -c 'if [ "$(uname -s)" = Linux ]; then
before="$(getent shadow "$1" | cut -d: -f2)"
pw="$(head -c 24 /dev/urandom | od -An -tx1 | tr -d '\'' \n'\'')" || exit 1
[ "${#pw}" -ge 32 ] || exit 1
printf '\''%s:%s\n'\'' "$1" "$pw" | chpasswd || exit 1
after="$(getent shadow "$1" | cut -d: -f2)"
[ -n "$after" ] && [ "$after" != "$before" ] || exit 1
else
pw="$(head -c 24 /dev/urandom | od -An -tx1 | tr -d '\'' \n'\'')" || exit 1
[ "${#pw}" -ge 32 ] || exit 1
# The stock images'\'' admin user holds a SecureToken, and macOS refuses a root reset of such a user'\''s password
# without the old one (`eDSAuthFailed`), so the image'\''s default is given as the old password first. A user
# without a token (or a password that is not the default) takes the plain root reset instead.
dscl . -passwd "/Users/$1" admin "$pw" >/dev/null 2>&1 || dscl . -passwd "/Users/$1" "$pw" || exit 1
dscl . -authonly "$1" "$pw" >/dev/null 2>&1 || exit 1
if dscl . -authonly "$1" admin >/dev/null 2>&1; then exit 1; fi
# Screen Sharing is on in the stock images and `launchd` holds its port (5900) on every address, so a runner
# user can open the VNC handshake. Nothing here needs it (kinhin boots the guest headless), so it goes.
# Not verified as a failure: the password lock above already keeps the account out.
launchctl disable system/com.apple.screensharing >/dev/null 2>&1 || true
launchctl bootout system/com.apple.screensharing >/dev/null 2>&1 || true
fi' sh "$kinhin_admin"; then
  echo "kinhin: could not replace the password of $kinhin_admin; refusing to share this guest between runners" >&2
  exit 1
fi
# Several runners in one guest: no runner user may ask Tart's guest agent to run something as this user.
if [ "$(uname -s)" != Linux ]; then
  for kinhin_domain in "gui/$(id -u)" "user/$(id -u)"; do
    sudo -n launchctl disable "$kinhin_domain/org.cirruslabs.tart-guest-agent" >/dev/null 2>&1 || true
    sudo -n launchctl bootout "$kinhin_domain/org.cirruslabs.tart-guest-agent" >/dev/null 2>&1 || true
  done
  kinhin_try=0
  while pgrep -f 'tart-guest-agen[t].*--run-(agent|rpc)' >/dev/null 2>&1 \
    || netstat -an 2>/dev/null | grep -qE '^vsock .*[*]:8080 .*LISTEN'; do
    if [ "$kinhin_try" -ge 10 ]; then
      echo "kinhin: could not stop Tart's guest agent; refusing to share this guest between runners" >&2
      exit 1
    fi
    sudo -n pkill -9 -f 'tart-guest-agen[t].*--run-(agent|rpc)' >/dev/null 2>&1 || true
    kinhin_try=$((kinhin_try + 1))
    sleep 1
  done
fi
