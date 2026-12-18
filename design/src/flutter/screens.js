// Screens of the shared Flutter UI. Every builder returns a window frame; build.mjs places and names it.
const PAD = 24;
function scr(section, os, w, h, fn, title) { const s = shell("w", w, h, { os, section }); fn(s.content, s.cw, s.ch, s); return s.win; }

function fleet(os = "macOS", w = 1000, h = 700, mode = "running") {
  return scr("Fleet", os, w, h, (c, cw, ch, s) => {
    const m = cw - PAD * 2, pill = { running: ["Running", "ok"], paused: ["Paused", "warn"], setup: ["Needs setup", "warn"], error: ["Not responding", "err"] }[mode];
    text(c, "Fleet", PAD, 20, { size: 22, weight: 600 }); badge(c, pill[0], PAD + 70, 24, pill[1]); badge(c, "Daemon", PAD + 70 + tw(pill[0], 12) + 24, 24);
    const stop = button(c, mode === "running" ? "Pause" : "Resume", 0, 18, { icon: "runners" }); stop.x = cw - PAD - stop.width; if (!s.compact) { const b = button(c, "Stop", 0, 18); b.x = stop.x - b.width - 8; }
    let y = 64;
    if (mode === "error") { banner(c, "err", "Fleet not responding. The daemon socket did not answer within 5 seconds.", PAD, y, m, "Restart daemon"); y += 56; }
    else if (mode === "setup") { const e = card(c, "Empty", PAD, y, m, 220); text(e, "Connect a forge to get started", 0, 70, { size: 18, weight: 600, w: m, align: "CENTER" }); text(e, "Add a GitHub, GitLab or Gitea account, then choose where jobs run.", 0, 100, { size: 13, color: K.mut, w: m, align: "CENTER" }); const b = button(e, "Open setup", 0, 140, { primary: true }); b.x = (m - b.width) / 2; return; }
    else { banner(c, "warn", "A host is almost out of disk. New runners are held until space frees up.", PAD, y, m, "Dismiss"); y += 56; }
    const sw = (m - 36) / 4; [["Hosts online", "3", "of 3"], ["Runners", "12", "9 busy"], ["Queued jobs", mode === "paused" ? "17" : "4", "oldest 2m"], ["Jobs today", "186", "98% ok"]].forEach((a, i) => statCard(c, a[0], a[1], a[2], PAD + i * (sw + 12), y, sw));
    y += 100; text(c, "Hosts", PAD, y, { size: 15, weight: 600 }); y += 28;
    table(c, PAD, y, m, [{ h: "Host", w: 2 }, { h: "OS", w: 1.4 }, { h: "Runtime", w: 1.6 }, { h: "Runners", w: 2 }, { h: "Status", w: 1.4 }], [
      ["mac-studio-01", cellOS("macOS"), "Tart", cellBar(0.67, "acc"), cellStatus("Healthy", "ok")],
      ["build-lin-02", cellOS("Linux"), "KVM + Docker", cellBar(0.83, "acc"), cellStatus("Healthy", "ok")],
      ["win-runner-01", cellOS("Windows"), "Hyper-V", cellBar(0.95, "warn"), cellStatus("Disk low", "warn")]]);
    y += 40 + 3 * 44 + 24; if (y + 200 < ch) { text(c, "Queued work", PAD, y, { size: 15, weight: 600 }); y += 28;
      table(c, PAD, y, m, [{ h: "Job", w: 2.2 }, { h: "Repo", w: 1.6 }, { h: "Needs", w: 1.4 }, { h: "Waiting", w: 1 }], [["build", "acme/web", cellOS("macOS"), "12s"], ["test", "acme/api", cellOS("Linux"), "41s"], ["package", "acme/desktop", cellOS("Windows"), "2m"]]); }
  });
}
function hosts(os = "macOS") {
  return scr("Hosts", os, 1000, 720, (c, cw, ch) => {
    const m = cw - PAD * 2; pageHead(c, "Hosts", "Machines that run your CI jobs. Each host runs the kinhin agent for its own OS.", PAD, 20, cw - PAD, [["Add host", true, "plus"]]);
    const hs = [["mac-studio-01", "macOS", "Apple M2 Ultra · 24 cores · 128 GB", "Tart · Apple container · Docker", 0.67, "ok", "Online"], ["build-lin-02", "Linux", "AMD EPYC 7543 · 32 cores · 256 GB", "KVM · Firecracker · Docker", 0.83, "ok", "Online"], ["win-runner-01", "Windows", "Intel Xeon W · 16 cores · 64 GB", "Hyper-V · WSL 2 · Docker", 0.95, "warn", "Disk low"]];
    hs.forEach((h, i) => { const y = 84 + i * 124, k = card(c, "Host card", PAD, y, m, 112); osBadge(k, h[1], 16, 16); text(k, h[0], 16, 44, { size: 16, weight: 600 }); text(k, h[2], 16, 68, { size: 12, color: K.mut }); text(k, h[3], 16, 86, { size: 12, color: K.dim });
      badge(k, h[6], m - 16 - tw(h[6], 12) - 16, 16, h[5]); text(k, "Runners " + Math.round(h[4] * 12) + " of 12", m - 330, 50, { size: 12, color: K.mut }); bar(k, m - 330, 72, 200, h[4], h[4] > 0.9 ? "warn" : "acc"); button(k, "Open", m - 100, 62, { h: 30 }); });
    const p = card(c, "Pair", PAD, 84 + 3 * 124 + 4, m, 128); text(p, "Pair a new host", 16, 14, { size: 15, weight: 600 }); text(p, "Install the agent on the machine, then enter this code. It works on macOS, Linux and Windows.", 16, 38, { size: 13, color: K.mut, w: m - 32 });
    frame(p, "Code", 16, 68, 170, 44, { r: 8, fill: P(K.surf2) }); text(p.children[p.children.length - 1], "K7QM-4DXP", 0, 12, { size: 18, weight: 600, mono: true, w: 170, align: "CENTER" });
    ["macOS", "Linux", "Windows"].forEach((o, i) => osBadge(p, o, 206 + i * 96, 79));
  });
}
function runners(os = "macOS") {
  return scr("Runners", os, 1000, 720, (c, cw) => {
    const m = cw - PAD * 2; pageHead(c, "Runners", "Where jobs run, how many, and how they're routed. Providers depend on the host OS.", PAD, 20, cw - PAD, []);
    let y = 84; const k = card(c, "Split", PAD, y, m, 96); text(k, "Split between pools", 16, 14, { size: 15, weight: 600 }); const w3 = m - 32; rect(k, 16, 44, w3 * 0.5, 8, { fill: P(K.acc), r: 4 }); rect(k, 16 + w3 * 0.5 + 2, 44, w3 * 0.3, 8, { fill: P(K.ok), r: 4 }); rect(k, 16 + w3 * 0.8 + 4, 44, w3 * 0.2 - 4, 8, { fill: P(K.warn), r: 4 });
    [["macOS · Tart", K.acc], ["Linux · KVM", K.ok], ["Windows · Hyper-V", K.warn]].forEach((a, i) => { oval(k, 16 + i * 180, 66, 8, 8, { fill: P(a[1]) }); text(k, a[0], 30 + i * 180, 62, { size: 12, color: K.mut }); });
    y += 112;
    [["macOS (Tart)", "macOS", "ready", "Base image macos-tahoe-xcode:latest · 2 VMs max on Apple hardware", "ok", true], ["Linux (KVM)", "Linux", "ready", "Base image kinhin-linux:latest · cap 8 · Firecracker microVMs", "ok", true], ["Windows (Hyper-V)", "Windows", "needs attention", "Hyper-V role not enabled on win-runner-01. Enable it to run jobs.", "warn", false], ["Docker", "Linux", "ready", "Available on every OS · cap 4 · image kinhin-ci:latest", "ok", true]].forEach((r, i) => {
      const q = card(c, "Pool", PAD, y + i * 96, m, 84); statusDot(q, 16, 20, r[4]); text(q, r[0], 34, 14, { size: 15, weight: 600 }); osBadge(q, r[1], 34 + tw(r[0], 15) + 12, 13); text(q, r[3], 34, 42, { size: 12, color: r[4] === "warn" ? K.warn : K.mut, w: m - 200 });
      badge(q, r[2], m - 130 - tw(r[2], 12), 14, r[4]); toggle(q, m - 56, 15, r[5]); button(q, "Edit", m - 78, 44, { h: 28 }); });
    const f = frame(c, "Unapplied", PAD, y + 4 * 96 + 8, m, 44, { r: 10, fill: P(K.warn, 0.12), stroke: P(K.warn, 0.35) }); text(f, "2 unapplied changes. Apply restarts the fleet if needed.", 14, 14, { size: 13, color: K.tx }); button(f, "Revert", m - 170, 6); button(f, "Apply", m - 82, 6, { primary: true });
  });
}
function tasks(os = "macOS") {
  return scr("Tasks", os, 1000, 700, (c, cw, ch) => {
    const m = cw - PAD * 2; pageHead(c, "Tasks", "Run a command or script on a clean runner, on any OS.", PAD, 20, cw - PAD, [["New task", true, "plus"]]);
    const lw = 320, l = card(c, "List", PAD, 84, lw, ch - 108);
    [["Build iOS release", "macOS", "ok", "2m ago"], ["Package installer", "Windows", "ok", "12m ago"], ["Smoke test", "Linux", "err", "1h ago"], ["Nightly benchmark", "Linux", "ok", "6h ago"], ["Sign and notarize", "macOS", "warn", "Running"]].forEach((r, i) => { const y = 8 + i * 64; if (i === 0) frame(l, "sel", 8, y, lw - 16, 56, { r: 8, fill: P(K.acc, 0.12) }); statusDot(l, 20, y + 14, r[2]); text(l, r[0], 36, y + 8, { size: 13, weight: 500 }); osBadge(l, r[1], 36, y + 30); text(l, r[3], lw - 90, y + 9, { size: 12, color: K.dim, w: 72, align: "RIGHT" }); });
    const dx = PAD + lw + 16, dw = m - lw - 16, d = card(c, "Detail", dx, 84, dw, ch - 108);
    text(d, "Build iOS release", 20, 18, { size: 17, weight: 600 }); osBadge(d, "macOS", 20, 48); badge(d, "Succeeded", 100, 48, "ok"); button(d, "Run again", dw - 120, 16, { primary: true, icon: "runners" });
    hline(d, 0, 88, dw); text(d, "Command", 20, 104, { size: 12, weight: 500, color: K.mut }); frame(d, "cmd", 20, 124, dw - 40, 40, { r: 8, fill: P(K.surf2) }); text(d.children[d.children.length - 1], "fastlane ios release", 12, 11, { size: 13, mono: true });
    text(d, "Environment", 20, 184, { size: 12, weight: 500, color: K.mut }); [["APP_ENV", "production", false], ["API_TOKEN", "••••••••••", true]].forEach((e, i) => { const y = 206 + i * 40; frame(d, "env", 20, y, dw - 40, 32, { r: 8, stroke: LINE() }); text(d, e[0], 32, y + 8, { size: 13, mono: true }); text(d, e[1], 200, y + 8, { size: 13, color: e[2] ? K.dim : K.tx }); if (e[2]) badge(d, "Secret", dw - 100, y + 5, "acc"); });
    text(d, "Last run", 20, 304, { size: 12, weight: 500, color: K.mut }); const log = frame(d, "log", 20, 324, dw - 40, ch - 108 - 344, { r: 8, fill: P(K.surf2) }); ["$ fastlane ios release", "[10:02:11] Resolving packages", "[10:02:48] Building for iOS 19", "[10:04:30] Uploading to TestFlight", "[10:04:52] Done in 2m 41s"].forEach((t, i) => text(log, t, 12, 10 + i * 20, { size: 12, mono: true, color: i === 4 ? K.ok : K.mut }));
  });
}
function newTask(os = "macOS") {
  return scr("Tasks", os, 1000, 700, (c, cw, ch) => {
    const s = sheet(c, cw, ch, "New task", 560, 560); const w = 520;
    field(s, "Name", "Build iOS release", 20, 58, w); field(s, "Runs on", "macOS (Tart)", 20, 124, 250, { select: true }); field(s, "Image", "macos-tahoe-xcode", 290, 124, 250, { select: true });
    field(s, "Command", "fastlane ios release", 20, 190, w, { mono: true });
    text(s, "Environment variables", 20, 256, { size: 12, weight: 500, color: K.mut }); field(s, "", "APP_ENV", 20, 276, 150, { mono: true }); field(s, "", "production", 180, 276, 200); button(s, "Add", 390, 278, { icon: "plus" });
    text(s, "Secrets", 20, 326, { size: 12, weight: 500, color: K.mut }); field(s, "", "API_TOKEN", 20, 346, 150, { mono: true }); field(s, "", "Paste value", 180, 346, 250, { ph: true }); icon(s, "eye", 440, 352, K.mut); check(s, 20, 404, true); text(s, "Also pass secrets as environment variables", 46, 405, { size: 13 });
    hline(s, 0, 490, 560); button(s, "Cancel", 560 - 20 - 74 - 8 - 96, 506); button(s, "Create task", 560 - 20 - 96, 506, { primary: true, w: 96 });
  });
}
function simpleList(section, sub, rows, os = "macOS", cta) {
  return scr(section, os, 1000, 700, (c, cw) => { const m = cw - PAD * 2; pageHead(c, section, sub, PAD, 20, cw - PAD, cta ? [cta] : []);
    rows.forEach((r, i) => { const k = card(c, "Row", PAD, 84 + i * 84, m, 72); statusDot(k, 16, 32, r[3]); text(k, r[0], 34, 16, { size: 15, weight: 600 }); text(k, r[1], 34, 40, { size: 12, color: K.mut, w: m - 260 }); if (r[2]) osBadge(k, r[2], m - 250, 25); badge(k, r[4], m - 16 - tw(r[4], 12) - 16 , 25, r[3] === "off" ? "neutral" : r[3]); }); });
}
const isolation = (os) => simpleList("Isolation", "How jobs are kept apart from each other and from the host.", [["Per-job VM", "Every job runs in a fresh VM. Nothing survives the job.", "macOS", "ok", "On"], ["Per-job microVM", "Firecracker microVM per job with a read-only base image.", "Linux", "ok", "On"], ["Hyper-V checkpoint", "Reset the VM to a clean checkpoint after each job.", "Windows", "ok", "On"], ["Sandbox user", "Run host jobs as a separate low-privilege user.", null, "warn", "Not set up"]], os);
const toolchains = (os) => simpleList("Toolchains", "Tools baked into runner images, per OS.", [["Xcode 17.2", "iOS, macOS and visionOS SDKs · simulators", "macOS", "ok", "Ready"], ["Visual Studio Build Tools 2025", "MSVC, .NET 10, Windows SDK", "Windows", "ok", "Ready"], ["Node, Go, Rust, Python", "Pinned versions, cached between jobs", "Linux", "ok", "Ready"], ["Android SDK 36", "Emulator image not built yet", "Linux", "warn", "Build image"]], os, ["Add toolchain", true, "plus"]);
const accounts = (os) => simpleList("Accounts", "Forge accounts kinhin watches for queued jobs.", [["GitHub · acme", "Scale set · 3 repositories · token in the OS credential store", null, "ok", "Connected"], ["GitLab · acme-group", "Group runner · polling every 15 s", null, "ok", "Connected"], ["Gitea · homelab", "Token expired 2 days ago", null, "err", "Sign in again"], ["Bitbucket", "Not connected", null, "off", "Connect"]], os, ["Add account", true, "plus"]);
function capacity(os = "macOS") {
  return scr("Capacity", os, 1000, 700, (c, cw) => { const m = cw - PAD * 2; pageHead(c, "Capacity", "What each host has, what runners use, and what stays free for the host.", PAD, 20, cw - PAD, []);
    [["mac-studio-01", "macOS", 0.62, 0.58, 0.41], ["build-lin-02", "Linux", 0.78, 0.7, 0.55], ["win-runner-01", "Windows", 0.7, 0.66, 0.93]].forEach((h, i) => { const k = card(c, "Host", PAD, 84 + i * 160, m, 148); text(k, h[0], 16, 14, { size: 15, weight: 600 }); osBadge(k, h[1], 16 + tw(h[0], 15) + 12, 13);
      [["CPU", h[2]], ["Memory", h[3]], ["Disk", h[4]]].forEach((r, j) => { const y = 52 + j * 30; text(k, r[0], 16, y, { size: 13, color: K.mut }); bar(k, 100, y + 5, m - 220, r[1], r[1] > 0.9 ? "err" : r[1] > 0.75 ? "warn" : "acc", 8); text(k, Math.round(r[1] * 100) + "%", m - 90, y, { size: 13, weight: 500, w: 74, align: "RIGHT" }); }); }); });
}
function logs(os = "macOS") {
  return scr("Logs", os, 1000, 700, (c, cw, ch) => { const m = cw - PAD * 2; pageHead(c, "Logs", null, PAD, 20, cw - PAD, [["Copy", false, "refresh"]]);
    segmented(c, ["All", "Info", "Warn", "Error"], 0, PAD, 62); field(c, "", "Search logs", PAD + 360, 62, 280, { ph: true }); const k = frame(c, "Log", PAD, 108, m, ch - 132, { r: 12, fill: P(K.surf2), stroke: LINE() });
    [["10:41:02", "info", "fleet: reconcile, demand 4, running 9"], ["10:41:03", "info", "win-runner-01: spawned runner win-r7 (Hyper-V)"], ["10:41:08", "warn", "win-runner-01: disk 93% used, holding new runners"], ["10:41:15", "info", "build-lin-02: job test (acme/api) started"], ["10:41:40", "error", "gitea homelab: token expired, 401 from /api/v1"], ["10:42:01", "info", "mac-studio-01: vm-a3 done, deleted"]].forEach((l, i) => { const y = 14 + i * 26; text(k, l[0], 14, y, { size: 12, mono: true, color: K.dim }); text(k, l[1].toUpperCase(), 100, y, { size: 12, mono: true, color: l[1] === "error" ? K.err : l[1] === "warn" ? K.warn : K.mut }); text(k, l[2], 170, y, { size: 12, mono: true, w: m - 190 }); }); });
}
function diagnostics(os = "macOS") {
  return scr("Diagnostics", os, 1000, 700, (c, cw) => { const m = cw - PAD * 2; pageHead(c, "Diagnostics", "Setup checks and what the healing agent fixed on its own.", PAD, 20, cw - PAD, [["Run checks", true, "refresh"]]);
    [["Agent connected on all hosts", "ok"], ["Forge tokens valid", "err"], ["Hyper-V role enabled on win-runner-01", "warn"], ["Base images up to date", "ok"], ["Clock in sync (within 2 s)", "ok"]].forEach((r, i) => { const k = card(c, "Check", PAD, 84 + i * 60, m, 50); statusDot(k, 16, 21, r[1]); text(k, r[0], 34, 17, { size: 14, weight: 500 }); if (r[1] !== "ok") button(k, r[1] === "err" ? "Sign in" : "Fix", m - 90, 9, { h: 32 }); });
    text(c, "Healing agent", PAD, 400, { size: 15, weight: 600 }); const h = card(c, "Healing", PAD, 428, m, 150); [["10:12", "Restarted a stuck runner on build-lin-02"], ["09:40", "Pruned 14 GB of old images on mac-studio-01"], ["08:03", "Retried a failed registration on win-runner-01"]].forEach((l, i) => { text(h, l[0], 16, 16 + i * 44, { size: 12, mono: true, color: K.dim }); text(h, l[1], 80, 16 + i * 44, { size: 13 }); }); });
}
function settings(os = "macOS") {
  return scr("Settings", os, 1000, 760, (c, cw) => { const m = cw - PAD * 2; pageHead(c, "Settings", null, PAD, 20, cw - PAD, []);
    const g = (title, y, rows) => { text(c, title, PAD, y, { size: 15, weight: 600 }); const k = card(c, title, PAD, y + 28, m, rows.length * 52); rows.forEach((r, i) => { if (i) hline(k, 0, i * 52, m); text(k, r[0], 16, i * 52 + 16, { size: 13, weight: 500 }); if (r[1] === true || r[1] === false) toggle(k, m - 52, i * 52 + 16, r[1]); else text(k, r[1], m - 316, i * 52 + 16, { size: 13, color: K.mut, w: 300, align: "RIGHT" }); }); return y + 28 + rows.length * 52 + 24; };
    let y = 70; y = g("General", y, [["Appearance", "Follow system"], ["Launch at login", true], ["Language", "English"]]); y = g("Daemon", y, [["Run as a background service", true], ["Remote access", "Off"], ["Fleet capacity limit", "Auto"]]); g("Updates and telemetry", y, [["Check for updates", true], ["Share anonymous usage", false], ["Send metrics to OpenTelemetry", "https://otel.example.com"]]); });
}
function wizard(os = "macOS") {
  return scr("Fleet", os, 1000, 700, (c, cw, ch) => { const s = sheet(c, cw, ch, "Set up kinhin", 620, 560);
    text(s, "Step 2 of 4", 20, 46, { size: 12, color: K.dim }); [0, 1, 2, 3].forEach((i) => rect(s, 20 + i * 148, 70, 140, 4, { fill: P(i < 2 ? K.acc : K.line, i < 2 ? 1 : 0.12), r: 2 }));
    text(s, "Where should jobs run?", 20, 94, { size: 20, weight: 600 }); text(s, "kinhin found these options on this machine. You can add more hosts later.", 20, 126, { size: 13, color: K.mut, w: 580 });
    [["Tart virtual machines", "Apple Silicon macOS and Linux VMs. Best isolation.", true], ["Docker containers", "Linux containers. Fast, lighter isolation.", true], ["Run directly on this machine", "No isolation. Only for repos you trust.", false]].forEach((r, i) => { const y = 164 + i * 92, k = frame(s, "Option", 20, y, 580, 80, { r: 12, fill: r[2] ? P(K.acc, 0.08) : P(K.surf), stroke: r[2] ? P(K.acc) : LINE() }); check(k, 18, 31, r[2]); text(k, r[0], 50, 16, { size: 15, weight: 600 }); text(k, r[1], 50, 42, { size: 13, color: K.mut }); });
    hline(s, 0, 490, 620); button(s, "Back", 20, 506); button(s, "Continue", 620 - 20 - 96, 506, { primary: true, w: 96 }); });
}
function tray(os) { // menu bar popover (macOS), tray flyout (Windows), indicator menu (Linux)
  const w = 320, f = figma.createFrame(); f.name = "tray"; f.resize(w, 340); f.fills = [P(K.surf)]; f.cornerRadius = os === "Windows" ? 8 : 12; f.strokes = [LINE()]; f.strokeWeight = 1; f.clipsContent = true; figma.currentPage.appendChild(f);
  oval(f, 16, 16, 16, 16, { stroke: P(K.accT), sw: 2.4 }); text(f, "kinhin", 40, 14, { size: 14, weight: 600 }); badge(f, "Running", w - 90, 14, "ok");
  [["Hosts online", "3 of 3"], ["Runners busy", "9 of 12"], ["Queued", "4"]].forEach((r, i) => { text(f, r[0], 16, 56 + i * 28, { size: 13, color: K.mut }); text(f, r[1], 0, 56 + i * 28, { size: 13, weight: 500, w: w - 16, align: "RIGHT" }); });
  hline(f, 0, 148, w); [["Open kinhin", true], ["Pause fleet"], ["Add host"], ["Settings"]].forEach((r, i) => { const y = 158 + i * 36; if (r[1]) frame(f, "hover", 8, y, w - 16, 32, { r: 6, fill: P(K.acc, 0.12) }); text(f, r[0], 20, y + 8, { size: 13, color: r[1] ? K.accT : K.tx, weight: r[1] ? 500 : 400 }); text(f, i === 0 ? (os === "macOS" ? "Cmd O" : "Ctrl O") : "", 0, y + 8, { size: 12, color: K.dim, w: w - 20, align: "RIGHT" }); });
  hline(f, 0, 306, w); text(f, "Quit kinhin", 20, 314, { size: 13, color: K.mut }); return f;
}
function sheetStates() { // empty, loading and error states of one list, plus long text
  const f = figma.createFrame(); f.name = "states"; f.resize(1000, 520); f.fills = [P(K.bg)]; figma.currentPage.appendChild(f);
  const t = (title, body, kind, i) => { const k = card(f, "State/" + kind, 24 + (i % 3) * 320, 24 + Math.floor(i / 3) * 240, 304, 220);
    if (kind === "loading") { [0, 1, 2].forEach((j) => rect(k, 20, 24 + j * 44, 264 - j * 40, 28, { fill: P(K.line, 0.08), r: 6, name: "skeleton" })); text(k, "Loading hosts…", 20, 170, { size: 13, color: K.mut }); return; }
    if (kind === "error") { icon(k, "alert", 142, 40, K.err); text(k, title, 20, 76, { size: 15, weight: 600, w: 264, align: "CENTER" }); text(k, body, 20, 102, { size: 13, color: K.mut, w: 264, align: "CENTER" }); button(k, "Try again", 106, 160, { primary: true }); return; }
    icon(k, kind === "empty" ? "hosts" : "tasks", 142, 40, K.dim); text(k, title, 20, 76, { size: 15, weight: 600, w: 264, align: "CENTER" }); text(k, body, 20, 102, { size: 13, color: K.mut, w: 264, align: "CENTER" }); button(k, kind === "empty" ? "Add host" : "New task", kind === "empty" ? 106 : 100, kind === "empty" ? 160 : 176, { primary: true, icon: "plus" }); };
  t("Add your first host", "Pair a Mac, Linux or Windows machine to start running jobs.", "empty", 0); t("", "", "loading", 1); t("Couldn't reach the daemon", "Check that it's running, then try again.", "error", 2);
  t("Keine Aufgaben", "Erstellen Sie eine Aufgabe, um einen Befehl auf einem sauberen Runner auszuführen.", "empty-de", 3);
  const d = card(f, "State/disabled", 24 + 320, 264, 304, 220); text(d, "Disabled and busy", 20, 20, { size: 15, weight: 600 }); const b1 = button(d, "Apply", 20, 60, { primary: true }); b1.opacity = 0.4; const b2 = button(d, "Rebuilding image", 20, 104, {}); text(d, "Rebuilding takes 20 to 40 minutes.", 20, 148, { size: 12, color: K.mut }); bar(d, 20, 176, 264, 0.45, "acc");
  const v = card(f, "State/validation", 24 + 640, 264, 304, 220); field(v, "Keep idle", "5", 20, 24, 160, { err: "Exceeds most at once (3)." }); text(v, "Cap is set by the host.", 20, 120, { size: 12, color: K.mut });
  return f;
}
