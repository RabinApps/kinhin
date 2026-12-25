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
