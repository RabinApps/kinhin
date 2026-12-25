// Helpers for design/kinhin-flutter.fig, the shared cross-platform (Flutter) UI. Concatenated in front of screens.js by build.mjs
// and run with `openpencil eval` (Figma plugin API). Absolute positioning; text reports its height. Inter only, solid fills only.
const THEMES = {
  light: { bg: "#F4F5F8", surf: "#FFFFFF", surf2: "#EEF0F4", line: "#0F172A", la: 0.1, tx: "#0F172A", mut: "#475569", dim: "#556070",
           acc: "#2455E6", onAcc: "#FFFFFF", accT: "#1D4ED8", ok: "#166534", warn: "#8A4506", err: "#A61B1B", dim2: "#0F172A", teal: "#0E7490", scrim: 0.35 },
  dark:  { bg: "#0D0F14", surf: "#161922", surf2: "#1E222D", line: "#FFFFFF", la: 0.1, tx: "#E8EBF2", mut: "#A3ACBD", dim: "#8E98AB",
           acc: "#3B66EE", onAcc: "#FFFFFF", accT: "#8BA9FF", ok: "#4ADE80", warn: "#FBBF24", err: "#F87171", dim2: "#FFFFFF", teal: "#22D3EE", scrim: 0.6 },
};
let K = THEMES.light;
const setTheme = (n) => { K = THEMES[n]; };
const hex = (h) => ({ r: parseInt(h.slice(1, 3), 16) / 255, g: parseInt(h.slice(3, 5), 16) / 255, b: parseInt(h.slice(5, 7), 16) / 255 });
const P = (h, a = 1) => ({ type: "SOLID", color: hex(h), opacity: a });
const LINE = () => P(K.line, K.la);
const FONTS = [["Inter", "Regular"], ["Inter", "Medium"], ["Inter", "SemiBold"], ["Roboto Mono", "Regular"]];
async function loadFonts() { for (const [family, style] of FONTS) await figma.loadFontAsync({ family, style }); }

function frame(parent, name, x, y, w, h, o = {}) {
  const f = figma.createFrame(); f.name = name; f.x = x; f.y = y; f.resize(w, h);
  f.fills = o.fill === undefined ? [] : Array.isArray(o.fill) ? o.fill : [o.fill];
  f.clipsContent = o.clip !== false; if (o.r) f.cornerRadius = o.r;
  if (o.stroke) { f.strokes = [o.stroke]; f.strokeWeight = o.sw || 1; }
  parent.appendChild(f); return f;
}
function rect(parent, x, y, w, h, o = {}) {
  const r = figma.createRectangle(); r.name = o.name || "Rectangle"; r.x = x; r.y = y; r.resize(w, h);
  r.fills = o.fill === undefined ? [] : [o.fill]; if (o.r) r.cornerRadius = o.r;
  if (o.stroke) { r.strokes = [o.stroke]; r.strokeWeight = o.sw || 1; }
  parent.appendChild(r); return r;
}
function oval(parent, x, y, w, h, o = {}) {
  const e = figma.createEllipse(); e.name = o.name || "Ellipse"; e.x = x; e.y = y; e.resize(w, h);
  e.fills = o.fill === undefined ? [] : [o.fill];
  if (o.stroke) { e.strokes = [o.stroke]; e.strokeWeight = o.sw || 1; }
  parent.appendChild(e); return e;
}
const hline = (p, x, y, w, name = "Divider") => rect(p, x, y, w, 1, { fill: LINE(), name });
function vec(parent, d, x, y, o = {}) {
  const v = figma.createVector(); v.name = o.name || "Icon path"; v.vectorPaths = [{ windingRule: "NONE", data: d }];
  v.strokes = [o.stroke || P(K.mut)]; v.strokeWeight = o.sw || 1.6; v.fills = [];
  const nums = (d.match(/-?\d+(?:\.\d+)?/g) || []).map(Number); let mx = Infinity, my = Infinity; for (let i = 0; i + 1 < nums.length; i += 2) { mx = Math.min(mx, nums[i]); my = Math.min(my, nums[i + 1]); }
  v.x = x + (isFinite(mx) ? mx : 0); v.y = y + (isFinite(my) ? my : 0);
  parent.appendChild(v); return v;
}
// text(parent, s, x, y, {size, w, weight, color, align, lh, mono, rtl})
function text(parent, s, x, y, o = {}) {
  const t = figma.createText(); const wt = o.weight >= 600 ? "SemiBold" : o.weight >= 500 ? "Medium" : "Regular";
  t.fontName = o.mono ? { family: "Roboto Mono", style: "Regular" } : { family: "Inter", style: wt };
  t.characters = s; t.fontSize = o.size || 13; t.x = x; t.y = y; t.fills = [P(o.color || K.tx)];
  if (o.lh) t.lineHeight = { value: o.lh, unit: "PIXELS" };
  if (o.align) t.textAlignHorizontal = o.align;
  if (o.w) { t.resize(o.w, Math.max(t.height, 10)); t.textAutoResize = "HEIGHT"; }
  t.name = o.name || s.slice(0, 40); parent.appendChild(t); return t;
}
const tw = (s, size = 13, mono = false) => Math.ceil(s.length * size * 0.6);

// Icons: 20px box, line style, one set on every OS. Drawn from primitives so they render the same everywhere.
function icon(parent, name, x, y, color) {
  const c = P(color || K.mut), g = frame(parent, "icon/" + name, x, y, 20, 20, { clip: false });
  const R = (a, b, w, h, r = 2) => rect(g, a, b, w, h, { stroke: c, sw: 1.6, r, name: "s" });
  const L = (d) => vec(g, d, 0, 0, { stroke: c });
  if (name === "fleet") { R(2, 3, 16, 5); R(2, 12, 16, 5); oval(g, 5, 5, 2, 2, { fill: c }); oval(g, 5, 14, 2, 2, { fill: c }); }
  else if (name === "hosts") { R(2, 3, 16, 11); L("M7 18 L13 18 M10 14 L10 18"); }
  else if (name === "runners") { oval(g, 2, 2, 16, 16, { stroke: c, sw: 1.6 }); L("M8 6.5 L13.5 10 L8 13.5 Z"); }
  else if (name === "tasks") { R(3, 2, 14, 16, 3); L("M6.5 7 L8 8.5 L11 5.5 M6.5 13 L13.5 13"); }
  else if (name === "isolation") { L("M10 2 L17 5 L17 10 C17 14 14 17 10 18 C6 17 3 14 3 10 L3 5 Z"); }
  else if (name === "toolchains") { L("M4 16 L11 9 M12 3 C15 2 18 5 17 8 L14 8 L12 6 Z M4 16 L5 17"); }
  else if (name === "accounts") { oval(g, 6, 2, 8, 8, { stroke: c, sw: 1.6 }); L("M3 18 C3 13 17 13 17 18"); }
  else if (name === "capacity") { R(2, 11, 4, 6, 1); R(8, 6, 4, 11, 1); R(14, 2, 4, 15, 1); }
  else if (name === "logs") { R(2, 3, 16, 14, 3); L("M6 8 L9 10.5 L6 13 M11 13 L14 13"); }
  else if (name === "diagnostics") { L("M2 10 L6 10 L8 4 L12 16 L14 10 L18 10"); }
  else if (name === "settings") { oval(g, 7, 7, 6, 6, { stroke: c, sw: 1.6 }); L("M10 2 L10 4.5 M10 15.5 L10 18 M2 10 L4.5 10 M15.5 10 L18 10 M4.3 4.3 L6 6 M14 14 L15.7 15.7 M4.3 15.7 L6 14 M14 6 L15.7 4.3"); }
  else if (name === "plus") { L("M10 4 L10 16 M4 10 L16 10"); }
  else if (name === "search") { oval(g, 3, 3, 11, 11, { stroke: c, sw: 1.6 }); L("M12 12 L17 17"); }
  else if (name === "check") { L("M4 10.5 L8.5 15 L16.5 5.5"); }
  else if (name === "x") { L("M5 5 L15 15 M15 5 L5 15"); }
  else if (name === "alert") { L("M10 3 L18 17 L2 17 Z M10 8 L10 12 M10 14.5 L10 14.6"); }
  else if (name === "chev") { L("M7 4 L13 10 L7 16"); }
  else if (name === "back") { L("M13 4 L7 10 L13 16"); }
  else if (name === "sidebar") { R(2, 3, 16, 14, 3); L("M7.5 3 L7.5 17"); }
  else if (name === "menu") { L("M3 5 L17 5 M3 10 L17 10 M3 15 L17 15"); }
  else if (name === "down") { L("M4 7 L10 13 L16 7"); }
  else if (name === "up") { L("M4 13 L10 7 L16 13"); }
  else if (name === "star") { L("M10 2 L12.4 7.4 L18 8 L13.8 11.8 L15 17.5 L10 14.6 L5 17.5 L6.2 11.8 L2 8 L7.6 7.4 Z"); }
  else if (name === "update") { oval(g, 2, 2, 16, 16, { stroke: c, sw: 1.6 }); L("M10 6 L10 14 M6.5 10.5 L10 14 L13.5 10.5"); }
  else if (name === "refresh") { L("M16 7 C14.5 3.5 9 2 5.5 5 M4 3 L4 7 L8 7 M4 13 C5.5 16.5 11 18 14.5 15 M16 17 L16 13 L12 13"); }
  else if (name === "eye") { L("M2 10 C5 5 15 5 18 10 C15 15 5 15 2 10 Z"); oval(g, 8, 8, 4, 4, { stroke: c, sw: 1.6 }); }
  else if (name === "bolt") { L("M11 2 L4 11 L10 11 L9 18 L16 9 L10 9 Z"); }
  else if (name === "film") { R(3, 3, 14, 14, 2); L("M7 3 L7 17 M13 3 L13 17 M3 8 L7 8 M3 12 L7 12 M13 8 L17 8 M13 12 L17 12"); }
  else if (name === "box") { L("M10 2 L17 6 L17 14 L10 18 L3 14 L3 6 Z M3 6 L10 10 L17 6 M10 10 L10 18"); }
  else if (name === "gauge") { L("M3 14 C3 8 6 4 10 4 C14 4 17 8 17 14 M10 14 L13.5 8"); }
  else if (name === "flow") { R(2, 3, 5, 5, 1); R(13, 12, 5, 5, 1); L("M7 5.5 L14 5.5 L14 12"); }
  else if (name === "cpu") { R(4, 4, 12, 12, 3); R(8, 8, 4, 4, 1); L("M8 1 L8 4 M12 1 L12 4 M8 16 L8 19 M12 16 L12 19 M1 8 L4 8 M1 12 L4 12 M16 8 L19 8 M16 12 L19 12"); }
  else if (name === "clock") { oval(g, 2, 2, 16, 16, { stroke: c, sw: 1.6 }); L("M10 5.5 L10 10 L13 12"); }
  else if (name === "info") { oval(g, 2, 2, 16, 16, { stroke: c, sw: 1.6 }); L("M10 9 L10 14"); oval(g, 9, 5.6, 2, 2, { fill: c }); }
  else if (name === "apple") { R(4, 3, 12, 14, 6); }
  return g;
}
const SECTIONS = [["Fleet", "fleet"], ["Tasks", "tasks"], ["Runtimes", "cpu"], ["Accounts", "accounts"], ["Toolchains", "toolchains"], ["Isolation", "isolation"], ["Diagnostics", "diagnostics"], ["Settings", "settings"]];

// ---- components -------------------------------------------------------------------------------------------------
function statusDot(p, x, y, kind) { const c = { ok: K.ok, warn: K.warn, err: K.err, off: K.dim, acc: K.accT }[kind] || K.dim; return oval(p, x, y, 8, 8, { fill: P(c), name: "dot/" + kind }); }
function badge(p, s, x, y, kind = "neutral") {
  const col = { neutral: K.mut, ok: K.ok, warn: K.warn, err: K.err, acc: K.accT }[kind];
  const w = tw(s, 12) + 16, f = frame(p, "Badge", x, y, w, 22, { r: 11, fill: P(kind === "neutral" ? K.line : col, kind === "neutral" ? 0.07 : 0.14) });
  text(f, s, 0, 4, { size: 12, weight: 500, color: col, w, align: "CENTER" }); return f;
}
function osBadge(p, os, x, y) { // text label with a colour-coded dot: no vendor logos
  const col = { macOS: K.accT, Linux: K.warn, Windows: K.ok }[os];
  const w = tw(os, 12) + 28, f = frame(p, "OS/" + os, x, y, w, 22, { r: 6, fill: P(K.line, 0.06) });
  oval(f, 8, 8, 6, 6, { fill: P(col) }); text(f, os, 20, 4, { size: 12, weight: 500, color: K.tx }); return f;
}
// The runtime of a Fleet card or row, from its label ("macOS (Tart)", "Linux (Apple container)", "Docker"): a tinted tile with its icon.
// Always beside the runtime's name, so neither the drawing nor the colour carries the meaning alone.
const runtimeOf = (s) => (/macOS/.test(s) ? "macos" : /Linux|Apple container/.test(s) ? "linux" : /Docker/.test(s) ? "docker" : /Host/.test(s) ? "host" : null);
const runtimeColor = (rt) => ({ macos: K.accT, linux: K.warn, docker: K.teal, host: K.mut })[rt];
// Our own solid drawings, not vendor logos: a laptop (macOS), a penguin (Linux), stacked shipping containers (Docker), a desktop screen (this machine). Drawn on a 24px grid.
function runtimeGlyph(p, rt, x, y, size) {
  const z = size / 24, c = P(runtimeColor(rt)), cut = P(K.surf), g = frame(p, "icon/" + rt, x, y, size, size, { clip: false });
  const R = (a, b, w, h, r, f = c) => rect(g, a * z, b * z, w * z, h * z, { fill: f, r: r * z, name: "s" });
  const O = (a, b, w, h, f = c) => oval(g, a * z, b * z, w * z, h * z, { fill: f, name: "s" });
  const S = (d, f = c) => { const v = vec(g, d.replace(/\d+(\.\d+)?/g, (n) => String(+(n * z).toFixed(2))), 0, 0, {}); v.vectorPaths = [{ windingRule: "NONZERO", data: v.vectorPaths[0].data }]; v.strokes = []; v.fills = [f]; };
  if (rt === "macos") { R(4, 4, 16, 12.5, 2.5); R(6, 6, 12, 8.5, 1, cut); R(10, 6, 4, 1.6, 0.8); R(1.5, 17.5, 21, 2.6, 1.3); }
  else if (rt === "linux") { S("M12 1.5 C8.6 1.5 7.4 4 7.4 6.8 C7.4 10 3.6 12.4 3.6 17 C3.6 20 6.6 21.5 12 21.5 C17.4 21.5 20.4 20 20.4 17 C20.4 12.4 16.6 10 16.6 6.8 C16.6 4 15.4 1.5 12 1.5 Z"); O(7.4, 10.6, 9.2, 10.2, cut); O(9, 4.6, 2.4, 2.8, cut); O(12.6, 4.6, 2.4, 2.8, cut); S("M10.2 8 L13.8 8 L12 10.2 Z", cut); R(4.6, 20.4, 6, 2.6, 1.3); R(13.4, 20.4, 6, 2.6, 1.3); }
  else if (rt === "docker") { for (const [a, b] of [[7, 3], [1.5, 12.5], [12.5, 12.5]]) { R(a, b, 10, 8.5, 1.4); for (const i of [2.3, 6.1]) R(a + i, b + 2, 1.6, 4.5, 0.6, cut); } }
  else if (rt === "host") { R(2, 3.5, 20, 13.5, 2.4); R(4.2, 5.7, 15.6, 9.1, 1, cut); R(10, 17, 4, 2.4, 0); R(7, 19.2, 10, 2.2, 1.1); }
  return g;
}
function runtimeTile(p, rt, x, y, size = 36) {
  const f = frame(p, "Runtime/" + rt, x, y, size, size, { r: size > 30 ? 9 : 7, fill: P(runtimeColor(rt), 0.13) }), n = size > 30 ? 24 : 18;
  runtimeGlyph(f, rt, (size - n) / 2, (size - n) / 2, n); return f;
}
function button(p, s, x, y, o = {}) {
  s = tr(s);
  const h = o.h || 32, w = o.w || tw(s, 13) + 28 + (o.icon ? 22 : 0);
  const f = frame(p, "Button", x, y, w, h, { r: 8, fill: o.primary ? P(K.acc) : o.danger ? P(K.err, 0.12) : P(K.line, 0.06), stroke: o.primary ? undefined : LINE() });
  const col = o.primary ? K.onAcc : o.danger ? K.err : K.tx;
  if (o.icon) icon(f, o.icon, 10, (h - 20) / 2, col);
  text(f, s, o.icon ? 16 : 0, (h - 16) / 2, { size: 13, weight: 500, color: col, w: w - (o.icon ? 16 : 0), align: "CENTER" }); return f;
}
function field(p, label, value, x, y, w, o = {}) {
  if (label) text(p, label, x, y, { size: 12, weight: 500, color: K.mut });
  const oy = label ? 20 : 0, f = frame(p, "Field", x, y + oy, w, 34, { r: 8, fill: P(K.surf), stroke: o.err ? P(K.err) : LINE() });
  text(f, value, 10, 9, { size: 13, color: o.ph ? K.dim : K.tx, mono: o.mono, w: w - 20 - (o.select ? 18 : 0) });
  if (o.select) icon(f, "down", w - 26, 7, K.mut);
  if (o.err) text(p, o.err, x, y + oy + 38, { size: 12, color: K.err, w });
  return f;
}
function toggle(p, x, y, on) { const f = frame(p, on ? "Switch/on" : "Switch/off", x, y, 36, 20, { r: 10, fill: on ? P(K.acc) : P(K.line, 0.2) }); oval(f, on ? 18 : 2, 2, 16, 16, { fill: P("#FFFFFF") }); return f; }
function check(p, x, y, on) { const f = frame(p, "Checkbox", x, y, 18, 18, { r: 5, fill: on ? P(K.acc) : P(K.surf), stroke: on ? undefined : P(K.line, 0.3) }); if (on) icon(f, "check", -1, -1, K.onAcc).resize(20, 20); return f; }
function segmented(p, items, active, x, y, o = {}) {
  const iw = o.iw || 84, f = frame(p, "Segmented", x, y, iw * items.length + 4, 32, { r: 8, fill: P(K.line, 0.07) });
  items.forEach((s, i) => { if (i === active) frame(f, "sel", 2 + i * iw, 2, iw, 28, { r: 6, fill: P(K.surf), stroke: LINE() }); text(f, s, 2 + i * iw, 8, { size: 13, weight: 500, color: i === active ? K.tx : K.mut, w: iw, align: "CENTER" }); });
  return f;
}
function card(p, name, x, y, w, h) { return frame(p, name, x, y, w, h, { r: 12, fill: P(K.surf), stroke: LINE() }); }
function bar(p, x, y, w, pct, kind = "acc", h = 6) { rect(p, x, y, w, h, { fill: P(K.line, 0.1), r: h / 2, name: "track" }); const c = { acc: K.acc, ok: K.ok, warn: K.warn, err: K.err }[kind]; rect(p, x, y, Math.max(h, w * pct), h, { fill: P(c), r: h / 2, name: "fill" }); }
function banner(p, kind, msg, x, y, w, action) {
  action = tr(action);
  const col = { warn: K.warn, err: K.err, ok: K.ok, acc: K.accT }[kind];
  const f = frame(p, "Banner/" + kind, x, y, w, 44, { r: 10, fill: P(col, 0.12), stroke: P(col, 0.35) });
  icon(f, kind === "ok" ? "check" : "alert", 12, 12, col); const t = text(f, msg, 40, 13, { size: 13, color: K.tx, w: w - 40 - (action ? tw(action) + 60 : 16) });
  const h = Math.max(44, Math.ceil(t.height) + 24); f.resize(w, h); t.y = (h - t.height) / 2; if (action) button(f, action, w - tw(action) - 40, (h - 32) / 2, { h: 32 }); return f;
}
function pageHead(p, title, sub, x, y, w, actions = []) {
  text(p, title, x, y, { size: 22, weight: 600 }); if (sub) text(p, sub, x, y + 30, { size: 13, color: K.mut, w: w - 260 });
  let ax = x + w - PAD; for (const a of actions.reverse()) { const b = button(p, a[0], 0, y - 2, { primary: a[1], icon: a[2] }); ax -= b.width + 8; b.x = ax + 8; }
  return y + (sub ? 58 : 40);
}
function statCard(p, label, value, sub, x, y, w, kind) {
  const c = card(p, "Stat", x, y, w, 84); text(c, label, 16, 14, { size: 12, weight: 500, color: K.mut });
  text(c, value, 16, 34, { size: 24, weight: 600 }); if (sub) text(c, sub, 16 + tw(value, 24) + 8, 44, { size: 12, color: kind === "warn" ? K.warn : K.dim }); return c;
}
// table: cols [{h, w, align}], rows [[cell fn or string]]; a cell fn receives (parent, x, y, w)
function table(p, x, y, w, cols, rows, o = {}) {
  const rh = o.rh || 44, c = card(p, "Table", x, y, w, 40 + rows.length * rh);
  const tot = cols.reduce((a, b) => a + b.w, 0); let cx = 16; const xs = [];
  cols.forEach((col) => { xs.push(cx); text(c, col.h, cx, 12, { size: 12, weight: 500, color: K.mut }); cx += (col.w / tot) * (w - 32); });
  rows.forEach((r, i) => { const ry = 40 + i * rh; hline(c, 0, ry, w);
    r.forEach((cell, j) => { const cw = (cols[j].w / tot) * (w - 32) - 8; if (typeof cell === "function") cell(c, xs[j], ry + (rh - 22) / 2, cw); else text(c, cell, xs[j], ry + (rh - 16) / 2, { size: 13, color: j === 0 ? K.tx : K.mut, weight: j === 0 ? 500 : 400, w: cw, mono: cols[j].mono }); }); });
  return c;
}
const cellBadge = (s, k) => (p, x, y) => badge(p, s, x, y, k);
const cellOS = (s) => (p, x, y) => osBadge(p, s, x, y);
const cellStatus = (s, k) => (p, x, y) => { statusDot(p, x, y + 7, k); text(p, s, x + 14, y + 3, { size: 13, color: K.tx }); };
const cellBar = (pct, k) => (p, x, y, w) => bar(p, x, y + 8, Math.min(w, 120), pct, k);

// ---- Queue ETA (PR 284's card, same copy) -----------------------------------------------------------------------
// state: [subtitle, headline, hint, confidence badge, share of the needed samples]
const ETA = {
  ready: ["From 24 finished jobs · last 30 days", "≈ 2m 36s to clear 3 queued jobs", "Mean 1m 18s · median 1m 12s · 8 job slots", ["Medium confidence", "neutral"]],
  idle: ["From 24 finished jobs · last 30 days", "Queue is empty — nothing to clear", "Mean 1m 18s · median 1m 12s · 8 job slots", ["Medium confidence", "neutral"]],
  building: ["Building samples", "12 of 20 finished jobs recorded", "The estimate appears once 20 finished jobs are recorded.", null, 0.6],
  empty: ["Store empty", null, "No finished jobs recorded yet. Timings appear as jobs finish."],
  off: ["Off", null, "Set eta.enabled: true in config.yaml to record finished-job timings."],
};
function etaBody(k, x, y, w, state, head = ETA[state][1]) { // the card below its title; returns the y after it
  const [, , hint, conf, share] = ETA[state]; const put = (s, o) => { const t = text(k, tr(s), x, y, { ...o, w }); y += Math.ceil(t.height); };
  if (head) { put(head, { size: 15, weight: 600 }); y += 4; } if (share) { bar(k, x, y + 4, Math.min(w, 280), share); y += 16; }
  put(hint, { size: 12, color: K.mut }); if (conf) { badge(k, conf[0], x, y + 8, conf[1]); y += 30; } return y;
}
function etaTile(p, x, y) { const f = frame(p, "ETA tile", x, y, 36, 36, { r: 9, fill: P(K.line, 0.07) }); icon(f, "clock", 8, 8, K.mut); return f; }
function infoBtn(p, x, y) { const f = frame(p, "Icon button/How Queue ETA works", x, y, 28, 28, { r: 8 }); icon(f, "info", 4, 4, K.mut); return f; }
const ETA_HELP = ["Kinhin records how long finished jobs and their steps take.",
  "Queue ETA uses the mean of successful samples in the lookback window, grouped by runtime when enough samples exist, and subtracts time already spent by running jobs.",
  "Each queued job is placed in the next free job slot for its runtime. Each running job and step shows the time left from its typical duration.",
  "Step estimates match finished steps by name, preferring the job's runtime.", "Failed, cancelled, timed-out and skipped jobs do not count as samples.", "Confidence reflects sample spread, recency and runtime coverage."];
function etaHelp(p, x, y, w) { // the info button's popover
  const f = frame(p, "Popover/How Queue ETA works", x, y, w, 900, { r: 12, fill: P(K.surf), stroke: P(K.line, 0.18) }); let by = 14;
  text(f, "How Queue ETA works", 14, by, { size: 13, weight: 600 }); by += 22; for (const s of ETA_HELP) { const t = text(f, s, 14, by, { size: 12, color: K.mut, w: w - 28 }); by += Math.ceil(t.height) + 6; } f.resize(w, by + 8); return f;
}

// ---- window chrome and shell (one design, OS-adaptive title bar) -----------------------------------------------
function chrome(win, os, w, title) {
  const th = os === "linux" ? 44 : 38; const bar = frame(win, "Titlebar/" + os, 0, 0, w, th, { fill: P(K.surf2) }); hline(bar, 0, th - 1, w);
  if (os === "macOS") { [["#FF5F57", 14], ["#FEBC2E", 34], ["#28C840", 54]].forEach(([c, x]) => oval(bar, x, 13, 12, 12, { fill: P(c), name: "traffic light" })); text(bar, title, 0, 11, { size: 13, weight: 500, color: K.mut, w, align: "CENTER" }); }
  else if (os === "Windows") { text(bar, title, 14, 10, { size: 12, color: K.mut });
    [["M0 0.5 L10 0.5", 0], ["", 1], ["M0 0 L10 10 M10 0 L0 10", 2]].forEach(([d, i]) => { const x = w - 138 + i * 46; if (i === 1) rect(bar, x + 18, 14, 10, 10, { stroke: P(K.mut), sw: 1.2, name: "maximize" }); else vec(bar, d, x + 18, i === 0 ? 19 : 14, { stroke: P(K.mut), sw: 1.2 }); }); }
  else { text(bar, title, 0, 13, { size: 13, weight: 500, color: K.tx, w, align: "CENTER" }); oval(bar, w - 37, 10, 24, 24, { fill: P(K.line, 0.08), name: "close" }); vec(bar, "M0 0 L8 8 M8 0 L0 8", w - 29, 18, { stroke: P(K.mut), sw: 1.3 }); }
  return th;
}
function shell(name, w, h, o = {}) {
  const os = o.os || "macOS", compact = w < 860;
  const win = figma.createFrame(); win.name = name; win.resize(w, h); win.fills = [P(K.bg)]; win.clipsContent = true; win.cornerRadius = os === "Windows" ? 8 : 12; win.strokes = [LINE()]; win.strokeWeight = 1;
  figma.currentPage.appendChild(win);
  const th = chrome(win, os, w, "Kinhin"), sw = compact ? 56 : (o.sbw || 208);
  const sb = frame(win, "Sidebar", 0, th, sw, h - th, { fill: P(K.surf2) }); rect(sb, sw - 1, 0, 1, h - th, { fill: LINE(), name: "edge" });
  // The rail has the button in place of the ring, as the Swift app has; from 650 to 859 it is disabled and its tooltip says why.
  if (!compact) { oval(sb, 14, 14, 18, 18, { stroke: P(K.accT), sw: 2.6, name: "kinhin ring" }); text(sb, "Kinhin", 40, 13, { size: 16, weight: 600 }); }
  { const b = frame(sb, compact ? "Icon button/Show sidebar (disabled)" : "Icon button/Hide sidebar", compact ? 14 : sw - 40, 9, 28, 28, { r: 8 }); icon(b, "sidebar", 4, 4, compact ? K.dim : K.mut); }
  SECTIONS.forEach(([lab, ic], i) => { const y = 52 + i * 36, on = lab === o.section;
    if (on) frame(sb, "nav selected", 8, y, sw - 16, 32, { r: 8, fill: P(K.acc, 0.14) });
    icon(sb, ic, compact ? 18 : 18, y + 6, on ? K.accT : K.mut); if (!compact) text(sb, lab, 46, y + 8, { size: 13, weight: on ? 600 : 500, color: on ? K.accT : K.tx }); });
  icon(sb, "star", 18, h - th - 36, "#B7791F"); if (!compact) text(sb, "Support kinhin", 46, h - th - 34, { size: 13, color: K.mut });
  const cx = sw, cw = w - sw, content = frame(win, "Content", cx, th, cw, h - th, {});
  return { win, content, cw, ch: h - th, th, compact };
}
function sheet(content, cw, ch, title, w, h) { // modal over a dimmed window
  rect(content, 0, 0, cw, ch, { fill: P("#000000", K.scrim), name: "scrim" });
  const s = frame(content, "Sheet", (cw - w) / 2, (ch - h) / 2, w, h, { r: 14, fill: P(K.surf), stroke: LINE() }); text(s, title, 20, 18, { size: 17, weight: 600 }); return s;
}

// ---- variants: right-to-left mirroring and German copy (long-string test) ----------------------------------------
function mirrorKids(f) {
  for (const c of f.children) {
    c.x = f.width - c.x - c.width;
    if (c.type === "TEXT") { const a = c.textAlignHorizontal; c.textAlignHorizontal = a === "LEFT" ? "RIGHT" : a === "RIGHT" ? "LEFT" : a; }
    else if (c.children && c.children.length) mirrorKids(c);
  }
}
function rtl(win) { const W = win.width; for (const ch of win.children) { if (ch.name === "Sidebar") { ch.x = W - ch.width; mirrorKids(ch); } else if (ch.name === "Content") { ch.x = 0; mirrorKids(ch); } } return win; }
const DE = { "Tasks": "Aufgaben", "Fleet": "Flotte", "Runtimes": "Laufzeiten", "Accounts": "Konten", "Toolchains": "Werkzeugketten", "Isolation": "Isolierung", "Diagnostics": "Diagnose", "Settings": "Einstellungen", "Support kinhin": "kinhin unterstützen",
  "Cron jobs and one-off tasks, each run isolated.": "Cron-Jobs und einmalige Aufgaben, jeweils isoliert ausgeführt.", "New Task…": "Neue Aufgabe…", "Run a Command…": "Befehl ausführen…", "All tasks": "Alle Aufgaben", "NEXT RUN": "NÄCHSTER LAUF", "LAST 24 HOURS": "LETZTE 24 STUNDEN", "RUNNING NOW": "LÄUFT GERADE",
  "TASK": "AUFGABE", "ISOLATION": "ISOLIERUNG", "LAST RUN": "ZULETZT", "ON": "AN", "Run now": "Starten", "succeeded": "erfolgreich", "failed": "fehlerhaft", "never run": "nie gelaufen", "Sandbox user": "Sandbox", "in 12 min": "in 12 Min.", "in 2 days": "in 2 Tagen", "Refresh": "Aktualisieren",
  "nightly-backup": "nächtliche-sicherung", "weekly-release-notes": "wöchentliche-hinweise", "Every day at 02:00 · Europe/Berlin": "Jeden Tag um 02:00 Uhr · Europe/Berlin", "Mondays at 09:00 · America/New_York": "Montags um 09:00 Uhr · America/New_York",
  "Pause": "Pausieren", "Stop": "Stoppen", "Running": "Läuft", "Dismiss": "Ausblenden", "Disk is almost full — new VMs are held until space frees up.": "Der Datenträger ist fast voll — neue VMs werden gehalten, bis Speicher frei wird.", "Current jobs": "Aktuelle Jobs", "Queued work": "Wartende Jobs", "View job": "Job ansehen", "Delete": "Löschen", "Run next": "Als Nächstes",
  "Queue ETA": "Warteschlange · ETA", "From 24 finished jobs · last 30 days": "Aus 24 abgeschlossenen Jobs · letzte 30 Tage", "Mean 1m 18s · median 1m 12s · 8 job slots": "Mittelwert 1m 18s · Median 1m 12s · 8 Job-Slots", "Medium confidence": "Mittlere Zuverlässigkeit",
  "≈ 2m 36s to clear 3 queued jobs": "≈ 2m 36s zum Leeren von 3 wartenden Jobs", "≈ 2m 36s to clear 4 queued jobs": "≈ 2m 36s zum Leeren von 4 wartenden Jobs", "≈ 48s left": "noch ≈ 48s", "≈ 26s left": "noch ≈ 26s", "≈ 31s left": "noch ≈ 31s" };
function de(win) { const walk = (n) => { if (n.type === "TEXT") { const t = DE[n.characters]; if (t) { n.characters = t; const p = n.parent;
      if (p && (p.name === "Button" || p.name === "Badge")) { const w0 = n.width; n.textAutoResize = "WIDTH_AND_HEIGHT"; const nw = Math.ceil(n.width) + (p.name === "Badge" ? 16 : 28); const oldW = p.width; n.resize(nw, n.height); n.x = 0; n.textAlignHorizontal = "CENTER"; const right = p.x + oldW, oldX = p.x, d = nw - oldW; p.resize(nw, p.height); if (p.parent && right > p.parent.width - 30) { p.x = right - nw; if (p.name === "Button") p.parent.children.forEach((c) => { if (c !== p && c.name === "Button" && c.y === p.y && c.x < oldX) c.x -= d; }); } } } } if (n.children) n.children.forEach(walk); }; walk(win); return win; }
