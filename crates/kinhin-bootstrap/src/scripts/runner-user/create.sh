if ! id {{user}} >/dev/null 2>&1; then
  if [ "$(uname -s)" = Linux ]; then
    $kinhin_sudo useradd -m -U -s /bin/bash {{user}}
  else
    if [ -n "$(dscl . -search /Users UniqueID {{id}})" ]; then
      echo "kinhin: user id {{id}} is already taken; cannot create the {{user}} user" >&2
      exit 1
    fi
    if ! dscl . -read /Groups/{{user}} >/dev/null 2>&1; then
      if [ -n "$(dscl . -search /Groups PrimaryGroupID {{id}})" ]; then
        echo "kinhin: group id {{id}} is already taken; cannot create the {{user}} group" >&2
        exit 1
      fi
      $kinhin_sudo dscl . -create /Groups/{{user}}
      $kinhin_sudo dscl . -create /Groups/{{user}} PrimaryGroupID {{id}}
      $kinhin_sudo dscl . -create /Groups/{{user}} RealName 'kinhin runner {{index}}'
    fi
    $kinhin_sudo dscl . -create /Users/{{user}}
    $kinhin_sudo dscl . -create /Users/{{user}} UserShell /bin/bash
    $kinhin_sudo dscl . -create /Users/{{user}} RealName 'kinhin runner {{index}}'
    $kinhin_sudo dscl . -create /Users/{{user}} UniqueID {{id}}
    $kinhin_sudo dscl . -create /Users/{{user}} PrimaryGroupID {{id}}
    $kinhin_sudo dscl . -create /Users/{{user}} NFSHomeDirectory /Users/{{user}}
    $kinhin_sudo dscl . -create /Users/{{user}} IsHidden 1
    $kinhin_sudo mkdir -p /Users/{{user}}
    $kinhin_sudo chown {{user}}:{{user}} /Users/{{user}}
  fi
fi
$kinhin_sudo chmod 0700 "$(kinhin_home_of {{user}})"
if [ "$(uname -s)" != Linux ]; then
  kinhin_keychain="$(kinhin_home_of {{user}})/Library/Keychains/kinhin.keychain-db"
  if ! kinhin_as {{user}} security default-keychain -d user >/dev/null 2>&1; then
    if ! { kinhin_as {{user}} mkdir -p "$(dirname "$kinhin_keychain")" \
        "$(kinhin_home_of {{user}})/Library/Preferences" \
      && { $kinhin_sudo test -f "$kinhin_keychain" \
        || kinhin_as {{user}} security create-keychain -p "" "$kinhin_keychain"; } \
      && kinhin_as {{user}} security set-keychain-settings "$kinhin_keychain" \
      && kinhin_as {{user}} security list-keychains -d user -s "$kinhin_keychain" \
      && kinhin_as {{user}} security default-keychain -d user -s "$kinhin_keychain" \
      && kinhin_as {{user}} security default-keychain -d user >/dev/null 2>&1; }; then
      echo 'kinhin: warning: could not give {{user}} a keychain; a job that uses the Keychain will hang' >&2
    fi
  fi
  if $kinhin_sudo test -f "$kinhin_keychain" \
    && ! kinhin_as {{user}} security unlock-keychain -p "" "$kinhin_keychain"; then
    echo 'kinhin: warning: could not give {{user}} a keychain; a job that uses the Keychain will hang' >&2
  fi
fi
if [ "$(uname -s)" != Linux ]; then
  kinhin_uid="$(id -u {{user}})"
  if ! $kinhin_sudo launchctl print "user/$kinhin_uid/dev.kinhin.pboard" >/dev/null 2>&1; then
    if ! { $kinhin_sudo sh -c 'printf "%s" "$1" > "$2"' sh '<plist version="1.0"><dict><key>Label</key><string>dev.kinhin.pboard</string><key>ProgramArguments</key><array><string>/usr/libexec/pboard</string></array><key>MachServices</key><dict><key>com.apple.pasteboard.1</key><true/></dict><key>LimitLoadToSessionType</key><string>Background</string></dict></plist>' /private/var/db/dev.kinhin.pboard.plist \
      && $kinhin_sudo chmod 0644 /private/var/db/dev.kinhin.pboard.plist \
      && $kinhin_sudo launchctl bootstrap "user/$kinhin_uid" /private/var/db/dev.kinhin.pboard.plist; }; then
      echo 'kinhin: warning: could not give {{user}} a pasteboard; a job that uses the clipboard will fail' >&2
    fi
  fi
fi
if [ "$(uname -s)" = Linux ] && [ -z "${KINHIN_NO_DOCKER_GROUP:-}" ]; then
  if getent group docker >/dev/null 2>&1; then
    $kinhin_sudo usermod -aG docker {{user}}
  fi
  if [ -S /var/run/docker.sock ]; then
    kinhin_sock_group="$(getent group "$(stat -c %g /var/run/docker.sock)" | cut -d: -f1 || true)"
    if [ -n "$kinhin_sock_group" ] && [ "$kinhin_sock_group" != root ]; then
      $kinhin_sudo usermod -aG "$kinhin_sock_group" {{user}}
    fi
  fi
fi
{{sudoers}}
