kinhin_register="$({{command}} 2>&1)" || { printf '%s\n' "$kinhin_register" >&2; exit 1; }
case "$kinhin_register" in
  *'cannot register new runner as ephemeral'*) echo {{refused}} >&2; exit 1 ;;
esac
