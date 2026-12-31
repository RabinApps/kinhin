for state in /var/run/kinhin-relay "$HOME/.kinhin-relay"; do
  if [ -f "$state/pid" ] || [ -f "$state/exit" ]; then break; fi
done
if [ ! -f "$state/exit" ] && kill -0 "$(cat "$state/pid" 2>/dev/null)" 2>/dev/null; then
  echo running
elif [ -f "$state/exit" ]; then
  # Looked for once more: the runner may have ended between the two questions.
  echo "exited $(cat "$state/exit")"
else
  echo gone
fi
