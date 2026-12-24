// Tokens and component sheet for the shared Flutter UI. Colours map 1:1 to the Flutter ThemeData extension (see docs).
function tokensSheet() {
  const f = figma.createFrame(); f.name = "tokens"; f.resize(1240, 1180); f.fills = [P(K.bg)]; figma.currentPage.appendChild(f);
  text(f, "kinhin shared UI: tokens and components", 32, 28, { size: 22, weight: 600 }); text(f, "One design system for macOS, Linux and Windows. Inter, one blue accent, solid fills, no gradients. Only the window chrome adapts per OS.", 32, 60, { size: 13, color: K.mut, w: 900 });
  const sw = (n, h, x, y) => { rect(f, x, y, 56, 40, { fill: P(h), r: 8, stroke: LINE(), name: n }); text(f, n, x + 64, y + 4, { size: 12, weight: 500 }); text(f, h, x + 64, y + 22, { size: 12, mono: true, color: K.dim }); };
  text(f, "Color (" + (K === THEMES.light ? "light" : "dark") + ")", 32, 104, { size: 15, weight: 600 });
  [["bg", K.bg], ["surface", K.surf], ["surface-2", K.surf2], ["text", K.tx], ["text-muted", K.mut], ["text-dim", K.dim], ["accent", K.acc], ["accent-text", K.accT], ["ok", K.ok], ["warn", K.warn], ["danger", K.err], ["teal", K.teal]].forEach((a, i) => sw(a[0], a[1], 32 + (i % 6) * 190, 134 + Math.floor(i / 6) * 56));
  text(f, "Type", 32, 262, { size: 15, weight: 600 }); [["Title 22 / 600", 22, 600], ["Section 15 / 600", 15, 600], ["Body 13 / 400", 13, 400], ["Label 12 / 500", 12, 500]].forEach((t, i) => text(f, t[0], 32, 292 + i * 32, { size: t[1], weight: t[2] })); text(f, "Mono 12: fastlane ios release", 32, 424, { size: 12, mono: true });
  text(f, "Spacing and radii", 360, 262, { size: 15, weight: 600 }); [2, 4, 8, 12, 16, 20, 24].forEach((s, i) => { rect(f, 360 + i * 60, 296, 40, s, { fill: P(K.acc), name: "space " + s }); text(f, String(s), 360 + i * 60, 326, { size: 12, color: K.dim }); }); [2, 4, 6, 8, 12].forEach((r, i) => { rect(f, 360 + i * 76, 356, 56, 56, { stroke: P(K.mut), sw: 1.5, r, name: "radius " + r }); text(f, "r" + r, 360 + i * 76, 418, { size: 12, color: K.dim }); });
  text(f, "Icons (one line set on every OS)", 780, 262, { size: 15, weight: 600 }); ["fleet", "hosts", "runners", "tasks", "isolation", "toolchains", "accounts", "capacity", "logs", "diagnostics", "settings", "plus", "search", "check", "x", "alert", "refresh", "eye", "bolt", "box", "clock", "info"].forEach((n, i) => icon(f, n, 780 + (i % 11) * 38, 296 + Math.floor(i / 11) * 40, K.mut));
  ["macos", "linux", "docker", "host"].forEach((n, i) => { runtimeTile(f, n, 780 + i * 110, 390); text(f, ["macOS", "Linux", "Docker", "Host"][i], 826 + i * 110, 400, { size: 12, weight: 500 }); });
  text(f, "Components", 32, 470, { size: 15, weight: 600 });
  button(f, "Primary", 32, 504, { primary: true }); button(f, "Secondary", 130, 504); button(f, "Delete", 244, 504, { danger: true }); button(f, "With icon", 330, 504, { icon: "plus" });
  badge(f, "Neutral", 460, 509); badge(f, "Ready", 530, 509, "ok"); badge(f, "Warning", 590, 509, "warn"); badge(f, "Failed", 664, 509, "err"); badge(f, "Default", 724, 509, "acc"); osBadge(f, "macOS", 800, 509); osBadge(f, "Linux", 872, 509); osBadge(f, "Windows", 940, 509);
  toggle(f, 32, 560, true); toggle(f, 80, 560, false); check(f, 140, 561, true); check(f, 170, 561, false); segmented(f, ["All", "Info", "Warn"], 0, 210, 552, { iw: 64 });
  // The button that the keyboard is on has a ring.
  text(f, "Keyboard focus", 440, 564, { size: 12, color: K.mut });
  [["Primary", { primary: true }, K.tx], ["Secondary", {}, K.accT], ["Delete", { danger: true }, K.accT]].reduce((x, [n, o, ring]) => { const b = button(f, n, x, 556, o); b.strokes = [P(ring)]; b.strokeWeight = 2; return x + b.width + 12; }, 540);
  field(f, "Label", "Value", 32, 600, 240); field(f, "Select", "macOS (Tart)", 292, 600, 240, { select: true }); field(f, "Error", "5", 552, 600, 240, { err: "Exceeds most at once (3)." }); field(f, "Mono", "fastlane ios release", 812, 600, 240, { mono: true });
  banner(f, "warn", "A host is almost out of disk.", 32, 700, 560, "Dismiss"); banner(f, "err", "Fleet not responding.", 612, 700, 560, "Restart"); banner(f, "ok", "Image rebuilt.", 32, 756, 560); banner(f, "acc", "Update 1.4 is available.", 612, 756, 560, "Install");
  bar(f, 32, 828, 300, 0.45, "acc"); bar(f, 360, 828, 300, 0.8, "warn"); bar(f, 690, 828, 300, 0.95, "err");
  statCard(f, "Runners", "12", "9 busy", 32, 860, 220); const t = table(f, 270, 860, 900, [{ h: "Host", w: 2 }, { h: "OS", w: 1 }, { h: "Status", w: 1 }], [["mac-studio-01", cellOS("macOS"), cellStatus("Healthy", "ok")], ["win-runner-01", cellOS("Windows"), cellStatus("Disk low", "warn")]]);
  return f;
}
