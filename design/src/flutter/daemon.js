// The app without a daemon: the banner that says so on every page, and Settings > Daemon mode, in every state the code can reach.
// A state that the app is at work on is a calm line and not an alarm; its Cancel is in the card.
const DMN_DOWN = "Fleet not responding — the daemon isn't running", DMN_FAIL = "kinhin couldn't start its background daemon: ";
const DMN_MOVE = `${DMN_FAIL}move kinhin to your Applications folder, then reopen it.`;
const DMN_NOCLI = "This build of kinhin can't install the background daemon. Run kinhin daemon in Terminal to start it.";
const DMN_WHY = "launchctl bootstrapped the daemon but it is not healthy: systemctl --user daemon-reload: Failed to connect to bus: No medium found";
const DMN_DIFF = "The background daemon runs 0.9.1, this app is 0.9.2.";
const CONNECTION_STATES = [
  ["Looking, or waiting for one that starts", "At launch, for at most a minute.", { note: "Connecting…" }],
  ["Installing", "At launch where no daemon is, and after Start daemon.", { note: "Installing the daemon…" }],
  ["Not running", "The button installs and starts it.", { lines: [DMN_DOWN], btn: "Start daemon" }],
  ["It could not be started", "The reason is the command line tool's, or the last error in the daemon's log.", { lines: [DMN_DOWN, DMN_FAIL + DMN_WHY], btn: "Start daemon" }],
  ["Still starting after a minute", "No button: it only needs its time.", { lines: [DMN_DOWN, "The background daemon is still starting. Reopen kinhin in a minute."] }],
  ["No answer in time", "Installed, but it hangs.", { lines: ["Fleet not responding — no answer within 5s"], btn: "Restart daemon" }],
  ["The app runs from a disk image", "macOS. Nothing may point at a place that goes away.", { lines: [DMN_DOWN, DMN_MOVE] }],
  ["A build without the command line tool", "Development builds.", { lines: [DMN_DOWN, DMN_NOCLI] }],
  ["Another version, this app's copy", "After an update the app does this by itself at launch.", { kind: "warn", lines: [DMN_DIFF], btn: "Restart daemon" }],
  ["Another version, another copy", "Installed from another kinhin.", { kind: "warn", lines: [DMN_DIFF], btn: "Use this app’s copy" }],
  ["Another version that the app cannot replace", "Run by hand, or a build without the command line tool.", { kind: "warn", lines: [DMN_DIFF, "Run kinhin daemon install in Terminal to run this app's version."] }],
  ["Too old for the page", "Only on the pages that need its new methods.", { kind: "warn", lines: ["This page needs a newer daemon. Update the daemon to use it."], btn: "Restart daemon" }]];
function connectionBanner(p, x, y, w, st) {
  if (st.note) return para(p, st.note, x, y, w);
  const col = st.kind === "warn" ? K.warn : K.err, side = w >= 440, f = frame(p, "Banner/" + (st.kind || "err"), x, y, w, 1000, { r: 10, fill: P(col, 0.12), stroke: P(col, 0.35) });
  icon(f, "alert", 10, 10, col); const b = st.btn ? button(f, st.btn, 0, 0, { h: 28 }) : null; let by = 12;
  for (const s of st.lines) by = para(f, s, 38, by, w - 50 - (b && side ? b.width + 10 : 0), { size: 13, color: K.tx });
  if (b && side) { by = Math.max(by, 30); b.x = w - 10 - b.width; b.y = Math.round((by + 12 - 28) / 2); } else if (b) { b.x = 38; b.y = by + 8; by += 36; }
  f.resize(w, by + 12); return y + by + 12;
}
function connectionStates(win) {
  const cw = { 350: 326, 650: 546, 1000: 744 }[win], cols = win === 350 ? 4 : 2;
  const b = board(`Connection banners: ${win === 1000 ? "default window (1000)" : `window ${win} wide`}`, "At the top of every page. What the daemon said last stays below it, greyed. In a narrow window the button goes under the text.", cols * (cw + 32) + 32);
  return grid(b, cols, cw, CONNECTION_STATES, (f, x, y, st) => connectionBanner(f, x, y, cw, st));
}

const DMN_HINT = "Uninstalling stops the fleet. kinhin installs the daemon again the next time it opens.";
const DAEMON_STATES = [
  ["Installed and running", "", { on: true, run: true, btns: ["Restart daemon", "Uninstall daemon…"], notes: [DMN_HINT] }],
  ["At work", "Installing, uninstalling or restarting. Only Cancel can be pressed.", { on: true, run: true, btns: ["Restart daemon", "Uninstall daemon…"], off: true, notes: ["Restarting the daemon…", DMN_HINT] }],
  ["Not installed", "", { btns: ["Install daemon…"] }],
  ["Installing", "", { btns: ["Install daemon…"], off: true, notes: ["Installing the daemon…"] }],
  ["From a disk image", "macOS. A daemon that is installed can still be restarted and removed.", { notes: [[DMN_MOVE, "warn"]] }],
  ["No command line tool", "Development builds: no button that would do nothing.", { on: true, notes: [DMN_NOCLI] }],
  ["Its program is gone", "The banner is above the card.", { stale: true, on: true, btns: ["Restart daemon", "Uninstall daemon…"], notes: [DMN_HINT] }]];
function daemonBody(k, x, y, w, st) {
  for (const [name, value] of [["Installed", st.on ? "Yes" : "No"], ["Running", st.run ? "Serving the fleet" : "Not serving"]]) {
    const r = frame(k, "Row", x, y, w, 38, { r: 8, fill: P(K.surf2) }); text(r, name, 10, 11, { size: 13, weight: 500 }); text(r, value, 10, 11, { size: 13, color: K.mut, w: w - 20, align: "RIGHT" }); y += 46;
  }
  if (st.btns) {
    let bx = x; for (const s of [...st.btns, ...(st.off ? ["Cancel"] : [])]) { const b = button(k, s, 0, 0, {}); if (st.off && s !== "Cancel") { b.name = "Button disabled"; b.fills = [P(K.line, 0.04)]; b.children[0].fills = [P(K.mut)]; } if (bx > x && bx + b.width > x + w) { bx = x; y += 40; } b.x = bx; b.y = y; bx += b.width + 8; }
    y += 42;
  }
  for (const s of st.notes || []) y = para(k, [].concat(s)[0], x, y, w, { color: s[1] === "warn" ? K.warn : K.mut }) + 8;
  return y - 8;
}
function daemonStates(win) {
  const cw = { 350: 326, 650: 546, 1000: 744 }[win], cols = win === 350 ? 4 : 2, sub = "The fleet runs in a background LaunchAgent that keeps running after you quit kinhin.";
  const b = board(`Settings, Daemon mode card: ${win === 1000 ? "default window (1000)" : `window ${win} wide`}`, "Buttons wrap to the next line where they do not fit.", cols * (cw + 32) + 32);
  return grid(b, cols, cw, DAEMON_STATES, (f, x, y, st) => {
    if (st.stale) y = connectionBanner(f, x, y, cw, { kind: "warn", lines: ["the daemon LaunchAgent is installed but its binary is missing — run kinhin daemon uninstall to remove it"] }) + 10;
    const k = card(f, "Card/Daemon mode", x, y, cw, 2000); let by = para(k, "Daemon mode", 14, 14, cw - 28, { size: 15, weight: 600, color: K.tx }) + 4; by = para(k, sub, 14, by, cw - 28) + 10;
    by = daemonBody(k, 14, by, cw - 28, st); k.resize(cw, by + 14); return y + by + 14;
  });
}
