trap '' HUP
echo $$ > {{pid_file}}
exec >> {{log}} 2>&1 < /dev/null
{{variable}}="$(cat "$1")" || exit 1
rm -f "$1"
export {{variable}}
shift
{{command}}
