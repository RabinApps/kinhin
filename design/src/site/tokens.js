// Tokens and components sheet: swatches, type scale, radii, components. Feeds website/src/styles/tokens.css.
function sheet(themeName) {
  const W = 1440, H = 2110; const f = pageFrame("Tokens and components", W, H, { gridH: H });
  text(f, "kinhin.dev design tokens", 80, 60, { size: 44, weight: 700, ls: -3 });
  text(f, "One blue accent for the interface; diagrams add one colour per role. Solid fills only: no gradients, no glows. Geist and Geist Mono.", 80, 120, { size: 17, color: K.mut });
  const sw = (x, y, name, h, a = 1, th = "dark") => { rect(f, x, y, 150, 72, { r: 10, fill: P(h, a), stroke: BORDER(), name }); mono(f, name, x, y + 80, { size: 12, color: K.tx, weight: 500 }); mono(f, h + (a < 1 ? " /" + a : ""), x, y + 98, { size: 11.5, color: K.dim }); };
  mono(f, "DARK", 80, 182, { size: 12, color: K.a1, weight: 500, ls: 8 });
  [["bg", "#05060A"], ["bg-2", "#090B12"], ["surface", "#0D1019"], ["code", "#070910"], ["text", "#EAEEF6"], ["muted", "#8B93A7"], ["dim", "#7A8399"], ["accent", "#3D8BFF"]].forEach(([n, h], i) => sw(80 + i * 168, 206, n, h));
  mono(f, "LIGHT", 80, 334, { size: 12, color: K.a1, weight: 500, ls: 8 });
  [["bg", "#F6F7FB"], ["bg-2", "#EEF0F7"], ["surface", "#FFFFFF"], ["code", "#0F1320"], ["text", "#0B0E14"], ["muted", "#4B5366"], ["dim", "#586179"], ["accent", "#1D5FE0"]].forEach(([n, h], i) => sw(80 + i * 168, 358, n, h));
  mono(f, "Text on tinted surfaces uses a deeper accent in light mode: accent-text #1850C8 (the fill stays #1D5FE0). Dim text: #7A8399 dark, #586179 light.", 80, 488, { size: 12, color: K.mut });
  mono(f, "TYPE", 80, 530, { size: 12, color: K.a1, weight: 500, ls: 8 });
  [["display", 72, 700, "Every job"], ["h1", 52, 700, "Quick start"], ["h2", 28, 700, "Requirements"], ["lead", 18, 400, "Ephemeral runners that scale to your queue."], ["body", 15.5, 400, "Every job gets a fresh VM or container."], ["label", 12.5, 500, "// WHAT YOU GET"]].forEach(([n, s, w, t], i) => { mono(f, n + " · " + s, 80, 580 + i * 70 + 10, { size: 12, color: K.dim }); text(f, t, 260, 570 + i * 70, { size: Math.min(s, 64), weight: w, ls: s > 40 ? -3 : 0, mono: n === "label", color: n === "label" ? K.a1 : K.tx }); });
  mono(f, "RADIUS / BORDER", 780, 530, { size: 12, color: K.a1, weight: 500, ls: 8 });
  [[8, "button, input"], [12, "code, callout"], [16, "panel, card"], [20, "media"]].forEach(([r, n], i) => { rect(f, 780 + i * 150, 570, 110, 80, { r, fill: P(K.panel, K.pa), stroke: BORDER() }); mono(f, r + "px", 780 + i * 150, 662, { size: 12, color: K.tx }); mono(f, n, 780 + i * 150, 680, { size: 11, color: K.dim }); });
  mono(f, "COMPONENTS", 80, 1010, { size: 12, color: K.a1, weight: 500, ls: 8 });
  button(f, "Get started", 80, 1050, { primary: true, w: 140, h: 48 }); button(f, "CLI reference", 236, 1050, { w: 150, h: 48 });
  chip(f, "BETA", 420, 1060, { color: K.a1 }); chip(f, "online", 500, 1060, { color: K.a1, dot: K.a1 });
  codeBlock(f, 80, 1130, 560, [["$ kinhin start", "#EAEEF6"], ["✓ fleet online", K.a1]], { title: "terminal" });
  const c = frame(f, "Callout", 700, 1050, 620, 92, { r: 12, fill: P(K.a1, 0.08), stroke: P(K.a1, 0.35) }); rect(c, 0, 0, 3, 92, { fill: P(K.a1) }); mono(c, "TIP", 22, 16, { size: 11.5, color: K.a1, weight: 500, ls: 10 }); text(c, "Callouts, tips and warnings all use the same blue treatment.", 22, 40, { size: 15, w: 570 });
  const wn = frame(f, "Callout warning", 700, 1160, 620, 92, { r: 12, fill: P(K.panel, K.pa), stroke: P(K.a1, 0.6) }); rect(wn, 0, 0, 3, 92, { fill: P(K.a1) }); mono(wn, "WARNING", 22, 16, { size: 11.5, color: K.tx, weight: 500, ls: 10 }); text(wn, "Warnings add a stronger outline instead of a new colour.", 22, 40, { size: 15, w: 570 });
  // platform labels: under a title, and beside a section heading
  mono(f, "PLATFORM LABELS", 80, 1310, { size: 12, color: K.a1, weight: 500, ls: 8 });
  platformBadge(f, "macOS and Linux (preview)", "Under a page title. The note is always on its own line.", 80, 1342, { w: 500 });
  platformBadge(f, "macOS", "Beside a heading, centred on its text.", 700, 0, { beside: text(f, "Tart Linux VMs", 700, 1338, { size: 28, weight: 700, ls: -2 }), w: 600 });
  // diagram roles: the three faces of a piece in each theme, then the floor (top, sides, line)
  mono(f, "DIAGRAM ROLES", 80, 1440, { size: 12, color: K.a1, weight: 500, ls: 8 });
  text(f, "Top, left and right face of every piece. One colour per role, always with a label.", 80, 1464, { size: 15, color: K.mut });
  ["dark", "light"].forEach((th, row) => {
    const y = 1506 + row * 288, b = frame(f, "Diagram roles " + th, 80, y, 1280, 268, { r: 16, fill: P(THEMES[th].bg), stroke: P(THEMES[th].border, THEMES[th].ba) }), tx = THEMES[th].tx, mut = THEMES[th].mut;
    mono(b, th.toUpperCase(), 24, 18, { size: 12, color: THEMES[th].a1, weight: 500, ls: 8 });
    ["forge", "kinhin", "macos", "linux", "docker", "host", "neutral", "floor"].forEach((n, i) => {
      const cx = 24 + i * 155, c = ROLES[th][n], d = iso(b, cx + 46, 74, 1);
      if (n === "floor") d.box(n, 0, 0, -12, 52, 52, 12, c, c[3]); else d.box(n, 4, 4, -8, 44, 44, 40, c);
      mono(b, n, cx, 146, { size: 13, color: tx, weight: 500 });
      (n === "floor" ? ["top", "left", "right", "line"] : ["top", "left", "right"]).forEach((k, j) => { rect(b, cx, 173 + j * 20, 12, 12, { r: 3, fill: P(c[j]), stroke: P(THEMES[th].border, THEMES[th].ba), name: n + " " + k }); mono(b, c[j], cx + 20, 172 + j * 20, { size: 12, color: mut }); mono(b, k, cx + 80, 172 + j * 20, { size: 12, color: mut }); });
    });
  });
  return f;
}
