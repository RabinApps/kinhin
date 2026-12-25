// What the Rust daemon tells since it can start again by itself, notices a hand-made config.yaml, holds runs back until a slot is
// free, says which part of a connection to repair, names images that jobs wait for, and has a Swift daemon or an early one beside it that makes no images. One builder for every width.
const SG = { h: 560, os: "Linux" };
const RETRY = "gitea: could not reach http://127.0.0.1:3000: connection refused";
const RETRY_AT = "kinhin tries to start again by itself at 5:52 PM. You don't need to do anything.";
const CONFIG_CHANGED = "config.yaml was changed outside the app and is not in use yet. The fleet still uses the previous settings.";
const NO_TART_IMAGES = "This version of kinhin can't make Tart images. It can use one that is already on this Mac: write its name into config.yaml. This command lists them.";
const tartList = (k, y) => { y = nNote(k, y, NO_TART_IMAGES); y += codeBox(k, NP, y, IW, ["tart list"]) + 8; return flow(k, NP, y, IW, [["Copy"]]) + 8; };

function fleetRetries(w) {
  return page(w, SG, () => narrow("Fleet", { os: "Linux", status: ["Stopped", "neutral"] }, (b, y) => {
    y = flow(b, NP, y, CW, [["Start", { primary: true }], ["Stop trying"]]) + 12;
    return sBanner(b, y, "err", `${RETRY}\n${RETRY_AT}`); }));
}
function fleetConfigChanged(w) {
  return page(w, SG, () => narrow("Fleet", { os: "Linux", status: ["Running", "ok"] }, (b, y) => {
    y = flow(b, NP, y, CW, [["Pause"], ["Stop"]]) + 12; y = sBanner(b, y, "warn", CONFIG_CHANGED, "Use the new settings") + 4;
    return nCard(b, y, "Queue 0 · Desired 0 · Cap 6 · 8 job slots", null, (k, by) => nNote(k, by, "Queue age 4s · checking every 15s") - 8); }));
}
function tasksWaiting(w) {
  return page(w, { ...SG, h: 760 }, () => narrow("Tasks", { os: "Linux" }, (b, y) => {
    y = subtitle(b, y, "Cron jobs and one-off tasks, each run on its own.");
    y = nCard(b, y, null, null, (k, by) => { text(k, "RUNNING NOW", NP, by + 2, { size: 12, weight: 500, color: K.mut }); text(k, "2 tasks", NP, by, { size: 15, weight: 600, w: IW, align: "RIGHT" }); text(k, "1 waiting", NP, by + 22, { size: 12, color: K.dim, w: IW, align: "RIGHT" }); return by + 38; });
    y = nCard(b, y, "All tasks", null, (k, by) => { by = sRow(k, by, "report", { sub: "Docker · next — · last waiting" }); return sRow(k, by, "nightly-backup", { sub: "Docker · next in 12 min · last running" }) - 8; });
    y = nCard(b, y, "report", null, (k, by) => { by = nNote(k, by, "Waiting for a free slot · since 5:50 PM"); by = sRow(k, by, "Today 17:50", { sub: "manual", badge: ["waiting", "neutral"] }); return flow(k, NP, by, IW, [["Cancel run"]]); });
    return nCard(b, y, "Log", null, (k, by) => { by += codeBox(k, NP, by, IW, ["No output yet."]) + 8; return nNote(k, by, "The run starts by itself as soon as a slot is free: 2 instances are running or about to and this Linux host fits 2") - 8; }); }));
}
function probeAnswers(w) {
  return page(w, { ...SG, h: 760 }, () => narrow("Accounts", { os: "Linux" }, (b, y) => {
    const card1 = (t, say) => { y = nCard(b, y, t, null, (k, by) => { by = nNote(k, by, say, "err"); by = nField(k, by, "Server address", "https://git.example.com"); by = nField(k, by, "Access token", "••••••••••••"); return flow(k, NP, by, IW, [["Connect", { primary: true }]]); }); };
    card1("Gitea", "Gitea can't be reached at this address, so the token was not checked. Check the server address and this machine's connection.");
    card1("GitLab", "GitLab answers, but refuses this token. Create a new one and paste it."); return y; }));
}
function tartWithoutImages(w) {
  return page(w, SG, () => narrow("Runtimes", {}, (b, y) => nCard(b, y, "macOS (Tart)", "labels: self-hosted, macos, arm64", (k, by) => { by = sRow(k, by, "tart", { sub: "installed ✓" }); by = sRow(k, by, "Base image", { sub: "kinhin-runner not prepared yet" }); return tartList(k, by) - 8; }, { rt: "macos" })));
}
function setupWithoutImages(w) {
  const keep = [NW, CW, IW, FW]; const { win, th } = plainWin(w, 1400, "macOS"); NW = w; CW = FW = w - NP * 2; IW = CW - NP * 2;
  try {
    const b = frame(win, "Content", 0, th, w, 1300, {}); let y = 16; text(b, "Get this Mac ready", NP, y, { size: 22, weight: 600 }); y += 40;
    y = nCard(b, y, "macOS jobs (optional)", "Run macOS workflows in disposable virtual machines powered by tart. Skip this if you only need Linux jobs.", (k, by) => { by = nRow(k, by, "tart", { sub: "installed ✓" }); by = nRow(k, by, "Base image", { sub: "kinhin-runner not prepared yet" }); return tartList(k, by) - 8; });
    b.resize(w, y + 4); win.resize(w, th + y + 4); return win;
  } finally { [NW, CW, IW, FW] = keep; }
}
function doctorTart(w) { // the parts of Tart, with a row for each image under images:
  return page(w, { h: 760 }, () => narrow("Diagnostics", {}, (b, y) => { y = diagTabs(b, y, 0);
    return nCard(b, y, "Health", "Checked 5:50 PM", (k, by) => {
      by = sRow(k, by, "Tart installed", { sub: "installed", dot: "ok" }); by = sRow(k, by, "Tart rollback", { sub: "no older tart is kept", dot: "ok" });
      by = sRow(k, by, "Softnet installed", { sub: "softnet is not installed, so VMs cannot be kept apart from your network", dot: "warn" });
      by = sRow(k, by, "Runner image prepared", { sub: "image 'kinhin-runner' found", dot: "ok" });
      return sRow(k, by, "Runner image prepared", { sub: "image 'xcode' not local yet, so the jobs with its labels wait", dot: "err" }) - 8; }); }));
}
// Jobs that wait for an image that is not on the machine, or that no runner can take. The button goes to the page that makes it.
function fleetMissingImages(w) {
  return page(w, { h: 560 }, () => narrow("Fleet", { status: ["Running", "ok"] }, (b, y) => {
    y = flow(b, NP, y, CW, [["Pause"], ["Stop"]]) + 12;
    y = sBanner(b, y, "warn", "Tart VMs of xcode are held: this image is not on this Mac; their jobs wait\ncontainer pool big is skipped: its image kinhin-linux-big is not built; its jobs wait", "Runtimes") + 4;
    y = nCard(b, y, "Queue 2 · Desired 0 · Cap 6 · 8 job slots", null, (k, by) => nNote(k, by, "Queue age 4s · checking every 15s") - 8) + 4;
    return nCard(b, y, "Queued work", "Oldest first · 1 queued", (k, by) => sRow(k, by, "train", { sub: "acme/ml · Gitea\nwaiting 12m\nno runner here has the label gpu" }) - 8); }));
}
