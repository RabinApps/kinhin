// Home page: desktop 1440, tablet 768 and mobile 390. build.mjs appends the calls.

function featureCard(parent, x, y, w, h, title, body, tag, accent) {
  const c = panel(parent, "Feature", x, y, w, h);
  glow(c, w - 40, 20, 220, accent, 0.18, "glow");
  // icon tile
  const t = frame(c, "icon", 24, 24, 44, 44, { r: 12, fill: P(accent, 0.12), stroke: P(accent, 0.4) });
  logoMark(t, 6, 6, 32, accent);
  text(c, title, 24, 88, { size: 19, weight: 500, ls: -1.5, w: w - 48 });
  text(c, body, 24, 120, { size: 14.5, color: K.mut, lh: 22, w: w - 48 });
  mono(c, tag + "  →", 24, h - 40, { size: 12.5, color: accent, weight: 500 });
  return c;
}

// ---- fleet diagram: forges, kinhin and one clean room per job -----------------------------------
const FORGES = ["GitHub", "GitLab", "Gitea", "Forgejo"];
const ROOMS = [["macOS VM", "Tart", "macos"], ["Linux container", "apple/container", "linux"], ["Docker", "container", "docker"]];
const zone = (parent, s, x, y, role, align = "LEFT") => mono(parent, s, align === "RIGHT" ? x - 200 : x, y, { size: 12.5, color: ["#C4B5FD", "#3D8BFF", "#5B3FB8", "#1850C8"][(K === THEMES.dark ? 0 : 2) + (role === "forge" ? 0 : 1)], weight: 500, ls: 8, w: 200, align });

// Dashes use the lightest face on the dark track and the mid face on the light one.
const litFace = () => (K === THEMES.dark ? 0 : 1);

// What the drawing promises, and the one runtime it has no room for. (x, y) is the top left; lines is how many the first text wraps to.
function fleetNote(p, x, y, w, lines, size = 15) {
  const lh = size + 8;
  text(p, "By default every job gets its own clean room on your Mac, deleted when the job ends.", x, y, { size, color: K.mut, lh, w });
  mono(p, "Host mode runs jobs on the Mac itself.", x, y + lines * lh + 8, { size: 12, color: K.mut, w, lh: 16 });
}

// wide: both slabs in one row, the three rooms side by side
function fleetWide(p, ox, oy, s) {
  const lit = litFace(), d = iso(p, ox, oy, s), ys = [47, 129, 211, 293], ry = [60, 170, 280], mid = 170, mx = 275, rx = 505, rw = 96;
  d.slab("Forges slab", 0, 0, 120, 340);
  d.slab("Link", 120, mid - 14, mx - 120, 28, 8);
  d.slab("Your Mac slab", mx, 0, 376, 340);
  ry.forEach((y, i) => d.roomFloor(ROOMS[i][0], rx, y - rw / 2, rw));
  const inn = [...ys.map((y) => [[68, y], [94, y]]), [[94, ys[0]], [94, ys[3]]], [[94, mid], [mx + 40, mid]]];
  const out = [[[mx + 105, mid], [450, mid]], [[450, ry[0]], [450, ry[2]]], ...ry.map((y) => [[450, y], [rx + rw / 2 - 12, y]])];
  d.tracks("Queue", inn); d.tracks("Jobs", out);
  d.flow("Queue", inn, R.forge[lit]); d.flow("Jobs", out, R.kinhin[lit]);
  FORGES.forEach((n, i) => { d.box(n, 20, ys[i] - 24, 0, 48, 48, 30, R.forge); d.mark(n, 20, ys[i] - 24, 30, 48); const [x, y] = d.pt(20, ys[i] + 24, 30); d.label(x - 9, y - 15, n, "", "RIGHT"); });
  d.tower(mx + 35, mid - 35, 70, 110);
  ROOMS.forEach(([n, sub, role], i) => { d.room(n, rx, ry[i] - rw / 2, rw, role, "x"); const [x, y] = d.pt(mx + 376, ry[i]); d.label(x + 20, y + 10, n, sub); });
  const [kx, ky] = d.pt(mx + 35, mid - 35, 110); d.label(kx, ky - 46, "kinhin", "autoscales", "CENTER", 17);
  const [fx, fy] = d.pt(0, 0); zone(p, "FORGES", fx + 22, fy - 18, "forge");
  const [zx, zy] = d.pt(mx + 90, 0); zone(p, "YOUR MAC", zx + 8, zy - 26, "kinhin");
}

// compact: each slab is a 2 x 2 square. stacked puts the Mac under the forges (phones); otherwise it sits down-right of them (tablet)
function fleetCompact(p, ox, oy, s, stacked) {
  const lit = litFace(), d = iso(p, ox, oy, s), A = 116, M = 184, c0 = 45, c1 = 139, st = 92, rw = 66;
  const fy = stacked ? 0 : c0 - A / 2, mx = 190, my = stacked ? 190 : 0, fm = fy + A / 2;
  const kx = mx + c0, ky = my + c0;
  d.slab("Forges slab", 0, fy, A, A, 14);
  if (stacked) { d.slab("Link a", A, fm - 11, kx + 11 - A, 22, 8); d.slab("Link b", kx - 11, fm + 11, 22, my - fm - 11, 8); }
  else d.slab("Link", A, fm - 11, mx - A, 22, 8);
  d.slab("Your Mac slab", mx, my, M, M, 14);
  const cells = [[c1, c0, "x"], [c0, c1, "y"], [c1, c1, "x"]];
  cells.forEach(([x, y], i) => d.roomFloor(ROOMS[i][0], mx + x - rw / 2, my + y - rw / 2, rw));
  const fp = [[32, 32], [32, 84], [84, 32], [84, 84]];
  const inn = [...fp.map(([x, y]) => [[x, fy + y], [x, fm]]), stacked ? [[32, fm], [kx, fm]] : [[32, fm], [kx - 23, fm]], ...(stacked ? [[[kx, fm], [kx, ky - 23]]] : [])];
  const out = [[[kx + 23, ky], [mx + c1 - 10, ky]], [[mx + st, ky], [mx + st, my + c1]], [[mx + st, my + c1], [mx + c1 - 10, my + c1]], [[kx, ky + 23], [kx, my + c1 - 10]]];
  d.tracks("Queue", inn); d.tracks("Jobs", out);
  d.flow("Queue", inn, R.forge[lit]); d.flow("Jobs", out, R.kinhin[lit]);
  fp.forEach(([x, y], i) => { d.box(FORGES[i], x - 16, fy + y - 16, 0, 32, 32, 22, R.forge); d.mark(FORGES[i], x - 16, fy + y - 16, 22, 32); });
  d.tower(kx - 23, ky - 23, 46, 64);
  cells.forEach(([x, y, door], i) => d.room(ROOMS[i][0], mx + x - rw / 2, my + y - rw / 2, rw, ROOMS[i][2], door));
  const at = (x, y, z, dx, dy, t, sub, al, size = 14) => { const [a, b] = d.pt(x, y, z); d.label(a + dx, b + dy, t, sub, al, size); };
  at(16, fy + 16, 22, 0, -26, "GitHub", "", "CENTER"); at(0, fy + 66, 0, -8, -22, "GitLab", "", "RIGHT");
  at(66, fy, 0, 8, -22, "Gitea", "", "LEFT");
  if (stacked) at(A - 46, fy + A, -14, -4, 4, "Forgejo", "", "RIGHT"); else at(A, fy + A, -14, 0, 8, "Forgejo", "", "CENTER");
  const ly = stacked ? c0 + 62 : c0 + 12; // phones: tuck the side labels inwards so they fit the panel
  at(mx + M, my + ly, -14, stacked ? 4 : 12, 4, ROOMS[0][0], ROOMS[0][1], "LEFT"); at(mx + ly + (stacked ? 20 : 0), my + M, -14, stacked ? -4 : -12, 4, ROOMS[1][0], ROOMS[1][1], "RIGHT");
  at(mx + M, my + M, -14, 0, 10, ROOMS[2][0], ROOMS[2][1], "CENTER");
  if (stacked) at(kx - 23, ky + 23, 64, -10, -14, "kinhin", "", "RIGHT", 16); else at(kx - 23, ky - 23, 64, 0, -44, "kinhin", "autoscales", "CENTER", 16);
}

// The Linux preview, 16px under the install terminal (tm): centred, muted, with an accent link. Returns the room it takes.
function linuxLine(f, tm, x, w, size, lines) {
  const say = "Also on Linux, as a preview: command line only, jobs run in Docker. ", link = "Linux preview →", lh = size + 8;
  const t = text(f, say + link, x, tm.y + tm.height + 16, { size, color: K.mut, lh, w, align: "CENTER", name: "Linux preview" });
  t.setRangeFills(say.length, say.length + link.length, [P(K.a1)]);
  return 16 + lines * lh;
}

// ---- desktop ---------------------------------------------------------------------------------
function desktop(themeName) {
  const W = 1440, H = 3520;
  const f = pageFrame(`Home / Desktop / ${themeName}`, W, H, { gridH: H });
  // hero atmosphere
  glow(f, 720, 330, 1100, K.a1, K.glow, "hero glow"); glow(f, 1080, 260, 760, K.a2, K.glow * 0.9, "hero glow 2");
  // orbit rings: drawn first and kept inside the hero, so no panel sits on them
  for (const [d, a] of [[560, 0.05], [440, 0.08], [320, 0.12]]) oval(f, 720 - d / 2, 356 - d / 2, d, d, { stroke: P(K.a1, a), sw: 1, name: "orbit" });
  nav(f, W, { active: -1 });
  chip(f, "macOS fleet CI · 4 forges · beta", 520, 128, { dot: K.a1 });
  text(f, "Every job in its own clean room,", 0, 200, { size: 72, weight: 700, ls: -4.5, w: W, align: "CENTER", lh: 78, name: "H1 a" });
  text(f, "on your own machine.", 0, 278, { size: 72, weight: 700, ls: -4.5, w: W, align: "CENTER", lh: 78, color: K.a1, name: "H1 b" });
  text(f, "Ephemeral runners that scale to your queue, store screenshots in every locale, launch videos rebuilt from your repo. No cloud bill, no watermark.", 360, 392, { size: 19, color: K.mut, lh: 30, w: 720, align: "CENTER" });
  button(f, "Get started", 500, 520, { primary: true, w: 140, h: 52 });
  button(f, "Why kinhin?", 656, 520, { w: 140, h: 52 });
  button(f, "CLI reference", 812, 520, { w: 140, h: 52 });
  // fleet diagram
  mono(f, "// HOW IT RUNS", 120, 690, { size: 12.5, color: K.a1, weight: 500, ls: 8 });
  text(f, "Parallel jobs, not a queue.", 120, 718, { size: 40, weight: 700, ls: -3, w: 700 });
  const fd = panel(f, "Fleet diagram", 120, 802, 1200, 680, { r: 20 });
  fleetWide(fd, 440, 72, 1.12);
  fleetNote(fd, 40, 576, 325, 2);

  // install terminal
  const tm = codeBlock(f, 330, 1550, 780, [
    ["$ curl -fsSL https://github.com/RabinApps/kinhin/releases/latest/download/install.sh | bash", "#EAEEF6"],
    ["$ kinhin config init && kinhin auth set", "#EAEEF6"],
    ["$ kinhin image prepare && kinhin start", "#EAEEF6"],
    ["✓ fleet online · 4 runners · 2 forges", K.a1],
  ], { title: "up and running in three commands", glow: true, name: "Install terminal" });
  const d = linuxLine(f, tm, 120, 1200, 16, 1);

  // launch video
  mono(f, "// LAUNCH VIDEO", 120, 1780 + d, { size: 12.5, color: K.a1, weight: 500, ls: 8 });
  text(f, "Rebuilt from your repo, every release.", 120, 1808 + d, { size: 40, weight: 700, ls: -3, w: 700 });
  const v = panel(f, "Video", 120, 1892 + d, 1200, 640, { r: 20, fill: P(K.code) });
  glow(v, 600, 320, 900, K.a2, 0.25, "vglow");
  const play = oval(v, 1080, 540, 64, 64, { fill: P("#FFFFFF", 0.12), stroke: P("#FFFFFF", 0.4), name: "play" });
  vec(v, "M 0 0 L 18 11 L 0 22 Z", { x: 1105, y: 561, stroke: P("#FFFFFF"), sw: 2 });
  const win = frame(v, "App window", 300, 130, 600, 300, { r: 12, fill: P("#FFFFFF", 0.05), stroke: P("#FFFFFF", 0.14) });
  for (let i = 0; i < 3; i++) oval(win, 14 + i * 16, 14, 10, 10, { fill: P("#FFFFFF", 0.2) });
  [["runner-01", 0.9], ["runner-02", 0.9], ["runner-03", 0.5], ["runner-04", 0.5]].forEach(([n, a], i) => { rect(win, 20, 52 + i * 56, 560, 44, { r: 8, fill: P("#FFFFFF", 0.04), name: "row" }); oval(win, 36, 68 + i * 56, 10, 10, { fill: P(K.a1, a) }); mono(win, n, 60, 66 + i * 56, { size: 13, color: "#C8D0E0" }); mono(win, a > 0.6 ? "running  ·  macOS 15" : "idle", 400, 66 + i * 56, { size: 12.5, color: "#8B93A7" }); });
  const cap = frame(v, "caption", 400, 500, 400, 44, { r: 10, fill: P("#000000", 0.6) }); text(cap, "Commit it. Screenshot it. Ship it.", 0, 11, { size: 17, weight: 500, color: "#FFFFFF", w: 400, align: "CENTER" });
  mono(v, "launch.mp4  ·  1:12  ·  captions · narration · vertical cut", 24, 600, { size: 12.5, color: "#8B93A7" });
  const tabs = frame(v, "tabs", 940, 20, 240, 34, { r: 8, fill: P("#FFFFFF", 0.06), stroke: BORDER() });
  mono(tabs, "launch", 18, 9, { size: 12.5, color: K.tx, weight: 500 }); mono(tabs, "beta-4", 120, 9, { size: 12.5, color: "#8B93A7" });

  // features
  mono(f, "// WHAT YOU GET", 120, 2600 + d, { size: 12.5, color: K.a1, weight: 500, ls: 8 });
  const feats = [
    ["Parallel jobs, not a queue", "A fleet of ephemeral runners scales to your queue, so jobs run side by side.", "Why kinhin", K.a1],
    ["Clean every time", "Every job gets a fresh VM or container, deleted when the job ends. Nothing leaks between jobs.", "Security", K.a1],
    ["Multi-forge, multi-runtime", "GitHub, Gitea, Forgejo and GitLab served from one pool, on Tart, apple/container, Docker or host mode.", "Runtimes & routing", K.a2],
    ["Store screenshots", "One fastlane lane captures localized App Store and Play screenshots in CI.", "Store screenshots", K.a1],
    ["Launch videos from a config", "Write the story in YAML. Get narration, captions, music and a vertical cut on every release.", "Add videos", K.a2],
    ["Menu bar or headless", "The same engine as a macOS app or a LaunchAgent daemon, with one config and one fleet.", "Install", K.a1],
  ];
  feats.forEach((fe, i) => featureCard(f, 120 + (i % 3) * 408, 2636 + d + Math.floor(i / 3) * 252, 384, 236, ...fe));

  // human / agent split
  const sp = panel(f, "For agents", 120, 3160 + d, 1200, 170, { r: 20 });
  glow(sp, 1000, 85, 520, K.a2, 0.22, "g");
  mono(sp, "// FOR AGENTS", 40, 34, { size: 12.5, color: K.a2, weight: 500, ls: 8 });
  text(sp, "Every page is also markdown.", 40, 62, { size: 30, weight: 700, ls: -2 });
  text(sp, "Ask for any URL with Accept: text/markdown, append .md, or start at llms.txt. Agent skills ship in the repo.", 40, 108, { size: 15, color: K.mut, w: 600 });
  codeBlock(sp, 720, 36, 440, [["$ curl -H 'Accept: text/markdown' \\", "#EAEEF6"], ["    https://kinhin.dev/guide/quick-start", "#EAEEF6"], ["# Quick start  …", K.a1]], { name: "curl" });
  // footer
  const ft = frame(f, "Footer", 0, 3370 + d, W, 110, {});
  line(ft, 0, 0, W, 1, BORDER(), "border");
  logoMark(ft, 114, 34, 32); text(ft, "kinhin", 150, 38, { size: 17, weight: 700 });
  mono(ft, "Apache-2.0 · Support · Used by · SupDesk", 120, 76, { size: 12.5, color: K.dim });
  mono(ft, "Your Mac is your CI.", 1000, 40, { size: 13, color: K.mut, w: 320, align: "RIGHT" });
  return f;
}

// ---- mobile ----------------------------------------------------------------------------------
function mobile(themeName) {
  const W = 390, H = 3332;
  const f = pageFrame(`Home / Mobile / ${themeName}`, W, H, { gridH: 760 });
  glow(f, 195, 250, 560, K.a1, K.glow, "hero glow"); glow(f, 330, 200, 360, K.a2, K.glow * 0.9, "hero glow 2");
  nav(f, W);
  chip(f, "macOS fleet CI · 4 forges · beta", 20, 100, { dot: K.a1 });
  text(f, "Every job in its\nown clean room,", 20, 150, { size: 44, weight: 700, ls: -4, w: 350, lh: 48 });
  text(f, "on your own\nmachine.", 20, 246, { size: 44, weight: 700, ls: -4, w: 350, lh: 48, color: K.a1 });
  text(f, "Ephemeral runners that scale to your queue, store screenshots in every locale, launch videos rebuilt from your repo. No cloud bill, no watermark.", 20, 356, { size: 16, color: K.mut, lh: 25, w: 350 });
  button(f, "Get started", 20, 480, { primary: true, w: 350, h: 50 });
  button(f, "Why kinhin?", 20, 542, { w: 350, h: 50 });
  mono(f, "// HOW IT RUNS", 20, 650, { size: 12, color: K.a1, weight: 500, ls: 8 });
  text(f, "Parallel jobs, not a queue.", 20, 674, { size: 28, weight: 700, ls: -2, w: 350 });
  const fd = panel(f, "Fleet diagram", 20, 730, 350, 580, { r: 18 });
  fleetCompact(fd, 175, 56, 0.95, true);
  zone(fd, "FORGES", 18, 18, "forge"); zone(fd, "YOUR MAC", 18, 238, "kinhin");
  fleetNote(fd, 18, 490, 314, 2, 14);
  const tm = codeBlock(f, 20, 1370, 350, [["$ curl -fsSL …/install.sh | bash", "#EAEEF6"], ["$ kinhin config init", "#EAEEF6"], ["$ kinhin start", "#EAEEF6"], ["✓ fleet online", K.a1]], { title: "3 commands", glow: true });
  const d = linuxLine(f, tm, 20, 350, 15, 2);
  mono(f, "// WHAT YOU GET", 20, 1590 + d, { size: 12, color: K.a1, weight: 500, ls: 8 });
  const feats = [["Parallel jobs, not a queue", "A fleet of ephemeral runners scales to your queue.", "Why kinhin", K.a1], ["Clean every time", "Fresh VM or container per job, deleted when it ends.", "Security", K.a1], ["Multi-forge, multi-runtime", "GitHub, Gitea, Forgejo and GitLab from one pool.", "Runtimes", K.a2], ["Store screenshots", "Localized App Store and Play screenshots in CI.", "Screenshots", K.a1], ["Launch videos from a config", "Narration, captions, music and a vertical cut.", "Add videos", K.a2]];
  feats.forEach((fe, i) => featureCard(f, 20, 1626 + d + i * 232, 350, 216, fe[0], fe[1], fe[2], fe[3]));
  const sp = panel(f, "For agents", 20, 2802 + d, 350, 300, { r: 18 }); glow(sp, 300, 40, 300, K.a2, 0.22, "g");
  mono(sp, "// FOR AGENTS", 20, 22, { size: 12, color: K.a2, weight: 500, ls: 8 });
  text(sp, "Every page is also markdown.", 20, 48, { size: 24, weight: 700, ls: -1.5, w: 310 });
  codeBlock(sp, 16, 124, 318, [["$ curl -H 'Accept: \\", "#EAEEF6"], ["  text/markdown' kinhin.dev/…", "#EAEEF6"]], { name: "curl" });
  const ft = frame(f, "Footer", 0, 3160 + d, W, 110, {}); line(ft, 0, 0, W, 1, BORDER(), "border");
  logoMark(ft, 14, 28, 32); text(ft, "kinhin", 50, 32, { size: 17, weight: 700 });
  mono(ft, "Apache-2.0 · Support · Used by", 20, 72, { size: 12, color: K.dim });
  return f;
}


// ---- tablet (768: the single-column layout with two-up cards; nav still shows its links) ----------
function tablet(themeName) {
  const W = 768, M = 64, IW = W - 2 * M, H = 3346;
  const f = pageFrame(`Home / Tablet / ${themeName}`, W, H, { gridH: 1000 });
  glow(f, 384, 300, 800, K.a1, K.glow, "hero glow");
  nav(f, W, { active: -1 });
  chip(f, "macOS fleet CI · 4 forges · beta", (W - 262) / 2, 118, { dot: K.a1 });
  text(f, "Every job in its own clean room,", 0, 172, { size: 48, weight: 700, ls: -4, w: W, align: "CENTER", lh: 62, name: "H1 a" });
  text(f, "on your own machine.", 0, 234, { size: 48, weight: 700, ls: -4, w: W, align: "CENTER", lh: 62, color: K.a1, name: "H1 b" });
  text(f, "Ephemeral runners that scale to your queue, store screenshots in every locale, launch videos rebuilt from your repo. No cloud bill, no watermark.", 94, 340, { size: 18, color: K.mut, lh: 28, w: 580, align: "CENTER" });
  button(f, "Get started", 124, 470, { primary: true, w: 140, h: 50 }); button(f, "Why kinhin?", 280, 470, { w: 140, h: 50 }); button(f, "CLI reference", 436, 470, { w: 160, h: 50 });
  mono(f, "// HOW IT RUNS", M, 600, { size: 12.5, color: K.a1, weight: 500, ls: 8 });
  text(f, "Parallel jobs, not a queue.", M, 628, { size: 36, weight: 700, ls: -2.5, w: IW });
  const fd = panel(f, "Fleet diagram", M, 700, IW, 630, { r: 20 });
  fleetCompact(fd, 160, 96, 1.3, false);
  zone(fd, "FORGES", 28, 26, "forge"); zone(fd, "YOUR MAC", 472, 216, "kinhin");
  fleetNote(fd, 28, 552, 584, 1, 14);
  const tm = codeBlock(f, M, 1398, IW, [["$ curl -fsSL …/install.sh | bash", "#EAEEF6"], ["$ kinhin config init && kinhin auth set", "#EAEEF6"], ["$ kinhin image prepare && kinhin start", "#EAEEF6"], ["✓ fleet online · 4 runners · 2 forges", K.a1]], { title: "up and running in three commands", glow: true, name: "Install terminal" });
  const d = linuxLine(f, tm, M, IW, 16, 1);
  mono(f, "// LAUNCH VIDEO", M, 1628 + d, { size: 12.5, color: K.a1, weight: 500, ls: 8 });
  text(f, "Rebuilt from your repo, every release.", M, 1656 + d, { size: 36, weight: 700, ls: -2.5, w: IW });
  const v = panel(f, "Video", M, 1718 + d, IW, 360, { r: 20, fill: P(K.code) });
  const win = frame(v, "App window", 100, 60, 440, 200, { r: 12, fill: P("#FFFFFF", 0.05), stroke: P("#FFFFFF", 0.14) });
  for (let i = 0; i < 3; i++) oval(win, 14 + i * 16, 14, 10, 10, { fill: P("#FFFFFF", 0.2) });
  oval(v, 288, 130, 64, 64, { fill: P("#FFFFFF", 0.12), stroke: P("#FFFFFF", 0.4), name: "play" });
  const cap = frame(v, "caption", 120, 290, 400, 44, { r: 10, fill: P("#000000", 0.6) }); text(cap, "Commit it. Screenshot it. Ship it.", 0, 11, { size: 17, weight: 500, color: "#FFFFFF", w: 400, align: "CENTER" });
  mono(f, "// WHAT YOU GET", M, 2146 + d, { size: 12.5, color: K.a1, weight: 500, ls: 8 });
  const feats = [
    ["Parallel jobs, not a queue", "A fleet of ephemeral runners scales to your queue.", "Why kinhin", K.a1], ["Clean every time", "Every job gets a fresh VM or container, deleted when it ends.", "Security", K.a1],
    ["Multi-forge, multi-runtime", "GitHub, Gitea, Forgejo and GitLab from one pool.", "Runtimes & routing", K.a2], ["Store screenshots", "One fastlane lane captures localized screenshots in CI.", "Store screenshots", K.a1],
    ["Launch videos from a config", "Narration, captions, music and a vertical cut on every release.", "Add videos", K.a2], ["Menu bar or headless", "A macOS app or a LaunchAgent daemon, one config.", "Install", K.a1],
  ];
  feats.forEach((fe, i) => featureCard(f, M + (i % 2) * 328, 2182 + d + Math.floor(i / 2) * 236, 312, 220, ...fe));
  const sp = panel(f, "For agents", M, 2916 + d, IW, 220, { r: 20 }); glow(sp, 540, 60, 400, K.a2, 0.22, "g");
  mono(sp, "// FOR AGENTS", 32, 28, { size: 12.5, color: K.a2, weight: 500, ls: 8 });
  text(sp, "Every page is also markdown.", 32, 56, { size: 28, weight: 700, ls: -2, w: 560 });
  codeBlock(sp, 32, 112, 576, [["$ curl -H 'Accept: text/markdown' \\", "#EAEEF6"], ["    https://kinhin.dev/guide/quick-start", "#EAEEF6"]], { name: "curl" });
  const ft = frame(f, "Footer", 0, 3196 + d, W, 110, {}); line(ft, 0, 0, W, 1, BORDER(), "border");
  logoMark(ft, 58, 34, 32); text(ft, "kinhin", 94, 38, { size: 17, weight: 700 });
  mono(ft, "Apache-2.0 · Support · Used by · SupDesk", M, 76, { size: 12.5, color: K.dim });
  return f;
}
