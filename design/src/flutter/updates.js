// Settings > Updates in every state the code can reach, and the sidebar while a release waits. One sentence says where things
// stand, one button acts on it. The row flows like every row: the button is beside the text where there is room, else below it.
const UPD_AT = "Dec 24, 2026, 9:10 AM";
const UPD_CHECK = "Check for Updates…", UPD_INSTALL = "Install Update…";
const UPDATE_STATES = [
  ["Not checked yet", "The first start.", { say: "kinhin 0.9.2" }],
  ["Checked in an earlier run", "What the app shows until it has checked in this run.", { say: `kinhin 0.9.2 — last checked ${UPD_AT}` }],
  ["Checking", "After a click. The button is disabled.", { say: "kinhin 0.9.2 — checking…", off: true }],
  ["Up to date", "The check found nothing newer.", { say: `kinhin 0.9.2 is up to date — last checked ${UPD_AT}` }],
  ["Update available", "macOS: the button opens the updater's own window, which installs and restarts.", { say: "Update available — kinhin 0.9.3 (you have 0.9.2).", btn: UPD_INSTALL }],
  ["Check failed", "The text after the colon is the system's. The button tries again.", { say: "Update check failed: An error occurred in retrieving update information. Please try again later." }],
  ["No updater", "A development build, or a copy that nobody knows the origin of. No button that would do nothing.", { say: "kinhin 0.9.2", hint: "This copy does not update itself. Update it the way you installed it.", none: true }],
  ["German", "The longest sentence.", { say: "kinhin 0.9.2 ist aktuell – zuletzt geprüft: 24. Dez. 2026, 09:10", btn: "Nach Updates suchen…" }],
  ["Right-to-left", "Mirrored.", { say: `kinhin 0.9.2 is up to date — last checked ${UPD_AT}`, rtl: true }]];
// The row; x, y, w: where it goes in its card. Returns the y after it.
function updatesRow(k, x, y, w, st) {
  const r = frame(k, "Row", x, y, w, 400, { r: 8, fill: P(K.surf2) }), beside = w - 20 >= 400;
  const b = st.none ? null : button(r, st.btn || UPD_CHECK, 0, 0, { h: 28 }); if (b && st.off) { b.name = "Button disabled"; b.fills = [P(K.line, 0.04)]; b.children[0].fills = [P(K.mut)]; }
  let by = para(r, st.say, 10, 14, w - 20 - (b && beside ? b.width + 12 : 0), { size: 13, weight: 500, color: K.tx }); if (st.hint) by = para(r, st.hint, 10, by + 3, w - 20);
  if (b && beside) { b.x = w - 10 - b.width; b.y = 8; by = Math.max(by, 30); } else if (b) { b.x = 10; b.y = by + 7; by += 35; }
  r.resize(w, by + (b && !beside ? 10 : 14)); return y + r.height + 8;
}
const UPD_NOW = { say: `kinhin 0.9.2 is up to date — last checked ${UPD_AT}` };
const updatesSec = (c, y, st = UPD_NOW, o = {}) => sec(c, y, "Updates", null, (k, w, by) => updatesRow(k, 16, by, w - 32, st) - 8, o);
const updatesCard = (b, y, st = UPD_NOW) => nCard(b, y, "Updates", null, (k, by) => updatesRow(k, NP, by, IW, st) - 8);
function updatesStates(win) {
  const cw = { 350: 326, 1000: 744 }[win], cols = win === 350 ? 3 : 2;
  const b = board(`Settings, Updates card: ${win === 1000 ? "default window (1000)" : `window ${win} wide`}`, win === 1000 ? "The button is beside the sentence." : "The button goes under the sentence.", cols * (cw + 32) + 32);
  return grid(b, cols, cw, UPDATE_STATES, (f, x, y, st) => {
    const keep = [NW, CW, IW, FW]; CW = FW = cw; IW = CW - NP * 2; NW = CW + NP * 2; let k, end;
    try { end = win === 1000 ? updatesSec(f, y, st, { m: cw }) : updatesCard(f, y, st); k = f.children[f.children.length - 1]; k.x = x; if (st.rtl) mirrorKids(k); } finally { [NW, CW, IW, FW] = keep; }
    return end - 14;
  });
}
// ---- the end of the sidebar while a release waits ----
const UPD_SIDEBARS = [["Sidebar", "From 860. The badge opens Settings; its tooltip names the version.", 208], ["Icon rail", "650 to 859, or folded: the same place, as an icon with the same tooltip.", 56], ["Drawer", "Below 650. A choice also closes the drawer.", 264]];
function updatesSidebar() {
  const b = board("Update available, in the navigation", "Above \"Support kinhin\", only while a release waits to be installed.", 3 * 296 + 32);
  return grid(b, 3, 264, UPD_SIDEBARS, (f, x, y, w) => {
    const s = frame(f, "Sidebar", x, y, w, 176, { fill: P(K.surf2) }), rail = w < 100; rect(s, w - 1, 0, 1, 176, { fill: LINE(), name: "edge" });
    frame(s, "nav selected", 8, 12, w - 16, 32, { r: 8, fill: P(K.acc, 0.14) }); icon(s, "settings", 18, 18, K.accT); if (!rail) text(s, "Settings", 46, 20, { size: 13, weight: 600, color: K.accT });
    if (rail) icon(s, "update", 18, 104, K.accT); else badge(s, "Update available", 18, 104, "acc");
    icon(s, "star", 18, 140, "#B7791F"); if (!rail) text(s, "Support kinhin", 46, 142, { size: 13, color: K.mut }); return y + 176;
  });
}
// ---- Linux and Windows: the app has kinhin's own command line tool install the update ----
const UPD_AUTO = "Check for updates automatically", UPD_FOUND = "Update available — kinhin 0.9.3 (you have 0.9.2).";
const UPD_LOSE = "1 task run is going. The daemon waits for it to end before it restarts.";
const UPDATE_STEPS = [
  ["Nothing newer", "With the choice whether it checks once a day. On is the default, as on a Mac.", { say: UPD_NOW.say, btns: [[UPD_CHECK]] }],
  ["Update available", "A copy that kinhin installed itself.", { say: UPD_FOUND, btns: [["Install Update…", { primary: true }], [UPD_CHECK]] }],
  ["A package manager installs it", "deb and rpm. The app never asks for the administrator's password.", { say: UPD_FOUND, hint: "Download the package from the release page. Then run this in a terminal, in the folder with the download.", code: "sudo apt install ./kinhin_0.9.3_amd64.deb", btns: [["Copy"], ["Release page"], [UPD_CHECK]] }],
  ["Downloading", "It can be cancelled until it installs.", { say: "Downloading kinhin 0.9.3…", bar: 0.4, btns: [["Cancel"]] }],
  ["Installing", "Verifying and installing look the same. From here on nothing stops it.", { say: "Installing kinhin 0.9.3…", hint: "This can't be stopped any more. The system may ask for your permission.", bar: 1 }],
  ["Restarting the daemon", "It waits for what would be lost.", { say: "Installing kinhin 0.9.3…", hint: UPD_LOSE, bar: 1 }],
  ["Installed", "The user restarts the app, never the app itself.", { say: "kinhin 0.9.3 is installed. Restart kinhin to use it.", btns: [["Restart kinhin", { primary: true }]] }],
  ["Installed, the daemon is still the old one", "The reason is the daemon's.", { say: "kinhin 0.9.3 is installed. Restart kinhin to use it.", warn: "The daemon is still the old version, because it was not restarted: 2 task run(s) are still going", btns: [["Restart kinhin", { primary: true }]] }],
  ["Failed", "The old version stays.", { say: UPD_FOUND, err: "The update was not installed: the signature of checksums.txt does not match; refusing to install this release", btns: [["Install Update…", { primary: true }], [UPD_CHECK]] }],
  ["Cancelled", "", { say: UPD_FOUND, hint: "The update was cancelled. Nothing was changed.", btns: [["Install Update…", { primary: true }], [UPD_CHECK]] }]];
function updatesStep(k, x, y, w, st) {
  const r = frame(k, "Row", x, y, w, 900, { r: 8, fill: P(K.surf2) }); let by = para(r, st.say, 10, 14, w - 20, { size: 13, weight: 500, color: K.tx });
  for (const [s, c] of [[st.err, K.err], [st.warn, K.warn], [st.hint, K.mut]]) if (s) by = para(r, s, 10, by + 3, w - 20, { color: c });
  if (st.code) by += 8 + codeBox(r, 10, by + 8, w - 20, w < 340 ? [st.code.slice(0, 19), "  " + st.code.slice(19)] : [st.code]);
  if (st.bar) { bar(r, 10, by + 10, w - 20, st.bar); by += 16; } if (st.btns) by = flow(r, 10, by + 8, w - 20, st.btns);
  r.resize(w, by + 12); y += r.height + 10; check(k, x, y, true); text(k, UPD_AUTO, x + 28, y, { size: 13, color: K.tx }); return y + 30;
}
function updatesSteps(win) {
  const cw = { 350: 326, 1000: 744 }[win], cols = win === 350 ? 3 : 2, b = board(`Settings, Updates card on Linux and Windows: ${win} wide`, "kinhin's own command line tool installs the update, and says each step.", cols * (cw + 32) + 32);
  return grid(b, cols, cw, UPDATE_STEPS, (f, x, y, st) => { const keep = [NW, CW, IW, FW]; CW = FW = cw; IW = CW - NP * 2; NW = CW + NP * 2;
    try { const end = nCard(f, y, "Updates", null, (k, by) => updatesStep(k, NP, by, IW, st) - 8); f.children[f.children.length - 1].x = x; return end - 14; } finally { [NW, CW, IW, FW] = keep; } });
}
