// Narrow class (350 to 649 wide) of the shared Flutter UI: every page, the drawer, a full-window sheet and a dialog at 350, the
// minimum window width. Same content and copy as screens.js, in one column. Everything flows: a helper returns the y after what it drew,
// measured from the text, so nothing overlaps or is cut off.
const NP = 12, NH = 48;
let NW = 350, CW = NW - NP * 2, IW = CW - NP * 2, FW = CW, wide = null, narrowBody = null, narrowSel = null; // page, card, card body and full widths; wide.js sets them for the larger classes
function para(p, s, x, y, w, o = {}) { const t = text(p, s, x, y, { size: 12, color: K.mut, ...o, w }); return y + Math.ceil(t.height); }
function iconBtn(p, name, x, y, label) { const f = frame(p, "Icon button/" + label, x, y, 40, 40, { r: 8 }); icon(f, name, 10, 10, K.tx); return f; }
function nToggle(p, x, y, on) { const f = frame(p, on ? "Switch/on" : "Switch/off", x, y, 42, 24, { r: 12, fill: on ? P(K.acc) : P(K.line, 0.2) }); oval(f, on ? 20 : 2, 2, 20, 20, { fill: P("#FFFFFF") }); return f; }
function nCheck(p, x, y, w, s, on) { const f = frame(p, "Checkbox row", x, y, w, 100, {}); check(f, 0, 3, on); const h = Math.max(24, para(f, s, 28, 4, w - 28, { size: 13, color: K.tx }) + 4); f.resize(w, h); return y + h + 4; }
let german = false; // nDe() sets it, so buttons are laid out at their translated width
const tr = (s) => (german && DE[s]) || s;
const nDe = (fn) => { german = true; try { return de(fn()); } finally { german = false; } };
// Buttons side by side, wrapping to the next line when the row is full.
function flow(p, x, y, w, list) { let cx = x, cy = y; for (const [s, o] of list) { const b = button(p, german ? DE[s] || s : s, 0, 0, o || {}); if (cx > x && cx + b.width > x + w) { cx = x; cy += 40; } b.x = cx; b.y = cy; cx += b.width + 8; } return cy + 32; }
// Window: title bar, then a header with the menu button, the section name and one status badge. Without o.h it is as tall as its content.
function narrow(section, o, fn) {
  if (narrowBody) return narrowBody(fn);
  if (wide) return widePage(section, o, fn);
  const { win, th } = plainWin(NW, o.h || 6000, o.os || "macOS");
  const hd = frame(win, "Header", 0, th, NW, NH, { fill: P(K.surf2) }); hline(hd, 0, NH - 1, NW);
  if (!o.plain) iconBtn(hd, o.back ? "back" : "menu", 4, 4, o.back ? "Back" : "Open navigation"); text(hd, section, o.plain ? 16 : 50, 13, { size: 17, weight: 600 });
  if (o.status) { const b = badge(hd, o.status[0], 0, 13, o.status[1]); b.x = NW - NP - b.width; }
  const top = th + NH, body = frame(win, "Content", 0, top, NW, (o.h || 6000) - top, {}); const end = fn(body, NP);
  let fh = 0; if (o.foot) { const ft = frame(win, "Footer", 0, 0, NW, 400, { fill: P(K.surf) }); hline(ft, 0, 0, NW); fh = o.foot(ft, NP) + NP; ft.resize(NW, fh); }
  const H = o.h || top + end + fh; body.resize(NW, H - top - fh); win.resize(NW, H); if (o.foot) win.children.find((c) => c.name === "Footer").y = H - fh;
  return win;
}
function nCard(b, y, title, sub, fn, o = {}) {
  const k = card(b, "Card/" + title, NP, y, CW, 5000); let by = NP, rw = 0, tx = NP; if (o.rt || o.eta) { if (o.eta) { etaTile(k, NP, NP); infoBtn(k, CW - NP - 24, NP - 4); } else runtimeTile(k, o.rt, NP, NP); tx += 46; rw = o.eta ? 76 : 46; }
  if (o.toggle !== undefined) { nToggle(k, CW - NP - 42, by - 2, o.toggle); rw += 50; }
  if (title) by = para(k, title, tx, by, IW - rw, { size: 15, weight: 600, color: K.tx }) + 4;
  if (o.badge) { badge(k, o.badge[0], tx, by + 2, o.badge[1]); by += 30; }
  if (sub) by = para(k, tr(sub), tx, by, IW - tx + NP - (o.eta ? 30 : 0)) + 8;
  by = fn ? fn(k, by + 2) : by; k.resize(CW, by + NP); return y + by + NP + NP;
}
// Row: title with an optional dot and badge, wrapped detail lines below, then buttons on their own line.
function nRow(k, y, title, o = {}) {
  const r = frame(k, "Row", NP, y, IW, 2000, { r: 8, fill: P(o.sel ? K.acc : K.surf2, o.sel ? 0.1 : 1) }); let x = 10, right = 0; if (o.rt) { runtimeTile(r, o.rt, 10, o.sub ? 11 : 6, 28); x = 48; }
  if (o.dot) { statusDot(r, 10, 15, o.dot); x = 26; }
  if (o.badge) { const b = badge(r, tr(o.badge[0]), 0, 8, o.badge[1]); const beside = o.btns && IW >= 440; b.x = beside ? x + tw(title, 13) + 6 : IW - 10 - b.width; right = beside ? 0 : b.width + 8; if (o.tag) { const g = badge(r, tr(o.tag[0]), 0, 8, o.tag[1]); g.x = beside ? b.x + b.width + 6 : b.x - 6 - g.width; right += beside ? 0 : g.width + 6; } }
  if (o.toggle !== undefined) { nToggle(r, IW - 52, 8, o.toggle); right = 50; }
  let by = para(r, title, x, 11, IW - x - 10 - right, { size: 13, weight: 500, color: K.tx, mono: o.mono }); if (right) by = Math.max(by, 30);
  for (const s of [].concat(o.sub || [])) by = para(r, s, x, by + 4, IW - x - 10, { color: o.subColor || K.mut });
  if (o.btns && IW >= 440) { const bs = o.btns.map((b) => (Array.isArray(b) ? button(r, b[0], 0, 0, { ...b[1], h: 28 }) : button(r, b, 0, 0, { h: 28 }))); let bx = IW - 10; for (const b of bs.reverse()) { bx -= b.width; b.x = bx; b.y = 8; bx -= 8; } if (!o.sub) by = Math.max(by, 30); }
  else if (o.btns) by = flow(r, x, by + 8, IW - x - 10, o.btns.map((b) => (Array.isArray(b) ? b : [b])));
  r.resize(IW, by + 10); return y + by + 18;
}
const nNote = (k, y, s, kind) => para(k, s, NP, y, IW, { color: { err: K.err, warn: K.warn, ok: K.ok }[kind] || K.mut }) + 8;
const nLabel = (k, y, s) => para(k, s, NP, y, IW, { weight: 500 }) + 6;
function nBanner(b, y, kind, msg, action) {
  const col = { warn: K.warn, err: K.err, ok: K.ok, acc: K.accT }[kind], f = frame(b, "Banner/" + kind, NP, y, FW, 1000, { r: 10, fill: P(col, 0.12), stroke: P(col, 0.35) });
  icon(f, "alert", 10, 10, col); const side = action && FW >= 440; let by = para(f, msg, 38, 12, FW - 50 - (side ? tw(action) + 40 : 0), { size: 13, color: K.tx }); if (side) { const a = button(f, action, 0, 6, { h: 28 }); a.x = FW - 8 - a.width; } else if (action) by = flow(f, 38, by + 8, FW - 50, [[action]]); f.resize(FW, by + 12); return y + by + 12 + 8;
}
function nSteps(k, y, list) { const n = Math.min(4, Math.floor(IW / 135)); list.forEach((r, i) => labelled(k, NP + (i % n) * (n > 2 ? 135 : 151), y + Math.floor(i / n) * 56, r[0], (kk, x, yy) => stepper(kk, x, yy, r[1]))); return y + Math.ceil(list.length / n) * 56; }
function nField(k, y, label, v, o = {}) { field(k, label, v, NP, y, o.w || IW, o); return y + (label ? 54 : 34) + (o.err ? 22 : 0) + 10; }

// ---- pages ----
function nFleet(o = {}) {
  return narrow("Fleet", { status: ["Running", "ok"], ...o }, (b, y) => {
    y = flow(b, NP, y, CW, [["Pause"], ["Stop"]]) + 12;
    y = nBanner(b, y, "warn", "Disk is almost full — new VMs are held until space frees up.", "Dismiss");
    y = nBanner(b, y, "err", "Couldn't apply your last settings change: config.yaml: max_runners must be ≥ min_runners.");
    y = nCard(b, y + 4, "Queue: 3 · Desired 4 · Cap 6 · 8 job slots", null, (k, by) => { by = nNote(k, by, "Queue age 42s · checking every 5s"); by = nNote(k, by, "→ queued: acme/web ×2, acme/infra ×1"); return nNote(k, by, "→ running: acme/api ×1, acme/web ×2") - 8; });
    y = nCard(b, y, "Queue ETA", ETA[o.eta || "ready"][0], (k, by) => etaBody(k, NP, by, IW, o.eta || "ready"), { eta: true });
    y = para(b, "Baking image for acme/api (go@1.22.5), using base meanwhile", NP + 4, y, CW - 8) + 12;
    y = nCard(b, y, "macOS (Tart)", "3 instances · cap 2", (k, by) => { by = nRow(k, by, "vm-a1", { dot: "ok", badge: ["busy", "ok"], sub: ["acme/web (build)", "CPU 120% · RAM 3.2/8 GB"], btns: ["Pipeline", "Delete"], tag: ["VM", "ok"] }); by = nRow(k, by, "vm-a2", { dot: "warn", badge: ["warm", "neutral"], sub: "ready to claim", btns: ["Delete"], tag: ["VM", "ok"] }); return nRow(k, by, "vm-b2", { dot: "acc", tag: ["VM", "ok"], badge: ["booting", "neutral"], sub: "cloning image…", btns: ["Delete"] }) - 8; }, { rt: "macos" });
    y = nCard(b, y, "Linux (Apple container)", "2 instances · cap 4", (k, by) => { by = nRow(k, by, "ctr-a1", { dot: "ok", badge: ["busy", "ok"], sub: ["pool big · acme/api · 2 jobs · test, lint", "CPU 90% · RAM 1.4/4 GB"], btns: ["Pipeline", "Delete"], tag: ["VM", "ok"] }); return nRow(k, by, "ctr-b2", { dot: "err", tag: ["VM", "ok"], badge: ["failed", "err"], sub: "⚠ image not found: kinhin-linux", subColor: K.err, btns: ["Delete"] }) - 8; }, { rt: "linux" });
    y = nCard(b, y, "Docker", "idle", null, { rt: "docker" });
    y = nCard(b, y, "Current jobs", null, (k, by) => { [["build — acme/web", "vm-a1 · macOS (Tart) · busy", "≈ 48s left"], ["test — acme/api", "ctr-a1 · runner 1 · Linux (Apple container) · busy", "≈ 26s left"]].forEach((r) => by = nRow(k, by, r[0], { rt: runtimeOf(r[1]), sub: [r[1], r[2]], btns: ["View job"] })); return by - 8; });
    return nCard(b, y, "Queued work", "Oldest first · 3 queued", (k, by) => { by = nRow(k, by, "▲  e2e", { rt: "macos", sel: true, badge: ["Next", "acc"], sub: ["acme/web · GitHub · macOS (Tart)", "waiting 8m · ≈ 1m 48s left"], btns: ["Clear"] }); [["#1  build", "acme/web · GitHub · macOS (Tart)", "waiting 4m · ≈ 2m 36s left"], ["#2  deploy", "acme/infra · GitLab · Docker", "waiting 40s · ≈ 1m 18s left"]].forEach((r) => by = nRow(k, by, r[0], { rt: runtimeOf(r[1]), sub: [r[1], r[2]], btns: ["Run next"] })); return by - 8; });
  });
}
function nDrawer(os = "macOS") { // the sidebar over a dimmed page, opened from the header's menu button
  const win = nFleet({ h: 500, os }), th = win.children[0].height, c = frame(win, "Drawer layer", 0, th, NW, 500 - th, {}); rect(c, 0, 0, NW, 500 - th, { fill: P("#000000", K.scrim), name: "scrim" });
  const d = frame(c, "Drawer", 0, 0, 264, 500 - th, { fill: P(K.surf2) }); oval(d, 16, 16, 18, 18, { stroke: P(K.accT), sw: 2.6, name: "kinhin ring" }); text(d, "Kinhin", 44, 15, { size: 16, weight: 600 }); iconBtn(d, "x", 220, 5, "Close navigation");
  SECTIONS.forEach(([lab, ic], i) => { const f = frame(d, "nav/" + lab, 8, 50 + i * 40, 248, 38, { r: 8, fill: i === 0 ? P(K.acc, 0.14) : undefined }); icon(f, ic, 10, 9, i === 0 ? K.accT : K.mut); text(f, lab, 42, 11, { size: 13, weight: i === 0 ? 600 : 500, color: i === 0 ? K.accT : K.tx }); });
  hline(d, 0, 500 - th - 84, 264); badge(d, "Update available", 16, 500 - th - 72, "acc"); icon(d, "star", 18, 500 - th - 36, "#B7791F"); text(d, "Support kinhin", 50, 500 - th - 34, { size: 13, color: K.mut }); return win;
}
function nTasks() {
  return narrow("Tasks", {}, (b, y) => {
    y = para(b, "Cron jobs and one-off tasks, each run isolated.", NP, y, CW, { size: 13 }) + 10; y = flow(b, NP, y, CW, [["New Task…", { primary: true }], ["Run a Command…"]]) + 12;
    y = nBanner(b, y, "warn", "1 run was missed while your Mac slept. weekly-release-notes ran once when it woke (missed: run once).", "See run") + 4;
    y = nCard(b, y, null, null, (k, by) => { [["NEXT RUN", "in 12 min", "nightly-backup"], ["LAST 24 HOURS", "38 succeeded", "1 failed · 0 missed"], ["RUNNING NOW", "2 tasks", "1 sandboxed · 1 in a VM"]].forEach((r, i) => { if (i) { hline(k, NP, by, IW); by += 10; } text(k, r[0], NP, by + 2, { size: 12, weight: 500, color: K.mut }); text(k, r[1], NP, by, { size: 15, weight: 600, w: IW, align: "RIGHT" }); text(k, r[2], NP, by + 22, { size: 12, color: K.dim, w: IW, align: "RIGHT" }); by += 46; }); return by - 8; });
    return nCard(b, y, "All tasks", "CI jobs stay on Fleet. These are runs kinhin starts itself.", (k, by) => { by = flow(k, NP, by, IW, [["Refresh"]]) + 10; [["nightly-backup", "Every day at 02:00 · Europe/Berlin", "Sandbox user", "in 12 min", "succeeded", true], ["weekly-release-notes", "Mondays at 09:00 · America/New_York", "VM", "in 2 days", "succeeded", true], ["sync-assets", "Every 6 hours", "Sandbox (you)", "in 3 h", "failed", true], ["legacy-script", "Every day at 04:30 · consent required", "Unisolated", "in 6 h", "succeeded", true], ["db-vacuum", "Disabled", "Sandbox user", "—", "never run", false]].forEach((r) => by = nRow(k, by, r[0], { toggle: r[5], sel: narrowSel === r[0], sub: [r[1], `${r[2]} · next ${r[3]} · last ${r[4]}`], subColor: r[2] === "Unisolated" ? K.err : null, btns: ["Run now"] })); return nNote(k, by, "legacy-script is unisolated: it runs as your user with no sandbox. Switch it to Sandboxed in its settings.", "warn") - 8; });
  });
}
function nTaskDetail() {
  return narrow("nightly-backup", { back: true }, (b, y) => {
    y = para(b, "Every day at 02:00 · next run in 12 min", NP, y, CW, { size: 13 }) + 10; badge(b, "Sandbox user", NP, y + 1, "acc"); nToggle(b, NW - NP - 42, y, true); y += 36; y = flow(b, NP, y, CW, [["Run now", { primary: true }], ["Edit…"]]) + 12;
    y = nBanner(b, y, "err", "Yesterday's run was stopped after 30 minutes (timeout). Retry now or raise the timeout.", "Retry") + 4;
    y = nCard(b, y, "Check", "Runs the task once on its runner and lists the tools it finds. It is a real run, with no retries.", (k, by) => { by = flow(k, NP, by, IW, [["Check"]]) + 10; by = nRow(k, by, "node", { sub: "found · v20.11.1" }); by = nRow(k, by, "pnpm", { sub: "missing", subColor: K.err }); by = nNote(k, by, "missing pnpm · the run failed (exit 127)", "err"); return nNote(k, by, "Checked Dec 24, 2026, 9:10 AM") - 8; });
    y = nCard(b, y, "Run history", "Last 30 days · logs kept 14 days", (k, by) => { [["Today 02:00", "schedule · 3 min 12 s · exit 0", "succeeded", "ok"], ["Yesterday 02:00", "schedule · 30 min 0 s · timeout", "failed", "err"], ["Sun 14:31", "manual · 3 min 3 s · exit 0", "succeeded", "ok"]].forEach((r) => by = nRow(k, by, r[0], { sub: r[1], badge: [r[2], r[3]] })); return by - 8; });
    y = nCard(b, y, "Log", null, (k, by) => { const f = frame(k, "code", NP, by, IW, 500, { r: 8, fill: P(K.surf2) }); let ly = 10; ["02:00:01 starting in sandbox (generic)", "02:00:03 $ ./scripts/backup.sh --target s3", "02:00:41 uploaded 412 files (1.8 GB)", "02:03:12 done · exit 0 · artifacts: 2"].forEach((l) => ly = para(f, l, 10, ly, IW - 20, { mono: true }) + 4); f.resize(IW, ly + 6); return by + ly + 6; });
    y = nCard(b, y, "Artifacts", "Copied out before the sandbox was deleted", (k, by) => { by = nRow(k, by, "dist/backup-2026-12-09.tar.gz", { sub: "1.8 GB" }); return nRow(k, by, "report.json", { sub: "12 KB" }) - 8; });
    return nCard(b, y, "Settings", "Edit changes apply to the next run.", (k, by) => { [["Schedule", "Every day at 02:00 · Europe/Berlin"], ["Command", "./scripts/backup.sh --target s3"], ["When a run overlaps", "Skip the new run"], ["When missed", "Run once on wake"], ["Timeout", "30 min"], ["Network", "s3.amazonaws.com, github.com"]].forEach((r) => by = nRow(k, by, r[0], { sub: r[1] })); return by - 8; });
  });
}
function nRuntimes(o = {}) {
  const foot = (f, y) => { y = para(f, "2 unapplied changes — Apply restarts the fleet if needed.", NP, y, CW, { size: 13, color: K.tx }) + 8; return flow(f, NP, y, CW, [["Revert"], ["Apply", { primary: true }]]); };
  return narrow("Runtimes", { foot, ...o }, (b, y) => {
    y = para(b, "Where jobs run, how many, and how they're routed.", NP, y, CW, { size: 13 }) + 12;
    y = nCard(b, y, "Fleet capacity", "Applies to every runtime. Changes stage until you press Apply.", (k, by) => { by = nSteps(k, by, [["Most VMs at once", 6], ["Fewest kept ready", 1], ["Jobs per VM", 1], ["Look every (s)", 15]]); by = nCheck(k, NP, by, IW, "Resume on its own once the queue is empty", true); by = nCheck(k, NP, by, IW, "Fresh VM for every job (recommended)", true) + 6; by = nLabel(k, by, "Each VM"); by = nSteps(k, by, [["CPU cores", 4], ["Memory (GB)", 8]]); by = nLabel(k, by, "Keep free for your Mac"); return nSteps(k, by, [["CPU", 2], ["Memory (GB)", 4], ["Disk (GB)", 20]]) - 8; });
    y = nCard(b, y, "Split between runtimes", "Shares always total 100%. Drag or type a number; lock a pool to keep its share.", (k, by) => { by += 8; [["macOS (Tart)", 0.5, "50% · cap 2"], ["Linux (Apple container)", 0.3, "30% · cap 4"], ["Docker", 0.2, "20% · cap 2"]].forEach((r) => { runtimeTile(k, runtimeOf(r[0]), NP, by - 6, 28); { const t = text(k, r[0], NP + 36, by, { size: 13, weight: 500 }); if (r[0].startsWith("macOS")) badge(k, "default", NP + 44 + Math.ceil(t.width), by - 3, "acc"); } text(k, r[2], NP, by, { size: 12, color: K.mut, w: IW, align: "RIGHT" }); bar(k, NP, by + 35, IW - 72, r[1], "acc", 6); button(k, "Lock", NP + IW - 60, by + 22, { w: 60 }); by += 66; }); return nNote(k, by, "Capped at 50% — macOS (Tart) is locked.", "warn") - 8; });
    const rt = (t, l, kind, bd, rows) => { y = nCard(b, y, t, l, (k, by) => { rows.forEach((r) => by = nRow(k, by, r[0], { sub: r[1], btns: r[2] ? [r[2]] : null })); return by - 8; }, { toggle: true, badge: [bd, kind], rt: runtimeOf(t) }); };
    rt("macOS (Tart)", "labels: self-hosted, macos, arm64", "ok", "ready", [["tart", ["installed ✓", "Homebrew · /opt/homebrew/bin/tart"]], ["Base image", "macos-tahoe-base:latest", "Rebuild image…"], ["Keep idle 1 · Warm VMs 1", "macOS allows 2 VMs per Mac across all images"], ["xcode", ["ready ✓", "Run jobs with labels: xcode"]]]);
    rt("Linux (Apple container)", "labels: self-hosted, linux, arm64 · kinhin-container", "ok", "ready", [["Container service", "installed ✓ · service running"], ["Base image", "kinhin-linux:latest", "Build image…"], ["Pools", "big (built) · small (not built)", "Add Container Pool…"]]);
    rt("Docker", "labels: self-hosted, linux, arm64 · kinhin-docker", "warn", "needs attention", [["Docker Desktop isn't running.", null, "Open Docker"], ["Most at once 3 · Keep idle 5", "Exceeds most at once (3)"]]);
    y = nCard(b, y, "Host (this Mac)", "Runs jobs directly on your Mac, no isolation. Used only by routes you add.", (k, by) => nNote(k, by, "No enable switch — add a route to a repo you trust. Each Host route needs explicit consent.") - 8, { badge: ["unisolated", "err"], rt: "host" });
    return nCard(b, y, "Routes", "Send a repository, or one workflow, to a runtime.", (k, by) => { [["acme/api", "Apple container", "neutral"], ["acme/web@Release Build", "macOS (Tart)", "neutral"], ["acme/legacy", "Host", "err"]].forEach((r) => by = nRow(k, by, r[0], { rt: runtimeOf(r[1]), badge: [r[1], r[2]], sub: r[0].includes("@") ? "(workflow)" : r[2] === "err" ? "unisolated" : null, subColor: r[2] === "err" ? K.err : null })); return flow(k, NP, by, IW, [["Add Route…"]]); });
  });
}
function nAccounts() {
  return narrow("Accounts", {}, (b, y) => {
    y = para(b, "Where kinhin picks up jobs. Tokens live in your Keychain, never in a file.", NP, y, CW, { size: 13 }) + 12; y = para(b, "Where does your code live?", NP, y, CW, { size: 13, weight: 600, color: K.tx }) + 4; y = para(b, "Select every forge kinhin should serve; each gets its own card below.", NP, y, CW) + 10;
    let x = NP; [["GitHub", 1], ["GitLab", 1], ["Gitea", 1], ["Forgejo", 0], ["Bitbucket", 0], ["Buildkite", 0], ["Azure DevOps", 0]].forEach((r) => { const c = chip(b, r[0], 0, 0, r[1]); if (x > NP && x + c.width > NW - NP) { x = NP; y += 42; } c.x = x; c.y = y; x += c.width + 8; }); y += 46;
    const acct = (t, status, kind, scope, tok, perms) => { y = nCard(b, y, t, null, (k, by) => { by = nNote(k, by, status, kind); by = nField(k, by, "Server address", "github.com (optional)", { ph: true }); by = nField(k, by, "Access token", "••••••••••••"); by = nField(k, by, "Repository or org", scope, { select: true }); by = flow(k, NP, by, IW, [[tok, { primary: true }], ["Remove"]]) + 12; by = nLabel(k, by, "Token permissions needed ⌄"); perms.forEach((s) => by = nNote(k, by, s) - 4); return flow(k, NP, by + 4, IW, [["Create token…"]]); }); };
    acct("GitHub", "Connected ✓ — 24 repositories visible. Pick one below.", "ok", "acme", "Replace", ["Repository: Actions (read), Administration (read & write)", "Organization: Self-hosted runners (read & write)"]);
    acct("Gitea", "That token didn't work — 401 unauthorized. It needs: repo, read:org.", "err", "Connect first to choose", "Connect", ["repository: read/write · organization: read"]);
    return nCard(b, y, "More accounts…", "Serve additional accounts (another org, a second server, a GitLab group) with their own tokens.", (k, by) => { by = nRow(k, by, "GitHub · client-b @ github.example.com", { sub: "No token yet — paste one to connect.", btns: ["Connect", "Remove"] }); by = nLabel(k, by + 4, "Add an account"); by = nField(k, by, "Forge", "GitLab", { select: true }); by = nField(k, by, "Name", "work"); by = nField(k, by, "Group or project", "acme/platform"); return flow(k, NP, by, IW, [["Add account"]]); });
  });
}
function nToolchains() {
  return narrow("Toolchains", {}, (b, y) => {
    y = para(b, "What every runner image has installed.", NP, y, CW, { size: 13 }) + 12;
    y = nCard(b, y, "How toolchains work", "Nothing is chosen in this app — repos describe what they need.", (k, by) => { [[".kinhin/config.yml (in the repo)", ["toolchains:", "  tools: [node@22, go@1.23]"]], ["config.yaml: toolchains.specs", ["toolchains:", "  specs: …"]]].forEach((r) => { by = nLabel(k, by, r[0]); by += codeBox(k, NP, by, IW, r[1]) + 8; by = flow(k, NP, by, IW, [["Copy"]]) + 12; }); return nNote(k, by, "Repos with neither get the plain base image.") - 8; });
    y = nCard(b, y, "Repos", "3 repos use derived images", (k, by) => { [["acme/web", [".kinhin/config.yml honored", "Tools node@22 pnpm · Homebrew jq", "Base image: kinhin-macos-15 · 62 GB", "Derived image: kinhin-web-abc123 · 9.1 GB"]], ["acme/api", ["Project toolchains", "Tools go@1.23 · Stacks backend", "Base image: kinhin-linux · 1.8 GB"]], ["Other repos", ["No toolchains baked", "Base image: kinhin-linux · 1.8 GB"]]].forEach((r) => by = nRow(k, by, r[0], { sub: r[1] })); return by - 8; });
    y = nCard(b, y, "Base images", "Rebuilt per runtime. The base image itself is chosen in Runtimes.", (k, by) => { [["macOS image (Tart)", null], ["Linux image (Apple container)", "Base image: kinhin-linux"], ["Linux image (Docker)", "Base image: kinhin-ci-linux"]].forEach((r) => by = nRow(k, by, r[0], { sub: r[1], btns: ["Rebuild base image…"] })); return by - 8; });
    return nCard(b, y, "Catalog", "What you can ask for. Copy a line into a repo's .kinhin/config.yml.", (k, by) => { by = nField(k, by, "", "Languages", { select: true }); by = nRow(k, by, "node", { badge: ["22.x", "neutral"], sub: "macOS · Linux · Requires: none" }); return nRow(k, by, "flutter (stack)", { badge: ["3.x", "neutral"], sub: "macOS only · needs Xcode image" }) - 8; });
  });
}
function nIsolation() {
  return narrow("Isolation", {}, (b, y) => {
    y = para(b, "How jobs and tasks are kept apart from your Mac and from each other.", NP, y, CW, { size: 13 }) + 10; y = nBanner(b, y, "warn", "Only partly tested against hostile jobs. Tart VMs and Softnet are not, and some attacks on the sandbox succeed.") + 4;
    y = nCard(b, y, "Isolation level", "What a job or task can see and touch. Set in config.yaml.", (k, by) => { [["Virtual machine", ["Default", "ok"], ["A fresh Tart VM or Apple container. The default, isolation: strict.", "✓ Own kernel, disk and processes", "✓ One runner per VM under strict", "– Apple containers can reach your LAN"]], ["Sandboxed", ["Tasks", "acc"], ["A task runs on this Mac in a sandbox with its own home and temp folders.", "✓ Writes are limited to listed folders", "– Shares the Mac's kernel: not a VM boundary"]], ["None", ["Unisolated", "err"], ["Runs as your user with full access.", "– Anything it runs can read your files"]]].forEach((r) => by = nRow(k, by, r[0], { badge: r[1], sub: r[2] })); return by - 8; });
    y = nCard(b, y, "CI jobs", null, (k, by) => { by = nRow(k, by, "Fleet-wide isolation", { sub: "not set (strict)" }); by = nRow(k, by, "Project acme/web", { badge: ["shared", "neutral"] }); return nRow(k, by, "runner_sandbox", { badge: ["Off", "neutral"], sub: "Sandboxes each runner of a Linux guest that isn't strict. They share the guest's kernel." }) - 8; });
    y = nCard(b, y, "Runners per strict VM", "strict_runners_per_vm in config.yaml. Off by default.", (k, by) => { by = nSteps(k, by, [["Runners per VM", 1]]); return nNote(k, by, "1 to 8. At 1, every job has a VM to itself. Above 1, runners share one Tart VM as separate guest users.") - 8; }, { badge: ["Off", "neutral"] });
    y = nCard(b, y, "Sandbox profile", "A task picks one with profile: and adds hosts with network:.", (k, by) => { segmented(k, ["generic", "node", "xcode"], 0, NP, by, { iw: 90 }); by += 44; by = nLabel(k, by, "Can write"); by = nNote(k, by, "<run>/work · <run>/home · <run>/tmp"); by = nLabel(k, by, "Cannot read"); return nNote(k, by, "~/.ssh · ~/Library/Keychains · other tasks' folders") - 8; });
    y = nCard(b, y, "Shared toolchain cache", "Only for projects that turn share_cache on. Strict instances don't mount it; shared ones get a private copy, seeded read-only.");
    y = nCard(b, y, "Sandbox engine", "kinhin uses Anthropic's open-source sandbox-runtime (srt), a beta, to build the sandbox.", (k, by) => { [["srt", "0.0.83 ✓"], ["Node.js", "22.14 ✓ · needs 22.12 or newer"], ["ripgrep", "14.1 ✓"]].forEach((r) => by = nRow(k, by, r[0], { sub: r[1] })); return by - 8; });
    y = nCard(b, y, "Sandbox users", "Tasks with isolation: strict and runtime: sandboxed run as one of these macOS users, not as you.", (k, by) => { by = nRow(k, by, "_kinhinsb1", { sub: "uid 450", badge: ["Idle", "neutral"] }); return nRow(k, by, "_kinhinsb2", { sub: "uid 451", badge: ["Busy", "acc"] }) - 8; }, { badge: ["Installed", "ok"] });
    return nCard(b, y, "Host (this Mac)", "Tasks and routes that run directly on your Mac.", (k, by) => nRow(k, by, "legacy-script", { badge: ["Unisolated", "err"] }) - 8);
  });
}
function nDiagnostics(tab = 0) {
  const find = tab === "find"; if (find) tab = 1;
  const names = ["Health", "Logs", "Benchmarks", "Containers", "Tools", "Isolation"];
  return narrow("Diagnostics", {}, (b, y) => {
    if (FW >= 540) segmented(b, names, tab, NP, y, { iw: 88 }); else field(b, "", names[tab], NP, y, CW, { select: true }); y += 46; // six segments don't fit: a menu, as the Swift app falls back to
    const rows = (k, by, l) => { l.forEach((r) => by = nRow(k, by, r[0], r[1])); return by - 8; };
    if (tab === 0) {
      y = nCard(b, y, "Health", "Checked 12:08 · probes run when you open Diagnostics", (k, by) => rows(k, flow(k, NP, by, IW, [["Re-check"]]) + 10, [["Host", { dot: "ok", sub: "10 cores · 32 GB RAM · 210 GB free · Apple silicon" }], ["Tart (macOS VMs)", { dot: "ok", sub: "healthy · 0.31.0" }], ["Apple container (Linux)", { dot: "err", subColor: K.warn, sub: "image not built yet (kinhin image prepare --container)" }], ["Disk pressure", { dot: "err", subColor: K.warn, sub: "Only 8 GB free — spawns are held" }], ["Storage · container_app_root", { dot: "err", subColor: K.warn, sub: "/Volumes/Slow/container — the volume does not have ownership enabled. Fix: run `sudo diskutil enableOwnership /Volumes/Slow`" }]]));
      y = nCard(b, y, "Healing", "Safe fixes run automatically; the rest wait for your approval. Advisor: Claude Haiku", (k, by) => { by = nLabel(k, by, "Waiting for your approval"); by = nRow(k, by, "Free 3.2 GB by removing 2 unused images.", { sub: "2 min ago", btns: [["Approve", { primary: true }], "Dismiss"] }); by = nLabel(k, by + 4, "Needs you"); by = nRow(k, by, "Docker Desktop is not running — start it.", { btns: ["Dismiss"] }); by = nLabel(k, by + 4, "Recent"); return nRow(k, by, "Rebuilt a stale derived image for acme/web.", { sub: "Fixed" }) - 8; });
      return nCard(b, y, "Keychain access", "Restore this build's access to tokens saved by an earlier build. Click Always Allow on every prompt.", (k, by) => flow(k, NP, by, IW, [["Restore Keychain access"]]));
    }
    if (tab === 1) return nCard(b, y, "Logs", null, (k, by) => {
      const big = IW >= 700; // room for one filter line and one line per entry; the log takes the height that is left
      if (big) { field(k, "", "Search logs (message, component, level)", NP, by, 380, { ph: true }); segmented(k, ["All", "Info+", "Warnings+", "Errors"], 0, NP + 396, by + 1, { iw: 84 }); nCheck(k, NP + 752, by + 5, 90, "Follow", true); text(k, "1,204 lines", NP, by + 9, { size: 12, color: K.dim, w: IW, align: "RIGHT" }); }
      else { by = nField(k, by, "", "Search logs", { ph: true }); field(k, "", "All levels", NP, by, 150, { select: true }); nCheck(k, NP + 166, by + 5, 100, "Follow", true); }
      by += 46;
      if (find) { const f = frame(k, "Find bar", NP, by, IW, 76, { r: 8, fill: P(K.surf2) }); field(f, "", "kinhin", 4, 4, IW - 8); text(f, "2 of 5", 12, 49, { size: 12, color: K.mut }); [["up", 104], ["down", 70], ["x", 36]].forEach(([i, r]) => icon(f, i, IW - r + 6, 47, K.tx)); by += 84; }
      const f = frame(k, "Log", NP, by, IW, 900, { r: 8, fill: P(K.surf2) }); let ly = 10;
      [["12:04:11 INFO", "runner vm-a1 started"], ["12:05:30 INFO", "job acme/web build picked up"], ["12:07:02 WARN", "forge poll slow (2.4s)"], ["12:07:44 ERROR", "image not found: kinhin-linux"]].forEach((l) => { const e = para(f, l[0], 10, ly, big ? 120 : IW - 20, { mono: true, color: l[0].includes("WARN") ? K.warn : l[0].includes("ERROR") ? K.err : K.dim }); ly = big ? para(f, l[1], 140, ly, IW - 150, { mono: true, color: K.tx }) + 8 : para(f, l[1], 10, e + 2, IW - 20, { mono: true, color: K.tx }) + 8; });
      if (big) ly = Math.max(ly, wide.h - 290); f.resize(IW, ly + 4); by += ly + 12; if (!big) by = nNote(k, by, "1,204 lines"); return flow(k, NP, by, IW, [["Open logs folder"]]);
    });
    if (tab === 2) { y = nCard(b, y, "Run a benchmark", "Last run 2 hours ago: macOS boot 41 s, Linux boot 4 s.", (k, by) => { by = nCheck(k, NP, by, IW, "Boot", true); by = nCheck(k, NP, by, IW, "Workload steps", true); by = nCheck(k, NP, by, IW, "Toolchains", false) + 4; segmented(k, ["Quick", "Thorough"], 0, NP, by, { iw: 90 }); by = flow(k, NP, by + 44, IW, [["Run…", { primary: true }], ["Cancel"]]) + 10; return nNote(k, by, "A thorough toolchains run takes 15–30 minutes or more. Running pauses the fleet if VMs are live.", "warn") - 8; }); return nCard(b, y, "Boot comparison", "Median of 3 runs", (k, by) => rows(k, by, [["macOS (Tart) · clone", { sub: "6.2 s" }], ["macOS (Tart) · boot to ready", { sub: "41 s" }], ["Apple container · start", { sub: "4.1 s" }], ["Docker · start", { sub: "2.7 s" }]])); }
    if (tab === 3) return nCard(b, y, "Containers", null, (k, by) => { segmented(k, ["Apple container", "Docker"], 0, NP, by, { iw: 130 }); by = flow(k, NP, by + 42, IW, [["Refresh"]]) + 10; return rows(k, by, [["ctr-a1", { sub: ["kinhin-linux · pool big · running", "CPU 80% · RAM 2/4 GB", "kinhin made it, so it can only be deleted."], btns: ["Delete…"] }], ["postgres-dev", { sub: "postgres:16 · up 3 days", btns: ["Stop", "Restart", "Delete…"] }]]); });
    if (tab === 4) { y = nCard(b, y, "Test a workflow", "Run a workflow file locally before pushing", (k, by) => flow(k, NP, by, IW, [["Choose Workflow File…"]])); return nCard(b, y, "Make a video", "Launch videos built in a container", (k, by) => nNote(k, flow(k, NP, by, IW, [["Make a Video…"]]) + 8, "Builds download the video image on first run.") - 8); }
    return nCard(b, y, "Isolation posture", "Checked 12:08", (k, by) => rows(k, by, [["Softnet", { dot: "ok", sub: "on — runner VMs cannot reach each other or your LAN" }], ["Sandbox engine", { dot: "ok", sub: "srt 0.0.83 · Node.js 22.14 · ripgrep 14.1" }], ["Shared guests", { dot: "err", sub: "runners can read each other's credentials: bitbucket" }], ["Unisolated routes and tasks", { dot: "err", sub: "legacy-script, route acme/legacy" }]]));
  });
}
function nSettings() {
  return narrow("Settings", {}, (b, y) => {
    y = nBanner(b, y, "warn", "The background daemon runs 0.9.1, this app is 0.9.2.", "Restart daemon") + 4;
    y = launchCard(b, y);
    y = updatesCard(b, y);
    y = nCard(b, y, "Command line tool", "Use `kinhin` in Terminal.", (k, by) => nRow(k, by, "Installed", { sub: "/opt/homebrew/bin/kinhin" }) - 8);
    y = nCard(b, y, "Files", "Everything here is saved in config.yaml — open it for settings that have no control.", (k, by) => flow(k, NP, by, IW, [["Open config file"], ["Open logs folder"]]));
    y = nCard(b, y, "Telemetry", "Send metrics and traces to your own collector", (k, by) => { by = nRow(k, by, "Send telemetry", { toggle: true, sub: "Telemetry is on, exporting metrics, traces." }); by = nRow(k, by, "Prometheus URL", { sub: "http://127.0.0.1:9464/metrics" }); by = nField(k, by + 4, "Prometheus address", "127.0.0.1:9464"); return flow(k, NP, by, IW, [["Save"], ["Refresh"]]); });
    y = nCard(b, y, "Alerts", "Webhooks for failures and healing events", (k, by) => { by = nRow(k, by, "Send alerts", { toggle: true }); by = nRow(k, by, "slack-ops", { sub: "slack · https://hooks.slack.com · warning+ · all events", btns: ["Edit", "Test", "Remove"] }); return flow(k, NP, by, IW, [["Add webhook…"], ["Refresh"]]); });
    y = nCard(b, y, "Daemon mode", "The fleet runs in a background LaunchAgent that keeps running after you quit kinhin.", (k, by) => { by = nRow(k, by, "Running", { sub: "Serving the fleet" }); return flow(k, NP, by, IW, [["Uninstall daemon…"]]); });
    y = nCard(b, y, "Reset", "Erase credentials, the daemon, or everything. Three confirmations.", (k, by) => flow(k, NP, by, IW, [["Reset kinhin…", { danger: true }]]));
    return nCard(b, y, "Feedback and support", "kinhin is free and built by one developer.", (k, by) => flow(k, NP, by, IW, [["Report an issue"], ["Support kinhin…"]]));
  });
}
function nWizard(step = 1) {
  const foot = (f, y) => { y = para(f, ["Connect GitHub and choose a repository, project or group (step 1).", "Set up something to run jobs on (step 2).", "Ready to start."][step - 1], NP, y, CW, { color: step === 3 ? K.ok : K.warn }) + 8; return flow(f, NP, y, CW, step === 1 ? [["Skip for now"], ["Continue", { primary: true }]] : step === 2 ? [["Back"], ["Skip for now"], ["Continue", { primary: true }]] : [["Back"], ["Start fleet", { primary: true }]]); };
  return narrow(["Connect your code", "Get this Mac ready", "Review & Start"][step - 1], { plain: true, h: 500, foot, status: [`Step ${step} of 3`, "neutral"] }, (b, y) => {
    if (step === 1) { y = para(b, "Pick every forge kinhin should serve and paste a token. It stays in your Keychain.", NP, y, CW, { size: 13 }) + 10; let x = NP; [["GitHub", 1], ["GitLab", 0], ["Gitea", 0], ["Forgejo", 0], ["Bitbucket", 0], ["Buildkite", 0], ["Azure DevOps", 0]].forEach((r) => { const c = chip(b, r[0], 0, 0, r[1]); if (x > NP && x + c.width > NW - NP) { x = NP; y += 42; } c.x = x; c.y = y; x += c.width + 8; }); y += 46; return nCard(b, y, "GitHub", "Not connected yet.", (k, by) => { by = nField(k, by, "Access token", "Paste a token", { ph: true }); by = nField(k, by, "Repository or org", "Connect first", { select: true, ph: true }); return flow(k, NP, by, IW, [["Connect", { primary: true }]]); }); }
    if (step === 2) { y = nCard(b, y, "macOS jobs (optional)", "Run macOS workflows in disposable virtual machines powered by tart. Skip this if you only need Linux jobs.", (k, by) => { by = nRow(k, by, "tart", { sub: "not installed", btns: ["Install…"] }); by = nRow(k, by, "Base image", { sub: "needs tart first", btns: ["Prepare image"] }); return nNote(k, by, "Prepare takes 20–60 min and downloads about 60 GB.") - 8; }); return nCard(b, y, "Linux jobs (optional)", "Pick where Linux jobs run.", (k, by) => flow(k, NP, by, IW, [["Set up Linux jobs…", { primary: true }]])); }
    y = nCard(b, y, "Review", null, (k, by) => { [["Serving", "acme @ github.com — GitHub"], ["Runs on", "Apple container (Linux)"], ["Image", "still being prepared (about 60 GB)"], ["Capacity", "apple container 100%"]].forEach((r) => by = nRow(k, by, r[0], { sub: r[1] })); return nRow(k, by, "Start the fleet automatically at login", { toggle: true }) - 8; }); return nCard(b, y, "Tune it (optional) ›", "Split your capacity and see how toolchains work.");
  });
}
function nNewTask(h) { // a sheet takes the whole window in this class: back button, scrolling form, pinned actions
  return narrow("New Task", { back: true, h, foot: (f, y) => flow(f, NP, y, CW, [["Cancel"], ["Add Task", { primary: true }]]) }, (b, y) => {
    y = para(b, "From the source", NP, y, CW, { size: 13, weight: 600, color: K.tx }) + 6; y = flow(b, NP, y, CW, [["Choose a File or Folder…"]]) + 12; y = nField(b, y, "Name", "nightly-backup", { w: CW }); y = nField(b, y, "Command or script", "./scripts/backup.sh --target s3", { mono: true, w: CW }); y = nField(b, y, "Schedule", "Every day at 02:00", { select: true, w: CW }); y = nField(b, y, "Time zone", "Europe/Berlin", { select: true, w: CW }); y = para(b, "Isolation", NP, y, CW, { weight: 500 }) + 4; segmented(b, ["VM", "Sandboxed", "None"], 1, NP, y, { iw: 104 }); y += 44; y = para(b, "The sandbox users are installed.", NP, y - 4, CW, { color: K.ok }) + 12;
    y = para(b, "Environment", NP, y, CW, { size: 13, weight: 600, color: K.tx }) + 4; y = para(b, "Values are stored in config.yaml. Use Secrets for tokens.", NP, y, CW) + 8; field(b, "", "APP_ENV", NP, y, 140, { mono: true }); field(b, "", "••••••••••", NP + 148, y, CW - 148); icon(b, "eye", NW - NP - 30, y + 7, K.mut); y += 42; y = flow(b, NP, y, CW, [["Add", { icon: "plus" }]]) + 14;
    y = para(b, "Secrets", NP, y, CW, { size: 13, weight: 600, color: K.tx }) + 4; y = para(b, "Values go to the Keychain, never to a file.", NP, y, CW) + 8; field(b, "", "API_TOKEN", NP, y, 140, { mono: true }); field(b, "", "Paste value", NP + 148, y, CW - 148, { ph: true }); y += 44; return nCheck(b, NP, y, CW, "Also pass secrets as environment variables", true) + 8;
  });
}
function nEtaHelp() { // the Queue ETA explanation: in this class a dialog over the dimmed page instead of a popover
  const win = nFleet({ h: 500 }), th = win.children[0].height, c = frame(win, "Dialog layer", 0, th, NW, 500 - th, {}); rect(c, 0, 0, NW, 500 - th, { fill: P("#000000", K.scrim), name: "scrim" });
  const d = etaHelp(c, 16, 0, NW - 32), h = d.height; d.resize(NW - 32, h + 44); const b = button(d, "Close", 14, h - 2, { w: NW - 60 }); d.y = Math.round((500 - th - d.height) / 2); return win;
}
// The Fleet page scrolled to its ETA card, in one of the card's other states.
function nEta(state) { return narrow("Fleet", { status: ["Running", "ok"], h: 500 }, (b, y) => { y = flow(b, NP, y, CW, [["Pause"], ["Stop"]]) + 12; y = nCard(b, y, "Queue: 0 · Desired 1 · Cap 6 · 8 job slots", null, (k, by) => nNote(k, by, "checking every 5s") - 8); return nCard(b, y, "Queue ETA", ETA[state][0], (k, by) => etaBody(k, NP, by, IW, state), { eta: true }); }); }
function nDialog() { // dialogs stay dialogs: window width less 16 on each side, buttons stacked, Cancel last
  const win = nFleet({ h: 500 }), th = win.children[0].height, c = frame(win, "Dialog layer", 0, th, NW, 500 - th, {}); rect(c, 0, 0, NW, 500 - th, { fill: P("#000000", K.scrim), name: "scrim" });
  const d = frame(c, "Dialog", 16, 0, NW - 32, 400, { r: 14, fill: P(K.surf), stroke: LINE() }), w = NW - 64; let y = para(d, "Delete vm-b2?", 16, 16, w, { size: 17, weight: 600, color: K.tx }) + 6; y = para(d, "This VM is running a job. The job will fail.", 16, y, w, { size: 13 }) + 16; button(d, "Delete", 16, y, { danger: true, w }); button(d, "Cancel", 16, y + 40, { w }); y += 88; d.resize(NW - 32, y); d.y = Math.round((500 - th - y) / 2); return win;
}
// Right-to-left: header, content, footer and drawer mirror; the title bar follows the OS.
function nRtl(win) { for (const c of win.children) if (/^(Header|Content|Footer|Drawer layer)$/.test(c.name)) mirrorKids(c); return win; }
