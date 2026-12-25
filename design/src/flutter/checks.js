// New Task and Edit Task with a daemon that reads a source and tries a task: what it found, what it took the place of, and the
// check in every state. The task's page shows the same check. The words are the app's; the grey ones under a tool the daemon's.
const checkRow = (f, y, w, title, sub, value, kind) => {
  const r = frame(f, "Row", 20, y, w, 200, { r: 8, fill: P(K.surf2) }), beside = value && w - 20 >= 400; let by = para(r, title, 10, 10, beside ? w * 0.6 - 10 : w - 20, { size: 13, weight: 500, color: K.tx });
  if (sub) by = para(r, sub, 10, by + 3, w - 20); if (beside) text(r, value, w * 0.6, 10, { size: 13, color: K.mut, w: w * 0.4 - 10, align: "RIGHT" }); else if (value) by = para(r, value, 10, by + 3, w - 20, { size: 13, color: kind === "err" ? K.err : K.mut });
  r.resize(w, by + 10); return y + by + 18;
};
const checkHead = (f, y, w, s, sub) => { y = para(f, s, 20, y, w, { size: 13, weight: 600, color: K.tx }) + 6; return sub ? para(f, sub, 20, y, w) + 8 : y; };
const CHECK_WARN = "Not checked yet. A check is a real run, so it can have side effects.";
function taskSource(w) { // a folder was read, and the user had typed a command before
  return dlg("New task", null, w, (f, y, iw) => {
    y = checkHead(f, y, iw, "From the source"); button(f, "Choose a File or Folder…", 20, y); y = para(f, "/home/me/web-app", 20, y + 42, iw, { color: K.tx }) + 6;
    y = para(f, "kinhin reads the folder's manifests, or the script's shebang and commands, and fills the task in. A runner sees no folder of this machine, so a script is copied into the task.", 20, y, iw) + 10;
    y = checkRow(f, y, iw, "Language", null, "JavaScript"); y = checkRow(f, y, iw, "node", "node@20 · detected", "node --version && npm --version"); y = checkRow(f, y, iw, "pnpm", "pnpm@9.1.0 · detected", "pnpm --version");
    y = para(f, "A Docker container cannot see a folder on this Linux host, so this task runs here with no isolation. Give the folder a git remote to run it in a Docker container.", 20, y, iw, { color: K.warn }) + 10;
    y = para(f, "The source replaced what you had set: Command, Isolation.", 20, y, iw, { color: K.warn }) + 6; button(f, "Put mine back", 20, y, { h: 28 }); y += 42;
    y = checkHead(f, y, iw, "Task"); field(f, "Name", "web-app", 20, y, iw); y += 64; field(f, "Command or script", "npm ci && npm test", 20, y, iw, { mono: true });
    return foot(f, y + 74, iw, [["Cancel"], ["Add Task", true]]);
  });
}
function taskChecks(w) { // one part per state, as they follow each other
  return dlg("Check", "Runs the task once on its runner, with a probe for each tool it needs.", w, (f, y, iw) => {
    const part = (s, fn) => { hline(f, 0, y, w); y = para(f, s, 20, y + 12, iw, { size: 11, weight: 600 }) + 8; fn(); y += 14; }, note = (s, c) => { y = para(f, s, 20, y, iw, { color: c || K.mut }) + 6; };
    const main = (off) => { const b = button(f, "Check", 20, y); if (off) disable(b); y += 36; }, stop = (off) => { const b = button(f, "Cancel check", 20, y, { h: 28 }); if (off) disable(b); y += 38; };
    part("BEFORE", () => { note(CHECK_WARN); main(); });
    part("RUNNING", () => { note("Checking on the runner…"); stop(); main(true); });
    part("THE DAEMON IS SILENT", () => { note("Checking on the runner…"); note("The daemon doesn't say how the check is going, and it may still run: the daemon isn't running", K.warn); stop(); main(true); });
    part("PASSED", () => { y = checkRow(f, y, iw, "node", null, "found · v20.11.1"); note("1 tool found · the run succeeded", K.ok); note("Checked Dec 25, 2026, 09:41"); main(); });
    part("A TOOL IS MISSING", () => { y = checkRow(f, y, iw, "pnpm", null, "missing", "err"); note("missing pnpm · the run failed (exit 127)", K.err); note("Checked Dec 25, 2026, 09:41"); y += codeBox(f, 20, y, iw, ["sh: 1: pnpm: not found"]) + 8; main(); });
    part("IT DID NOT START", () => { y = checkRow(f, y, iw, "curl", null, "unknown"); note("1 tool not probed · the run failed (exit ?)", K.err); note("secrets not stored: TOKEN (report-TOKEN); store each with `kinhin task set-secret ITEM`", K.err); note("Checked Dec 25, 2026, 09:41"); main(); });
    part("CANCELLED", () => { y = checkRow(f, y, iw, "sleep", null, "found"); note("1 tool found · the run was cancelled", K.err); note("Checked Dec 25, 2026, 09:41"); main(); });
    return y;
  });
}
