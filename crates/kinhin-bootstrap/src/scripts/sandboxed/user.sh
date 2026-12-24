# Runner {{index}} of {{count}}, as {{user}}.
# Registering again: whatever an earlier runner of this user left running goes first.
$kinhin_sudo pkill -KILL -u {{user}} 2>/dev/null || true
$kinhin_sudo rm -rf {{directory}}
$kinhin_sudo mkdir -p {{directory}}
$kinhin_sudo cp {{program}} {{directory}}/
{{set_up}}
