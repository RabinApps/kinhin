set -euo pipefail
rm -rf {{directory}}
mkdir -p {{directory}}
chmod 700 {{directory}}
cd {{directory}}
if [ "$(uname -s)" = Linux ]; then kinhin_system=linux; else kinhin_system=darwin; fi
case "$(uname -m)" in
  arm64|aarch64) kinhin_arch=arm64 ;;
  *) kinhin_arch=amd64 ;;
esac
{{download}}
chmod 700 runner
{{settings}}
{{before}}nohup /bin/bash -c {{run}} kinhin {{server}} {{name}} >/dev/null 2>&1 </dev/null{{after}} &
runner_pid=$!

# A runner that dies at once must fail registration with its own output, not look started. One that has taken its job is
# done already when the job is short.
sleep 2
if ! kill -0 "$runner_pid" 2>/dev/null && ! grep -q {{taken}} run.log; then
  echo "runner exited immediately:"
  tail -n 20 run.log
  exit 1
fi
echo "runner started"
echo "$runner_pid" > {{state}}/pid
