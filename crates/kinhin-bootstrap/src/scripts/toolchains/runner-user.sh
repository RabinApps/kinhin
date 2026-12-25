if id -u {{user}} >/dev/null 2>&1; then
runner_group="$(id -gn {{user}})"
{{steps}}
fi
