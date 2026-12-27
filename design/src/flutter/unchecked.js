// What the app says when a daemon cannot tell (or do) everything: "Not checked" for the sandbox, accounts that strict refuses, and
// tasks that it runs but cannot save. One builder per page for every width, from the helpers of narrow.js; the words are the app's.
const NOT_CHECKED = "Not checked", FOLLOWS = "Fleet (strict)", TRUST = "shared or none means you trust everything that account runs.";
const refusal = (host) => `Strict starts no runner for this account, so its jobs wait. ${host} is on this machine or a private network, which a strict runner cannot reach, so it could never register.`;
const page = (w, o, fn) => (w === 350 ? fn() : at(w, 0, fn, o));
function disable(b) { b.name = "Button disabled"; b.fills = [P(K.line, 0.04)]; b.children[0].fills = [P(K.mut)]; return b; }
// A row as AppRow lays it out: badge, picker or switch always beside the text; value and button only from 400 on.
function sRow(k, y, title, o = {}) {
  const x = o.x ?? NP, w = o.w || IW, beside = w - 20 >= 400, r = frame(k, "Row", x, y, w, 2000, { r: 8, fill: P(K.surf2) }), subs = [].concat(o.sub || []);
  let end; if (o.badge) end = badge(r, ...[o.badge[0], 0, 0, o.badge[1]]); else if (o.pick) end = field(r, "", o.pick, 0, 0, 150, { select: true, ph: true }); else if (o.toggle !== undefined) { end = nToggle(r, 0, 0, o.toggle); if (o.off) { end.name += " disabled"; end.opacity = 0.6; } } else if (o.btn && beside) end = button(r, o.btn, 0, 0, { h: 28, danger: o.danger });
  const tx = o.dot ? 28 : 10, room = w - tx - 10 - (end ? end.width + 10 : o.value && beside ? w * 0.4 : 0); if (o.dot) statusDot(r, 10, 15, o.dot);
  let by = para(r, title, tx, 10, room, { size: 13, weight: 500, color: K.tx }); for (const s of subs) by = para(r, s, tx, by + 3, room);
  if (o.value && beside) text(r, o.value, w * 0.6, 10, { size: 13, color: K.mut, w: w * 0.4 - 10, align: "RIGHT" }); else if (o.value) by = para(r, o.value, tx, by + 3, room, { size: 13 });
  if (o.btn && !beside) { button(r, o.btn, tx, by + 6, { h: 28, danger: o.danger }); by += 34; }
  const h = Math.max(by + 10, end ? end.height + 16 : 0); if (end) { end.x = w - 10 - end.width; end.y = subs.length ? 8 : (h - end.height) / 2; if (!subs.length) r.children.find((c) => c.type === "TEXT").y = (h - 16) / 2; }
  r.resize(w, h); return y + h + 8;
}
function sBanner(b, y, kind, msg, action, o = {}) {
  const col = { warn: K.warn, err: K.err, acc: K.accT }[kind], x = o.x ?? NP, w = o.w || FW, side = w >= 440, f = frame(b, "Banner/" + kind, x, y, w, 1000, { r: 10, fill: P(col, 0.12), stroke: P(col, 0.35) }), a = action && frame(f, "Actions", 0, 0, 1000, 28, {});
  // The first of several is the one to choose.
  if (a) { let ax = 0; for (const [i, s] of [].concat(action).entries()) ax += button(a, s, ax, 0, { h: 28, primary: i === 0 && Array.isArray(action) }).width + 8; a.resize(ax - 8, 28); }
  let h = para(f, msg, 42, 12, w - 54 - (a && side ? a.width + 10 : 0), { size: 13, color: K.tx }) + 12; if (a && side) { h = Math.max(h, 48); a.x = w - 12 - a.width; a.y = (h - 28) / 2; f.children[0].y = (h - f.children[0].height) / 2; } else if (a) { a.x = 42; a.y = h - 4; h += 36; }
  icon(f, kind === "acc" ? "info" : "alert", 12, side ? (h - 20) / 2 : 11, col); f.resize(w, h); return y + h + 8;
}
const notes = (k, y, ...l) => { for (const s of l) y = nNote(k, y, ...[].concat(s)); return y; };
const subtitle = (b, y, s) => para(b, s, NP, y, FW, { size: 13 }) + 12;

// ---- Isolation ----
const LEVELS = [["Virtual machine", ["Default", "ok"], ["A fresh Tart VM or Apple container. The default, isolation: strict.", "✓ Own kernel, disk and processes", "✓ One runner per VM by default", "✓ Tart VMs boot behind Softnet", "– Apple containers can reach your LAN", "– Only two macOS VMs run at once"]],
  ["Sandboxed", ["Tasks", "acc"], ["A task runs on this Mac in a sandbox with its own home and temp folders.", "✓ Writes are limited to listed folders", "✓ Cannot read your home folder or other volumes", "✓ No network unless hosts are listed", "– Shares the Mac's kernel: not a VM boundary", "– No iOS Simulator or login-Keychain signing"]],
  ["None", ["Unisolated", "err"], ["Runs as your user with full access.", "✓ Xcode, simulators and Keychain work as for you", "– Anything it runs can read your files"]]];
function levelsBody(k, by) {
  if (IW < 640) { for (const [n, b, l] of LEVELS) { const y0 = by; by = sRow(k, by, n, { badge: b }) - 8; const r = k.children[k.children.length - 1]; r.children.forEach((c) => { if (c.type === "TEXT") c.y = 10; else c.y = 8; }); let ty = 34; for (const s of l) ty = para(r, s, 10, ty, IW - 20) + 6; r.resize(IW, ty + 4); by = y0 + ty + 12; } return by - 8; }
  const w = (IW - 24) / 3, fs = LEVELS.map(([n, b, l], i) => { const f = frame(k, "Level", NP + i * (w + 12), by, w, 900, { r: 10, fill: i ? P(K.surf) : P(K.acc, 0.08), stroke: i ? LINE() : P(K.acc) }); text(f, n, 12, 12, { size: 13, weight: 500 }); const g = badge(f, b[0], 0, 9, b[1]); g.x = w - 12 - g.width; let ty = 38; for (const s of l) ty = para(f, s, 12, ty, w - 24) + 6; return [f, ty + 6]; });
  const h = Math.max(...fs.map((f) => f[1])); fs.forEach((f) => f[0].resize(w, h)); return by + h;
}
function isoAccounts(k, by, list) { for (const [n, f, host] of list) { by = sRow(k, by, n, { sub: f, pick: FOLLOWS }); if (host) by = nNote(k, by, refusal(host), "warn"); } return nNote(k, by, TRUST) - 8; }
function isolationState(w, state) { // state: "unchecked", or "refused" (an account that strict cannot serve)
  const un = state === "unchecked"; return page(w, {}, () => narrow("Isolation", {}, (b, y) => {
    y = subtitle(b, y, "How jobs and tasks are kept apart from your Mac and from each other.");
    y = (un ? y : sBanner(b, y, "acc", "Tested live against hostile jobs. Tasks sandboxed as your own user are off, so a sandboxed task runs as a separate user and reads only what every user of this Mac can.", "Details")) + 4;
    y = nCard(b, y, "Isolation level", "What a job or task can see and touch. Set in config.yaml.", levelsBody);
    y = nCard(b, y, "CI jobs", null, (k, by) => { by = sRow(k, by, "Fleet-wide isolation:", { badge: ["not set (strict)", "ok"] }); by = sRow(k, by, "Project acme/web", { badge: ["shared", "neutral"] }); by = sRow(k, by, "runner_sandbox", { sub: "Sandboxes each runner of a Linux guest that isn’t strict. They share the guest’s kernel.", badge: ["Off", "neutral"] });
      by = sRow(k, by, "gVisor (runsc) for strict containers", { sub: "Runs each strict container job under gVisor, a user-space kernel. Slower, with a smaller kernel attack surface.", toggle: false, off: true });
      return notes(k, by, [un ? "Not checked: the daemon does not say whether there is a runsc runtime. docker.runtime_sandbox: gvisor in config.yaml turns this on." : "Unavailable: no runsc runtime was found on this Mac. Install gVisor to turn this on.", "warn"], "Unset means strict: each runner serves one job, whatever its origin. For an account with many repositories, only its own or the top-level isolation: can loosen it.", "Gitea or Forgejo runners on older servers can take a second job before they are deleted.") - 8; });
    y = nCard(b, y, "Accounts", "An account can choose its own level for its runners. Unset follows the fleet.", (k, by) => isoAccounts(k, by, [["github", "GitHub"], ["gitea", "Gitea", un ? null : "10.0.0.8"]]));
    y = nCard(b, y, "Runners per strict VM", "runners_per_vm in config.yaml. Off by default.", (k, by) => { const g = badge(k, "Off", 0, 12, "neutral"); g.x = CW - NP - g.width; by = nSteps(k, by, [["Runners per VM", 1]]); return nNote(k, by, "1 to 8. At 1, every job has a VM to itself. Above 1, runners share one Tart VM as separate guest users. There is no VM boundary between those jobs.") - 8; });
    if (!un) y = nCard(b, y, "Sandbox profile", "A task picks one with profile:, and adds hosts with network: and paths with allow_read:.", (k, by) => { segmented(k, ["generic", "node", "xcode"], 0, NP, by, { iw: 72 }); by += 42; for (const [t, v] of [["Can write", "<run>/work · <run>/home · <run>/tmp"], ["Cannot read", "/Users · /Volumes · /private/tmp · /private/var/tmp · /private/var/folders · Other tasks' folders"]]) { by = nLabel(k, by, t) - 2; by = para(k, v, NP, by, IW, { color: K.tx }) + 8; }
      by = nNote(k, by, "The run’s own folder, its tools and what allow_read: names can still be read."); by = nLabel(k, by, "Network allow-list") - 2; return notes(k, by, "No network.", ["The iOS Simulator and code signing with the login Keychain are not available.", "warn"]) - 8; });
    y = nCard(b, y, "Shared toolchain cache", "Only for projects that turn share_cache on. Strict instances don’t mount it; shared ones get a private copy, seeded read-only.");
    if (un) y = nCard(b, y, "Sandbox", null, (k, by) => { for (const s of ["Sandbox engine", "Sandbox as your own user", "Sandbox users"]) by = sRow(k, by, s, { badge: [NOT_CHECKED, "warn"] }); return nNote(k, by, "The daemon can't say whether sandboxed tasks can run here, so nothing in this list counts as ready.", "warn") - 8; });
    else {
      y = nCard(b, y, "Sandbox engine", "kinhin uses Anthropic's open-source sandbox-runtime (srt), a beta, to build the sandbox.", (k, by) => { by = sRow(k, by, "srt", { value: "0.0.83 ✓" }); by = sRow(k, by, "Node.js", { sub: "Needs 22.12 or newer", value: "22.14 ✓" }); by = sRow(k, by, "ripgrep", { value: "14.1 ✓" }); return nNote(k, by, "Sandboxes use Apple's Seatbelt, which Apple has deprecated but still ships.") - 8; });
      y = nCard(b, y, "Sandbox as your own user", null, (k, by) => { by = sRow(k, by, "Allow tasks sandboxed as you", { sub: "isolation: shared with runtime: sandboxed", toggle: false }); return nNote(k, by, "Off until an administrator turns it on, because such a task can read the variables of your other programs. Changing it asks for an administrator’s name and password. While it is off these tasks are refused, and isolation: strict runs them as a sandbox user.") - 8; });
      y = nCard(b, y, "Sandbox users", "Tasks with isolation: strict and runtime: sandboxed run as one of these macOS users, not as you, so they can't read your processes.", (k, by) => { by = sRow(k, by, "Status", { badge: ["Installed", "ok"] }); by = sRow(k, by, "_kinhinsb1", { sub: "uid 450", badge: ["Idle", "neutral"] }); by = sRow(k, by, "_kinhinsb2", { sub: "uid 451", badge: ["Busy", "acc"] }); by = sRow(k, by, "Ephemeral per-task users", { sub: "Doctor has not checked this yet. Run kinhin doctor to see it.", badge: [NOT_CHECKED, "neutral"] }); return removal(k, by, "The app does not install or remove them. To remove them and their home directories, run this in Terminal:") - 8; });
    }
    return nCard(b, y, "Host (this Mac)", "Tasks and routes that run directly on your Mac.", (k, by) => nNote(k, by, "Nothing is configured to run unisolated on this Mac.") - 8);
  }));
}

// ---- Accounts and the wizard ----
function forgeChips(b, y, on) {
  y = para(b, "Where does your code live?", NP, y, FW, { size: 13, weight: 600, color: K.tx }) + 4; y = para(b, "Select every forge kinhin should serve; each gets its own card below.", NP, y, FW) + 10;
  let x = NP; for (const n of ["GitHub", "GitLab", "Gitea", "Forgejo", "Buildkite", "Azure DevOps", "Bitbucket"]) { const c = chip(b, n, 0, 0, on.includes(n)); if (x > NP && x + c.width > NP + FW) { x = NP; y += 42; } c.x = x; c.y = y; x += c.width + 8; } return y + 46;
}
function levelRow(k, by, title, host, o) { by = sRow(k, by, title, { pick: FOLLOWS, ...o }); const x = o?.x ?? NP, w = o?.w || IW; by = para(k, refusal(host), x, by, w, { color: K.warn }) + 8; return para(k, TRUST, x, by, w) + 8; }
function forgeCard(b, y, name, server, scope, needs, host) {
  return nCard(b, y, name, null, (k, by) => {
    const wide = IW >= 480; if (wide) { const r = button(k, "Remove", 0, 12, { h: 28 }); r.x = CW - NP - r.width; }
    by = nNote(k, by, "Token stored in your Keychain ✓ — paste a new one only to replace it.");
    if (wide) { const go = button(k, "Replace", 0, by + 21, { primary: true }); go.x = CW - NP - go.width; const f = (go.x - NP - 24) / 2; field(k, "Server address", server, NP, by, f, { ph: !host }); field(k, "Access token", "••••••••••••", NP + f + 12, by, f); icon(k, "eye", NP + f * 2 - 18, by + 27); by += 64; }
    else { by = nField(k, by, "Server address", server, { ph: !host }); field(k, "Access token", "••••••••••••", NP, by, IW); icon(k, "eye", NP + IW - 30, by + 27); by += 64; }
    by = nField(k, by, "Repository or org", scope, { select: true, w: wide ? 340 : IW }); if (!wide) by = flow(k, NP, by, IW, [["Replace", { primary: true }], ["Remove"]]) + 10;
    by = nNote(k, by, host ? "Use a path for one repository (or project), or a group/org name to serve everything under it. The token is kept in your Keychain, never in a file." : "Use owner/name for one repo, or just an org name to serve every repo in it. The token is kept in your Keychain, never in a file. GitHub is hosted at github.com by default. Add an enterprise host only for GHES (https://github.example.com) or GHEC data residency (https://acme.ghe.com).");
    if (host) by = levelRow(k, by, "Isolation level", host);
    const p = frame(k, "Perms", NP, by, IW, 900, { r: 8, fill: P(K.surf2) }), t = text(p, "Token permissions needed", 10, 10, { size: 12, weight: 500 }); icon(p, needs ? "down" : "chev", 16 + Math.ceil(t.width), 7).rescale(0.8); let ty = 32;
    if (needs) { ty = para(p, "Access token", 10, ty + 2, IW - 20, { weight: 500, color: K.tx }) + 2; ty = para(p, "• Scope: write:repository (register and remove runners, read queued jobs, list repositories)", 10, ty, IW - 20) + 8; button(p, "Create token…", 10, ty, { h: 28 }); ty = para(p, "The token's user must own the repository (or be an administrator); scopes alone aren't enough.", 10, ty + 36, IW - 20) + 10; }
    p.resize(IW, ty); return by + ty;
  });
}
const giteaCard = (b, y, scope) => forgeCard(b, y, "Gitea", "http://10.0.0.8:3000", scope, true, "10.0.0.8");
function accountsRefused(w) {
  return page(w, {}, () => narrow("Accounts", {}, (b, y) => {
    y = subtitle(b, y, "Where kinhin picks up jobs. Tokens live in your Keychain, never in a file."); y = forgeChips(b, y, ["GitHub", "Gitea"]);
    y = forgeCard(b, y, "GitHub", w === 350 ? "https://github.example.com…" : "e.g. https://github.example.com…", "acme", false); y = giteaCard(b, y, "acme/api");
    return nCard(b, y, "More accounts…", "Serve additional accounts (another org, a second server, a GitLab group) with their own tokens.", (k, by) => {
      const r = frame(k, "Row", NP, by, IW, 2000, { r: 8, fill: P(K.surf2) }), wide = IW >= 500, rm = button(r, "Remove", 0, 8, { h: 28 }), t = text(r, "GitLab · acme @ 10.0.0.9", 10, 13, { size: 13, weight: 500 }); rm.x = IW - 10 - rm.width; let ry = 44; if (wide) badge(r, "lab", 18 + Math.ceil(t.width), 10); else { badge(r, "lab", 10, 34); ry = 62; }
      ry = para(r, "Token stored in your Keychain ✓ — paste a new one only to replace it.", 10, ry, IW - 20) + 6; const fw = wide ? 420 : IW - 20; field(r, "", "••••••••••••", 10, ry, fw); icon(r, "eye", fw - 20, ry + 7); if (wide) { button(r, "Replace", 18 + fw, ry + 1, { primary: true }); ry += 42; } else { button(r, "Replace", 10, ry + 42, { primary: true }); ry += 84; }
      ry = levelRow(r, ry, "Isolation level", "10.0.0.9", { x: 10, w: IW - 20 }); r.resize(IW, ry + 2); by += ry + 18;
      by = para(k, "Add an account", NP, by, IW, { size: 13, weight: 600, color: K.tx }) + 8;
      const fs = [["Forge", "GitHub", { select: true }], ["Name", "name, e.g. work", { ph: true }], ["Repository or org", "owner/name, or an org name", { ph: true }], ["Server address", w === 350 ? "https://github.example.com…" : "https://github.exam…", { ph: true }]], n = IW >= 600 ? 3 : 1, f = (IW - 12 * (n - 1)) / n;
      fs.forEach(([l, v, o], i) => field(k, l, v, NP + (i % n) * (f + 12), by + Math.floor(i / n) * 64, f, o)); by += Math.ceil(fs.length / n) * 64; const p = frame(k, "Perms", NP, by, IW, 34, { r: 8, fill: P(K.surf2) }), pt = text(p, "Token permissions needed", 10, 10, { size: 12, weight: 500 }); icon(p, "chev", 14 + Math.ceil(pt.width), 7);
      disable(button(k, "Add account", NP, by + 46)); return by + 78;
    });
  }));
}
function setupRefused(w, step) {
  const title = ["Connect your code", "", "Review & Start"][step - 1], sub = ["Pick every forge kinhin should serve and paste a token. It stays in your Keychain.", "", "Check the summary, then start. Change any of it later in Accounts and Runtimes."][step - 1];
  const body = (b, y) => {
    if (step === 1) return giteaCard(b, forgeChips(b, y, ["Gitea"]), "acme/web");
    y = nCard(b, y, "Review", null, (k, by) => {
      const runs = "Linux jobs only (Docker) — macOS jobs need tart, which isn't set up";
      if (w === 350) for (const [t, s] of [["Serving", "acme/web @ http://10.0.0.8:3000 — Gitea, account gitea"], ["Runs on", runs], ["Capacity", "Docker 100%"]]) by = sRow(k, by, t, { sub: s });
      else by += codeBox(k, NP, by, IW, ["Serving:", "•  acme/web @ http://10.0.0.8:3000 — Gitea, account gitea", `Runs on:  ${runs}`, "Capacity:  Docker 100%"]) + 8;
      return levelRow(k, by, "Isolation level of gitea", "10.0.0.8") - 8; });
    text(b, "Start the fleet automatically at login", NP, y + 4, { size: 13 }); nToggle(b, NP + CW - 42, y, true); y += 36;
    return nCard(b, y, "Tune it (optional)", "Split your capacity and see how toolchains work.", (k, by) => { icon(k, "chev", CW - NP - 20, 14); return by - 10; });
  };
  if (w === 350) return narrow(title, { plain: true, status: [`Step ${step} of 3`, "neutral"], foot: (f, y) => flow(f, NP, y, CW, step === 1 ? [["Skip for now"], ["Continue", { primary: true }], ["Open config.yaml"]] : [["Back"], ["Start fleet", { primary: true }], ["Open config.yaml"]]) }, (b, y) => body(b, subtitle(b, y, sub)));
  const { win, th } = plainWin(w, 4000, "macOS"), keep = [NW, CW, IW, FW]; NW = w; CW = FW = w - 48; IW = CW - NP * 2;
  try {
    [1, 2, 3].forEach((i) => { oval(win, 24 + (i - 1) * 30, th + 22, 22, 22, { fill: i === step ? P(K.acc) : P(K.line, 0.1) }); text(win, String(i), 24 + (i - 1) * 30, th + 26, { size: 12, weight: 600, color: i === step ? K.onAcc : K.mut, w: 22, align: "CENTER" }); });
    text(win, `Step ${step} of 3 — ${title}`, 120, th + 25, { size: 12, weight: 500, color: K.mut }); text(win, title, 24, th + 60, { size: 22, weight: 600 }); text(win, sub, 24, th + 92, { size: 13, color: K.mut, w: w - 48 });
    const b = frame(win, "Content", 24 - NP, th + 124, w - 48 + NP * 2, 3000, {}), end = body(b, 0); b.resize(b.width, end); let fy = th + 124 + end + 12, x = 24; for (const s of step === 1 ? ["Skip for now", "Open config.yaml"] : ["Open config.yaml"]) x += button(win, s, x, fy).width + 8;
    const go = button(win, step === 1 ? "Continue" : "Start fleet", 0, fy, { primary: true }); go.x = w - 24 - go.width; if (step === 3) { const bk = button(win, "Back", 0, fy); bk.x = go.x - 8 - bk.width; } win.resize(w, fy + 52); return win;
  } finally { [NW, CW, IW, FW] = keep; }
}

// ---- Settings, scrolled to its last cards, and the question of a reset of everything ----
function settingsUnchecked(ask) {
  const win = page(1000, { h: 560 }, () => narrow("Settings", {}, (b, y) => {
    y = nCard(b, y, "Daemon mode", "The fleet runs in a background LaunchAgent that keeps running after you quit kinhin.", (k, by) => { by = sRow(k, by, "Installed", { value: "Yes" }); by = sRow(k, by, "Running", { value: "Serving the fleet" }); by = flow(k, NP, by, IW, [["Restart daemon"], ["Uninstall daemon…"]]) + 8; return nNote(k, by, "Uninstalling stops the fleet. kinhin installs the daemon again the next time it opens.") - 8; });
    y = nCard(b, y, "Sandbox", null, (k, by) => { by = sRow(k, by, "Sandbox users", { badge: [NOT_CHECKED, "warn"] }); return nNote(k, by, "This version cannot look at the sandbox users, so they may still be on this Mac.", "warn") - 8; });
    return nCard(b, y, "Reset", null, (k, by) => sRow(k, by, "Reset kinhin…", { sub: "Erase credentials, the daemon, or everything. Three confirmations.", btn: "Reset kinhin…", danger: true }) - 8);
  }));
  if (!ask) return win;
  const th = win.children[0].height, c = frame(win, "Dialog layer", 0, th, win.width, win.height - th, {}); rect(c, 0, 0, c.width, c.height, { fill: P("#000000", K.scrim), name: "scrim" });
  const d = frame(c, "Dialog", (c.width - 400) / 2, 0, 400, 400, { r: 14, fill: P(K.surf), stroke: LINE() }); let y = para(d, "Remove sandbox users too?", 20, 20, 360, { size: 17, weight: 600, color: K.tx }) + 8;
  y = para(d, "The \"Everything\" scope also removes the kinhin sandbox users (_kinhinsb*) and their home directories. This cannot be undone.", 20, y, 360, { size: 13 }) + 20; const go = button(d, "Remove them", 0, y, { danger: true }), no = button(d, "Cancel", 0, y); go.x = 380 - go.width; no.x = go.x - 8 - no.width; d.resize(400, y + 52); d.y = Math.round((c.height - d.height) / 2); return win;
}

// ---- Fleet and Health ----
function fleetRefusal() {
  return page(1000, { h: 560 }, () => narrow("Fleet", { status: ["Running", "ok"] }, (b, y) => {
    y = flow(b, NP, y, CW, [["Pause"], ["Stop"]]) + 12; y = sBanner(b, y, "err", "isolation: strict refuses accounts.gitea; jobs that need strict wait there (kinhin doctor says why; isolation: shared lets them run)", "Isolation") + 4;
    y = nCard(b, y, "Queue 4 · Desired 4 · Cap 6 · 8 job slots", null, (k, by) => notes(k, by, "Queue age 42s · checking every 5s", "queued: acme/web ×2, acme/api ×1", "running: acme/api ×1, acme/web ×1") - 8);
    y = nCard(b, y, "Queue ETA", ETA.ready[0], (k, by) => etaBody(k, NP, by, IW, "ready", "≈ 2m 36s to clear 4 queued jobs"), { eta: true });
    return nCard(b, y, "macOS (Tart)", "1 instance · cap 2", (k, by) => nRow(k, by, "vm-a1", { dot: "ok", badge: ["busy", "ok"], tag: ["VM", "ok"], sub: "acme/web · build · CPU 120% · RAM 3.2/8 GB", btns: ["Pipeline", "Delete"] }) - 8, { rt: "macos" });
  }));
}
function healthUnchecked() {
  return page(1000, { h: 640 }, () => narrow("Diagnostics", {}, (b, y) => {
    y = subtitle(b, y, "Health, logs, benchmarks and tools in one place."); segmented(b, ["Health", "Logs", "Benchmarks", "Containers", "Tools", "Isolation"], 0, NP, y, { iw: 92 }); y += 46;
    y = nCard(b, y, "Health", "Checked 5:50 PM · probes run when you open Diagnostics", (k, by) => { const r = button(k, "Re-check", 0, 12, { h: 28 }); r.x = CW - NP - r.width;
      for (const [t, s, d] of [["Host", "10 cores · 32 GB RAM · 210 GB free · Apple silicon", "ok"], ["Docker (Linux)", "installed — not enabled for Linux jobs (turn it on in Runtimes)", "ok"], ["Capacity", "6 VMs · 8 job slots — memory", "ok"], [NOT_CHECKED, "This daemon does not check: Jobs on the machine itself, Unused images, Image disk usage, Installation, Sandbox engine, Isolation & transport, Storage, Toolchain cache", "off"]]) by = sRow(k, by, t, { sub: s, dot: d }); return by - 8; });
    return nCard(b, y, "Keychain access", "Restore this build's access to tokens saved by an earlier build. Click Always Allow on every prompt.", (k, by) => flow(k, NP, by, IW, [["Restore Keychain access"]]));
  }));
}

// ---- New Task: nobody knows whether the sandbox users are there ----
function newTaskUnchecked() {
  return dlg("New task", null, 640, (f, y, w) => {
    const X = 20, H = 314, half = 286, hd = (s, sub) => { y = para(f, s, X, y, w, { size: 13, weight: 600, color: K.tx }) + 6; if (sub) y = para(f, sub, X, y, w) + 8; }, lab = (s, x, yy) => text(f, s, x, yy, { size: 12, weight: 500, color: K.mut }), eye = (x) => icon(f, "eye", x, y + 7), X_ = () => icon(f, "x", 594, y + 7);
    hd("From the source"); button(f, "Choose a File or Folder…", X, y); y = para(f, "kinhin reads the folder's manifests, or the script's shebang and commands, and fills the task in. A runner VM sees no folder of this Mac, so a script is copied into the task.", X, y + 40, w) + 14;
    hd("Task"); field(f, "Name", "", X, y, half); field(f, "Command or script", "", H, y, half); y += 64; field(f, "Schedule", "Every day at 02:00", X, y, half, { select: true }); field(f, "Time zone", "Europe/Berlin", H, y, half, { select: true }); y = para(f, "Next: Fri, Dec 25 02:00 · Sat, Dec 26 02:00 · Sun, Dec 27 02:00", X, y + 62, w) + 12;
    lab("If the previous run is still going", X, y); launchSegments(f, ["Skip", "Queue", "Allow overlap"], 0, X, y + 20); lab("If the Mac was asleep at the time", H, y); launchSegments(f, ["Skip", "Run once on wake"], 0, H, y + 20); y += 64;
    labelled(f, X, y, "Timeout (min)", (k, x, yy) => stepper(k, x, yy, 30)); labelled(f, X + 110, y, "Retries", (k, x, yy) => stepper(k, x, yy, 0)); y += 58; lab("Isolation", X, y); launchSegments(f, ["VM", "Docker", "Sandboxed", "None"], 2, X, y + 20); y += 64;
    lab("Profile", X, y); launchSegments(f, ["Generic", "Node", "Xcode"], 0, X, y + 20); field(f, "Network hosts (optional)", "", H, y, half); y += 66; check(f, X, y, false); text(f, "Inspect HTTPS", X + 28, y, { size: 13, color: K.mut }); y = para(f, "Inspect HTTPS needs a network host.", X + 28, y + 19, w - 28) + 12;
    y = para(f, "Runs as a separate sandbox user, not as you, so it can't read your processes. No iOS Simulator or login-Keychain signing, and no network unless config.yaml lists hosts. To run it as you instead, set isolation: shared in config.yaml.", X, y, w) + 10; y = para(f, "Not checked: the daemon does not say whether the sandbox users are installed. Strict sandboxed tasks are refused until they are.", X, y, w, { color: K.warn }) + 14;
    hd("Environment", "Plain variables. Values are stored as text in config.yaml."); field(f, "", "Name", X, y, 208, { mono: true, ph: true }); field(f, "", "Value", X + 216, y, 346, { ph: true }); eye(X + 532); X_(); y += 44; button(f, "Add variable", X, y, { icon: "plus", h: 28 }); y += 42;
    hd("Secrets", "Values go to the Keychain, never to a file."); field(f, "", "Name", X, y, 164, { mono: true, ph: true }); field(f, "", "Keychain item", X + 172, y, 164, { ph: true }); field(f, "", "Paste value", X + 344, y, 218, { ph: true }); eye(X + 532); X_(); y += 44; check(f, X, y, false); text(f, "Also set as an environment variable", X + 28, y + 1, { size: 13 }); y += 30; button(f, "Add secret", X, y, { icon: "plus", h: 28 }); y += 42;
    hd("Check", "Runs the task once on its runner, with a probe for each tool it needs."); y = para(f, "Not checked yet. A check is a real run, so it can have side effects.", X, y, w) + 10; button(f, "Check", X, y); return foot(f, y + 46, w, [["Cancel"], ["Add Task", true]]);
  });
}

// ---- Tasks of a daemon that runs them and cannot save them ----
const NO_VM = "this Linux host has no Tart VMs"; // the daemon's own words
const TASKS_LIMITED = [["nightly-backup", "Every day at 02:00 · Europe/Berlin", ["Docker", "neutral"], "in 12 min", ["succeeded", "ok"], true], ["sync-assets", "Every 6h", ["Unisolated", "err"], "in 3 h", ["failed", "err"], true], ["db-vacuum", "Disabled", ["Docker", "neutral"], "—", ["never run", "neutral"], false], ["ios-build", "Run by hand", ["Can't run", "warn"], "—", ["never run", "neutral"], true]];
function tasksUnsaved(w) {
  const o = { os: "Linux" }; return page(w, o, () => narrow("Tasks", o, (b, y) => {
    y = subtitle(b, y, "Cron jobs and one-off tasks, each run on its own."); y = flow(b, NP, y, FW, [["Edit YAML…", { primary: true }]]) + 12;
    y = sBanner(b, y, "acc", "Tasks run on this daemon, but adding, changing and checking one in the app needs a newer one. Until then, write tasks in config.yaml.") + 4;
    const tiles = [["NEXT RUN", "in 12 min", "nightly-backup"], ["LAST 24 HOURS", "38 succeeded", "1 failed · 0 missed"], ["RUNNING NOW", "0 tasks", "0 sandboxed · 0 in a VM · 0 unisolated"]];
    if (w > 350) { const cw = (FW - 24) / 3, g = frame(b, "Card/Tiles", NP, y, FW, 92, {}); tiles.forEach((r, i) => { const k = card(g, "Stat", i * (cw + 12), 0, cw, 108); text(k, r[0], 14, 14, { size: 12, weight: 500, color: K.mut }); text(k, r[1], 14, 33, { size: 22, weight: 600 }); para(k, r[2], 14, 64, cw - 28); }); g.resize(FW, 108); y += 122; }
    else y = nCard(b, y, null, null, (k, by) => {
      tiles.forEach((r, i) => { if (i) { hline(k, NP, by, IW); by += 10; } text(k, r[0], NP, by + 2, { size: 12, weight: 500, color: K.mut }); text(k, r[1], NP, by, { size: 15, weight: 600, w: IW, align: "RIGHT" }); by = para(k, r[2], NP + 120, by + 22, IW - 120, { align: "RIGHT" }) + 8; }); return by - 8; });
    return nCard(b, y, "All tasks", "CI jobs stay on Fleet. These are runs kinhin starts itself.", (k, by) => {
      const run = (f, r, x, yy) => { const n = button(f, "Run now", x, yy, { h: 28 }); if (r[2][0] === "Can't run") disable(n); return n; };
      if (w > 350) { const r0 = button(k, "Refresh", 0, 12, { h: 28 }); r0.x = CW - NP - r0.width; const X = [10, 252, 372, 456, 552]; ["TASK", "ISOLATION", "NEXT RUN", "LAST RUN", "ON"].forEach((t, i) => text(k, t, NP + X[i], by, { size: 12, weight: 500, color: K.mut })); by += 22;
        for (const r of TASKS_LIMITED) { const f = frame(k, "Task", NP, by, IW, 52, { r: 8, fill: P(K.surf2) }); text(f, r[0], 10, 8, { size: 13, weight: 500, color: r[5] ? K.tx : K.mut }); text(f, r[1], 10, 28, { size: 12, color: K.mut }); badge(f, r[2][0], X[1], 15, r[2][1]); text(f, r[3], X[2], 18, { size: 12, color: K.mut }); badge(f, r[4][0], X[3], 15, r[4][1]); nToggle(f, X[4], 14, r[5]); const n = run(f, r, 0, 12); n.x = IW - 10 - n.width; by += 60; } }
      else { by = flow(k, NP, by, IW, [["Refresh"]]) + 10; for (const r of TASKS_LIMITED) { const f = frame(k, "Task", NP, by, IW, 400, { r: 8, fill: P(K.surf2) }); nToggle(f, IW - 52, 8, r[5]); let ty = para(f, r[0], 10, 10, IW - 72, { size: 13, weight: 500, color: r[5] ? K.tx : K.mut }); ty = para(f, r[1], 10, ty + 3, IW - 72); ty = para(f, `${r[2][0]} · next ${r[3]} · last ${r[4][0]}`, 10, ty + 3, IW - 72, { color: { err: K.err, warn: K.warn }[r[2][1]] ?? K.mut }); run(f, r, 10, ty + 6); f.resize(IW, ty + 44); by += ty + 52; } }
      return notes(k, by, ["sync-assets is unisolated: it runs as your user with no sandbox.", "warn"], ["ios-build can't run on this machine with its isolation and runtime. Change them in config.yaml.\n" + NO_VM, "warn"]) - 8;
    });
  }));
}
function taskCannotRun(w) {
  const o = { os: "Linux", section: "Tasks", back: true }, bad = ["Can't run", "warn"], win = page(w, o, () => narrow("ios-build", { ...o, status: w > 350 ? bad : null }, (b, y) => {
    y = subtitle(b, y, "Run by hand"); if (w === 350) { badge(b, bad[0], NP, y + 1, bad[1]); nToggle(b, NW - NP - 42, y, true); y += 34; }
    y = flow(b, NP, y, FW, [["Run now"], ["Edit YAML…"]]) + 12; if (w > 350) y = para(b, "‹ All tasks", NP, y, FW, { size: 13, weight: 500, color: K.accT }) + 10;
    const act = (k, by, s, off) => { const n = button(k, s, 0, 12, { h: 28 }); if (off) disable(n); if (w > 350) { n.x = CW - NP - n.width; return by; } n.x = NP; n.y = by; return by + 36; };
    y = nCard(b, y, "Check", "Runs the task once on its runner and lists the tools it finds. It is a real run, with no retries.", (k, by) => { by = act(k, by, "Check", true); return nNote(k, by, "Checking a task needs a newer daemon.") - 8; });
    y = nCard(b, y, "Run history", "The last 50 runs, with their logs and artifacts.", (k, by) => nNote(k, by, "No runs yet.") - 8);
    return nCard(b, y, "Settings", "Changes apply to the next run.", (k, by) => { by = act(k, by, "Edit YAML…"); by = sRow(k, by, "Schedule", { value: "Run by hand" }); by = sRow(k, by, "Command", { value: "./build.sh" }); by = sRow(k, by, "Isolation", { sub: NO_VM, badge: bad }); by = sRow(k, by, "When a run overlaps", { value: "Skip the new run" }); by = sRow(k, by, "When missed", { value: "Skip it" }); return sRow(k, by, "Timeout", { value: "1 h" }) - 8; });
  }));
  // After the layout: it finds a page's buttons by their name, and puts them beside the title.
  const c = win.children.find((k) => k.name === "Content"), go = disable(c.children.find((k) => k.name === "Button")); if (w > 350) nToggle(c, go.x - 50, go.y + 4, true); return win;
}

// ---- A daemon on Linux: its sandbox, jobs on the machine itself, and what doctor finds there ----
const RIGHTS = "Such a job can read kinhin's tokens, and use Docker if your user can.", LINUX = { os: "Linux" };
const INSTALL = "sudo apt-get install -y bubblewrap socat ripgrep && sudo npm install -g @anthropic-ai/sandbox-runtime@0.0.83";
const mono = (k, y, s) => { const f = frame(k, "Code", NP, y, IW, 400, { r: 8, fill: P(K.surf2) }), h = para(f, s, 10, 8, IW - 20, { color: K.tx }) + 8; f.resize(IW, h); return y + h + 8; };
function hostCard(b, y) {
  return nCard(b, y, "Host (this machine)", "Tasks and routes that run directly on this machine.", (k, by) => {
    by = sRow(k, by, "acme/api", { badge: ["Unisolated", "err"] }); by = nNote(k, by, RIGHTS, "warn");
    by = sBanner(k, by + 4, "warn", "Host routes run unisolated. A coming release sandboxes them, which would block:", null, { w: IW });
    return notes(k, by, ...["installing git hooks, and writing .gitconfig or shell startup files in the job's work directory", "reading ~/.ssh and other credentials of the user", "using Docker", "writes outside the job's own directory", "network access to hosts that are not on an allow-list"].map((s) => "• " + s)) - 8;
  });
}
function isolationLinux(w, ready) {
  return page(w, LINUX, () => narrow("Isolation", LINUX, (b, y) => {
    y = subtitle(b, y, "How jobs and tasks are kept apart from this machine and from each other.");
    y = sBanner(b, y, "warn", "On Linux the sandbox held against hostile tasks in a cloud container. No physical Linux machine was tried yet. A sandboxed task runs as your own user and shares the machine's kernel, so give it only code you trust.", "Details") + 4;
    y = nCard(b, y, "Sandbox profile", "A task picks one with profile:, and adds hosts with network: and paths with allow_read:.", (k, by) => { segmented(k, ["generic", "node"], 0, NP, by, { iw: 72 }); by += 42; for (const [t, v] of [["Can write", "<run>/work · <run>/home · <run>/tmp"], ["Cannot read", "/home · /root · /media · /mnt · /srv · /tmp · /var/tmp · /run · Other tasks' folders"]]) { by = nLabel(k, by, t) - 2; by = para(k, v, NP, by, IW, { color: K.tx }) + 8; }
      by = nNote(k, by, "The run’s own folder, its tools and what allow_read: names can still be read."); by = nLabel(k, by, "Network allow-list") - 2; return nNote(k, by, "No network.") - 8; });
    y = nCard(b, y, "Sandbox engine", "kinhin uses Anthropic's open-source sandbox-runtime (srt), a beta, to build the sandbox.", (k, by) => {
      if (!ready) { by = sBanner(k, by, "warn", "Sandboxed tasks can't start until everything below is installed.", "Copy command", { w: IW }); by = mono(k, by, INSTALL); }
      for (const [n, v, min] of [["node", "22.24.0", "22.12"], ["ripgrep", "14.1.0"], ["srt", ready && "0.0.83"], ["bubblewrap", ready && "0.9.0"], ["socat", ready && "1.8.0.0"], ...(ready ? [["seccomp", "installed"], ["self-check", "the sandbox holds"]] : [])]) by = sRow(k, by, n, { sub: min && `Needs ${min} or newer`, value: v ? `${v} ✓` : "not installed" });
      return by - 8; });
    return hostCard(b, y);
  }));
}
function reachLinux() {
  return dlg("What a sandboxed task can still reach", null, 440, (f, y, w) => {
    for (const [t, s] of [["As your own user (isolation: shared)", "The rest of the system, such as /etc and /opt, where your user can read it. Home folders, /tmp, /run and other disks are hidden, apart from the task's own folder, its tools and what allow_read: names."], ["Kernel", "It shares the machine's kernel, like a Docker task, so a kernel exploit gets out."], ["Network", "Only the hosts in network:. An allowed host can be asked for other sites it serves, unless the task sets inspect_tls: true."], ["Closed", "It sees only its own processes, shared memory and network, and cannot open Unix sockets, Docker's included."]]) { y = para(f, t, 20, y, w, { size: 13, weight: 500, color: K.tx }) + 2; y = para(f, s, 20, y, w) + 12; }
    y = para(f, "Read the Isolation guide", 20, y, w, { size: 13, color: K.accT }); return foot(f, y + 14, w, [["Close", true]]);
  });
}
function hostRoute(w) {
  return dlg("Add Route", "Send a repository, or one workflow, to a runtime. Use owner/repo or owner/repo@Workflow Name.", w, (f, y, iw) => {
    field(f, "Repository or workflow pattern", "acme/scripts", 20, y, iw); y += 64; field(f, "Runtime", "Host (this machine)", 20, y, iw, { select: true }); y += 66;
    check(f, 20, y, false); y = para(f, "Host only: run this repo's code directly on this machine, unisolated. " + RIGHTS, 48, y, iw - 28, { size: 13, color: K.tx }) + 10;
    y = para(f, "Host routes run this repo's code directly on this machine with your privileges. Tick the box to confirm, or pick another runtime.", 20, y, iw, { color: K.err }) + 12;
    return foot(f, y, iw, [["Cancel"], ["Add", true]]);
  });
}
function runtimesHost(w) {
  return page(w, LINUX, () => narrow("Runtimes", LINUX, (b, y) => nCard(b, y, "Host (this machine)", "Runs jobs directly on this machine, no isolation. Used only by routes you add.", (k, by) => notes(k, by, "No enable switch — add a route to a repo you trust. Each Host route needs explicit consent.", [RIGHTS, "warn"]) - 8, { badge: ["unisolated", "err"] })));
}
function dockerOnIntel(w) { // the architecture of the machine is the native one; the other one is emulated
  return page(w, LINUX, () => narrow("Runtimes", LINUX, (b, y) => nCard(b, y, "Docker", "labels: self-hosted, linux, x64, kinhin-docker", (k, by) => {
    by = nField(k, by, "Architecture", "arm64 (emulated)", { select: true }); by = nSteps(k, by, [["Most at once", 4], ["Keep idle", 0]]);
    by = nNote(k, by, "linux/arm64 runs under emulation (QEMU) on this machine. Expect jobs that are several times slower, and some software fails under emulation: JITs, certain Go/Java/.NET builds, and anything using unsupported CPU instructions. Prefer linux/amd64 unless a job needs arm64.");
    return nNote(k, by, "Rebuild the Docker image after changing architecture.") - 8;
  }, { badge: ["ready", "ok"] })));
}
function forgeRefusal(w) { // forge_probe's strictRefusal, in the daemon's words
  return page(w, LINUX, () => narrow("Accounts", LINUX, (b, y) => nCard(b, y, "Gitea", null, (k, by) => {
    by = nNote(k, by, "Connected ✓ — 12 repositories visible."); by = nField(k, by, "Server address", "http://10.0.0.8:3000"); by = nField(k, by, "Repository or org", "acme/api", { select: true });
    by = sRow(k, by, "Isolation level", { pick: FOLLOWS });
    by = para(k, "Strict starts no runner for this account, so its jobs wait. isolation: strict refuses this: 10.0.0.8 is on this machine or a private network, which a strict runner cannot reach, so it could never register. Set isolation: shared to use it (at the top level for an account with many repositories) (docs/isolation.md)", NP, by, IW, { color: K.warn }) + 8;
    return para(k, TRUST, NP, by, IW);
  })));
}
function doctorLinux(w, tab) {
  return page(w, LINUX, () => narrow("Diagnostics", LINUX, (b, y) => {
    y = subtitle(b, y, "Health, logs, benchmarks and tools in one place."); if (w > 350) { segmented(b, ["Health", "Logs", "Benchmarks", "Containers", "Tools", "Isolation"], tab ? 5 : 0, NP, y, { iw: 92 }); y += 46; }
    const row = (k, by, [t, s, d, warn]) => { by = sRow(k, by, t, { sub: s, dot: d }); return warn ? para(k, "⚠ " + warn, NP + 28, by - 4, IW - 28, { color: K.warn }) + 10 : by; };
    const rows = tab ? [["Sandbox engine", "node: 22.24.0 · ripgrep: 14.1.0 · srt: not installed · bubblewrap: not installed · socat: not installed", "err", INSTALL], ["Shared guests", "none", "ok"], ["Unisolated routes and tasks", "route acme/api, report", "err"], ["Shared toolchain cache", "no job writes the shared cache directly", "ok"], ["Runner sandbox", "off", "ok"], ["Hostile-job test suite", "held on Linux in a cloud container, not tried on a physical machine yet (docs/isolation.md)", "err"]]
      : [["Host", "4 cores · 15 GB RAM · 47 GB free", "ok"], ["Installation", ["1.0.0 · deb", "/usr/bin/kinhin"], "ok", "more than one kinhin on PATH: /home/me/bin/kinhin, /usr/bin/kinhin; the first one runs, so remove the others"], ["Docker (Linux)", "ready — image runner", "ok"], ["Jobs on the machine itself", ["acme/api", "Fix: kinhin setup repair host-agent"], "err", "host routes run repo code directly on this machine with your privileges, unisolated. Such a job runs as the user that runs kinhin: it can read all files of that user, also kinhin's tokens, and use Docker if that user can"], ["Capacity", "2 VMs · 2 job slots — memory", "ok"], ["Isolation & transport", "No runner starts for: gitea", "err", "accounts.gitea: isolation: strict refuses this: 10.0.0.8 is on this machine or a private network, which a strict runner cannot reach, so it could never register. Set isolation: shared to use it"], ["Tasks that can't run", "tidy: the sandbox is not available, so nothing was run: srt: not installed; bubblewrap: not installed; socat: not installed", "err"], [NOT_CHECKED, "This daemon does not check: Unused images, Image disk usage, Storage, Toolchain cache", "off"]];
    return nCard(b, y, tab ? "Isolation posture" : "Health", tab ? null : "Checked 5:50 PM · probes run when you open Diagnostics", (k, by) => { for (const r of rows) by = row(k, by, r); return by - 8; });
  }));
}
