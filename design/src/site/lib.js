// Helpers for the kinhin.dev design. Concatenated in front of each page script by build.mjs and run
// with `openpencil eval` (Figma plugin API). Everything is absolutely positioned; text reports its height.
const THEMES = {
  dark: { bg: "#05060A", bg2: "#090B12", surf: "#0D1019", border: "#FFFFFF", ba: 0.09, tx: "#EAEEF6", mut: "#8B93A7", dim: "#7A8399",
          a1: "#3D8BFF", a2: "#3D8BFF", atx: "#3D8BFF", ok: "#7DB2FF", warn: "#7DB2FF", err: "#7DB2FF", grid: "#FFFFFF", ga: 0.035, glow: 0.22, panel: "#FFFFFF", pa: 0.04, code: "#070910" },
  light: { bg: "#F6F7FB", bg2: "#EEF0F7", surf: "#FFFFFF", border: "#0B0E14", ba: 0.1, tx: "#0B0E14", mut: "#4B5366", dim: "#586179", a1: "#1D5FE0", a2: "#1D5FE0", atx: "#1850C8",
           ok: "#1D5FE0", warn: "#1D5FE0", err: "#1D5FE0", grid: "#0B0E14", ga: 0.05, glow: 0.14, panel: "#0B0E14", pa: 0.035, code: "#0F1320" },
};
let K = THEMES.dark;
// Diagram roles: [top, left, right] face colours. `floor` adds the line colour used for slab edges and tracks.
const HOST = { dark: ["#AAB6CF", "#66738F", "#434E66"], light: ["#C3CBDB", "#8A95AD", "#667089"] };
const ROLES = {
  dark: { forge: ["#C4B5FD", "#8B6CF0", "#6847CF"], kinhin: ["#8FBDFF", "#3D8BFF", "#2463C4"], macos: ["#7CEBD8", "#1FB8A3", "#13806F"], linux: ["#FFDB80", "#F0AE1F", "#B27B0C"],
          docker: ["#FFA8B5", "#F0607A", "#B83C54"], host: HOST.dark, neutral: HOST.dark, floor: ["#141A2B", "#0D1220", "#0A0E19", "#2C3957"] },
  light: { forge: ["#A78BFA", "#7C5CE0", "#5B3FB8"], kinhin: ["#6BA3FF", "#1D5FE0", "#1648AB"], macos: ["#4FD1BD", "#0F9482", "#0B6B5E"], linux: ["#F7C04A", "#C98A0A", "#94640A"],
           docker: ["#F58A9B", "#D6405C", "#A32C44"], host: HOST.light, neutral: HOST.light, floor: ["#E6EAF4", "#CFD6E6", "#BDC6DA", "#A9B4CC"] },
};
let R = ROLES.dark;
const setTheme = (n) => { K = THEMES[n]; R = ROLES[n]; };
const hex = (h) => ({ r: parseInt(h.slice(1, 3), 16) / 255, g: parseInt(h.slice(3, 5), 16) / 255, b: parseInt(h.slice(5, 7), 16) / 255 });
const P = (h, a = 1) => ({ type: "SOLID", color: hex(h), opacity: a });
const GT = { h: { m00: 1, m01: 0, m02: 0, m10: 0, m11: 1, m12: 0 }, v: { m00: 0, m01: 1, m02: 0, m10: -1, m11: 0, m12: 1 }, d: { m00: 0.7, m01: 0.7, m02: 0, m10: -0.7, m11: 0.7, m12: 0.5 } };
const GL = (stops) => P(stops[stops.length > 1 ? 1 : 0][1], 1); // no gradients in this design: solid only
const GR = (h, a) => P(h, a);
const BORDER = () => P(K.border, K.ba);
const ACC = () => P(K.a1);

const FONTS = [["Geist", "Regular"], ["Geist", "Medium"], ["Geist", "Bold"], ["GeistMono", "Regular"], ["GeistMono", "Medium"]];
async function loadFonts() { for (const [family, style] of FONTS) await figma.loadFontAsync({ family, style }); }

function frame(parent, name, x, y, w, h, o = {}) {
  const f = figma.createFrame(); f.name = name; f.x = x; f.y = y; f.resize(w, h);
  f.fills = o.fill === undefined ? [] : Array.isArray(o.fill) ? o.fill : [o.fill];
  f.clipsContent = o.clip !== false; if (o.r) f.cornerRadius = o.r;
  if (o.stroke) { f.strokes = [o.stroke]; f.strokeWeight = o.sw || 1; }
  if (o.fx) f.effects = o.fx;
  parent.appendChild(f); return f;
}
function rect(parent, x, y, w, h, o = {}) {
  const r = figma.createRectangle(); r.name = o.name || "Rectangle"; r.x = x; r.y = y; r.resize(w, h);
  r.fills = o.fill === undefined ? [] : Array.isArray(o.fill) ? o.fill : [o.fill];
  if (o.r) r.cornerRadius = o.r;
  if (o.stroke) { r.strokes = [o.stroke]; r.strokeWeight = o.sw || 1; }
  if (o.fx) r.effects = o.fx; if (o.op !== undefined) r.opacity = o.op;
  parent.appendChild(r); return r;
}
function oval(parent, x, y, w, h, o = {}) {
  const e = figma.createEllipse(); e.name = o.name || "Ellipse"; e.x = x; e.y = y; e.resize(w, h);
  e.fills = o.fill === undefined ? [] : Array.isArray(o.fill) ? o.fill : [o.fill];
  if (o.stroke) { e.strokes = [o.stroke]; e.strokeWeight = o.sw || 1; }
  if (o.fx) e.effects = o.fx; if (o.op !== undefined) e.opacity = o.op;
  parent.appendChild(e); return e;
}
const shadow = (h, a, r, y = 0) => ({ type: "DROP_SHADOW", color: { ...hex(h), a }, offset: { x: 0, y }, radius: r, spread: 0, visible: true, blendMode: "NORMAL" });
const glow = () => null; // glows are gradients: not used
function line(parent, x, y, w, h, fill, name = "Line") { return rect(parent, x, y, w, h, { fill, name }); }
function grid(parent, w, h, step = 56, name = "Grid") {
  const g = frame(parent, name, 0, 0, w, h, {});
  for (let x = 0; x <= w; x += step) line(g, x, 0, 1, h, P(K.grid, K.ga), "v");
  for (let y = 0; y <= h; y += step) line(g, 0, y, w, 1, P(K.grid, K.ga), "h");
  return g;
}
function vec(parent, d, o = {}) {
  const v = figma.createVector(); v.name = o.name || "Vector"; v.vectorPaths = [{ windingRule: "NONE", data: d }];
  v.strokes = [o.stroke || P(K.a1)]; v.strokeWeight = o.sw || 2; v.fills = []; v.x = o.x || 0; v.y = o.y || 0; if (o.op !== undefined) v.opacity = o.op;
  parent.appendChild(v); return v;
}
// text(parent, str, x, y, {size, w, weight: 400|500|700, mono, color, a, lh, ls, align, gradient})
function text(parent, s, x, y, o = {}) {
  const t = figma.createText(); const wt = o.weight >= 700 ? "Bold" : o.weight >= 500 ? "Medium" : "Regular";
  t.fontName = { family: o.mono ? "GeistMono" : "Geist", style: o.mono && wt === "Bold" ? "Medium" : wt };
  t.characters = s; t.fontSize = o.size || 16; t.x = x; t.y = y;
  t.fills = [o.gradient || P(o.color || K.tx, o.a === undefined ? 1 : o.a)];
  if (o.lh) t.lineHeight = { value: o.lh, unit: "PIXELS" };
  if (o.ls !== undefined) t.letterSpacing = { value: o.ls, unit: "PERCENT" };
  if (o.align) t.textAlignHorizontal = o.align;
  if (o.w) { t.resize(o.w, Math.max(t.height, 10)); t.textAutoResize = "HEIGHT"; }
  t.name = o.name || s.slice(0, 40);
  parent.appendChild(t); return t;
}
const mono = (parent, s, x, y, o = {}) => text(parent, s, x, y, { mono: true, ...o });

function logoMark(parent, x, y, s, color) {
  // the kinhin ring: stroke circle (mark.svg is r=18.25 stroke 3.5 in a 64 box)
  const d = s * (36.5 / 64), sw = s * (3.5 / 64);
  return oval(parent, x + (s - d) / 2, y + (s - d) / 2, d, d, { stroke: P(color || K.a1), sw, name: "Ring" });
}
// one of the site's line icons (ICONS, from build.mjs) in an s x s box
function icon(parent, name, x, y, s, color) {
  const k = s / 24, cmds = ICONS[name], xs = [], ys = [];
  cmds.forEach(([, ...q]) => { if (q.length) { xs.push(q.at(-2)); ys.push(q.at(-1)); } });
  const mx = Math.min(...xs), my = Math.min(...ys), n2 = (n) => Math.round(n * k * 1000) / 1000;
  const v = vec(parent, cmds.map(([c, ...q]) => [c, ...q.map((n, i) => n2(n - (i % 2 ? my : mx)))].join(" ")).join(" "), { name: name + " icon", stroke: P(color), sw: 1.75 * k, x: x + mx * k, y: y + my * k });
  v.strokeCap = "ROUND"; v.strokeJoin = "ROUND"; return v;
}
// muted text with **bold** parts in the main text colour and [links] in the accent colour
function rich(parent, s, x, y, o = {}) {
  const runs = s.split(/(\*\*.+?\*\*|\[.+?\])/).filter(Boolean).map((r) => (r.startsWith("**") ? [r.slice(2, -2), "bold"] : r[0] === "[" ? [r.slice(1, -1), "link"] : [r]));
  const t = text(parent, runs.map(([r]) => r).join(""), x, y, { color: K.mut, ...o }); let at = 0;
  for (const [r, kind] of runs) {
    const end = at + r.length;
    if (kind) t.setRangeFills(at, end, [P(kind === "bold" ? K.tx : K.atx || K.a1)]);
    if (kind === "bold") t.setRangeFontName(at, end, { family: "Geist", style: "Bold" }); // Geist 600 on the site; only these faces are bundled
    at = end;
  }
  return t;
}
function chip(parent, s, x, y, o = {}) {
  const c = o.color || K.a1; const wd = Math.ceil(s.length * (o.mono === false ? 7 : 7.4)) + 24;
  const f = frame(parent, "Chip", x, y, wd, 26, { r: 13, fill: P(c, 0.1), stroke: P(c, 0.35) });
  const t = mono(f, s, 12, 6, { size: 12, color: c, weight: 500 });
  if (o.dot) { // the dot, 6 apart from the text, centred together
    f.resize(wd + 12, 26); t.x = (wd + 12 - t.width) / 2 + 6;
    oval(f, t.x - 12, 10, 6, 6, { fill: P(o.dot), name: "dot" });
  }
  return f;
}
// Platform label (website/platforms.ts). With `beside`, a heading's text node, it sits 14px to its right, centred on it.
// The note always takes its own line, 8px under the taller of the two. Returns the bottom edge.
function platformBadge(parent, label, note, x, y, o = {}) {
  const h = o.beside, b = chip(parent, "Runs on: " + label, h ? h.x + h.width + 14 : x, h ? h.y + h.height / 2 - 13 : y); b.name = "Platform label";
  const end = Math.max(b.y + 26, h ? h.y + h.height : 0); if (!note) return end;
  const n = text(parent, note, x, end + 8, { size: 14, color: K.mut, lh: 20, w: o.w || 620, name: "Platform note" }); return end + 8 + n.height;
}
function button(parent, s, x, y, o = {}) {
  const w = o.w || Math.ceil(s.length * 8.4) + 44, h = o.h || 44;
  if (o.primary) {
    const f = frame(parent, "Button", x, y, w, h, { r: 10, fill: ACC() });
    text(f, s, 0, (h - 20) / 2, { size: 15, weight: 500, color: "#04060B", w, align: "CENTER" }); return f;
  }
  const f = frame(parent, "Button", x, y, w, h, { r: 10, fill: P(K.panel, K.pa), stroke: BORDER() });
  text(f, s, 0, (h - 20) / 2, { size: 15, weight: 500, w, align: "CENTER" }); return f;
}
function panel(parent, name, x, y, w, h, o = {}) {
  return frame(parent, name, x, y, w, h, { r: o.r === undefined ? 16 : o.r, fill: o.fill || P(K.panel, K.pa), stroke: o.stroke || BORDER(), clip: o.clip, fx: o.fx });
}
// terminal / code block. lines: array of [text, color?]. o.title: a window bar; o.tabs: a window bar with tabs, o.open the one showing
function codeBlock(parent, x, y, w, lines, o = {}) {
  const lh = 22, pad = 18, head = o.tabs ? 45 : o.title ? 38 : 0, mh = o.methods ? 44 : 0, h = lines.length * lh + pad * 2 + head + mh;
  const f = frame(parent, o.name || "Code", x, y, w, h, { r: 12, fill: P(K.code), stroke: BORDER(),  });
  if (o.title) {
    line(f, 0, head - 1, w, 1, BORDER(), "sep");
    for (let i = 0; i < 3; i++) oval(f, 16 + i * 16, 13, 10, 10, { fill: P("#FFFFFF", 0.18) });
    mono(f, o.title, 0, 11, { size: 12, color: "#8B93A7", w, align: "CENTER" });
  }
  if (o.tabs) {
    line(f, 0, head - 1, w, 1, BORDER(), "sep");
    for (let i = 0; i < 3; i++) oval(f, 16 + i * 18, 17, 10, 10, { fill: P("#FFFFFF", 0.18) });
    let tx = 78;
    o.tabs.forEach((s, i) => {
      const on = i === o.open, t = mono(f, s, tx + 14, 14, { size: 12.5, color: on ? "#EAEEF6" : "#8B93A7", weight: 500 }), tw = Math.ceil(t.width) + 28;
      if (on) rect(f, tx, head - 2, tw, 2, { fill: P("#3D8BFF"), name: "open tab" });
      tx += tw;
    });
  }
  if (o.methods) { // a second row of tabs under the first: how to install, on the system above
    let mx = pad;
    o.methods.forEach((s, i) => {
      const on = i === (o.method ?? 0), t = mono(f, s, mx + 12, head + 14, { size: 12, color: on ? "#EAEEF6" : "#8B93A7", weight: 500 }), tw = Math.ceil(t.width) + 24;
      if (on) { rect(f, mx, head + 8, tw, 28, { r: 8, fill: P("#FFFFFF", 0.1), name: "open method" }); f.appendChild(t); } // the pill under its label
      mx += tw + 4;
    });
  }
  lines.forEach((l, i) => {
    const [s, c] = Array.isArray(l) ? l : [l];
    mono(f, s, pad, head + mh + pad + i * lh, { size: 13.5, color: c || "#C8D0E0", lh });
  });
  return f;
}
function nav(parent, w, o = {}) {
  const h = 68; const f = frame(parent, "Nav", 0, 0, w, h, { fill: P(K.bg, 0.72) });
  line(f, 0, h - 1, w, 1, BORDER(), "border");
  const px = w < 600 ? 20 : 40;
  logoMark(f, px - 6, 18, 32); text(f, "kinhin", px + 30, 21, { size: 19, weight: 700, ls: -2 });
  if (w >= 900) { // the site folds its links into the menu below 900px
    chip(f, "BETA", px + 112, 21, { color: K.a2 });
    // Six links fit beside the buttons only above 1180px; below that the site folds them into the menu.
    if (w > 1180) ["Guide", "Blog", "Docs", "Calculator", "Community", "Contact"].forEach((s, i) => mono(f, s, px + 196 + [0, 72, 144, 216, 326, 426][i], 24, { size: 13.5, color: i === (o.active ?? -1) ? K.tx : K.mut, weight: 500 }));
    else { rect(f, w - px - 232, 28, 22, 2, { fill: P(K.tx) }); rect(f, w - px - 232, 38, 22, 2, { fill: P(K.tx) }); }
    if (w >= 900) { // the stars button drops out below 900 so the links never collide with the buttons
      const su = frame(f, "Support", w - px - 310, 16, 100, 36, { r: 8, fill: P(K.panel, K.pa), stroke: BORDER() });
      text(su, "♥", 74, 8, { size: 14, color: K.a1 }); mono(su, "Support", 14, 10, { size: 13, color: K.mut });
      const gh = frame(f, "Stars", w - px - 440, 16, 120, 36, { r: 8, fill: P(K.panel, K.pa), stroke: BORDER() });
      mono(gh, "★ 1.2k", 0, 10, { size: 13, color: K.mut, w: 120, align: "CENTER" });
    }
    const sr = frame(f, "Search", w - px - 200, 16, 90, 36, { r: 8, fill: P(K.panel, K.pa), stroke: BORDER() });
    mono(sr, "⌘ K", 0, 10, { size: 13, color: K.mut, w: 90, align: "CENTER" });
    const dl = frame(f, "Download", w - px - 100, 16, 110, 36, { r: 10, fill: ACC() });
    text(dl, "Download", 0, 8, { size: 14, weight: 500, color: "#04060B", w: 110, align: "CENTER" });
  } else {
    rect(f, w - px - 22, 28, 22, 2, { fill: P(K.tx) }); rect(f, w - px - 22, 38, 22, 2, { fill: P(K.tx) });
    mono(f, "⌘K", w - px - 70, 24, { size: 13, color: K.mut });
  }
  return f;
}
function pageFrame(name, w, h, o = {}) {
  const f = figma.createFrame(); f.name = name; f.resize(w, h); f.x = o.x || 0; f.y = o.y || 0; f.fills = [P(K.bg)]; f.clipsContent = true;
  figma.currentPage.appendChild(f);
  if (o.grid !== false) grid(f, w, Math.min(h, o.gridH || 900), 56);
  return f;
}

// ---- isometric "clean rooms" drawing -----------------------------------------------------------
// World units: x runs down-right, y runs down-left, z is up. (ox, oy) is where world 0,0,0 lands in the parent; s scales.
// Every face is one solid fill. Draw back to front: slabs, tracks, then pieces by increasing x + y.
function iso(parent, ox, oy, s) {
  const C = Math.cos(Math.PI / 6), T = 6; // T: room wall thickness
  const pt = (x, y, z = 0) => [ox + (x - y) * C * s, oy + ((x + y) / 2 - z) * s];
  const r2 = (n) => Math.round(n * 100) / 100;
  // one vector layer from one or more closed outlines given in world points
  function faces(name, polys, fill, stroke, sw = 1) {
    const ps = polys.map((p) => p.map((q) => pt(...q))), all = ps.flat();
    const mx = Math.min(...all.map((q) => q[0])), my = Math.min(...all.map((q) => q[1]));
    const v = figma.createVector(); v.name = name;
    v.vectorPaths = [{ windingRule: "NONZERO", data: ps.map((p) => p.map((q, i) => `${i ? "L" : "M"} ${r2(q[0] - mx)} ${r2(q[1] - my)}`).join(" ") + " Z").join(" ") }];
    v.fills = fill ? [P(fill)] : []; v.strokes = stroke ? [P(stroke)] : []; v.strokeWeight = sw;
    parent.appendChild(v); v.x = mx; v.y = my; return v;
  }
  function box(name, x, y, z, w, d, h, c, stroke) {
    const X = x + w, Y = y + d, Z = z + h;
    faces(name + " left", [[[x, Y, z], [X, Y, z], [X, Y, Z], [x, Y, Z]]], c[1], stroke);
    faces(name + " right", [[[X, y, z], [X, Y, z], [X, Y, Z], [X, y, Z]]], c[2], stroke);
    faces(name + " top", [[[x, y, Z], [X, y, Z], [X, Y, Z], [x, Y, Z]]], c[0], stroke);
  }
  const slab = (name, x, y, w, d, t = 16) => box(name, x, y, -t, w, d, t, R.floor, R.floor[3]);
  // right-angled path on the floor: a solid band, with dashes along it. pts are [x, y].
  const along = (a, b, f) => { const L = Math.hypot(b[0] - a[0], b[1] - a[1]); return f((b[0] - a[0]) / L, (b[1] - a[1]) / L, L); };
  const strip = (a, u, v, from, to, hw) => [[from, hw], [to, hw], [to, -hw], [from, -hw]].map(([l, w]) => [a[0] + u * l - v * w, a[1] + v * l + u * w]);
  const segs = (pts) => pts.slice(1).map((b, i) => [pts[i], b]);
  const tracks = (name, paths) => faces(name + " track", paths.flatMap((pts) => segs(pts).map(([a, b]) => along(a, b, (u, v, L) => strip(a, u, v, -6, L + 6, 6)))), R.floor[3]);
  const flow = (name, paths, color) => faces(name + " flow", paths.flatMap((pts) => segs(pts).flatMap(([a, b]) => along(a, b, (u, v, L) => {
    const n = Math.max(1, Math.round(L / 15)), step = L / n; return Array.from({ length: n }, (_, i) => strip(a, u, v, (i + 0.2) * step, (i + 0.8) * step, 1.7));
  }))), color);
  const roomFloor = (name, x, y, w, d = w) => faces(name + " floor", [[[x, y], [x + w, y], [x + w, y + d], [x, y + d]]], R.floor[2]);
  // open-topped room: tall back walls, low front walls, a doorway (in the x or y back wall) and the job inside it
  function room(name, x, y, w, role, door) {
    const c = R[role], X = x + w, Y = y + w, H = w * 0.42, lo = w * 0.14, g = 12, m = w / 2, j = w * 0.3;
    if (door === "y") { box(name + " wall", x, y, 0, m - g, T, H, c); box(name + " wall", x + m + g, y, 0, m - g, T, H, c); }
    else box(name + " wall", x, y, 0, w, T, H, c);
    if (door === "x") { box(name + " wall", x, y + T, 0, T, m - g - T, H, c); box(name + " wall", x, y + m + g, 0, T, m - g, H, c); }
    else box(name + " wall", x, y + T, 0, T, w - T, H, c);
    box(name + " job", x + m - j / 2, y + m - j / 2, 0, j, j, j, c);
    box(name + " front wall", X - T, y + T, 0, T, w - T, lo, c); box(name + " front wall", x + T, Y - T, 0, w - T, T, lo, c);
  }
  function tower(x, y, w, h) {
    box("kinhin", x, y, 0, w, w, h, R.kinhin);
    const ring = Array.from({ length: 40 }, (_, i) => [x + w / 2 + Math.cos(i * Math.PI / 20) * w * 0.27, y + w / 2 + Math.sin(i * Math.PI / 20) * w * 0.27, h]);
    faces("kinhin ring", [ring], null, "#FFFFFF", Math.max(2, w * 0.06 * s));
  }
  // a forge's mark (MARKS, from build.mjs) lying on a w x w block top: upright to the reader and only flattened
  function mark(name, x, y, z, w) {
    const [cx, cy] = pt(x + w / 2, y + w / 2, z), k = (w * 0.92 * C * s) / 24;
    const at = (n, i) => (i % 2 ? cy + (n - 12) * k / (2 * C) : cx + (n - 12) * k);
    const cmds = MARKS[name.toLowerCase()].map(([c, ...q]) => [c, ...q.map(at)]);
    const ends = cmds.filter((q) => q.length > 1).flatMap(([, ...q]) => Array.from({ length: q.length / 2 }, (_, i) => [q[2 * i], q[2 * i + 1]]));
    const mx = Math.min(...ends.map((q) => q[0])), my = Math.min(...ends.map((q) => q[1]));
    const v = figma.createVector(); v.name = name + " mark";
    v.vectorPaths = [{ windingRule: "NONZERO", data: cmds.map(([c, ...q]) => [c, ...q.map((n, i) => r2(n - (i % 2 ? my : mx)))].join(" ")).join(" ") }];
    v.fills = [P("#1E1147")]; v.strokes = []; parent.appendChild(v); v.x = mx; v.y = my; return v;
  }
  // title and optional second line; (x, y) is the left, centre or right of the first line's top
  function label(x, y, title, sub, align = "LEFT", size = 15) {
    const W = 200, lx = align === "LEFT" ? x : align === "RIGHT" ? x - W : x - W / 2;
    text(parent, title, lx, y, { size, weight: 500, w: W, align, lh: size + 5 });
    if (sub) mono(parent, sub, lx, y + size + 6, { size: 12, color: K.mut, w: W, align, lh: 16 });
  }
  return { pt, box, slab, tracks, flow, roomFloor, room, tower, mark, label };
}
