#!/bin/bash
# kinhin-toolchain: per-job installs from kinhin's toolchain catalog (linux).
# Baked by `kinhin image prepare`; print it on the host with `kinhin toolchains helper`.
set -euo pipefail

KT_VERSION_SENTINEL='__KINHIN_VERSION__'
KT_SPEC_SENTINEL='__KINHIN_SPEC__'
KT_PROVIDERS='node dotnet java erlang'
KT_ORIG_PATH="$PATH"
KT_PERSISTED_PATHS=':'
export PATH="$HOME/.local/share/mise/shims:$PATH"

kt_die() {
  echo "kinhin-toolchain: $*" >&2
  exit 1
}

kt_require_privilege() {
  if [ "$(id -u)" -ne 0 ] && ! sudo -n true >/dev/null 2>&1; then
    echo "kinhin-toolchain: this runner has neither root nor passwordless sudo, so per-job installs cannot run here." >&2
    echo "  The tools must be baked into the image: set toolchains: on the container section or pool," >&2
    echo "  then run 'kinhin image prepare' (it runs as root)." >&2
    echo "  See docs/toolchains.md#which-install-path-fits-your-runner" >&2
    exit 1
  fi
}

kt_usage() {
  cat <<'KT_USAGE'
usage: kinhin-toolchain install <id[@version]>...
       kinhin-toolchain list

Installs catalog toolchains for this job only. Unknown ids pass through to
`mise use --global`. New PATH entries and cache variables are appended to
$GITHUB_PATH / $GITHUB_ENV so later workflow steps see them.
KT_USAGE
}

kt_list() {
  cat <<'KT_LIST'
{{listing}}
KT_LIST
}

# kt_body ID MODE: print the install body (MODE 0 = default, 1 = versioned).
kt_body() {
  case "$1:$2" in
{{bodies}}
  *) return 1 ;;
  esac
}

kt_known() {
  case "$1" in
  {{known}}) return 0 ;;
  *) return 1 ;;
  esac
}

kt_requires() {
  case "$1" in
{{requirements}}
  *) ;;
  esac
}

# The command that shows requirement ID is already installed.
kt_command() {
  case "$1" in
  erlang) echo erl ;;
  *) echo "$1" ;;
  esac
}

kt_cache_vars() {
  case "$1" in
{{cache_variables}}
  *) ;;
  esac
}

# Runs after each body inside its shell: records PATH and cache envs.
KT_EPILOGUE='
printf "%s" "$PATH" > "$KT_STATE/path"
for kt_v in $KT_VARS; do
  if [ -n "${!kt_v:-}" ]; then printf "%s=%s\n" "$kt_v" "${!kt_v}" >> "$KT_STATE/env"; fi
done'

kt_persist() {
  local state="$1" entry line
  if [ -f "$state/path" ]; then
    local IFS=':'
    for entry in $(cat "$state/path"); do
      [ -n "$entry" ] && [ -d "$entry" ] || continue
      case ":$KT_ORIG_PATH:" in *":$entry:"*) continue ;; esac
      case "$KT_PERSISTED_PATHS" in *":$entry:"*) continue ;; esac
      KT_PERSISTED_PATHS="$KT_PERSISTED_PATHS$entry:"
      export PATH="$entry:$PATH"
      if [ -n "${GITHUB_PATH:-}" ]; then printf '%s\n' "$entry" >> "$GITHUB_PATH"; fi
    done
    unset IFS
  fi
  if [ -f "$state/env" ]; then
    while IFS= read -r line; do
      export "${line?}"
      if [ -n "${GITHUB_ENV:-}" ]; then printf '%s\n' "$line" >> "$GITHUB_ENV"; fi
    done < "$state/env"
  fi
}

kt_run() {
  local id="$1" version="$2" spec="$3" body vars state
  if ! kt_known "$id"; then
    body="$(kt_body '*' passthrough)"
    body="${body//$KT_SPEC_SENTINEL/$spec}"
    vars='MISE_CACHE_DIR'
  elif [ -n "$version" ]; then
    body="$(kt_body "$id" 1)" || kt_die "'$id' does not take a version; use plain '$id'"
    body="${body//$KT_VERSION_SENTINEL/$version}"
    vars="$(kt_cache_vars "$id")"
  else
    body="$(kt_body "$id" 0)"
    vars="$(kt_cache_vars "$id")"
  fi
  state="$(mktemp -d)"
  echo "==> kinhin-toolchain: installing $spec" >&2
  if ! KT_STATE="$state" KT_VARS="$vars" KT_SPEC="$spec" bash -c "$body
$KT_EPILOGUE"; then
    rm -rf "$state"
    kt_die "installing '$spec' failed"
  fi
  kt_persist "$state"
  rm -rf "$state"
}

kt_install() {
  [ "$#" -gt 0 ] || kt_die "install needs at least one id (see: kinhin-toolchain list)"
  local spec_re='^[A-Za-z0-9._+:/@-]+$' version_re='^[A-Za-z0-9._+-]+$'
  local spec id version requested=' ' ordered=() rest=() req
  for spec in "$@"; do
    [[ $spec =~ $spec_re ]] || kt_die "invalid spec '$spec'"
    id="${spec%%@*}"
    [ -n "$id" ] || kt_die "invalid spec '$spec'"
    requested="$requested$id "
    # Runtime providers (node, dotnet, java) go first so dependents find them.
    case " $KT_PROVIDERS " in
    *" $id "*) ordered+=("$spec") ;;
    *) rest+=("$spec") ;;
    esac
  done
  for spec in "$@"; do
    id="${spec%%@*}"
    for req in $(kt_requires "$id"); do
      case "$requested" in *" $req "*) continue ;; esac
      command -v "$(kt_command "$req")" >/dev/null 2>&1 \
        || kt_die "'$id' needs $req: add it to the same install (e.g. kinhin-toolchain install $req $spec)"
    done
  done
  for spec in ${ordered[@]+"${ordered[@]}"} ${rest[@]+"${rest[@]}"}; do
    id="${spec%%@*}"
    version=''
    case "$spec" in *@*) version="${spec#*@}" ;; esac
    if kt_known "$id" && [ -n "$version" ]; then
      [[ $version =~ $version_re ]] || kt_die "invalid version '$version' for '$id'"
    fi
    kt_run "$id" "$version" "$spec"
  done
}

case "${1:-}" in
install)
  kt_require_privilege
  shift
  kt_install "$@"
  ;;
list) kt_list ;;
-h | --help | help | '') kt_usage ;;
*)
  kt_usage >&2
  exit 2
  ;;
esac

