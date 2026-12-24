// Settings > Launch in every state the code can reach, the login alert, the fleet's notifications and the Mac app menu.
// The card's layout follows the room in its row: segments beside the text from 640, under it from 440, a menu below that.
const LAUNCH_EN = { card: "Launch", show: "Show at launch", login: "Launch kinhin at login", fleet: "Start the fleet at login",
  modes: ["Window + menu bar", "Window only", "Menu bar only"],
  says: ["Opens a fleet window and keeps the ○ in the menu bar.", "A normal app — no menu bar item; closing the window quits kinhin.", "The classic tray app — open the window any time from the menu."] };
const LAUNCH_DE = { card: "Start", show: "Beim Start anzeigen", login: "kinhin bei der Anmeldung starten", fleet: "Flotte bei der Anmeldung starten",
  modes: ["Fenster + Menüleiste", "Nur Fenster", "Nur Menüleiste"],
  says: ["Öffnet ein Flottenfenster und behält das ○ in der Menüleiste.", "Eine normale App – kein Menüleistensymbol; das Schließen des Fensters beendet kinhin.", "Die klassische Tray-App – öffne das Fenster jederzeit über das Menü."] };
const NO_TRAY = "This desktop shows no menu bar items. On GNOME, the AppIndicator extension adds them.";
const NOT_INSTALLED = "Applies to the installed kinhin.app.";

// Segments as wide as their names, so a longer language needs no other layout.
function launchSegments(p, names, active, x, y) {
  const f = frame(p, "Segmented", x, y, 1000, 32, { r: 8, fill: P(K.line, 0.07) }); let sx = 2;
  names.forEach((s, i) => { const t = text(f, s, 0, 8, { size: 13, weight: 500, color: i === active ? K.tx : K.mut }), w = Math.max(56, Math.ceil(t.width) + 24);
    if (i === active) { const b = frame(f, "sel", sx, 2, w, 28, { r: 6, fill: P(K.surf), stroke: LINE() }); f.insertChild(f.children.indexOf(t), b); } t.x = sx + Math.round((w - t.width) / 2); sx += w; });
  f.resize(sx + 2, 32); return f;
}
// A switch as the app draws it: disabled, its track keeps its colour at 20 %. low: as low as the others on the Settings page.
function launchSwitch(r, w, h, o, small) {
  const f = o.low ? toggle(r, w - 48, (h - 20) / 2, o.on) : nToggle(r, w - (small ? 50 : 52), small ? (h - 24) / 2 : 8, o.on);
  if (o.off) { f.name = "Switch/" + (o.on ? "on" : "off") + " disabled"; f.fills = [P(o.on ? K.acc : K.line, 0.2)]; }
}
function launchRow(k, x, y, w, title, o, small) {
  const r = frame(k, "Row", x, y, w, 400, { r: 8, fill: P(K.surf2) }), px = small ? 12 : 10; let by = para(r, title, px, small ? (o.hint ? 8 : 10) : 11, w - px - 62, { size: 13, weight: 500, color: o.off ? K.mut : K.tx });
  if (o.hint) by = para(r, o.hint, px, by + 4, w - px - 62); const h = Math.max(small ? 38 : 40, by + (small ? 10 : 10)); r.resize(w, h); launchSwitch(r, w, h, o, small); return y + h + 8;
}
// st: mode (0 to 2), noTray, dev (not installed), noConfig, L (words). Returns the y after the last row.
function launchBody(k, x, y, w, st = {}, small = false) {
  const L = st.L || LAUNCH_EN, mode = st.mode || 0, names = st.noTray ? L.modes.slice(0, 2) : L.modes;
  // Without a tray, "keeps the ○ in the menu bar" is not true: the hint takes that sentence's place.
  const lines = [...(st.noTray && mode === 0 ? [] : [L.says[mode]]), ...(st.noTray ? [NO_TRAY] : [])];
  if (w < 440) { field(k, L.show, names[mode], x, y, w, { select: true }); y += 62; for (const s of lines) y = para(k, s, x, y, w) + 4; y += 6; }
  else {
    const r = frame(k, "Row", x, y, w, 400, { r: 8, fill: P(K.surf2) }), px = small ? 12 : 10, sg = launchSegments(r, names, mode, px, 0), beside = w >= 640, tw0 = beside ? w - sg.width - px * 2 - 16 : w - px * 2;
    let by = para(r, L.show, px, small ? 8 : 11, tw0, { size: 13, weight: 500, color: K.tx }); for (const s of lines) by = para(r, s, px, by + 4, tw0);
    if (beside) { const h = Math.max(48, by + 10); sg.x = w - 8 - sg.width; sg.y = Math.round((h - 32) / 2); r.resize(w, h); y += h + 8; } else { sg.y = by + 10; r.resize(w, by + 52); y += by + 60; }
  }
  y = launchRow(k, x, y, w, L.login, st.dev ? { on: false, off: true, hint: NOT_INSTALLED } : { on: true, low: st.low }, small);
  return launchRow(k, x, y, w, L.fleet, { on: true, off: st.noConfig, low: st.low }, small);
}
const launchCard = (b, y, st = {}) => nCard(b, y, (st.L || LAUNCH_EN).card, null, (k, by) => launchBody(k, NP, by, IW, st) - 8);
const launchSec = (c, y, st = {}, o = {}) => sec(c, y, (st.L || LAUNCH_EN).card, null, (k, w, by) => launchBody(k, 16, by, w - 32, st, true) - 8, o);

const LAUNCH_STATES = [
  ["Window + menu bar", "The default.", { mode: 0 }], ["Window only", "", { mode: 1 }], ["Menu bar only", "", { mode: 2 }],
  ["No tray, window + menu bar", "Linux desktop without tray icons. \"Menu bar only\" is not offered. A stored \"Menu bar only\" shows as this one.", { mode: 0, noTray: true }],
  ["No tray, window only", "The hint follows the sentence.", { mode: 1, noTray: true }],
  ["Not the installed app", "Development build: the switch is off and disabled. The other rows work.", { dev: true }],
  ["Config file unknown", "Not read yet, or with an error: only the last switch is disabled, and shows the default (on). The card is not greyed.", { noConfig: true }],
  ["German", "The longest names and sentence.", { mode: 1, L: LAUNCH_DE }], ["Right-to-left", "Mirrored, segments and switches too.", { mode: 0, rtl: true }]];
function board(title, sub, w) {
  const f = figma.createFrame(); f.name = "board"; f.resize(w, 6000); f.fills = [P(K.bg)]; f.clipsContent = true; figma.currentPage.appendChild(f);
  text(f, title, 32, 28, { size: 22, weight: 600 }); return { f, y: para(f, sub, 32, 60, w - 64, { size: 13 }) + 24 };
}
const caption = (f, title, note, x, y, w) => { y = para(f, title, x, y, w, { size: 13, weight: 600, color: K.tx }); return (note ? para(f, note, x, y + 4, w) : y) + 10; };
// Items in rows: each item draws its caption, then its picture below the tallest caption of the row. draw(f, x, y, item) returns its end.
function grid(b, cols, cw, items, draw) {
  let y = b.y;
  for (let i = 0; i < items.length; i += cols) { const row = items.slice(i, i + cols), at = (j) => 32 + j * (cw + 32); const top = Math.max(...row.map((it, j) => caption(b.f, it[0], it[1], at(j), y, cw))); y = Math.max(...row.map((it, j) => draw(b.f, at(j), top, it[2]))) + 32; }
  b.f.resize(b.f.width, y); return b.f;
}
function launchStates(win) { // win: the window width that the card is drawn for
  const cw = { 350: 326, 650: 546, 1000: 744 }[win], cols = win === 350 ? 4 : 2;
  const how = { 350: "Three segments do not fit, so the choice is a menu, as on Diagnostics. Its sentence stays below it.", 650: "The segments go under the sentence.", 1000: "The segments are beside the text." }[win];
  const b = board(`Settings, Launch card: ${win === 1000 ? "default window (1000)" : `window ${win} wide`}`, `${how} The card follows its own width: rows of 640 and more put the segments beside the text, rows of 440 and more under it, narrower ones use the menu.`, cols * (cw + 32) + 32);
  const items = LAUNCH_STATES.slice(); if (win === 350) items.push(["Menu open", "The app's usual select menu.", { mode: 0, open: true }], ["Menu open, no tray", "Two choices.", { mode: 0, noTray: true, open: true }]);
  return grid(b, cols, cw, items, (f, x, y, st) => {
    const keep = [NW, CW, IW, FW]; CW = FW = cw; IW = CW - NP * 2; NW = CW + NP * 2; let k, end;
    try { end = win === 1000 ? launchSec(f, y, st, { m: cw }) : launchCard(f, y, st); k = f.children[f.children.length - 1]; k.x = x; if (st.rtl) mirrorKids(k); if (st.open) launchMenu(k, st); } finally { [NW, CW, IW, FW] = keep; }
    return end - 14;
  });
}
function launchMenu(k, st) { // the open menu of the select, over what is below it
  const names = LAUNCH_EN.modes.slice(0, st.noTray ? 2 : 3), at = k.children.find((c) => c.name === "Field"), m = frame(k, "Menu", at.x, at.y + at.height + 4, at.width, names.length * 32 + 12, { r: 8, fill: P(K.surf), stroke: P(K.line, 0.18) });
  names.forEach((s, i) => { if (i === st.mode) icon(m, "check", 10, 12 + i * 32, K.accT); text(m, s, 38, 14 + i * 32, { size: 13 }); });
}

// ---- the alert "Launch at login" ----
const LOGIN_ALERTS = [["Needs approval", "macOS. The switch stays on: kinhin is registered and waits for the approval.", "kinhin needs your approval to open at login. Approve it in System Settings → General → Login Items."],
  ["Could not be added", "The switch goes back to off. The text after the colon is the system's.", "kinhin could not be added to your login items: Operation not permitted"],
  ["Could not be removed", "The switch goes back to on. The text after the colon is the system's.", "kinhin could not be removed from your login items: Operation not permitted"]];
function loginAlert(p, x, y, w, message) { // the alert component; in a narrow window its button fills the width
  const slim = w < 360, pad = slim ? 16 : 20, d = frame(p, "Dialog", x, y, w, 600, { r: 14, fill: P(K.surf), stroke: LINE() }); let by = para(d, "Launch at login", pad, pad - 2, w - pad * 2, { size: 17, weight: 600, color: K.tx }) + 8;
  by = para(d, message, pad, by, w - pad * 2, { size: 13 }) + 16; const b = button(d, "OK", pad, by, { primary: true, w: slim ? w - pad * 2 : 72 }); if (!slim) b.x = w - pad - b.width; d.resize(w, by + 32 + pad); return d;
}
function loginAlerts() {
  const b = board("Alert: Launch at login", "After \"Launch kinhin at login\" is switched. One button; Escape and a click outside also close it. Top: window from 650. Bottom: window 350.", 3 * 432 + 32);
  b.f.resize(b.f.width, 6000); const wide3 = grid(b, 3, 400, LOGIN_ALERTS, (f, x, y, m) => { const d = loginAlert(f, x, y, 400, m); return y + d.height; }); const y = wide3.height; wide3.resize(wide3.width, 6000); let end = 0;
  LOGIN_ALERTS.forEach((a, i) => { const d = loginAlert(b.f, 32 + i * 432, y, 318, a[2]); end = Math.max(end, y + d.height); }); b.f.resize(b.f.width, end + 32); return b.f;
}
function loginAlertWin() { return scr("Settings", "macOS", 1000, 520, (c, cw, ch) => { launchSec(c, head(c, "Settings", null)); rect(c, 0, 0, cw, ch, { fill: P("#000000", K.scrim), name: "scrim" }); const d = loginAlert(c, (cw - 400) / 2, 0, 400, LOGIN_ALERTS[0][2]); d.y = Math.round((ch - d.height) / 2); }); }
function nLoginAlert() {
  const win = narrow("Settings", { h: 500 }, (b, y) => launchCard(b, y)), th = win.children[0].height, c = frame(win, "Dialog layer", 0, th, NW, 500 - th, {}); rect(c, 0, 0, NW, 500 - th, { fill: P("#000000", K.scrim), name: "scrim" });
  const d = loginAlert(c, 16, 0, NW - 32, LOGIN_ALERTS[0][2]); d.y = Math.round((500 - th - d.height) / 2); return win;
}

// ---- notifications: schematic, the system draws them ----
const ALERTS = [
  ["Rejected token", "When a poll brings an error that was not there before. Click: opens the window on Accounts.", ["kinhin needs attention", "account 'work': GitLab rejected the access token (401): expired, revoked, or wrong instance. Fix: kinhin auth set --account NAME with a new token"]],
  ["Full disk, or any other error", "Same title and rule; the body is the fleet's error, word for word. Click: opens the window on Fleet.", ["kinhin needs attention", "disk pressure: 25 GB free, a new docker instance needs 10 GB + 20 GB reserve — holding spawns"]],
  ["Fleet stopped answering", "Once, when a fleet that answered stops answering; not at launch, not on every poll. The body is the reason, in the app's own words. Click: opens the window on Fleet.", ["kinhin fleet not responding", "the daemon isn't running"]],
  ["Repair finished", "Once for each fix that newly succeeded; fixes from before the app started stay silent. The body is the fix's detail. Click: opens the window on Diagnostics > Health.", ["kinhin fixed a problem", "pruned 2 unused image(s) or stale record(s) (up to ~12 GB allocated)"]]];
function notifications() {
  const b = board("Notifications", "Schematic: the system draws them, in its own style, and may shorten the body. Titles are translated; errors and repair details come from the fleet as they are. Every click also brings the window to the front.", 2 * 432 + 32);
  return grid(b, 2, 400, ALERTS, (f, x, y, [title, body]) => { const n = frame(f, "Notification", x, y, 400, 300, { r: 12, fill: P(K.surf), stroke: LINE() }), t = frame(n, "App icon", 12, 12, 36, 36, { r: 9, fill: P(K.acc, 0.14) }); oval(t, 9, 9, 18, 18, { stroke: P(K.accT), sw: 2.6, name: "kinhin ring" });
    let by = para(n, title, 60, 12, 328, { size: 13, weight: 600, color: K.tx }); by = para(n, body, 60, by + 3, 328, { size: 13 }); n.resize(400, Math.max(60, by + 12)); return y + n.height; });
}
// ---- the Mac app menu: schematic, the system draws it ----
function appMenu() {
  const b = board("Mac app menu", "Schematic: macOS draws it. The menu beside the Apple menu while the app has a window. Not on Windows and Linux.", 2 * 332 + 32), both = [["Hide kinhin", "⌘H"], ["Hide Others", "⌥⌘H"], ["Show All"], null, ["Quit kinhin", "⌘Q"]];
  return grid(b, 2, 300, [["Setup is done", "Settings… opens the window on Settings.", [["About kinhin"], null, ["Settings…", "⌘,"], null, ...both]], ["Setup is not done", "Setup… opens the window on the setup wizard. It has no shortcut.", [["About kinhin"], null, ["Setup…"], null, ...both]]], (f, x, y, rows) => {
    text(f, "kinhin", x + 14, y + 2, { size: 13, weight: 600 }); const m = frame(f, "Menu", x, y + 26, 300, 600, { r: 8, fill: P(K.surf), stroke: P(K.line, 0.18) }); let my = 6;
    for (const r of rows) { if (!r) { hline(m, 14, my + 5, 272); my += 11; continue; } text(m, r[0], 14, my + 5, { size: 13 }); if (r[1]) text(m, r[1], 14, my + 5, { size: 13, color: K.dim, w: 272, align: "RIGHT" }); my += 26; } m.resize(300, my + 6); return y + 26 + m.height; });
}
