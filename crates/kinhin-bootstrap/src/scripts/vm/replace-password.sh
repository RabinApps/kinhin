if [ "$(uname -s)" = Linux ]; then
before="$(getent shadow "$1" | cut -d: -f2)"
pw="$(head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n')" || exit 1
[ "${#pw}" -ge 32 ] || exit 1
printf '%s:%s\n' "$1" "$pw" | chpasswd || exit 1
after="$(getent shadow "$1" | cut -d: -f2)"
[ -n "$after" ] && [ "$after" != "$before" ] || exit 1
else
pw="$(head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n')" || exit 1
[ "${#pw}" -ge 32 ] || exit 1
# The stock images' admin user holds a SecureToken, and macOS refuses a root reset of such a user's password
# without the old one (`eDSAuthFailed`), so the image's default is given as the old password first. A user
# without a token (or a password that is not the default) takes the plain root reset instead.
dscl . -passwd "/Users/$1" admin "$pw" >/dev/null 2>&1 || dscl . -passwd "/Users/$1" "$pw" || exit 1
dscl . -authonly "$1" "$pw" >/dev/null 2>&1 || exit 1
if dscl . -authonly "$1" admin >/dev/null 2>&1; then exit 1; fi
# Screen Sharing is on in the stock images and `launchd` holds its port (5900) on every address, so a runner
# user can open the VNC handshake. Nothing here needs it (kinhin boots the guest headless), so it goes.
# Not verified as a failure: the password lock above already keeps the account out.
launchctl disable system/com.apple.screensharing >/dev/null 2>&1 || true
launchctl bootout system/com.apple.screensharing >/dev/null 2>&1 || true
fi
