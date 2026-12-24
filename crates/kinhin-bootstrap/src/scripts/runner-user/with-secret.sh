{{variable}}="$(cat "$1")" || exit 1
rm -f "$1"
export {{variable}}
shift
{{command}}
