// Tasks and isolation landing page, desktop 1440 (dark and light) and mobile 390. build.mjs appends the call.
// Copy here is design copy: ship it on the site only once the feature behind each claim has landed (see docs/plans/task-isolation.md).
function tierPanel(parent, x, y, w, h, title, badge, body, yes, no, accent) {
  const c = panel(parent, "Tier " + title, x, y, w, h);
  chip(c, badge, 24, 24, { color: accent });
  text(c, title, 24, 66, { size: 24, weight: 700, ls: -1.5, w: w - 48 });
  text(c, body, 24, 104, { size: 14.5, color: K.mut, lh: 22, w: w - 48 });
  yes.forEach((s, i) => { mono(c, "✓", 24, 190 + i * 30, { size: 13, color: K.a1, weight: 500 }); text(c, s, 48, 188 + i * 30, { size: 14, w: w - 72 }); });
  no.forEach((s, i) => { mono(c, "–", 24, 190 + yes.length * 30 + i * 30, { size: 13, color: K.dim }); text(c, s, 48, 188 + yes.length * 30 + i * 30, { size: 14, color: K.mut, w: w - 72 }); });
  return c;
}
function desktop(themeName) {
  const W = 1440, H = 2960;
  const f = pageFrame(`Tasks / Desktop / ${themeName}`, W, H, { gridH: 900 });
  nav(f, W, { active: -1 });
  chip(f, "runner management for your Mac", 540, 128, { dot: K.a1 });
  text(f, "Run anything on your Mac.", 0, 186, { size: 80, weight: 700, ls: -4.5, w: W, align: "CENTER", lh: 88, name: "H1 a" });
  text(f, "Isolated per task.", 0, 270, { size: 80, weight: 700, ls: -4.5, w: W, align: "CENTER", lh: 88, color: K.a1, name: "H1 b" });
  text(f, "CI jobs from your forges, cron jobs on a schedule and one-off tasks all run in their own VM or sandbox, share toolchains read-only and keep their data apart.", 340, 384, { size: 19, color: K.mut, lh: 30, w: 760, align: "CENTER" });
  button(f, "Get started", 520, 500, { primary: true, w: 140, h: 52 });
  button(f, "How isolation works", 676, 500, { w: 220, h: 52 });

  // three sources feeding one isolated layer
  mono(f, "// ONE RUNNER SYSTEM", 120, 660, { size: 12.5, color: K.a1, weight: 500, ls: 8 });
  text(f, "Three ways in. One isolated way to run.", 120, 688, { size: 40, weight: 700, ls: -3, w: 900 });
  const fd = panel(f, "Sources diagram", 120, 772, 1200, 360, { r: 20 });
  const col = (title, items, x, strong) => {
    const b = frame(fd, "node " + title, x, 40, 280, 280, { r: 14, fill: P(K.code), stroke: strong ? P(K.a1, 0.6) : BORDER() });
    mono(b, title.toUpperCase(), 20, 18, { size: 12, color: strong ? K.a1 : K.dim, weight: 500, ls: 10 });
    items.forEach(([s, sub], j) => { oval(b, 20, 66 + j * 72, 8, 8, { fill: P(K.a1), name: "dot" }); mono(b, s, 40, 58 + j * 72, { size: 14.5, color: K.tx }); mono(b, sub, 40, 82 + j * 72, { size: 12, color: K.dim }); });
  };
  col("sources", [["CI jobs", "GitHub · GitLab · Gitea"], ["Cron jobs", "every 6h · 0 2 * * *"], ["Ad-hoc & agent tasks", "kinhin task run"]], 40, false);
  col("kinhin", [["Schedules & queues", "missed-run and overlap rules"], ["Autoscales", "to your Mac's capacity"], ["Cleans up", "task data deleted after each run"]], 460, true);
  col("isolation", [["VM per task", "Tart · Apple container"], ["Sandboxed", "own home, allow-listed network"], ["None", "explicit consent only"]], 880, false);
  rect(fd, 320, 180, 140, 2, { fill: P(K.a1, 0.8), name: "wire" }); rect(fd, 740, 180, 140, 2, { fill: P(K.a1, 0.8), name: "wire" });

  // tiers
  mono(f, "// ISOLATION LEVELS", 120, 1220, { size: 12.5, color: K.a1, weight: 500, ls: 8 });
  text(f, "Pick the boundary. Know what it covers.", 120, 1248, { size: 40, weight: 700, ls: -3, w: 900 });
  tierPanel(f, 120, 1332, 384, 400, "VM per task", "strongest", "A fresh Tart VM or Apple container for each task, deleted afterwards.",
    ["Own kernel, disk, network and processes", "Toolchain from a read-only base image", "Softnet blocks other VMs and your LAN"], ["macOS allows 2 VMs at once"], K.a1);
  tierPanel(f, 528, 1332, 384, 400, "Sandboxed", "dense", "Your Mac or a guest runs the task in a sandbox built on Anthropic's open-source sandbox-runtime.",
    ["Writes only its own work folder", "Cannot read ~/.ssh, Keychain or other tasks", "Network limited to an allow-list"], ["Shares the Mac's kernel: not a VM boundary"], K.a1);
  tierPanel(f, 936, 1332, 384, 400, "None", "unisolated", "Runs as your user with full access. Needs consent for each route.",
    ["Xcode, simulators and Keychain just work"], ["Anything it runs can read your files"], K.dim);

  // cron example
  mono(f, "// CRON JOBS", 120, 1820, { size: 12.5, color: K.a1, weight: 500, ls: 8 });
  text(f, "A schedule in config. A fresh sandbox per run.", 120, 1848, { size: 40, weight: 700, ls: -3, w: 1000 });
  codeBlock(f, 120, 1932, 580, [
    ["tasks:", "#EAEEF6"], ["  - name: nightly-backup", "#EAEEF6"], ["    run: ./scripts/backup.sh", "#EAEEF6"],
    ["    schedule: \"0 2 * * *\"", K.a1], ["    timezone: Europe/Berlin", "#EAEEF6"], ["    isolation: sandboxed", K.a1],
    ["    missed: run-once", "#EAEEF6"], ["    network: [s3.amazonaws.com]", "#EAEEF6"],
  ], { title: "config.yaml", name: "Tasks config" });
  const h = panel(f, "Run history", 740, 1932, 580, 330, { r: 14 });
  mono(h, "RUN HISTORY · nightly-backup", 24, 22, { size: 12, color: K.dim, weight: 500, ls: 6 });
  [["Today 02:00", "schedule", "3 min", "succeeded"], ["Yesterday 02:00", "schedule", "30 min", "timeout"], ["Sun 14:31", "manual", "3 min", "succeeded"], ["Sat 02:00", "missed → run once", "3 min", "succeeded"]].forEach((r, i) => {
    const y = 62 + i * 54; line(h, 24, y - 12, 532, 1, BORDER(), "sep");
    mono(h, r[0], 24, y, { size: 13.5, color: K.tx }); mono(h, r[1], 200, y, { size: 13, color: K.mut }); mono(h, r[2], 380, y, { size: 13, color: K.mut });
    mono(h, r[3], 470, y, { size: 13, color: r[3] === "timeout" ? K.mut : K.a1, weight: 500 });
  });
  text(h, "Output and artifacts are kept for 14 days. Everything else the run wrote is deleted.", 24, 286, { size: 13.5, color: K.mut, w: 532 });

  // honest limits
  const lim = panel(f, "Honest limits", 120, 2340, 1200, 200, { r: 20 });
  mono(lim, "// HONEST LIMITS", 40, 34, { size: 12.5, color: K.a1, weight: 500, ls: 8 });
  text(lim, "A sandbox is not a VM.", 40, 62, { size: 30, weight: 700, ls: -2 });
  text(lim, "Sandboxed tasks share your Mac's kernel and use Apple's Seatbelt, which Apple has deprecated. Run untrusted code, such as fork pull requests, in a VM. kinhin does that by default.", 40, 108, { size: 15, color: K.mut, lh: 24, w: 1100 });

  // CTA + footer
  text(f, "Your Mac is your runner system.", 0, 2620, { size: 44, weight: 700, ls: -3, w: W, align: "CENTER" });
  button(f, "Get started", 570, 2700, { primary: true, w: 140, h: 52 }); button(f, "Read the isolation guide", 726, 2700, { w: 220, h: 52 });
  const ft = frame(f, "Footer", 0, 2850, W, 110, {});
  line(ft, 0, 0, W, 1, BORDER(), "border");
  logoMark(ft, 114, 34, 32); text(ft, "kinhin", 150, 38, { size: 17, weight: 700 });
  mono(ft, "Apache-2.0 · Support · Used by · SupDesk", 120, 76, { size: 12.5, color: K.dim });
  return f;
}

// ---- mobile 390: everything stacks into one column ------------------------------------------
function tierCard(parent, y, title, badge, body, yes, no, accent) {
  const c = panel(parent, "Tier " + title, 20, y, 350, 100, {});
  chip(c, badge, 20, 20, { color: accent });
  text(c, title, 20, 58, { size: 22, weight: 700, ls: -1.5, w: 310 });
  let yy = 94; const b = text(c, body, 20, yy, { size: 14.5, color: K.mut, lh: 22, w: 310 }); yy += b.height + 14;
  yes.forEach((s) => { mono(c, "✓", 20, yy + 2, { size: 13, color: K.a1, weight: 500 }); const x = text(c, s, 42, yy, { size: 14, lh: 21, w: 288 }); yy += x.height + 8; });
  no.forEach((s) => { mono(c, "–", 20, yy + 2, { size: 13, color: K.dim }); const x = text(c, s, 42, yy, { size: 14, lh: 21, color: K.mut, w: 288 }); yy += x.height + 8; });
  c.resize(350, yy + 12); return c.height;
}
function mobile(themeName) {
  const W = 390; const f = pageFrame(`Tasks / Mobile / ${themeName}`, W, 4300, { gridH: 760 });
  nav(f, W);
  chip(f, "runner management for your Mac", 20, 100, { dot: K.a1 });
  text(f, "Run anything\non your Mac.", 20, 150, { size: 40, weight: 700, ls: -3, w: 350, lh: 46, name: "H1 a" });
  text(f, "Isolated per task.", 20, 246, { size: 40, weight: 700, ls: -3, w: 350, lh: 46, color: K.a1, name: "H1 b" });
  text(f, "CI jobs from your forges, cron jobs on a schedule and one-off tasks all run in their own VM or sandbox, share toolchains read-only and keep their data apart.", 20, 330, { size: 16, color: K.mut, lh: 25, w: 350 });
  button(f, "Get started", 20, 480, { primary: true, w: 350, h: 50 }); button(f, "How isolation works", 20, 540, { w: 350, h: 50 });
  mono(f, "// ONE RUNNER SYSTEM", 20, 640, { size: 12, color: K.a1, weight: 500, ls: 8 });
  text(f, "Three ways in. One isolated way to run.", 20, 666, { size: 30, weight: 700, ls: -2, w: 350, lh: 36 });
  const fd = panel(f, "Sources diagram", 20, 780, 350, 560, { r: 20 });
  [["sources", [["CI jobs", "GitHub · GitLab · Gitea"], ["Cron jobs", "every 6h · 0 2 * * *"], ["Ad-hoc & agent tasks", "kinhin task run"]], false], ["kinhin", [["Schedules & queues", "missed-run and overlap rules"], ["Autoscales", "to your Mac's capacity"], ["Cleans up", "task data deleted after each run"]], true], ["isolation", [["VM per task", "Tart · Apple container"], ["Sandboxed", "own home, allow-listed network"], ["None", "explicit consent only"]], false]].forEach(([title, items, strong], i) => {
    const b = frame(fd, "node " + title, 16, 16 + i * 180, 318, 164, { r: 14, fill: P(K.code), stroke: strong ? P(K.a1, 0.6) : BORDER() });
    mono(b, title.toUpperCase(), 18, 14, { size: 12, color: strong ? K.a1 : K.dim, weight: 500, ls: 10 });
    items.forEach(([s, sub], j) => { oval(b, 18, 48 + j * 36, 8, 8, { fill: P(K.a1), name: "dot" }); mono(b, s, 36, 42 + j * 36, { size: 13.5, color: K.tx }); mono(b, sub.length > 30 ? sub.slice(0, 29) + "…" : sub, 36, 58 + j * 36, { size: 11, color: K.dim }); });
  });
  mono(f, "// ISOLATION LEVELS", 20, 1400, { size: 12, color: K.a1, weight: 500, ls: 8 });
  text(f, "Pick the boundary. Know what it covers.", 20, 1426, { size: 30, weight: 700, ls: -2, w: 350, lh: 36 });
  let y = 1540;
  y += tierCard(f, y, "VM per task", "strongest", "A fresh Tart VM or Apple container for each task, deleted afterwards.", ["Own kernel, disk, network and processes", "Toolchain from a read-only base image", "Softnet blocks other VMs and your LAN"], ["macOS allows 2 VMs at once"], K.a1) + 16;
  y += tierCard(f, y, "Sandboxed", "dense", "Your Mac or a guest runs the task in a sandbox built on Anthropic's open-source sandbox-runtime.", ["Writes only its own work folder", "Cannot read ~/.ssh, Keychain or other tasks", "Network limited to an allow-list"], ["Shares the Mac's kernel: not a VM boundary"], K.a1) + 16;
  y += tierCard(f, y, "None", "unisolated", "Runs as your user with full access. Needs consent for each route.", ["Xcode, simulators and Keychain just work"], ["Anything it runs can read your files"], K.dim) + 48;
  mono(f, "// CRON JOBS", 20, y, { size: 12, color: K.a1, weight: 500, ls: 8 });
  text(f, "A schedule in config. A fresh sandbox per run.", 20, y + 26, { size: 30, weight: 700, ls: -2, w: 350, lh: 36 }); y += 150;
  const cb = codeBlock(f, 20, y, 350, [["tasks:", "#EAEEF6"], ["  - name: nightly-backup", "#EAEEF6"], ["    run: ./scripts/backup.sh", "#EAEEF6"], ["    schedule: \"0 2 * * *\"", K.a1], ["    isolation: sandboxed", K.a1], ["    missed: run-once", "#EAEEF6"]], { title: "config.yaml", name: "Tasks config" });
  y += cb.height + 20;
  const h = panel(f, "Run history", 20, y, 350, 290, { r: 14 });
  mono(h, "RUN HISTORY · nightly-backup", 20, 20, { size: 11.5, color: K.dim, weight: 500, ls: 5 });
  [["Today 02:00", "3 min", "succeeded"], ["Yesterday 02:00", "30 min", "timeout"], ["Sun 14:31", "3 min", "succeeded"], ["Sat 02:00", "3 min", "succeeded"]].forEach((r, i) => {
    const yy = 56 + i * 48; line(h, 20, yy - 10, 310, 1, BORDER(), "sep");
    mono(h, r[0], 20, yy, { size: 13, color: K.tx }); mono(h, r[1], 170, yy, { size: 13, color: K.mut }); mono(h, r[2], 230, yy, { size: 12.5, color: r[2] === "timeout" ? K.mut : K.a1, weight: 500 });
  });
  text(h, "Output and artifacts are kept for 14 days. Everything else is deleted.", 20, 250, { size: 13, color: K.mut, w: 310, lh: 19 });
  y += 290 + 48;
  const lim = panel(f, "Honest limits", 20, y, 350, 270, { r: 20 });
  mono(lim, "// HONEST LIMITS", 24, 26, { size: 12, color: K.a1, weight: 500, ls: 8 });
  text(lim, "A sandbox is not a VM.", 24, 52, { size: 26, weight: 700, ls: -2, w: 302 });
  text(lim, "Sandboxed tasks share your Mac's kernel and use Apple's Seatbelt, which Apple has deprecated. Run untrusted code, such as fork pull requests, in a VM. kinhin does that by default.", 24, 96, { size: 15, color: K.mut, lh: 24, w: 302 });
  y += 270 + 48;
  text(f, "Your Mac is your runner system.", 20, y, { size: 32, weight: 700, ls: -2, w: 350, align: "CENTER", lh: 38 });
  button(f, "Get started", 20, y + 100, { primary: true, w: 350, h: 50 }); button(f, "Read the isolation guide", 20, y + 160, { w: 350, h: 50 });
  const ft = frame(f, "Footer", 0, y + 250, W, 110, {}); line(ft, 0, 0, W, 1, BORDER(), "border");
  logoMark(ft, 14, 28, 32); text(ft, "kinhin", 50, 32, { size: 17, weight: 700 }); mono(ft, "Apache-2.0 · Support · Used by", 20, 72, { size: 12, color: K.dim });
  f.resize(W, y + 250 + 110);
  return f;
}
