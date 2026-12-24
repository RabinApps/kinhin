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
