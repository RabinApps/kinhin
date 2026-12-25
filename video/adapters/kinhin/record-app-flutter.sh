#!/bin/bash
# The kinhin adapter's recorder for the Flutter app (app/): the counterpart of record-app.sh, on Linux and without a desktop.
# The app runs its scripted demo fleet in a private X server (Xvfb) with software rendering, and ffmpeg records the window.
# So every take has the same size, scale and light look, with no pointer, no title bar and nothing of your own desktop.
#
# Usage: video/adapters/kinhin/record-app-flutter.sh [seconds]    (default 65: the demo starts ~10 s in and plays 48 s)
# Env:   KINHIN_DEMO  demo script: a built-in name (default "launch") or a repo-relative/absolute .json path
#        VIDEO_RAW_DIR  where the clip goes (default video/raw/kinhin); it writes app-flutter.mov, .json and -pointer.json
#        VIDEO_OUT      output file instead of <VIDEO_RAW_DIR>/app-flutter.mov
# Needs: flutter, Xvfb, xdotool, ffmpeg with x11grab, dbus-run-session, python3.
set -euo pipefail
cd "$(dirname "$0")/../../.."   # the repository root

[ "$(uname -s)" = Linux ] || { echo "this recorder needs Linux (Xvfb); on a Mac, run it in a container" >&2; exit 1; }
for tool in flutter Xvfb xdotool ffmpeg dbus-run-session setsid python3; do
  command -v "$tool" >/dev/null || { echo "$tool is missing" >&2; exit 1; }
done

SECONDS_TO_RECORD="${1:-65}"
DEMO="${KINHIN_DEMO:-launch}"
OUT="${VIDEO_OUT:-${VIDEO_RAW_DIR:-video/raw/kinhin}/app-flutter.mov}"
mkdir -p "$(dirname "$OUT")"
rm -f "$OUT"

# The window in logical pixels, drawn at twice that size. Its shape is the one frame-app.sh gives a window (1600 x 1256),
# so the picture is not stretched.
WIDTH=1000; HEIGHT=785; SCALE=2
W=$((WIDTH * SCALE)); H=$((HEIGHT * SCALE))

echo "==> building the demo app"
(cd app && flutter build linux --debug >/dev/null)
APP="$(ls app/build/linux/*/debug/bundle/kinhin_app)"

WORK="$(mktemp -d)"
XVFB_PID=""; APP_PID=""
# The app runs in a process group of its own, with its D-Bus: both end together.
stop_all() {
  [ -z "$APP_PID" ] || kill -- "-$APP_PID" 2>/dev/null || true
  [ -z "$APP_PID" ] || wait "$APP_PID" 2>/dev/null || true
  [ -z "$XVFB_PID" ] || { kill "$XVFB_PID" 2>/dev/null; wait "$XVFB_PID" 2>/dev/null; } || true
  rm -rf "$WORK"
}
trap stop_all EXIT

# The screen is larger than the window, so there is a place for the pointer where it touches nothing.
Xvfb -displayfd 3 -screen 0 "$((W + 100))x$((H + 100))x24" -nolisten tcp 3>"$WORK/display" 2>"$WORK/xvfb.log" &
XVFB_PID=$!
for _ in $(seq 1 100); do [ -s "$WORK/display" ] && break; sleep 0.1; done
[ -s "$WORK/display" ] || { cat "$WORK/xvfb.log" >&2; echo "Xvfb did not start" >&2; exit 1; }
DISPLAY=":$(cat "$WORK/display")"; export DISPLAY

mkdir "$WORK/support"
echo "{\"language\":\"en\",\"window\":{\"x\":0,\"y\":0,\"width\":$WIDTH,\"height\":$HEIGHT}}" > "$WORK/support/app-preferences.json"
# The demo script starts at a fixed moment (the app idles until then), so the story's place in the clip is known.
ORIGIN="$(python3 -c 'import time; print(f"{time.time() + 15:.3f}")')"
echo "==> launching the demo app (KINHIN_DEMO=$DEMO)"
# GSETTINGS_BACKEND and XDG_CONFIG_HOME keep this machine's own look out, so the app gets the light default.
env -u WAYLAND_DISPLAY -u GTK_THEME GDK_BACKEND=x11 GDK_SCALE=$SCALE GDK_DPI_SCALE=1 GSETTINGS_BACKEND=memory \
  XDG_CONFIG_HOME="$WORK" LIBGL_ALWAYS_SOFTWARE=1 KINHIN_SUPPORT_DIR="$WORK/support" KINHIN_DEMO="$DEMO" \
  KINHIN_DEMO_ORIGIN="$ORIGIN" setsid dbus-run-session -- "$APP" >"$WORK/app.log" 2>&1 &
APP_PID=$!

is_open() {
  local id
  for id in $(xdotool search --onlyvisible --name '^kinhin$' 2>/dev/null); do
    xdotool getwindowgeometry --shell "$id" | tr '\n' ' ' | grep -q "X=0 Y=0 WIDTH=$W HEIGHT=$H " && return
  done
  return 1
}
for _ in $(seq 1 80); do is_open && break; sleep 0.1; done
is_open || { cat "$WORK/app.log" >&2; echo "the app opened no window of ${W}x$H" >&2; exit 1; }
xdotool mousemove "$((W + 90))" "$((H + 90))"
sleep 2   # the first picture, and the end of any hover

echo "==> recording ${W}x$H for ${SECONDS_TO_RECORD}s"
ffmpeg -nostdin -y -nostats -f x11grab -framerate 30 -draw_mouse 0 -video_size "${W}x$H" -i "$DISPLAY+0,0" \
  -t "$SECONDS_TO_RECORD" -c:v libx264 -preset ultrafast -crf 8 -pix_fmt yuv420p "$OUT" 2>"$WORK/ffmpeg.log" ||
  { cat "$WORK/ffmpeg.log" >&2; exit 1; }
kill -0 "$APP_PID" 2>/dev/null || { cat "$WORK/app.log" >&2; echo "the app ended during the take" >&2; exit 1; }
python3 - "$ORIGIN" "$WORK/ffmpeg.log" "${OUT%.*}" <<'PY'
import json, re, sys
# x11grab dates its frames by the wall clock, and ffmpeg prints the first one's date as the input's start.
origin, log, stem = float(sys.argv[1]), open(sys.argv[2]).read(), sys.argv[3]
first = float(re.search(r"start: (\d{9,}\.\d+)", log)[1])
if first > origin:
    raise SystemExit("the recording began after the demo did")
json.dump({"demoStartsAt": round(origin - first, 3)}, open(stem + ".json", "w"))
# Nobody clicks in a take: a video's autoZoom finds a log without clicks and leaves the camera where it is.
json.dump({"samples": [], "clicks": []}, open(stem + "-pointer.json", "w"))
PY
echo "==> wrote $OUT"
