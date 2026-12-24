as_root=""
if [ "$(id -u)" != 0 ] && sudo -n true 2>/dev/null; then as_root="sudo -n"; fi
date +%z
for log in "$HOME"/bitbucket-runners/'kinhin-1-r1'/runner.log /opt/bitbucket-runners/'kinhin-1-r1'/runner.log /opt/bitbucket-runners/run-1/runner.log /opt/kinhin-runners/'kinhin-1-r1'/runner.log "${KINHIN_SUPPORT_DIR:-$HOME/Library/Application Support/Kinhin}/host-instances"/*/'kinhin-1-r1'/runner.log "$HOME"/bitbucket-runners/'it'\''s'/runner.log /opt/bitbucket-runners/'it'\''s'/runner.log /opt/bitbucket-runners/run-2/runner.log /opt/kinhin-runners/'it'\''s'/runner.log "${KINHIN_SUPPORT_DIR:-$HOME/Library/Application Support/Kinhin}/host-instances"/*/'it'\''s'/runner.log; do
  $as_root test -f "$log" || continue
  echo "KINHIN-RUNNER-LOG"
  $as_root grep -E '^\[[^]]*\] (Executing step\.|Completing step with result |Finished executing step\.)' "$log" | tail -n 60 | cut -c 1-200
done
exit 0