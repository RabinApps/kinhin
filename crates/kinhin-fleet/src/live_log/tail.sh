d="$(mktemp -d "${TMPDIR:-/tmp}/kinhin-steptail.XXXXXX")" || exit 0
trap 'rm -rf "$d"' EXIT
# `DEVICE:INODE:LINKS` of a name in this directory, not following a link, and of the file open as stdin.
if stat -c %i / >/dev/null 2>&1; then
  named() { stat -c %d:%i:%h "./$1"; }
  opened() { stat -L -c %d:%i:%h /dev/fd/0; }
else
  named() { stat -f %d:%i:%l "./$1"; }
  opened() { stat -f %d:%i:%l; }
fi
# Copies the bytes of page $1 from $2 to $3, after the header $4. The job can write in its agent's directory, and
# this user can read more than the job can (another runner's directory, say), so a page must be a plain file of
# that very directory. Both are held open before they are checked, so swapping in a link later gains nothing.
page() (
  dir="${1%/*}"; name="${1##*/}"
  case "$dir" in */_diag/pages) sub=_diag/pages ;; *) sub=joblogs ;; esac
  agent="$(cd -P "${dir%/"$sub"}" && /bin/pwd -P)" || exit 1
  cd -P "$dir" && [ "$(/bin/pwd -P)" = "$agent/$sub" ] || exit 1
  exec < "./$name" || exit 1
  id="$(named "$name")"
  case "$id" in *:1) ;; *) exit 1 ;; esac
  [ "$id" = "$(opened)" ] || exit 1
  [ -z "$4" ] || printf '\036%s\n' "$4"
  tail -c +$(($2 + 1)) | head -c $(($3 - $2)) | LC_ALL=C tr -d '\036'
) 2>/dev/null
n=0
last=""
pass=0
while [ "$SECONDS" -lt 21600 ]; do
  for f in "$HOME"/actions-runner*/_diag/pages/*.log /opt/actions-runner*/_diag/pages/*.log \
           "$HOME"/azure-agent/*/_diag/pages/*.log /opt/azure-agent/*/_diag/pages/*.log \
           "$HOME"/azure-agents/*/_diag/pages/*.log /opt/azure-agents/*/_diag/pages/*.log \
           "$HOME"/gitea-runner/run-*/joblogs/*.log /opt/gitea-runner/run-*/joblogs/*.log \
           /opt/kinhin-runners/*/_diag/pages/*.log; do
    [ -f "$f" ] && [ ! -L "$f" ] || continue
    k="$(printf '%s' "$f" | tr '/ ' '__')"
    if [ ! -f "$d/$k.ord" ]; then
      n=$((n + 1))
      echo "$n" > "$d/$k.ord"
      if [ "${RESUME:-0}" = 1 ] && [ "$pass" = 0 ]; then
        wc -c < "$f" | tr -d ' ' > "$d/$k.off"
      else
        echo 0 > "$d/$k.off"
      fi
    fi
    off="$(cat "$d/$k.off")"
    size="$(wc -c < "$f" | tr -d ' ')"
    if [ "$size" -gt "$off" ]; then
      header=""
      # A header only when the file changes: one file's bytes stay contiguous, so a multi-byte
      # character split across two chunks is not cut by a header.
      if [ "$last" != "$f" ]; then
        # The runner (actions-runner is 1, actions-runner-N is N, an Azure agent <name>-rN is N; anything
        # else 1) and the job the page belongs to (the page's name up to the first underscore: the job's timeline id), so several
        # runners on one VM, and the successive jobs of a non-ephemeral runner, stay apart.
        case "$f" in
          */actions-runner-[0-9]*/*) r="${f#*/actions-runner-}"; r="${r%%/*}" ;;
          */azure-agent*/*-r[0-9]*/_diag/*)
            r="${f%/_diag/*}"; r="${r##*-r}" ;;
          *) r=1 ;;
        esac
        # A directory or file name is the job's to choose: only digits (and letters, dashes, dots for the
        # job id) go into the header, never a space, newline or RS that could start another header.
        case "$r" in ""|*[!0-9]*) r=1 ;; esac
        b="${f##*/}"; b="${b%.log}"; b="${b%%_*}"
        b="$(printf '%s' "$b" | LC_ALL=C tr -cd 'A-Za-z0-9.-' | LC_ALL=C cut -c1-64)"
        [ -n "$b" ] || b=x
        header="$(printf 'KINHIN-STEP %s %s %s' "$(cat "$d/$k.ord")" "$r" "$b")"
      fi
      if page "$f" "$off" "$size" "$header"; then
        last="$f"
        echo "$size" > "$d/$k.off"
      fi
    fi
  done
  pass=1
  sleep 1
done
