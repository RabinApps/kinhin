// What newer daemons answer, and what the app says where the daemon or an administrator has the last word: Apple container beside
// Docker, the sandbox users and the command that removes them, a consent that waits, a paused fleet, words on Linux and Windows.
// One builder per state for every width, from the helpers of narrow.js and unchecked.js; the words are the app's.
const REMOVE_CMD = 'sudo "$(command -v kinhin)" sandbox uninstall';
const removal = (k, by, hint) => { by = nNote(k, by, hint); by += codeBox(k, NP, by, IW, IW < 400 ? ['sudo "$(command -v kinhin)" \\', "  sandbox uninstall"] : [REMOVE_CMD]) + 8; return flow(k, NP, by, IW, [["Copy command"]]) + 8; };
const headBtn = (k, label) => { const r = button(k, label, 0, 12, { h: 28 }); r.x = CW - NP - r.width; };
const SHORT = { h: 560 }; // a page shorter than its navigation
const DIAG = ["Health", "Logs", "Benchmarks", "Containers", "Tools", "Isolation"];
function diagTabs(b, y, on) { y = subtitle(b, y, "Health, logs, benchmarks and tools in one place."); if (NW < 640) { field(b, "", DIAG[on], NP, y, FW, { select: true }); return y + 46; } segmented(b, DIAG, on, NP, y, { iw: 92 }); return y + 46; }

function doctorAnswers(w) { // Health on a Mac with Apple container, whose kernel is missing, and the sandbox users
  return page(w, {}, () => narrow("Diagnostics", {}, (b, y) => { y = diagTabs(b, y, 0);
    return nCard(b, y, "Health", "Checked 5:50 PM", (k, by) => { if (IW >= 480) headBtn(k, "Re-check");
      for (const [t, s, d] of [["Host", "10 cores · 32 GB RAM · 210 GB free · Apple silicon", "ok"], ["Docker (Linux)", "installed", "ok"], ["Tart (macOS VMs)", "healthy", "ok"], ["Base image (macOS VMs)", ["macos-tahoe-base", "⚠ tag is mutable — bakes may drift; pin a digest"], "warn"], ["Apple container (Linux)", ["image kinhin-linux not built yet", "Fix: kinhin image prepare --container --target kinhin-linux"], "err"], ["Container Linux kernel", "not installed — Linux containers can't start without it (a one-time download)", "err"], ["Image disk usage", "container 4 GB · tart 45 GB", "ok"], ["Unused images", ["2, up to 3 GB", "Fix: kinhin image prune"], "ok"], ["Room for a runner", "pool big needs 16 cores, and 10 can be used", "err"], ["Storage · tart_home", "/Volumes/Slow/tart — the volume is not mounted", "err"], ["Capacity", "6 instances · 8 job slots — memory", "ok"], ["Sandbox users", "2 installed", "ok"]]) by = sRow(k, by, t, { sub: s, dot: d });
      return by - 8; });
  }));
}
function logsFound(w) {
  return page(w, SHORT, () => narrow("Diagnostics", {}, (b, y) => { y = diagTabs(b, y, 1);
    return nCard(b, y, "Daemon log", null, (k, by) => { field(k, "", "acme/web", NP, by, Math.min(IW, 320)); by += 44; by = nNote(k, by, "Matching lines: 2 of 214");
      return by + codeBox(k, NP, by, IW, w === 350 ? ["17:49:02 acme/web: job queued", "17:49:08 acme/web: started"] : ["17:49:02  acme/web: job 4182 queued", "17:49:08  acme/web: runner vm-a1 started"]) ; });
  }));
}
function toolsUnavailable(w) {
  return page(w, SHORT, () => narrow("Diagnostics", {}, (b, y) => { y = diagTabs(b, y, 4);
    return nCard(b, y, "Tools", null, (k, by) => { for (const t of ["Test a workflow…", "Make a video…"]) { by = sRow(k, by, t, { sub: "This daemon can't do this yet." }); } return by - 8; });
  }));
}
function isolationAnswers(w) { // the switch while macOS asks an administrator; accounts for which shared changes nothing; removal by command
  return page(w, {}, () => narrow("Isolation", {}, (b, y) => {
    y = subtitle(b, y, "How jobs and tasks are kept apart from your Mac and from each other.");
    y = nCard(b, y, "Accounts", "An account can choose its own level for its runners. Unset follows the fleet.", (k, by) => {
      by = sRow(k, by, "gitea", { sub: "Gitea", pick: FOLLOWS }); by = nNote(k, by, refusal("10.0.0.8"), "warn");
      by = sRow(k, by, "gitlab", { sub: "GitLab", badge: [FOLLOWS, "neutral"] }); by = nNote(k, by, refusal("10.0.0.9"), "warn");
      return notes(k, by, "A project or route in config.yaml asks for strict, so another level for this account would change nothing.", TRUST) - 8; });
    y = nCard(b, y, "Sandbox as your own user", null, (k, by) => { by = sRow(k, by, "Allow tasks sandboxed as you", { sub: "isolation: shared with runtime: sandboxed", toggle: true, off: true });
      return nNote(k, by, "Waiting for an administrator: macOS asks for a name and password. You can keep using kinhin meanwhile.") - 8; });
    return nCard(b, y, "Sandbox users", "Tasks with isolation: strict and runtime: sandboxed run as one of these macOS users, not as you, so they can't read your processes.", (k, by) => {
      by = sRow(k, by, "Status", { badge: ["Installed", "ok"] }); return removal(k, by, "The app does not install or remove them. To remove them and their home directories, run this in Terminal:") - 8; });
  }));
}
function settingsRemoval(w) {
  return page(w, SHORT, () => narrow("Settings", {}, (b, y) => nCard(b, y, "Sandbox", null, (k, by) => { by = sRow(k, by, "Sandbox users", { badge: ["Installed", "ok"] });
    return removal(k, by, "To remove the sandbox users (_kinhinsb*) and their home directories, run this in Terminal. It asks for your administrator password and cannot be undone. Strict sandboxed tasks need these users until `kinhin sandbox setup` runs again.") - 8; })));
}
function resetByHand(w) {
  return dlg("Reset kinhin — Everything?", "This will be erased. It cannot be undone.", w, (f, y, iw) => {
    y = para(f, "• config.yaml and every stored token\n• The daemon, logs and local state\n• All VMs and images", 20, y, iw, { size: 13, color: K.tx }) + 12;
    y = para(f, "Only an administrator can remove the sandbox users. If they are left behind, run this in Terminal:", 20, y, iw) + 8;
    y += codeBox(f, 20, y, iw, iw < 400 ? ['sudo "$(command -v kinhin)" \\', "  sandbox uninstall"] : [REMOVE_CMD]) + 8; button(f, "Copy command", 20, y, { h: 28 });
    return foot(f, y + 48, iw, [["Cancel"], ["Continue", false, true]]);
  });
}
function fleetQuiet(w) { // paused, a token missing, nothing queued: no poll interval, no Requeue or Skip
  return page(w, SHORT, () => narrow("Fleet", { status: ["Paused", "warn"] }, (b, y) => {
    y = flow(b, NP, y, CW, [["Resume", { primary: true }], ["Stop"]]) + 12; y = sBanner(b, y, "err", "No token for account gitea, so its jobs are not picked up.", "Accounts") + 4;
    y = nCard(b, y, "Queue 0 · Desired 0 · Cap 6 · 8 job slots", null, (k, by) => nNote(k, by, "Queue age 0s") - 8);
    return nCard(b, y, "Queued work", "Oldest first", (k, by) => nNote(k, by, "No jobs waiting.") - 8);
  }));
}
function appleContainer(w) {
  return page(w, SHORT, () => narrow("Runtimes", {}, (b, y) => {
    y = nCard(b, y, "Linux (Docker)", "Capacity 18 instances", (k, by) => sRow(k, by, "Docker", { badge: ["ready", "ok"] }) - 8, { rt: "docker" });
    return nCard(b, y, "Linux (Apple container)", "Capacity 19 instances", (k, by) => { by = sRow(k, by, "Apple container", { badge: ["needs attention", "warn"] }); return nNote(k, by, "Apple container is installed, but it has no Linux kernel yet.", "warn") - 8; }, { rt: "docker" });
  }));
}
function setupBroken() {
  return narrow("Connect your code", { plain: true, status: ["Step 1 of 3", "neutral"], foot: (f, y) => flow(f, NP, y, CW, [["Skip for now"], ["Continue", { primary: true }], ["Open config.yaml"]]) }, (b, y) => {
    y = subtitle(b, y, "Pick every forge kinhin should serve and paste a token. It stays in your Keychain.");
    return sBanner(b, y, "err", "config.yaml has a problem — accounts: duplicate name ‘github’. Fix it with Edit YAML…", "Edit YAML…"); });
}
function settingsLinux(w) {
  const o = { os: "Linux" }; return page(w, { ...o, ...SHORT }, () => narrow("Settings", o, (b, y) => {
    y = nCard(b, y, "Launch", null, (k, by) => { field(k, "Show at launch", "Window + system tray", NP, by, Math.min(IW, 280), { select: true }); return by + 58; });
    return nCard(b, y, "Command line tool", "Use kinhin in a terminal.", (k, by) => sRow(k, by, "Installed", { sub: "~/.local/bin/kinhin" }) - 8);
  }));
}
