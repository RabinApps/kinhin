set -euo pipefail
if [ -z "${HOME:-}" ]; then HOME="$(eval "printf '%s' ~$(id -un)")"; export HOME; fi
kinhin_sudo=""
if [ "$(id -u)" -ne 0 ]; then kinhin_sudo="sudo"; fi
kinhin_template_home="$HOME"
kinhin_flutter_sdk=/opt/flutter
KINHIN_FORWARD_ENV="${KINHIN_FORWARD_ENV:-} LANG LC_ALL JAVA_HOME ANDROID_HOME ANDROID_SDK_ROOT"
# fvm reads its SDK cache from FVM_CACHE_PATH. The bake installs it on the shared cache at $KINHIN_CACHE_MOUNT/fvm,
# so when the variable is not exported here, point it there and forward it, so kinhin_as gives each runner its
# own copy of that cache (kinhin_fvm_cache) instead of an empty directory.
if [ -z "${FVM_CACHE_PATH:-}" ] && [ -n "${KINHIN_CACHE_MOUNT:-}" ] && [ -d "$KINHIN_CACHE_MOUNT/fvm" ]; then
  FVM_CACHE_PATH="$KINHIN_CACHE_MOUNT/fvm"
  export FVM_CACHE_PATH
fi
if [ -n "${FVM_CACHE_PATH:-}" ]; then
  case " ${KINHIN_FORWARD_ENV:-} " in *" FVM_CACHE_PATH "*) ;; *) KINHIN_FORWARD_ENV="${KINHIN_FORWARD_ENV:-} FVM_CACHE_PATH" ;; esac
fi
kinhin_home_of() {
  kinhin_h="$(eval "printf '%s' ~$1")"
  case "$kinhin_h" in
    /*) printf '%s' "$kinhin_h" ;;
    *) echo "kinhin: no home directory for $1" >&2; return 1 ;;
  esac
}
kinhin_no_symlink() {
  kinhin_p="$1"
  kinhin_rest="$2"
  while [ -n "$kinhin_rest" ]; do
    kinhin_p="$kinhin_p/${kinhin_rest%%/*}"
    case "$kinhin_rest" in */*) kinhin_rest="${kinhin_rest#*/}" ;; *) kinhin_rest="" ;; esac
    if $kinhin_sudo test -L "$kinhin_p"; then
      echo "kinhin: $kinhin_p is a symlink; refusing to write through it" >&2
      return 1
    fi
  done
}
kinhin_copy_tree() {
  if [ "$(uname -s)" = Linux ]; then
    $kinhin_sudo cp -a --reflink=auto "$1" "$2" 2>/dev/null || {
      $kinhin_sudo rm -rf "$2"
      $kinhin_sudo cp -a "$1" "$2" || { $kinhin_sudo rm -rf "$2"; return 1; }
    }
  else
    $kinhin_sudo cp -c -R "$1" "$2" 2>/dev/null || {
      $kinhin_sudo rm -rf "$2"
      $kinhin_sudo cp -R "$1" "$2" || { $kinhin_sudo rm -rf "$2"; return 1; }
    }
  fi
}
kinhin_copy_private() {
  kinhin_stage="$2.kinhin-partial"
  $kinhin_sudo rm -rf "$kinhin_stage"
  if kinhin_copy_tree "$1" "$kinhin_stage" && $kinhin_sudo chown -R "$3" "$kinhin_stage" \
    && { [ -z "${4:-}" ] || kinhin_as "${3%%:*}" sh -c 'find "$1" -type l | while IFS= read -r l; do t="$(readlink "$l")"; case "$t" in "$3"|"$3"/*) ;; "$2"/*) ln -sfn "$3/${t#"$2"/}" "$l" || exit 1 ;; esac; done' sh "$kinhin_stage" "$4" "$5"; }; then
    if [ "$(uname -s)" = Linux ]; then
      $kinhin_sudo mv -T "$kinhin_stage" "$2" && return 0
    else
      $kinhin_sudo mv "$kinhin_stage" "$2" && return 0
    fi
  fi
  $kinhin_sudo rm -rf "$kinhin_stage"
  echo "kinhin: could not copy $1 to $2" >&2
  return 1
}
kinhin_cache_dirs() {
  [ -n "${KINHIN_CACHE_MOUNT:-}" ] || return 0
  for kinhin_cvar in ${KINHIN_FORWARD_ENV:-}; do
    eval "kinhin_cval=\"\${$kinhin_cvar:-}\""
    case "$kinhin_cval" in "$KINHIN_CACHE_MOUNT"/*) ;; *) continue ;; esac
    $kinhin_sudo chmod 1777 "$kinhin_cval" 2>/dev/null \
      || echo "kinhin: warning: could not share $kinhin_cval between runner users" >&2
    kinhin_cdir="$kinhin_cval/$1"
    if ! $kinhin_sudo test -e "$kinhin_cdir" && ! $kinhin_sudo test -L "$kinhin_cdir"; then
      if $kinhin_sudo mkdir "$kinhin_cdir" 2>/dev/null && ! $kinhin_sudo chown "$1" "$kinhin_cdir" 2>/dev/null; then
        $kinhin_sudo rmdir "$kinhin_cdir" 2>/dev/null || true
      fi
    fi
    if ! $kinhin_sudo test -e "$kinhin_cdir" && ! $kinhin_sudo test -L "$kinhin_cdir"; then
      echo "kinhin: warning: $1 has no $kinhin_cvar cache directory" >&2
    elif $kinhin_sudo test -L "$kinhin_cdir" || ! $kinhin_sudo test -d "$kinhin_cdir" \
      || [ "$(kinhin_owner_of "$kinhin_cdir")" != "$1" ]; then
      echo "kinhin: $kinhin_cdir is not a directory owned by $1; refusing it as its $kinhin_cvar cache" >&2
      return 1
    fi
  done
  kinhin_fvm_cache "$1"
}
kinhin_owner_of() {
  if [ "$(uname -s)" = Linux ]; then $kinhin_sudo stat -c %U "$1"; else $kinhin_sudo stat -f %Su "$1"; fi
}
kinhin_fvm_cache() {
  case "${FVM_CACHE_PATH:-}" in "${KINHIN_CACHE_MOUNT:-/nonexistent-kinhin}"/*) ;; *) return 0 ;; esac
  kinhin_fdir="$FVM_CACHE_PATH/$1"
  $kinhin_sudo test -d "$kinhin_fdir" || return 0
  kinhin_fowner="$(kinhin_owner_of "$FVM_CACHE_PATH")"
  if [ -d "$FVM_CACHE_PATH/versions" ] && [ "$(kinhin_owner_of "$FVM_CACHE_PATH/versions")" = "$kinhin_fowner" ] \
    && ! $kinhin_sudo test -e "$kinhin_fdir/versions" && ! $kinhin_sudo test -L "$kinhin_fdir/versions"; then
    kinhin_copy_private "$FVM_CACHE_PATH/versions" "$kinhin_fdir/versions" "$1" "$FVM_CACHE_PATH" "$kinhin_fdir" \
      || return 1
  fi
  if [ -L "$FVM_CACHE_PATH/default" ] && [ "$(kinhin_owner_of "$FVM_CACHE_PATH/default")" = "$kinhin_fowner" ] \
    && ! $kinhin_sudo test -e "$kinhin_fdir/default" && ! $kinhin_sudo test -L "$kinhin_fdir/default"; then
    kinhin_ftarget="$(readlink "$FVM_CACHE_PATH/default")"
    case "$kinhin_ftarget" in
      "$FVM_CACHE_PATH"/*) kinhin_ftarget="$kinhin_fdir/${kinhin_ftarget#"$FVM_CACHE_PATH"/}" ;;
    esac
    kinhin_as "$1" ln -s "$kinhin_ftarget" "$kinhin_fdir/default" || return 1
  fi
}
kinhin_rehome() {
  kinhin_r="$1"
  if [ -n "$kinhin_template_home" ] && [ "$kinhin_template_home" != / ]; then
    case "$kinhin_r" in
      "$kinhin_template_home"/*) kinhin_r="$kinhin_home/${kinhin_r#"$kinhin_template_home"/}" ;;
    esac
  fi
  if [ -n "$kinhin_flutter_bin" ]; then
    case "$kinhin_r" in
      "$kinhin_flutter_sdk"/bin|"$kinhin_flutter_sdk"/bin/*)
        kinhin_r="$kinhin_home/.kinhin-flutter${kinhin_r#"$kinhin_flutter_sdk"}" ;;
    esac
  fi
  printf '%s' "$kinhin_r"
}
kinhin_as() {
  kinhin_user="$1"
  shift
  kinhin_home="$(kinhin_home_of "$kinhin_user")"
  kinhin_flutter_bin=""
  if [ "$(uname -s)" = Linux ] && [ -x "$kinhin_flutter_sdk/bin/flutter" ]; then
    kinhin_flutter_bin="$kinhin_home/.kinhin-flutter/bin"
  fi
  kinhin_path=""
  kinhin_flutter_seen=""
  while IFS= read -r kinhin_entry; do
    kinhin_entry="$(kinhin_rehome "$kinhin_entry")"
    if [ -n "$kinhin_flutter_bin" ] && [ "$kinhin_entry" = "$kinhin_flutter_bin" ]; then kinhin_flutter_seen=1; fi
    kinhin_path="${kinhin_path:+$kinhin_path:}$kinhin_entry"
  done <<< "$(printf '%s' "$PATH" | tr ':' '\n')"
  if [ -n "$kinhin_flutter_bin" ] && [ -z "$kinhin_flutter_seen" ]; then
    kinhin_path="$kinhin_flutter_bin${kinhin_path:+:$kinhin_path}"
  fi
  for kinhin_gem_bin in "$kinhin_template_home"/.gem/ruby/*/bin "$kinhin_template_home"/.local/share/gem/ruby/*/bin; do
    [ -d "$kinhin_gem_bin" ] || continue
    kinhin_gem_bin="$(kinhin_rehome "$kinhin_gem_bin")"
    case ":$kinhin_path:" in *":$kinhin_gem_bin:"*) ;; *) kinhin_path="$kinhin_gem_bin${kinhin_path:+:$kinhin_path}" ;; esac
  done
  for kinhin_var in ${KINHIN_FORWARD_ENV:-}; do
    eval "kinhin_isset=\${$kinhin_var+x}"
    if [ -n "$kinhin_isset" ]; then
      eval "kinhin_val=\$$kinhin_var"
      case "$kinhin_val" in
        "${KINHIN_CACHE_MOUNT:-/nonexistent-kinhin}"/*) kinhin_val="$kinhin_val/$kinhin_user" ;;
        *) kinhin_val="$(kinhin_rehome "$kinhin_val")" ;;
      esac
      set -- "$kinhin_var=$kinhin_val" "$@"
    fi
  done
  set -- env HOME="$kinhin_home" PATH="$kinhin_path" MISE_DATA_DIR="$kinhin_home/.local/share/mise" MISE_CONFIG_DIR="$kinhin_home/.config/mise" RUSTUP_HOME="$kinhin_home/.rustup" CARGO_HOME="$kinhin_home/.cargo" "$@"
  if [ -n "${kinhin_sandboxed:-}" ]; then
    $kinhin_sudo unshare --mount --pid --ipc --fork --kill-child --mount-proc -- \
      sh -c "$kinhin_sandbox_init" kinhin-sandbox "$kinhin_user" "$@"
  elif [ "$(uname -s)" = Linux ]; then
    $kinhin_sudo runuser -u "$kinhin_user" -- "$@"
  else
    kinhin_uid="$(id -u "$kinhin_user")" || return 1
    $kinhin_sudo launchctl asuser "$kinhin_uid" sudo -H -u "$kinhin_user" -- "$@"
  fi
}
# Prepare every runner's directory before any runner starts.
if ! id kinhin-r1 >/dev/null 2>&1; then
  if [ "$(uname -s)" = Linux ]; then
    $kinhin_sudo useradd -m -U -s /bin/bash kinhin-r1
  else
    if [ -n "$(dscl . -search /Users UniqueID 601)" ]; then
      echo "kinhin: user id 601 is already taken; cannot create the kinhin-r1 user" >&2
      exit 1
    fi
    if ! dscl . -read /Groups/kinhin-r1 >/dev/null 2>&1; then
      if [ -n "$(dscl . -search /Groups PrimaryGroupID 601)" ]; then
        echo "kinhin: group id 601 is already taken; cannot create the kinhin-r1 group" >&2
        exit 1
      fi
      $kinhin_sudo dscl . -create /Groups/kinhin-r1
      $kinhin_sudo dscl . -create /Groups/kinhin-r1 PrimaryGroupID 601
      $kinhin_sudo dscl . -create /Groups/kinhin-r1 RealName 'kinhin runner 1'
    fi
    $kinhin_sudo dscl . -create /Users/kinhin-r1
    $kinhin_sudo dscl . -create /Users/kinhin-r1 UserShell /bin/bash
    $kinhin_sudo dscl . -create /Users/kinhin-r1 RealName 'kinhin runner 1'
    $kinhin_sudo dscl . -create /Users/kinhin-r1 UniqueID 601
    $kinhin_sudo dscl . -create /Users/kinhin-r1 PrimaryGroupID 601
    $kinhin_sudo dscl . -create /Users/kinhin-r1 NFSHomeDirectory /Users/kinhin-r1
    $kinhin_sudo dscl . -create /Users/kinhin-r1 IsHidden 1
    $kinhin_sudo mkdir -p /Users/kinhin-r1
    $kinhin_sudo chown kinhin-r1:kinhin-r1 /Users/kinhin-r1
  fi
fi
$kinhin_sudo chmod 0700 "$(kinhin_home_of kinhin-r1)"
if [ "$(uname -s)" != Linux ]; then
  kinhin_keychain="$(kinhin_home_of kinhin-r1)/Library/Keychains/kinhin.keychain-db"
  if ! kinhin_as kinhin-r1 security default-keychain -d user >/dev/null 2>&1; then
    if ! { kinhin_as kinhin-r1 mkdir -p "$(dirname "$kinhin_keychain")" \
        "$(kinhin_home_of kinhin-r1)/Library/Preferences" \
      && { $kinhin_sudo test -f "$kinhin_keychain" \
        || kinhin_as kinhin-r1 security create-keychain -p "" "$kinhin_keychain"; } \
      && kinhin_as kinhin-r1 security set-keychain-settings "$kinhin_keychain" \
      && kinhin_as kinhin-r1 security list-keychains -d user -s "$kinhin_keychain" \
      && kinhin_as kinhin-r1 security default-keychain -d user -s "$kinhin_keychain" \
      && kinhin_as kinhin-r1 security default-keychain -d user >/dev/null 2>&1; }; then
      echo 'kinhin: warning: could not give kinhin-r1 a keychain; a job that uses the Keychain will hang' >&2
    fi
  fi
  if $kinhin_sudo test -f "$kinhin_keychain" \
    && ! kinhin_as kinhin-r1 security unlock-keychain -p "" "$kinhin_keychain"; then
    echo 'kinhin: warning: could not give kinhin-r1 a keychain; a job that uses the Keychain will hang' >&2
  fi
fi
if [ "$(uname -s)" != Linux ]; then
  kinhin_uid="$(id -u kinhin-r1)"
  if ! $kinhin_sudo launchctl print "user/$kinhin_uid/dev.kinhin.pboard" >/dev/null 2>&1; then
    if ! { $kinhin_sudo sh -c 'printf "%s" "$1" > "$2"' sh '<plist version="1.0"><dict><key>Label</key><string>dev.kinhin.pboard</string><key>ProgramArguments</key><array><string>/usr/libexec/pboard</string></array><key>MachServices</key><dict><key>com.apple.pasteboard.1</key><true/></dict><key>LimitLoadToSessionType</key><string>Background</string></dict></plist>' /private/var/db/dev.kinhin.pboard.plist \
      && $kinhin_sudo chmod 0644 /private/var/db/dev.kinhin.pboard.plist \
      && $kinhin_sudo launchctl bootstrap "user/$kinhin_uid" /private/var/db/dev.kinhin.pboard.plist; }; then
      echo 'kinhin: warning: could not give kinhin-r1 a pasteboard; a job that uses the clipboard will fail' >&2
    fi
  fi
fi
if [ "$(uname -s)" = Linux ] && [ -z "${KINHIN_NO_DOCKER_GROUP:-}" ]; then
  if getent group docker >/dev/null 2>&1; then
    $kinhin_sudo usermod -aG docker kinhin-r1
  fi
  if [ -S /var/run/docker.sock ]; then
    kinhin_sock_group="$(getent group "$(stat -c %g /var/run/docker.sock)" | cut -d: -f1 || true)"
    if [ -n "$kinhin_sock_group" ] && [ "$kinhin_sock_group" != root ]; then
      $kinhin_sudo usermod -aG "$kinhin_sock_group" kinhin-r1
    fi
  fi
fi
kinhin_visudo=""
if command -v visudo >/dev/null 2>&1; then
  kinhin_visudo="$(command -v visudo)"
elif [ -x /usr/sbin/visudo ]; then
  kinhin_visudo=/usr/sbin/visudo
fi
if [ -z "$kinhin_visudo" ]; then
  echo "kinhin: warning: sudo is not installed in this guest; runner_user_sudo has no effect for kinhin-r1" >&2
else
  $kinhin_sudo rm -f "$kinhin_template_home/.kinhin-sudoers-1"
  (umask 077; printf '%s ALL=(ALL) NOPASSWD: ALL\n' kinhin-r1 > "$kinhin_template_home/.kinhin-sudoers-1")
  $kinhin_sudo chown 0:0 "$kinhin_template_home/.kinhin-sudoers-1"
  $kinhin_sudo chmod 0440 "$kinhin_template_home/.kinhin-sudoers-1"
  if ! $kinhin_sudo "$kinhin_visudo" -cf "$kinhin_template_home/.kinhin-sudoers-1" >/dev/null; then
    $kinhin_sudo rm -f "$kinhin_template_home/.kinhin-sudoers-1"
    echo "kinhin: the sudoers entry for kinhin-r1 failed visudo -c" >&2
    exit 1
  fi
  $kinhin_sudo mkdir -p /etc/sudoers.d
  $kinhin_sudo mv -f "$kinhin_template_home/.kinhin-sudoers-1" /etc/sudoers.d/kinhin-r1
fi
if [ "$(uname -s)" = Linux ]; then runner_group="$(id -gn)"; else runner_group=kinhin-r1; fi
kinhin_user_home="$(kinhin_home_of kinhin-r1)"
for kinhin_rel in .local/share/mise .local/state/mise .config/mise .rustup .cargo/bin .cargo/env .gem .local/share/gem fvm .docker/buildx/instances/kinhin .docker/contexts/meta/8dd62385d58987c973e20f07afc7d84500728e3d75bbf83ea5500387733088e3 .docker/contexts/tls/8dd62385d58987c973e20f07afc7d84500728e3d75bbf83ea5500387733088e3; do
  if [ -e "$kinhin_template_home/$kinhin_rel" ] && ! $kinhin_sudo test -e "$kinhin_user_home/$kinhin_rel"; then
    kinhin_no_symlink "$kinhin_user_home" "$kinhin_rel"
    kinhin_as kinhin-r1 mkdir -p "$(dirname "$kinhin_user_home/$kinhin_rel")"
    kinhin_no_symlink "$kinhin_user_home" "$kinhin_rel"
    kinhin_copy_private "$kinhin_template_home/$kinhin_rel" "$kinhin_user_home/$kinhin_rel" kinhin-r1:"$runner_group" \
      "$kinhin_template_home" "$kinhin_user_home"
  fi
done
: "${kinhin_flutter_rev_dir:=/var/lib/kinhin/flutter-rev}"
if [ "$(uname -s)" = Linux ] && [ -x "$kinhin_flutter_sdk/bin/flutter" ]; then
  kinhin_sdk_rev="$(git -c safe.directory='*' -C "$kinhin_flutter_sdk" rev-parse HEAD 2>/dev/null || true)"
  kinhin_rev_file="$kinhin_flutter_rev_dir/kinhin-r1"
  kinhin_copy_rev="$($kinhin_sudo cat "$kinhin_rev_file" 2>/dev/null || true)"
  if ! $kinhin_sudo test -e "$kinhin_user_home/.kinhin-flutter" || { [ -n "$kinhin_sdk_rev" ] && [ "$kinhin_copy_rev" != "$kinhin_sdk_rev" ]; }; then
    kinhin_no_symlink "$kinhin_user_home" .kinhin-flutter
    kinhin_no_symlink "$kinhin_user_home" .kinhin-flutter.new
    kinhin_no_symlink "$kinhin_user_home" .kinhin-flutter.old
    # The new SDK is built beside the old one, so a job still using the old one keeps it until the swap.
    $kinhin_sudo rm -rf "$kinhin_user_home/.kinhin-flutter.new"
    kinhin_copy_private "$kinhin_flutter_sdk" "$kinhin_user_home/.kinhin-flutter.new" kinhin-r1:"$runner_group" \
      || { echo "kinhin: could not copy the Flutter SDK for kinhin-r1" >&2; exit 1; }
    $kinhin_sudo rm -rf "$kinhin_user_home/.kinhin-flutter.old"
    if $kinhin_sudo test -e "$kinhin_user_home/.kinhin-flutter"; then
      $kinhin_sudo mv -T "$kinhin_user_home/.kinhin-flutter" "$kinhin_user_home/.kinhin-flutter.old"
    fi
    $kinhin_sudo mv -T "$kinhin_user_home/.kinhin-flutter.new" "$kinhin_user_home/.kinhin-flutter"
    $kinhin_sudo rm -rf "$kinhin_user_home/.kinhin-flutter.old"
    # Root writes the revision into a directory no runner user can write, so no symlink can redirect it.
    if [ -n "$kinhin_sdk_rev" ]; then
      $kinhin_sudo mkdir -p "$kinhin_flutter_rev_dir"
      $kinhin_sudo sh -c 'printf "%s\n" "$1" > "$2"' sh "$kinhin_sdk_rev" "$kinhin_rev_file"
    fi
  fi
fi
kinhin_cache_dirs kinhin-r1 || exit 1
if [ ! -x '/opt/actions-runner-1/config.sh' ]; then
$kinhin_sudo rm -rf '/opt/actions-runner-1'
$kinhin_sudo mkdir -p '/opt/actions-runner-1'
$kinhin_sudo cp -a "$HOME"/'actions-runner/.' '/opt/actions-runner-1'/ 2>/dev/null || {
# No runner template in this guest: download runner v2.325.0 instead of aborting.
rm -rf "$kinhin_template_home/.kinhin-runner-download-1"
mkdir -p "$kinhin_template_home/.kinhin-runner-download-1"
cd "$kinhin_template_home/.kinhin-runner-download-1"
if [ "$(uname -s)" = Linux ]; then
curl --proto-redir '=https' --tlsv1.2 -fsSL 'https://github.com/actions/runner/releases/download/v2.325.0/actions-runner-linux-arm64-2.325.0.tar.gz' -o 'runner.tar.gz'
expected="$(curl --proto-redir '=https' --tlsv1.2 -fsSL 'https://api.github.com/repos/actions/runner/releases/tags/v2.325.0' | grep -o 'BEGIN SHA linux-arm64 -->[0-9a-f]*' | head -1 | sed 's/.*-->//' || true)"
if [ -z "$expected" ]; then
  echo "error: could not determine the published SHA-256 for runner.tar.gz; refusing to install" >&2
  rm -f 'runner.tar.gz'
  exit 1
fi
if command -v sha256sum >/dev/null 2>&1; then
  actual="$(sha256sum 'runner.tar.gz' | cut -d' ' -f1)"
else
  actual="$(shasum -a 256 'runner.tar.gz' | cut -d' ' -f1)"
fi
if [ "$actual" != "$expected" ]; then
  echo "error: SHA-256 mismatch for runner.tar.gz (expected $expected, got $actual)" >&2
  rm -f 'runner.tar.gz'
  exit 1
fi
else
curl --proto-redir '=https' --tlsv1.2 -fsSL 'https://github.com/actions/runner/releases/download/v2.325.0/actions-runner-osx-arm64-2.325.0.tar.gz' -o 'runner.tar.gz'
expected="$(curl --proto-redir '=https' --tlsv1.2 -fsSL 'https://api.github.com/repos/actions/runner/releases/tags/v2.325.0' | grep -o 'BEGIN SHA osx-arm64 -->[0-9a-f]*' | head -1 | sed 's/.*-->//' || true)"
if [ -z "$expected" ]; then
  echo "error: could not determine the published SHA-256 for runner.tar.gz; refusing to install" >&2
  rm -f 'runner.tar.gz'
  exit 1
fi
if command -v sha256sum >/dev/null 2>&1; then
  actual="$(sha256sum 'runner.tar.gz' | cut -d' ' -f1)"
else
  actual="$(shasum -a 256 'runner.tar.gz' | cut -d' ' -f1)"
fi
if [ "$actual" != "$expected" ]; then
  echo "error: SHA-256 mismatch for runner.tar.gz (expected $expected, got $actual)" >&2
  rm -f 'runner.tar.gz'
  exit 1
fi
fi
tar xzf runner.tar.gz
rm -f runner.tar.gz
cd - >/dev/null
$kinhin_sudo cp -a "$kinhin_template_home/.kinhin-runner-download-1"/. '/opt/actions-runner-1'/
rm -rf "$kinhin_template_home/.kinhin-runner-download-1"
}
$kinhin_sudo rm -f '/opt/actions-runner-1'/.runner '/opt/actions-runner-1'/.runner_migrated '/opt/actions-runner-1'/.credentials '/opt/actions-runner-1'/.credentials_migrated '/opt/actions-runner-1'/.credentials_rsaparams
fi
$kinhin_sudo mkdir -p '/opt/actions-runner-1'
$kinhin_sudo chown -R kinhin-r1:"$runner_group" '/opt/actions-runner-1'
$kinhin_sudo chmod 0750 '/opt/actions-runner-1'
if [ "$(uname -s)" != Linux ] && [ "$(id -u)" -ne 0 ]; then
  $kinhin_sudo chmod -N '/opt/actions-runner-1'
  $kinhin_sudo chmod +a "user:$(id -un) allow list,search,readattr,readextattr,readsecurity" '/opt/actions-runner-1'
fi
if ! id kinhin-r2 >/dev/null 2>&1; then
  if [ "$(uname -s)" = Linux ]; then
    $kinhin_sudo useradd -m -U -s /bin/bash kinhin-r2
  else
    if [ -n "$(dscl . -search /Users UniqueID 602)" ]; then
      echo "kinhin: user id 602 is already taken; cannot create the kinhin-r2 user" >&2
      exit 1
    fi
    if ! dscl . -read /Groups/kinhin-r2 >/dev/null 2>&1; then
      if [ -n "$(dscl . -search /Groups PrimaryGroupID 602)" ]; then
        echo "kinhin: group id 602 is already taken; cannot create the kinhin-r2 group" >&2
        exit 1
      fi
      $kinhin_sudo dscl . -create /Groups/kinhin-r2
      $kinhin_sudo dscl . -create /Groups/kinhin-r2 PrimaryGroupID 602
      $kinhin_sudo dscl . -create /Groups/kinhin-r2 RealName 'kinhin runner 2'
    fi
    $kinhin_sudo dscl . -create /Users/kinhin-r2
    $kinhin_sudo dscl . -create /Users/kinhin-r2 UserShell /bin/bash
    $kinhin_sudo dscl . -create /Users/kinhin-r2 RealName 'kinhin runner 2'
    $kinhin_sudo dscl . -create /Users/kinhin-r2 UniqueID 602
    $kinhin_sudo dscl . -create /Users/kinhin-r2 PrimaryGroupID 602
    $kinhin_sudo dscl . -create /Users/kinhin-r2 NFSHomeDirectory /Users/kinhin-r2
    $kinhin_sudo dscl . -create /Users/kinhin-r2 IsHidden 1
    $kinhin_sudo mkdir -p /Users/kinhin-r2
    $kinhin_sudo chown kinhin-r2:kinhin-r2 /Users/kinhin-r2
  fi
fi
$kinhin_sudo chmod 0700 "$(kinhin_home_of kinhin-r2)"
if [ "$(uname -s)" != Linux ]; then
  kinhin_keychain="$(kinhin_home_of kinhin-r2)/Library/Keychains/kinhin.keychain-db"
  if ! kinhin_as kinhin-r2 security default-keychain -d user >/dev/null 2>&1; then
    if ! { kinhin_as kinhin-r2 mkdir -p "$(dirname "$kinhin_keychain")" \
        "$(kinhin_home_of kinhin-r2)/Library/Preferences" \
      && { $kinhin_sudo test -f "$kinhin_keychain" \
        || kinhin_as kinhin-r2 security create-keychain -p "" "$kinhin_keychain"; } \
      && kinhin_as kinhin-r2 security set-keychain-settings "$kinhin_keychain" \
      && kinhin_as kinhin-r2 security list-keychains -d user -s "$kinhin_keychain" \
      && kinhin_as kinhin-r2 security default-keychain -d user -s "$kinhin_keychain" \
      && kinhin_as kinhin-r2 security default-keychain -d user >/dev/null 2>&1; }; then
      echo 'kinhin: warning: could not give kinhin-r2 a keychain; a job that uses the Keychain will hang' >&2
    fi
  fi
  if $kinhin_sudo test -f "$kinhin_keychain" \
    && ! kinhin_as kinhin-r2 security unlock-keychain -p "" "$kinhin_keychain"; then
    echo 'kinhin: warning: could not give kinhin-r2 a keychain; a job that uses the Keychain will hang' >&2
  fi
fi
if [ "$(uname -s)" != Linux ]; then
  kinhin_uid="$(id -u kinhin-r2)"
  if ! $kinhin_sudo launchctl print "user/$kinhin_uid/dev.kinhin.pboard" >/dev/null 2>&1; then
    if ! { $kinhin_sudo sh -c 'printf "%s" "$1" > "$2"' sh '<plist version="1.0"><dict><key>Label</key><string>dev.kinhin.pboard</string><key>ProgramArguments</key><array><string>/usr/libexec/pboard</string></array><key>MachServices</key><dict><key>com.apple.pasteboard.1</key><true/></dict><key>LimitLoadToSessionType</key><string>Background</string></dict></plist>' /private/var/db/dev.kinhin.pboard.plist \
      && $kinhin_sudo chmod 0644 /private/var/db/dev.kinhin.pboard.plist \
      && $kinhin_sudo launchctl bootstrap "user/$kinhin_uid" /private/var/db/dev.kinhin.pboard.plist; }; then
      echo 'kinhin: warning: could not give kinhin-r2 a pasteboard; a job that uses the clipboard will fail' >&2
    fi
  fi
fi
if [ "$(uname -s)" = Linux ] && [ -z "${KINHIN_NO_DOCKER_GROUP:-}" ]; then
  if getent group docker >/dev/null 2>&1; then
    $kinhin_sudo usermod -aG docker kinhin-r2
  fi
  if [ -S /var/run/docker.sock ]; then
    kinhin_sock_group="$(getent group "$(stat -c %g /var/run/docker.sock)" | cut -d: -f1 || true)"
    if [ -n "$kinhin_sock_group" ] && [ "$kinhin_sock_group" != root ]; then
      $kinhin_sudo usermod -aG "$kinhin_sock_group" kinhin-r2
    fi
  fi
fi
kinhin_visudo=""
if command -v visudo >/dev/null 2>&1; then
  kinhin_visudo="$(command -v visudo)"
elif [ -x /usr/sbin/visudo ]; then
  kinhin_visudo=/usr/sbin/visudo
fi
if [ -z "$kinhin_visudo" ]; then
  echo "kinhin: warning: sudo is not installed in this guest; runner_user_sudo has no effect for kinhin-r2" >&2
else
  $kinhin_sudo rm -f "$kinhin_template_home/.kinhin-sudoers-2"
  (umask 077; printf '%s ALL=(ALL) NOPASSWD: ALL\n' kinhin-r2 > "$kinhin_template_home/.kinhin-sudoers-2")
  $kinhin_sudo chown 0:0 "$kinhin_template_home/.kinhin-sudoers-2"
  $kinhin_sudo chmod 0440 "$kinhin_template_home/.kinhin-sudoers-2"
  if ! $kinhin_sudo "$kinhin_visudo" -cf "$kinhin_template_home/.kinhin-sudoers-2" >/dev/null; then
    $kinhin_sudo rm -f "$kinhin_template_home/.kinhin-sudoers-2"
    echo "kinhin: the sudoers entry for kinhin-r2 failed visudo -c" >&2
    exit 1
  fi
  $kinhin_sudo mkdir -p /etc/sudoers.d
  $kinhin_sudo mv -f "$kinhin_template_home/.kinhin-sudoers-2" /etc/sudoers.d/kinhin-r2
fi
if [ "$(uname -s)" = Linux ]; then runner_group="$(id -gn)"; else runner_group=kinhin-r2; fi
kinhin_user_home="$(kinhin_home_of kinhin-r2)"
for kinhin_rel in .local/share/mise .local/state/mise .config/mise .rustup .cargo/bin .cargo/env .gem .local/share/gem fvm .docker/buildx/instances/kinhin .docker/contexts/meta/8dd62385d58987c973e20f07afc7d84500728e3d75bbf83ea5500387733088e3 .docker/contexts/tls/8dd62385d58987c973e20f07afc7d84500728e3d75bbf83ea5500387733088e3; do
  if [ -e "$kinhin_template_home/$kinhin_rel" ] && ! $kinhin_sudo test -e "$kinhin_user_home/$kinhin_rel"; then
    kinhin_no_symlink "$kinhin_user_home" "$kinhin_rel"
    kinhin_as kinhin-r2 mkdir -p "$(dirname "$kinhin_user_home/$kinhin_rel")"
    kinhin_no_symlink "$kinhin_user_home" "$kinhin_rel"
    kinhin_copy_private "$kinhin_template_home/$kinhin_rel" "$kinhin_user_home/$kinhin_rel" kinhin-r2:"$runner_group" \
      "$kinhin_template_home" "$kinhin_user_home"
  fi
done
: "${kinhin_flutter_rev_dir:=/var/lib/kinhin/flutter-rev}"
if [ "$(uname -s)" = Linux ] && [ -x "$kinhin_flutter_sdk/bin/flutter" ]; then
  kinhin_sdk_rev="$(git -c safe.directory='*' -C "$kinhin_flutter_sdk" rev-parse HEAD 2>/dev/null || true)"
  kinhin_rev_file="$kinhin_flutter_rev_dir/kinhin-r2"
  kinhin_copy_rev="$($kinhin_sudo cat "$kinhin_rev_file" 2>/dev/null || true)"
  if ! $kinhin_sudo test -e "$kinhin_user_home/.kinhin-flutter" || { [ -n "$kinhin_sdk_rev" ] && [ "$kinhin_copy_rev" != "$kinhin_sdk_rev" ]; }; then
    kinhin_no_symlink "$kinhin_user_home" .kinhin-flutter
    kinhin_no_symlink "$kinhin_user_home" .kinhin-flutter.new
    kinhin_no_symlink "$kinhin_user_home" .kinhin-flutter.old
    # The new SDK is built beside the old one, so a job still using the old one keeps it until the swap.
    $kinhin_sudo rm -rf "$kinhin_user_home/.kinhin-flutter.new"
    kinhin_copy_private "$kinhin_flutter_sdk" "$kinhin_user_home/.kinhin-flutter.new" kinhin-r2:"$runner_group" \
      || { echo "kinhin: could not copy the Flutter SDK for kinhin-r2" >&2; exit 1; }
    $kinhin_sudo rm -rf "$kinhin_user_home/.kinhin-flutter.old"
    if $kinhin_sudo test -e "$kinhin_user_home/.kinhin-flutter"; then
      $kinhin_sudo mv -T "$kinhin_user_home/.kinhin-flutter" "$kinhin_user_home/.kinhin-flutter.old"
    fi
    $kinhin_sudo mv -T "$kinhin_user_home/.kinhin-flutter.new" "$kinhin_user_home/.kinhin-flutter"
    $kinhin_sudo rm -rf "$kinhin_user_home/.kinhin-flutter.old"
    # Root writes the revision into a directory no runner user can write, so no symlink can redirect it.
    if [ -n "$kinhin_sdk_rev" ]; then
      $kinhin_sudo mkdir -p "$kinhin_flutter_rev_dir"
      $kinhin_sudo sh -c 'printf "%s\n" "$1" > "$2"' sh "$kinhin_sdk_rev" "$kinhin_rev_file"
    fi
  fi
fi
kinhin_cache_dirs kinhin-r2 || exit 1
if [ ! -x '/opt/actions-runner-2/config.sh' ]; then
$kinhin_sudo rm -rf '/opt/actions-runner-2'
$kinhin_sudo mkdir -p '/opt/actions-runner-2'
$kinhin_sudo cp -a "$HOME"/'actions-runner/.' '/opt/actions-runner-2'/ 2>/dev/null || {
# No runner template in this guest: download runner v2.325.0 instead of aborting.
rm -rf "$kinhin_template_home/.kinhin-runner-download-2"
mkdir -p "$kinhin_template_home/.kinhin-runner-download-2"
cd "$kinhin_template_home/.kinhin-runner-download-2"
if [ "$(uname -s)" = Linux ]; then
curl --proto-redir '=https' --tlsv1.2 -fsSL 'https://github.com/actions/runner/releases/download/v2.325.0/actions-runner-linux-arm64-2.325.0.tar.gz' -o 'runner.tar.gz'
expected="$(curl --proto-redir '=https' --tlsv1.2 -fsSL 'https://api.github.com/repos/actions/runner/releases/tags/v2.325.0' | grep -o 'BEGIN SHA linux-arm64 -->[0-9a-f]*' | head -1 | sed 's/.*-->//' || true)"
if [ -z "$expected" ]; then
  echo "error: could not determine the published SHA-256 for runner.tar.gz; refusing to install" >&2
  rm -f 'runner.tar.gz'
  exit 1
fi
if command -v sha256sum >/dev/null 2>&1; then
  actual="$(sha256sum 'runner.tar.gz' | cut -d' ' -f1)"
else
  actual="$(shasum -a 256 'runner.tar.gz' | cut -d' ' -f1)"
fi
if [ "$actual" != "$expected" ]; then
  echo "error: SHA-256 mismatch for runner.tar.gz (expected $expected, got $actual)" >&2
  rm -f 'runner.tar.gz'
  exit 1
fi
else
curl --proto-redir '=https' --tlsv1.2 -fsSL 'https://github.com/actions/runner/releases/download/v2.325.0/actions-runner-osx-arm64-2.325.0.tar.gz' -o 'runner.tar.gz'
expected="$(curl --proto-redir '=https' --tlsv1.2 -fsSL 'https://api.github.com/repos/actions/runner/releases/tags/v2.325.0' | grep -o 'BEGIN SHA osx-arm64 -->[0-9a-f]*' | head -1 | sed 's/.*-->//' || true)"
if [ -z "$expected" ]; then
  echo "error: could not determine the published SHA-256 for runner.tar.gz; refusing to install" >&2
  rm -f 'runner.tar.gz'
  exit 1
fi
if command -v sha256sum >/dev/null 2>&1; then
  actual="$(sha256sum 'runner.tar.gz' | cut -d' ' -f1)"
else
  actual="$(shasum -a 256 'runner.tar.gz' | cut -d' ' -f1)"
fi
if [ "$actual" != "$expected" ]; then
  echo "error: SHA-256 mismatch for runner.tar.gz (expected $expected, got $actual)" >&2
  rm -f 'runner.tar.gz'
  exit 1
fi
fi
tar xzf runner.tar.gz
rm -f runner.tar.gz
cd - >/dev/null
$kinhin_sudo cp -a "$kinhin_template_home/.kinhin-runner-download-2"/. '/opt/actions-runner-2'/
rm -rf "$kinhin_template_home/.kinhin-runner-download-2"
}
$kinhin_sudo rm -f '/opt/actions-runner-2'/.runner '/opt/actions-runner-2'/.runner_migrated '/opt/actions-runner-2'/.credentials '/opt/actions-runner-2'/.credentials_migrated '/opt/actions-runner-2'/.credentials_rsaparams
fi
$kinhin_sudo mkdir -p '/opt/actions-runner-2'
$kinhin_sudo chown -R kinhin-r2:"$runner_group" '/opt/actions-runner-2'
$kinhin_sudo chmod 0750 '/opt/actions-runner-2'
if [ "$(uname -s)" != Linux ] && [ "$(id -u)" -ne 0 ]; then
  $kinhin_sudo chmod -N '/opt/actions-runner-2'
  $kinhin_sudo chmod +a "user:$(id -un) allow list,search,readattr,readextattr,readsecurity" '/opt/actions-runner-2'
fi
cd '/opt/actions-runner-1'
rm -f "$kinhin_template_home/.kinhin-stage-1"
(umask 077; printf '%s' 'eyJhIjo1fQ==' > "$kinhin_template_home/.kinhin-stage-1")
if ! kinhin_as kinhin-r1 sh -c 'umask 077; rm -f "$1" && cat > "$1"' sh '/opt/actions-runner-1/.kinhin-jitconfig' < "$kinhin_template_home/.kinhin-stage-1"; then rm -f "$kinhin_template_home/.kinhin-stage-1"; exit 1; fi
rm -f "$kinhin_template_home/.kinhin-stage-1"
# JIT runners are already registered by the scale-set API; config.sh does not take a JIT config.
kinhin_as kinhin-r1 sh -c 'ACTIONS_RUNNER_INPUT_JITCONFIG="$(cat "$1")"; export ACTIONS_RUNNER_INPUT_JITCONFIG; rm -f "$1"; exec ./run.sh > run.log 2>&1 </dev/null' sh '/opt/actions-runner-1/.kinhin-jitconfig' >/dev/null 2>&1 </dev/null &
runner_pid=$!

sleep 2
if ! kill -0 "$runner_pid" 2>/dev/null; then
  echo "runner exited immediately:"
  kinhin_as kinhin-r1 tail -n 20 run.log
  exit 1
fi
echo "runner started"
cd '/opt/actions-runner-2'
rm -f "$kinhin_template_home/.kinhin-stage-2"
(umask 077; printf '%s' 'eyJhIjo2fQ==' > "$kinhin_template_home/.kinhin-stage-2")
if ! kinhin_as kinhin-r2 sh -c 'umask 077; rm -f "$1" && cat > "$1"' sh '/opt/actions-runner-2/.kinhin-jitconfig' < "$kinhin_template_home/.kinhin-stage-2"; then rm -f "$kinhin_template_home/.kinhin-stage-2"; exit 1; fi
rm -f "$kinhin_template_home/.kinhin-stage-2"
# JIT runners are already registered by the scale-set API; config.sh does not take a JIT config.
kinhin_as kinhin-r2 sh -c 'ACTIONS_RUNNER_INPUT_JITCONFIG="$(cat "$1")"; export ACTIONS_RUNNER_INPUT_JITCONFIG; rm -f "$1"; exec ./run.sh > run.log 2>&1 </dev/null' sh '/opt/actions-runner-2/.kinhin-jitconfig' >/dev/null 2>&1 </dev/null &
runner_pid=$!

sleep 2
if ! kill -0 "$runner_pid" 2>/dev/null; then
  echo "runner exited immediately:"
  kinhin_as kinhin-r2 tail -n 20 run.log
  exit 1
fi
echo "runner started"