// The larger window classes, from the same page builders as narrow.js. Cards keep one readable width and the page adds columns:
// one up to 1239 (Compact and Regular), two from 1240 (Wide), three from 1728 (Extra wide), at most 1680 in all, centered.
const GAP = 16;
// columns: for each column count, the card titles of columns 2 and 3 (the rest stay in the first).
const COLS = {
  Fleet: { 2: [["Queue", "Current jobs", "Queued work"]], 3: [["Linux", "Docker"], ["Queue", "Current jobs", "Queued work"]] },
  Runtimes: { 2: [["macOS", "Linux", "Docker", "Host"]], 3: [["macOS", "Linux"], ["Docker", "Host", "Routes"]] },
  Accounts: { 2: [["Gitea", "More"]], 3: [["Gitea"], ["More"]] },
  Toolchains: { 2: [["Repos", "Base images"]], 3: [["Repos"], ["Base images", "Catalog"]] },
  Isolation: { 2: [["Sandbox", "Shared", "Host"]], 3: [["Runners", "Sandbox profile", "Shared"], ["Sandbox engine", "Sandbox users", "Host"]] },
  Diagnostics: { 2: [["Healing", "Keychain", "Boot comparison", "Make"]], 3: [["Healing"], ["Keychain"]] },
  Settings: { 2: [["Telemetry", "Alerts", "Daemon", "Reset"]], 3: [["Telemetry", "Alerts"], ["Daemon", "Reset", "Feedback"]] },
};
// Places a page's cards. What comes before the first card (intro, banners, chips) spans the page; page buttons go beside the title.
function place(kids, x0, y0, colW, sets) {
  const first = kids.findIndex((k) => k.name.startsWith("Card/")), top = kids.slice(0, first), rest = kids.slice(first); let ty = y0;
  let last = null; for (const k of top) { const oy = k.y; k.x += x0 - NP; k.y = last && Math.abs(oy - last.oy) < 3 ? last.ny : ty; last = { oy, ny: k.y }; ty = Math.max(ty, k.y + Math.ceil(k.height) + 10); }
  const ys = [ty, ...sets.map(() => ty)]; let col = 0;
  for (const k of rest) { if (k.name.startsWith("Card/")) { const i = sets.findIndex((s) => s.some((t) => k.name.startsWith("Card/" + t))); col = i + 1; } else k.name = "Note/" + k.name; k.x = x0 + col * (colW + GAP) + (k.name.startsWith("Card/") ? 0 : 4); k.y = ys[col]; ys[col] += Math.ceil(k.height) + 14; }
  return Math.max(...ys);
}
function widePage(section, o, fn) {
  const W = wide, s = shell("w", W.w, 6000, { os: W.os || "macOS", section: W.section || section }), c = s.content;
  text(c, section, W.x, 20, { size: 22, weight: 600 }); if (o.status) badge(c, o.status[0], W.x + tw(section, 22) + 10, 24, o.status[1]);
  const n = c.children.length; fn(c, 0); let kids = c.children.slice(n); const first = kids.findIndex((k) => k.name.startsWith("Card/"));
  let bx = W.x + W.full; for (const b of kids.slice(0, first).filter((k) => k.name === "Button").reverse()) { bx -= b.width; b.x = bx; b.y = 18; bx -= 8; } kids = kids.filter((k, i) => !(i < first && k.name === "Button"));
  let end = place(kids, W.x, 60, CW, W.cols > 1 ? (COLS[section] || {})[W.cols] || [] : []);
  let fh = 0, ft; if (o.foot) { ft = frame(c, "Apply bar", W.x, 0, W.full, 52, { r: 10, fill: P(K.surf), stroke: LINE() }); o.foot(ft, 0); const [t, ...bs] = ft.children; t.x = 14; t.y = 17; let x = W.full - 10; for (const b of bs.reverse()) { x -= b.width; b.x = x; b.y = 10; x -= 8; } fh = 68; }
  const H = Math.max(W.h, s.th + end + fh + 10); c.resize(s.cw, H - s.th); s.win.resize(W.w, H); if (ft) ft.y = H - s.th - 62;
  const sb = s.win.children.find((k) => k.name === "Sidebar"), d = H - 6000; sb.resize(sb.width, H - s.th); for (const k of sb.children) if (k.y > 5000) k.y += d; else if (k.name === "edge") k.resize(1, H - s.th);
  return s.win;
}
// at(w, h, page): build a page at a window size. one: a page that reads best as a single full-width card (Logs).
function at(w, h, fn, o = {}) {
  const side = w < 860 ? 56 : 208, room = w - side - PAD * 2, cols = o.one ? 1 : w >= 1728 ? 3 : w >= 1240 ? 2 : 1, full = Math.min(room, cols > 1 || o.one ? 1680 : 744);
  const keep = [NW, CW, IW, FW]; CW = (full - GAP * (cols - 1)) / cols; IW = CW - NP * 2; FW = full; NW = full + NP * 2; wide = { w, h, cols, full, x: PAD + Math.max(0, (room - full) / 2), ...o };
  try { return fn(); } finally { [NW, CW, IW, FW] = keep; wide = null; }
}
// Tasks from 1240 up: the list stays beside the task that is open.
function tasksSplit(w, h) {
  const list = Math.min(560, Math.round((w - 256) * 0.42)), room = Math.min(w - 256, 1680) - list - GAP;
  const win = at(w, h, () => { FW = list; CW = list; IW = CW - NP * 2; NW = CW + NP * 2; narrowSel = "nightly-backup"; try { return nTasks(); } finally { narrowSel = null; } }, { cols: 1 }), c = win.children.find((k) => k.name === "Content");
  const x = PAD + Math.max(0, (w - 256 - 1680) / 2) + list + GAP; 
  const keep = [NW, CW, IW, FW]; CW = FW = room; IW = CW - NP * 2; NW = CW + NP * 2; const n = c.children.length; let end;
  const save = narrowBody; narrowBody = (fn) => { fn(c, 0); }; try { nTaskDetail(); } finally { narrowBody = save; [NW, CW, IW, FW] = keep; }
  text(c, "nightly-backup", x, 60, { size: 17, weight: 600 }); const kids = c.children.slice(n, -1); end = place(kids, x, 90, room, []);
  const th = win.children[0].height, H = Math.max(win.height, th + end + 10); c.resize(c.width, H - th); const sb = win.children.find((k) => k.name === "Sidebar"), d = H - win.height; sb.resize(sb.width, H - th); for (const k of sb.children) if (k.y > 500) k.y += d; else if (k.name === "edge") k.resize(1, H - th); win.resize(w, H); return win;
}
