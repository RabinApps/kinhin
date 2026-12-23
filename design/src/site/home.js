// Home page: desktop 1440, tablet 768 and mobile 390. build.mjs appends the calls.

const PILL = "macOS · Linux · 7 forges";
const INTRO = "Run **GitHub Actions, GitLab, Gitea, Forgejo, Azure Pipelines, Buildkite and Bitbucket** jobs on your own Apple Silicon Mac or Linux machine. By default, each gets a fresh VM or container. Free and open source.";

// Card grid; each row is as tall as its tallest card. Returns the bottom edge.
function features(parent, x, y, cols, w, gap, rowGap, minH, feats) {
  for (let i = 0; i < feats.length; i += cols) {
    const row = feats.slice(i, i + cols).map(([ic, title, body, tag], j) => {
      const c = panel(parent, "Feature", x + j * (w + gap), y, w, minH);
      const t = frame(c, "icon", 24, 24, 44, 44, { r: 12, fill: P(K.a1, 0.12), stroke: P(K.a1, 0.4) });
      icon(t, ic, 10, 10, 24, K.a1);
      const h = text(c, title, 24, 88, { size: 19, weight: 500, ls: -1.5, lh: 24, w: w - 48 });
      const b = text(c, body, 24, 96 + h.height, { size: 14.5, color: K.mut, lh: 22, w: w - 48 });
      return { c, tag: mono(c, tag + "  →", 24, 0, { size: 12.5, color: K.a1, weight: 500 }), need: b.y + b.height + 50 };
    });
    const h = Math.max(minH, ...row.map((r) => r.need));
    row.forEach((r) => { r.c.resize(w, h); r.tag.y = h - 40; });
    y += h + rowGap;
  }
  return y - rowGap;
}

// The launch video's still: the kinhin app window on a laptop. (x, y, w, h) is the lid; the base sticks out below it.
// small drops the runtimes; tiny also drops the states.
// The app is drawn in its own light colours in both themes.
function laptop(parent, x, y, w, h, size) {
  const tiny = size === "tiny", small = tiny || size === "small";
  const lid = frame(parent, "Laptop", x, y, w, h, { r: 16, fill: P("#1A2133"), stroke: P("#FFFFFF", 0.18) });
  const b = small ? 9 : 12, m = tiny ? 9 : small ? 14 : 26, sw = tiny ? 86 : small ? 100 : 150;
  const scr = frame(lid, "Screen", b, b, w - 2 * b, h - 2 * b, { r: 7, fill: P("#24365C") });
  const W = scr.width - 2 * m, H = scr.height - 2 * m, win = frame(scr, "App window", m, m, W, H, { r: 10, fill: P("#F2F2F7") });
  const side = frame(win, "Sidebar", 0, 0, sw, H, { fill: P("#E3E5EC") });
  ["#FF5F57", "#FEBC2E", "#28C840"].forEach((c, i) => oval(side, 12 + i * 15, 12, 9, 9, { fill: P(c) }));
  const step = small ? 26 : 32;
  ["Fleet", "Tasks", "Runtimes", "Accounts", "Settings"].slice(0, tiny ? 3 : 5).forEach((n, i) => {
    if (!i) rect(side, 8, 36, sw - 16, step - 2, { r: 6, fill: P("#0B62D6"), name: "selected" });
    text(side, n, 18, 36 + i * step + (step - 18) / 2, { size: 12.5, weight: 500, color: i ? "#2C2F38" : "#FFFFFF", lh: 16 });
  });
  const cx = sw + (small ? 12 : 22), cw = W - cx - (small ? 12 : 22), rh = small ? 34 : 46, top = small ? 44 : 62;
  text(win, "Fleet", cx, small ? 12 : 20, { size: small ? 15 : 20, weight: 700, color: "#15171C", lh: 24 });
  const rows = [["runner-01", "macOS (Tart)", "running"], ["runner-02", "macOS (Tart)", "running"], ["runner-03", "Linux (Apple container)", "running"], ["runner-04", "Docker", "idle"], ["runner-05", "Docker", "idle"]].slice(0, tiny ? 2 : small ? 3 : 5);
  const card = frame(win, "Runners", cx, top, cw, rows.length * rh + 8, { r: 8, fill: P("#FFFFFF"), stroke: P("#D5D7DF") });
  rows.forEach(([n, rt, st], i) => {
    const ry = 4 + i * rh, mid = ry + rh / 2;
    if (i) line(card, 12, ry, cw - 24, 1, P("#E6E7EC"), "sep");
    oval(card, 12, mid - 4, 8, 8, { fill: P(st === "idle" ? "#A5A8B3" : "#28A745"), name: "dot" });
    text(card, n, 30, mid - 8, { size: 12.5, weight: 500, color: "#15171C", lh: 16 });
    if (!tiny) text(card, small ? st : rt, small ? cw - 112 : 130, mid - 8, { size: 12.5, color: "#5A5E6B", lh: 16, w: small ? 100 : 170, align: small ? "RIGHT" : "LEFT" });
    if (!small) text(card, st, cw - 92, mid - 8, { size: 12.5, color: "#5A5E6B", lh: 16, w: 80, align: "RIGHT" });
  });
  const out = Math.round(w * 0.08), base = small ? 12 : 16;
  rect(parent, x - out, y + h, w + 2 * out, base, { r: base / 2, fill: P("#3A455E"), name: "Laptop base" });
  rect(parent, x + w / 2 - w * 0.08, y + h, w * 0.16, base / 2 - 1, { r: 3, fill: P("#1A2133"), name: "Laptop notch" });
}
function playButton(parent, x, y, d = 64) {
  oval(parent, x, y, d, d, { fill: P("#FFFFFF", 0.12), stroke: P("#FFFFFF", 0.4), name: "play" });
  vec(parent, "M 0 0 L 18 11 L 0 22 Z", { x: x + d / 2 - 7, y: y + d / 2 - 11, stroke: P("#FFFFFF"), sw: 2 });
}

// "Sponsored by", straight under the video: the label, the logos underneath, each 28 tall, and a button to become a sponsor. The button is
// beside the logos, or under them on a phone. A sponsor's own logo file is placed as it is: its colours on light pages,
// its white version on dark ones. Returns the bottom edge.
function sponsoredBy(f, x, y, w, small) {
  const p = panel(f, "Sponsored by", x, y, w, small ? 178 : 126), gap = 32;
  mono(p, "// SPONSORED BY", 0, 24, { size: small ? 12 : 12.5, color: K.a1, weight: 500, ls: 8, lh: 20, w, align: "CENTER" });
  const logos = SPONSORS.map(([name, light, dark]) => {
    const img = figma.createImage(Uint8Array.from(atob(K === THEMES.dark ? dark : light), (c) => c.charCodeAt(0)));
    return rect(p, 0, 66, 145, 28, { fill: { type: "IMAGE", imageHash: img.hash, scaleMode: "FIT" }, name: name + " logo" });
  });
  const add = button(p, "Become a sponsor", 0, small ? 110 : 62, { w: 155, h: small ? 44 : 36 }), row = small ? logos : [...logos, add];
  let at = (w - row.reduce((sum, n) => sum + n.width + gap, -gap)) / 2;
  for (const n of row) { n.x = at; at += n.width + gap; }
  if (small) add.x = (w - add.width) / 2;
  return y + p.height;
}

// ---- fleet diagram: forges, kinhin and one clean room per job -----------------------------------
// The supported forges (docs/forges.md), [name, its mark, step along the road, side of it]: four behind the road and three in front of it, half a step back.
const FORGES = [["GitHub", "github", 0, 37], ["GitLab", "gitlab", 1, 37], ["Gitea", "gitea", 2, 37], ["Azure Pipelines", "azuredevops", 0.5, 103], ["Forgejo", "forgejo", 1.5, 103], ["Buildkite", "buildkite", -0.5, 103], ["Bitbucket", "bitbucket", -1, 37]];
const ROOMS = [["macOS VM", "Tart", "macos"], ["Linux container", "apple/container", "linux"], ["Docker", "needs shared mode", "docker"]];
const zone = (parent, s, x, y, role, align = "LEFT") => mono(parent, s, align === "RIGHT" ? x - 200 : x, y, { size: 12.5, color: role === "host" ? (K === THEMES.dark ? "#AAB6CF" : "#535C74") : ["#C4B5FD", "#3D8BFF", "#5B3FB8", "#1850C8"][(K === THEMES.dark ? 0 : 2) + (role === "forge" ? 0 : 1)], weight: 500, ls: 8, w: 200, align });

// Dashes use the lightest face on the dark track and the mid face on the light one.
const litFace = () => (K === THEMES.dark ? 0 : 1);

// Under the drawing: what it promises, and Apple's limit. Returns the bottom edge.
function fleetNotes(p, x, y, w, size) {
  const a = text(p, "By default, every job runs in its own VM or container.", x, y, { size, color: K.mut, lh: size + 8, w });
  const b = rich(p, "Apple allows two macOS VMs per Mac at a time.\n[How to run more jobs →]", x, a.y + a.height + 10, { size: 12, w, lh: 17, mono: true, name: "VM limit" });
  return b.y + b.height;
}

// Jobs on their way along the tracks; the site moves them.
const jobs = (d, at) => at.forEach(([x, y]) => d.box("Job", x - 7.5, y - 7.5, 0, 15, 15, 11, R.forge));

// One slab for every forge, with a road along its middle that every block has a short track to. The road leaves the slab as a
// bridge to the Mac in front.
// big: room for wider labels. Without it (phones) the forges stand further apart, so their labels do not touch. Returns how far down the front
// corner is. The places are those of website/diagrams/fleet.mmd, two thirds the size.
function fleet(p, ox, oy, s, big) {
  const lit = litFace(), d = iso(p, ox, oy, s), step = big ? 50 : 57, x0 = big ? 113 : 116, W = x0 + 2 * step + 27, D = 140, M = 184, c0 = 45, c1 = 139, st = 92, rw = 66;
  const [mx, my] = big ? [238, 258] : [288, 278], fm = 70, kx = mx + c0, ky = my + c0;
  const all = FORGES.map(([n, m, i, y]) => [n, m, x0 + i * step, y, R.forge]), far = x0 - step - 37;
  d.slab("Forges slab", far, 0, W - far, D, 14);
  d.slab("Link a", W, fm - 11, kx + 11 - W, 22, 8); d.slab("Link b", kx - 11, fm + 11, 22, my - fm - 11, 8);
  d.slab("Your Mac slab", mx, my, M, M, 14);
  const cells = [[c1, c0, "x"], [c0, c1, "y"], [c1, c1, "x"]];
  cells.forEach(([x, y], i) => d.roomFloor(ROOMS[i][0], mx + x - rw / 2, my + y - rw / 2, rw));
  const inn = [...all.map(([, , x, y]) => [[x, y], [x, fm]]), [[x0 - step, fm], [kx, fm]], [[kx, fm], [kx, ky - 23]]];
  const out = [[[kx + 23, ky], [mx + c1 - 10, ky]], [[mx + st, ky], [mx + st, my + c1]], [[mx + st, my + c1], [mx + c1 - 10, my + c1]], [[kx, ky + 23], [kx, my + c1 - 10]]];
  d.tracks("Queue", inn); d.tracks("Jobs", out);
  d.flow("Queue", inn, R.forge[lit]); d.flow("Jobs", out, R.kinhin[lit]);
  jobs(d, [[W + 10, fm], [kx, fm + 60], [kx, my - 10], [mx + st, ky + 20]]);
  all.forEach(([name, mark, x, y, role]) => { d.box(name, x - 16, y - 16, 0, 32, 32, 22, role); d.mark(mark, x - 16, y - 16, 22, 32); });
  d.tower(kx - 23, ky - 23, 46, 64);
  cells.forEach(([x, y, door], i) => d.room(ROOMS[i][0], mx + x - rw / 2, my + y - rw / 2, rw, ROOMS[i][2], door));
  const at = (x, y, z, dx, dy, t, sub, al, size = 14) => { const [a, b] = d.pt(x, y, z); d.label(a + dx, b + dy, t, sub, al, size); };
  all.forEach(([name, , x, y]) => {
    if (y < fm) at(x, y - 16, 22, 9, -16, name, "", "LEFT");
    else if (!big && name === "Forgejo") at(W, D, -14, 0, 7, name, "", "CENTER"); // under the slab's front corner
    else at(x, D, -14, -7, 3, name, "", "RIGHT");
  });
  const ly = c0 + (big ? 45 : 84); // the side labels are tucked inwards so they fit the panel
  at(mx + M, my + ly, -14, 4, 4, ROOMS[0][0], ROOMS[0][1], "LEFT"); at(mx + ly + 20, my + M, -14, -4, 4, ROOMS[1][0], ROOMS[1][1], "RIGHT");
  at(mx + M, my + M, -14, 0, big ? 10 : 36, ROOMS[2][0], ROOMS[2][1], "CENTER");
  at(kx - 23, ky + 23, 64, -10, big ? -24 : -14, "kinhin", big ? "autoscales" : "", "RIGHT", 16);
  return (mx + my) / 2 + M;
}

// The kicker and the panel with the drawing and its notes. Returns the panel.
function fleetPanel(f, x, y, w) {
  const big = w > 500, s = big ? 1.2 : 0.75, pad = big ? 24 : 18, oy = big ? 60 : 72;
  mono(f, "// PARALLEL JOBS, NOT A QUEUE", x, y, { size: big ? 12.5 : 12, color: K.a1, weight: 500, ls: 8 });
  const p = panel(f, "Fleet diagram", x, y + 28, w, 900, { r: big ? 20 : 18 });
  const front = fleet(p, pad + (big ? 278 : 127), oy, s, big);
  zone(p, "FORGES", w - pad, pad, "forge", "RIGHT");
  p.resize(w, fleetNotes(p, pad, Math.round(oy + front * s + (big ? 100 : 116)), w - 2 * pad, 14) + pad);
  return p;
}

// ---- isolation diagram: one floor per kernel (website/diagrams/isolation.mmd) --------------------
// (ox, oy) is where the two back floors would meet. low puts the kernel labels under their floors (phones).
function isolation(p, ox, oy, s, low) {
  const d = iso(p, ox, oy, s), u = 75, w = 95, rw = 71, in_ = 12;
  const floor = (name, x, y, depth) => d.slab(name, x, y, w, depth, 10);
  const at = (x, y, z, dx, dy, t, sub, al) => { const [a, b] = d.pt(x, y, z); d.label(a + dx, b + dy, t, sub, al, 14); };
  const kernel = (t, x, y, role, dx, dy) => { const [a, b] = d.pt(x, y, -10); mono(p, t, a + dx - 100, b + dy, { size: 12, color: R[role][K === THEMES.dark ? 0 : 2], weight: 500, ls: 8, w: 200, align: "CENTER" }); };
  const one = (name, sub, x, y, role, side) => {
    floor(name + " floor", x, y, w); d.roomFloor(name, x + in_, y + in_, rw); d.room(name, x + in_, y + in_, rw, role);
    at(x + in_, y + in_, rw * 0.42, 0, -44, name, sub, "CENTER");
    if (low) kernel("OWN KERNEL", x + w, y + w, role, 0, 8); else kernel("OWN KERNEL", x + w, y + w, role, side * 92, -16);
  };
  one("Tart VM", "macOS or Linux", 0, 2.2 * u, "macos", -1); one("Apple container", "Linux", 2.2 * u, 0, "linux", 1);
  const x = (low ? 3.35 : 2.65) * u, y = (low ? 2.8 : 2.1) * u, gap = 1.1 * u, D = w + gap;
  floor("Docker floor", x, y, D);
  for (const i of [0, 1]) { const ry = y + in_ + i * gap; d.roomFloor("Docker job", x + in_, ry, rw); d.room("Docker job", x + in_, ry, rw, "docker"); at(x + w, ry + rw / 2, -10, 8, 4, "Docker job", "", "LEFT"); }
  kernel("SHARED LINUX KERNEL", x + w, y + D, "docker", low ? 0 : -128, low ? 14 : -10);
}

function isolationNote(p, x, y, w, size = 15) {
  text(p, "Each floor is one kernel. Docker jobs share theirs.", x, y, { size, color: K.mut, lh: size + 8, w });
  text(p, "How sandboxed tasks run →", x, y + size + 12, { size, color: K.a1, lh: size + 8, w });
}

// The install terminal's tabs (website/index.md, setups): name, lines, the note under it. The page opens on the first.
const CURL = "$ curl -fsSL …/install.sh | bash";
const CURL_CLI = "$ curl -fsSL …/install.sh | bash -s -- --cli-only", NPX_CLI = "$ npx kinhin --cli-only";
const BREW = "$ brew install --cask rabinapps/tap/kinhin", BREW_CLI = "$ brew install rabinapps/tap/kinhin-cli", NPX = "$ npx kinhin";
// [name, lines (what the open method shows), note, methods (the tabs under, in order), the line a method replaces, the open method]
const SETUPS = [
  ["macOS", [BREW, "$ kinhin setup repair tart", "$ kinhin config init && kinhin auth set", "$ kinhin image prepare && kinhin start", "✓ fleet online"],
    "**First time?** Softnet needs a one-time setup. [Quick\u00a0start\u00a0→]",
    [["Homebrew", BREW], ["npx", NPX], ["Script", CURL]], 0, 0],
  ["Linux", [NPX_CLI, "$ kinhin config init && kinhin auth set", "$ kinhin image prepare --docker", "$ kinhin start", "✓ fleet online"],
    "**CLI only on Linux:** there is no app. It also needs Docker, Node.js and a few packages. [Set\u00a0it\u00a0up\u00a0on\u00a0Linux\u00a0→]",
    [["Homebrew", BREW_CLI], ["npx", NPX_CLI], ["Script", CURL_CLI]], 0, 1],
  ["WSL", ["# PowerShell as administrator, then restart", "> wsl --install", "# In Ubuntu, with Docker running", NPX_CLI, "$ kinhin config init && kinhin auth set", "$ kinhin image prepare --docker", "$ kinhin start"],
    "**Not tested yet.** CLI only, with no app. WSL also needs a setting that keeps it running. [Set\u00a0it\u00a0up\u00a0in\u00a0WSL\u00a0→]",
    [["npx", NPX_CLI], ["Script", CURL_CLI]], 3, 0],
];
const lineColor = (l) => (l[0] === "✓" ? K.a1 : l[0] === "#" ? "#8B93A7" : "#EAEEF6");
// The terminal with one tab open and its note. Returns the bottom edge.
function installTerminal(f, x, y, w, size, align = "CENTER", open = 0, method) {
  const [name, base, note, methods, at, first] = SETUPS[open];
  method = method ?? first; // the one the page opens on
  const lines = base.map((l, i) => (i === at ? methods[method][1] : l));
  const tm = codeBlock(f, x, y, w, lines.map((l) => [l, lineColor(l)]), { tabs: SETUPS.map((s) => s[0]), open, methods: methods.map((m) => m[0]), method, name: `Install terminal / ${name} / ${methods[method][0]}` });
  const n = rich(f, note, x, tm.y + tm.height + 16, { size, lh: size + 8, w, align, name: "Install note" });
  return n.y + n.height;
}
// The other tabs, open: a reference frame, not a page. A system, then which install method is open.
function terminals(themeName) {
  const f = pageFrame(`Home / Terminal tabs / ${themeName}`, 1440, 400, { grid: false });
  const shown = [[0, 0], [1, 1], [2, 0], [0, 1], [0, 2], [1, 2]];
  const ends = shown.map(([s, m], i) => installTerminal(f, 40 + (i % 3) * 460, 40 + Math.floor(i / 3) * 380, 440, 14.5, "LEFT", s, m));
  f.resize(1440, Math.max(...ends) + 40); return f;
}
// Beside or above the isolation diagram: kicker, heading, what the diagram shows and a link. Returns the bottom edge.
function isolationIntro(f, x, y, w, h, size) {
  mono(f, "// HOW JOBS ARE ISOLATED", x, y, { size: h < 36 ? 12 : 12.5, color: K.a1, weight: 500, ls: 8 });
  const t = text(f, "What keeps jobs apart.", x, y + (h < 36 ? 24 : 28), { size: h, weight: 700, ls: h < 36 ? -2 : -2.5, w });
  const b = rich(f, "By default, **each job has its own kernel**. Docker jobs share one, so on a Mac they need isolation:\u00a0shared. [How\u00a0isolation\u00a0works\u00a0→]", x, t.y + t.height + 16, { size, lh: size + 10, w, name: "Isolation text" });
  return b.y + b.height;
}

// ---- desktop ---------------------------------------------------------------------------------
function desktop(themeName) {
  const W = 1440, H = 3885, TOP = 140; // TOP: 72 under the header
  const f = pageFrame(`Home / Desktop / ${themeName}`, W, H, { gridH: H });
  // hero atmosphere
  glow(f, 720, 330, 1100, K.a1, K.glow, "hero glow"); glow(f, 1080, 260, 760, K.a2, K.glow * 0.9, "hero glow 2");
  // orbit rings: drawn first, behind the left column
  for (const [d, a] of [[560, 0.05], [440, 0.08], [320, 0.12]]) oval(f, 390 - d / 2, TOP + 267 - d / 2, d, d, { stroke: P(K.a1, a), sw: 1, name: "orbit" });
  nav(f, W, { active: -1 });
  // left column: 550 wide, its pill centred on the kicker of the right column, which is 594 wide; 56 between them
  const fd = fleetPanel(f, 726, TOP, 594), x = 120, top = TOP - 5;
  chip(f, PILL, x, top, { dot: K.a1 });
  text(f, "Every job in its\nown clean room,", x, top + 54, { size: 52, weight: 700, ls: -4.5, w: 550, lh: 57, name: "H1 a" });
  text(f, "on your own machine.", x, top + 168, { size: 52, weight: 700, ls: -4.5, w: 550, lh: 57, color: K.a1, name: "H1 b" });
  rich(f, INTRO, x, top + 249, { size: 18, color: K.mut, lh: 29, w: 580 });
  button(f, "Get started", x, top + 375, { primary: true, w: 140, h: 52 });
  button(f, "Why kinhin?", x + 154, top + 375, { w: 140, h: 52 });

  installTerminal(f, x, top + 467, 550, 14.5, "LEFT");

  const vy = fd.y + fd.height + 120, iy = vy + 1022, wy = iy + 578;
  // launch video
  mono(f, "// LAUNCH VIDEO", 120, vy, { size: 12.5, color: K.a1, weight: 500, ls: 8 });
  text(f, "Rebuilt from your repo, every release.", 120, vy + 28, { size: 40, weight: 700, ls: -3, w: 700 });
  const v = panel(f, "Video", 120, vy + 112, 1200, 640, { r: 20, fill: P(K.code) });
  laptop(v, 250, 66, 700, 452); playButton(v, 1080, 540);
  mono(v, "launch.mp4  ·  1:12  ·  captions · narration · vertical cut", 24, 600, { size: 12.5, color: "#8B93A7" });
  const tabs = frame(v, "tabs", 940, 20, 240, 34, { r: 8, fill: P("#FFFFFF", 0.06), stroke: BORDER() });
  mono(tabs, "launch", 18, 9, { size: 12.5, color: "#EAEEF6", weight: 500 }); mono(tabs, "beta-4", 120, 9, { size: 12.5, color: "#8B93A7" });
  sponsoredBy(f, 120, v.y + v.height + 24, 1200); // 120 above the next section

  // isolation diagram, with its text beside it, centred against it
  isolationIntro(f, 120, iy + 154, 520, 40, 17);
  const id = panel(f, "Isolation diagram", 726, iy, 594, 458, { r: 12 });
  isolation(id, 297, 6, 1, false); isolationNote(id, 22, 388, 550);

  // features
  mono(f, "// WHAT YOU GET", 120, wy, { size: 12.5, color: K.a1, weight: 500, ls: 8 });
  const end = features(f, 120, wy + 36, 3, 384, 24, 16, 236, [
    ["parallel", "Parallel jobs, not a queue", "A fleet of ephemeral runners scales to your queue, so jobs run side by side.", "Why kinhin"],
    ["clean", "Clean every time", "By default, every job gets a fresh VM or container, deleted when the job ends.", "Security"],
    ["clock", "Scheduled tasks", "Cron jobs and one-off commands, by default each in its own fresh VM.", "Tasks"],
    ["shield", "Isolation you can choose (unreleased)", "A VM per job by default, a task sandbox or none, with the limits of each written down. Only partly tested against hostile jobs.", "Isolation"],
    ["forge", "Multi-forge, multi-runtime", "GitHub, GitLab, Gitea, Forgejo, Azure Pipelines, Buildkite and Bitbucket served from one fleet, on Tart, apple/container, Docker or host mode.", "Runtimes & routing"],
    ["screenshot", "Store screenshots", "One fastlane lane captures localized App Store and Play screenshots in CI.", "Store screenshots"],
    ["video", "Launch videos from a config", "Write the story in YAML. Get narration, captions, music and a vertical cut on every release.", "Add videos"],
    ["menubar", "Menu bar or headless", "The same engine as a macOS app or a LaunchAgent daemon, with one config and one fleet.", "Install"],
  ]);

  // human / agent split
  const sp = panel(f, "For agents", 120, end + 120, 1200, 170, { r: 20 });
  glow(sp, 1000, 85, 520, K.a2, 0.22, "g");
  mono(sp, "// FOR AGENTS", 40, 34, { size: 12.5, color: K.a2, weight: 500, ls: 8 });
  text(sp, "Every page is also markdown.", 40, 62, { size: 30, weight: 700, ls: -2 });
  text(sp, "Ask for any URL with Accept: text/markdown, append .md, or start at llms.txt. Agent skills ship in the repo.", 40, 108, { size: 15, color: K.mut, w: 600 });
  codeBlock(sp, 720, 36, 440, [["$ curl -H 'Accept: text/markdown' \\", "#EAEEF6"], ["    https://kinhin.dev/guide/quick-start", "#EAEEF6"], ["# Quick start  …", K.a1]], { name: "curl" });
  // footer
  const ft = frame(f, "Footer", 0, sp.y + sp.height + 40, W, 110, {});
  line(ft, 0, 0, W, 1, BORDER(), "border");
  logoMark(ft, 114, 34, 32); text(ft, "kinhin", 150, 38, { size: 17, weight: 700 });
  mono(ft, "Apache-2.0 · Support · Used by · SupDesk · Privacy · Terms", 120, 76, { size: 12.5, color: K.dim });
  mono(ft, "Your Mac is your CI.", 1000, 40, { size: 13, color: K.mut, w: 320, align: "RIGHT" });
  f.resize(W, ft.y + ft.height); return f;
}

// ---- mobile ----------------------------------------------------------------------------------
function mobile(themeName) {
  const W = 390, H = 4600;
  const f = pageFrame(`Home / Mobile / ${themeName}`, W, H, { gridH: 760 });
  glow(f, 195, 250, 560, K.a1, K.glow, "hero glow"); glow(f, 330, 200, 360, K.a2, K.glow * 0.9, "hero glow 2");
  nav(f, W);
  chip(f, PILL, 20, 100, { dot: K.a1 });
  text(f, "Every job in its\nown clean room,", 20, 150, { size: 44, weight: 700, ls: -4, w: 350, lh: 48 });
  text(f, "on your own\nmachine.", 20, 246, { size: 44, weight: 700, ls: -4, w: 350, lh: 48, color: K.a1 });
  rich(f, INTRO, 20, 356, { size: 16, color: K.mut, lh: 25, w: 350 });
  button(f, "Get started", 20, 494, { primary: true, w: 350, h: 50 });
  button(f, "Why kinhin?", 20, 556, { w: 350, h: 50 });
  const fy = installTerminal(f, 20, 646, 350, 15) + 56;
  const fd = fleetPanel(f, 20, fy, 350), vy = fd.y + fd.height + 80; // each section below starts from the one above it
  mono(f, "// LAUNCH VIDEO", 20, vy, { size: 12, color: K.a1, weight: 500, ls: 8 });
  text(f, "Rebuilt from your repo,\nevery release.", 20, vy + 24, { size: 28, weight: 700, ls: -2, w: 350, lh: 34 });
  const v = panel(f, "Video", 20, vy + 112, 350, 284, { r: 18, fill: P(K.code) });
  laptop(v, 40, 30, 270, 170, "tiny"); playButton(v, 288, 222, 44);
  const iy = sponsoredBy(f, 20, v.y + v.height + 24, 350, true) + 80;
  const py = isolationIntro(f, 20, iy, 350, 28, 15) + 20, wy = py + 412 + 80;
  const id = panel(f, "Isolation diagram", 20, py, 350, 412, { r: 18 });
  isolation(id, 175, 22, 0.64, true); isolationNote(id, 18, 340, 314, 14);
  mono(f, "// WHAT YOU GET", 20, wy, { size: 12, color: K.a1, weight: 500, ls: 8 });
  const end = features(f, 20, wy + 36, 1, 350, 0, 16, 216, [
    ["parallel", "Parallel jobs, not a queue", "A fleet of ephemeral runners scales to your queue.", "Why kinhin"], ["clean", "Clean every time", "Fresh VM or container per job, deleted when it ends.", "Security"],
    ["clock", "Scheduled tasks", "Cron jobs and one-off commands, by default each in its own fresh VM.", "Tasks"],
    ["shield", "Isolation you can choose (unreleased)", "A VM per job by default, a task sandbox or none, with the limits of each written down. Only partly tested against hostile jobs.", "Isolation"],
    ["forge", "Multi-forge, multi-runtime", "GitHub, GitLab, Gitea, Forgejo, Azure Pipelines, Buildkite and Bitbucket served from one fleet.", "Runtimes"], ["screenshot", "Store screenshots", "Localized App Store and Play screenshots in CI.", "Screenshots"],
    ["video", "Launch videos from a config", "Narration, captions, music and a vertical cut.", "Add videos"], ["menubar", "Menu bar or headless", "A macOS app or a LaunchAgent daemon, one config.", "Install"],
  ]);
  const sp = panel(f, "For agents", 20, end + 80, 350, 220, { r: 18 }); glow(sp, 300, 40, 300, K.a2, 0.22, "g");
  mono(sp, "// FOR AGENTS", 20, 22, { size: 12, color: K.a2, weight: 500, ls: 8 });
  text(sp, "Every page is also markdown.", 20, 48, { size: 24, weight: 700, ls: -1.5, w: 310 });
  codeBlock(sp, 16, 124, 318, [["$ curl -H 'Accept: \\", "#EAEEF6"], ["  text/markdown' kinhin.dev/…", "#EAEEF6"]], { name: "curl" });
  const ft = frame(f, "Footer", 0, sp.y + sp.height + 58, W, 110, {}); line(ft, 0, 0, W, 1, BORDER(), "border");
  logoMark(ft, 14, 28, 32); text(ft, "kinhin", 50, 32, { size: 17, weight: 700 });
  mono(ft, "Apache-2.0 · Support · Privacy · Terms", 20, 72, { size: 12, color: K.dim });
  f.resize(W, ft.y + ft.height); return f;
}


// ---- tablet (768: the single-column layout with two-up cards; nav still shows its links) ----------
function tablet(themeName) {
  const W = 768, M = 64, IW = W - 2 * M, H = 4600;
  const f = pageFrame(`Home / Tablet / ${themeName}`, W, H, { gridH: 1000 });
  glow(f, 384, 300, 800, K.a1, K.glow, "hero glow");
  nav(f, W, { active: -1 });
  chip(f, PILL, (W - (Math.ceil(PILL.length * 7.4) + 36)) / 2, 118, { dot: K.a1 });
  text(f, "Every job in its own clean room,", 0, 172, { size: 48, weight: 700, ls: -4, w: W, align: "CENTER", lh: 62, name: "H1 a" });
  text(f, "on your own machine.", 0, 234, { size: 48, weight: 700, ls: -4, w: W, align: "CENTER", lh: 62, color: K.a1, name: "H1 b" });
  rich(f, INTRO, 94, 340, { size: 18, color: K.mut, lh: 28, w: 580, align: "CENTER" });
  button(f, "Get started", 236, 470, { primary: true, w: 140, h: 50 }); button(f, "Why kinhin?", 392, 470, { w: 140, h: 50 });
  const fy = installTerminal(f, M, 560, IW, 16) + 56;
  const fd = fleetPanel(f, M, fy, IW), vy = fd.y + fd.height + 80, iy = vy + 690; // each section below starts from the one above it
  mono(f, "// LAUNCH VIDEO", M, vy, { size: 12.5, color: K.a1, weight: 500, ls: 8 });
  text(f, "Rebuilt from your repo, every release.", M, vy + 28, { size: 36, weight: 700, ls: -2.5, w: IW });
  const v = panel(f, "Video", M, vy + 100, IW, 360, { r: 20, fill: P(K.code) });
  laptop(v, 132, 54, 376, 240, "small"); playButton(v, 552, 272);
  sponsoredBy(f, M, v.y + v.height + 24, IW); // 80 above the next section
  const py = isolationIntro(f, M, iy, IW, 36, 16) + 24, wy = py + 458 + 80;
  const id = panel(f, "Isolation diagram", M, py, IW, 458, { r: 12 });
  isolation(id, IW / 2, 6, 1, false); isolationNote(id, 28, 388, 584);
  mono(f, "// WHAT YOU GET", M, wy, { size: 12.5, color: K.a1, weight: 500, ls: 8 });
  const end = features(f, M, wy + 36, 2, 312, 16, 16, 220, [
    ["parallel", "Parallel jobs, not a queue", "A fleet of ephemeral runners scales to your queue.", "Why kinhin"], ["clean", "Clean every time", "Every job gets a fresh VM or container, deleted when it ends.", "Security"],
    ["clock", "Scheduled tasks", "Cron jobs and one-off commands, by default each in its own fresh VM.", "Tasks"],
    ["shield", "Isolation you can choose (unreleased)", "A VM per job by default, a task sandbox or none, with the limits of each written down. Only partly tested against hostile jobs.", "Isolation"],
    ["forge", "Multi-forge, multi-runtime", "GitHub, GitLab, Gitea, Forgejo, Azure Pipelines, Buildkite and Bitbucket served from one fleet.", "Runtimes & routing"], ["screenshot", "Store screenshots", "One fastlane lane captures localized screenshots in CI.", "Store screenshots"],
    ["video", "Launch videos from a config", "Narration, captions, music and a vertical cut on every release.", "Add videos"], ["menubar", "Menu bar or headless", "A macOS app or a LaunchAgent daemon, one config.", "Install"],
  ]);
  const sp = panel(f, "For agents", M, end + 80, IW, 220, { r: 20 }); glow(sp, 540, 60, 400, K.a2, 0.22, "g");
  mono(sp, "// FOR AGENTS", 32, 28, { size: 12.5, color: K.a2, weight: 500, ls: 8 });
  text(sp, "Every page is also markdown.", 32, 56, { size: 28, weight: 700, ls: -2, w: 560 });
  codeBlock(sp, 32, 112, 576, [["$ curl -H 'Accept: text/markdown' \\", "#EAEEF6"], ["    https://kinhin.dev/guide/quick-start", "#EAEEF6"]], { name: "curl" });
  const ft = frame(f, "Footer", 0, sp.y + sp.height + 60, W, 110, {}); line(ft, 0, 0, W, 1, BORDER(), "border");
  logoMark(ft, 58, 34, 32); text(ft, "kinhin", 94, 38, { size: 17, weight: 700 });
  mono(ft, "Apache-2.0 · Support · Used by · SupDesk · Privacy · Terms", M, 76, { size: 12.5, color: K.dim });
  f.resize(W, ft.y + ft.height); return f;
}
