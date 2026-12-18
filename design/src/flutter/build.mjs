#!/usr/bin/env node
// Builds design/kinhin-flutter.fig (the shared Flutter UI for macOS, Linux and Windows) and design/exports/flutter/*.png headlessly
// with the OpenPencil CLI (npm i -g @open-pencil/cli). Only Inter is bundled with the CLI: that is the typeface used throughout.
//   node design/src/flutter/build.mjs [name-prefix ...]      (no args = every frame)
import { execFileSync } from "node:child_process";
import { readFileSync, writeFileSync, mkdirSync, mkdtempSync, existsSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { tmpdir } from "node:os";

const here = dirname(fileURLToPath(import.meta.url));
const design = resolve(here, "../..");
const FIG = join(design, "kinhin-flutter.fig");
const OUT = join(design, "exports/flutter");
const src = ["lib.js", "screens.js", "tokens.js", "sheets.js"].map((f) => readFileSync(join(here, f), "utf8")).join("\n");

// [frame name, call expression, theme, width, height, row]. Only pages that exist in the app (see design/kinhin-app.fig): Fleet, Tasks,
// Runtimes, Accounts, Toolchains, Isolation, Diagnostics (6 tabs), Settings, the setup wizard, sheets and the menu bar.
const PAGES = [];
for (const theme of ["light", "dark"]) {
  const add = (name, call, w, h, row) => PAGES.push([`${name} / ${theme}`, call, theme, w, h, row]);
  add("Tokens and components", "tokensSheet()", 1240, 1180, 0);
  add("Fleet", 'fleet("macOS", 1000, 1250)', 1000, 1250, 1); add("Fleet / Paused", 'fleet("macOS", 1000, 520, "paused")', 1000, 520, 1); add("Fleet / Needs setup", 'fleet("macOS", 1000, 520, "setup")', 1000, 520, 1); add("Fleet / Not responding", 'fleet("macOS", 1000, 520, "error")', 1000, 520, 1); add("Fleet / compact 650", 'fleet("macOS", 650, 1250)', 650, 1250, 1);
  add("Tasks", 'tasks("macOS")', 1000, 780, 2); add("Tasks / Empty", 'tasks("macOS", "empty")', 1000, 720, 2); add("Tasks / Daemon stopped", 'tasks("macOS", "daemon")', 1000, 720, 2); add("Tasks / Detail", 'tasks("macOS", "detail")', 1000, 1500, 2); add("Tasks / Running", 'tasks("macOS", "running")', 1000, 520, 2);
  add("Runtimes", 'runtimes("macOS")', 1000, 1900, 3); add("Accounts", 'accounts("macOS")', 1000, 1500, 3); add("Toolchains", 'toolchains("macOS")', 1000, 1500, 3); add("Isolation", 'isolation("macOS")', 1000, 1900, 3);
  ["Health", "Logs", "Benchmarks", "Containers", "Tools", "Isolation tab"].forEach((t, i) => add(`Diagnostics / ${t}`, `diagnostics("macOS", ${i})`, 1000, i === 0 ? 1500 : 640, 4));
  add("Settings", 'settings("macOS")', 1000, 2300, 5);
  [1, 2, 3].forEach((s) => add(`Setup wizard / Step ${s}`, `wizard("macOS", ${s})`, 720, s === 2 ? 780 : 660, 6));
  add("Sheet / New Task", 'newTask("macOS")', 1000, 700, 7); add("Alert / Stop serving", 'alertWin("macOS", 0)', 1000, 520, 7); add("Alert / Cannot start", 'alertWin("macOS", 1)', 1000, 520, 7);
  // missing designs: sheets, dialogs, edge states, German and right-to-left variants of existing pages
  const sh2 = [["Sheet / Add Route", "addRoute()", 460, 360], ["Sheet / Container pool", "containerPool()", 520, 520], ["Sheet / Edit config", "editConfig()", 520, 380], ["Sheet / Add webhook", "addWebhook()", 520, 560],
    ["Sheet / Install tart", "installTart()", 460, 320], ["Sheet / Homebrew missing", "brewMissing()", 440, 200], ["Sheet / Choose Linux runtime", "linuxPicker()", 720, 300],
    ["Confirm / Delete VM", 'confirm("Delete vm-b2?", "This VM is running a job. The job will fail.", "Delete", true)', 360, 220], ["Confirm / Remove container pool", 'confirm("Remove container pool \u201csmall\u201d?", "Its runners drain and its image stays on disk.", "Remove", true)', 360, 220], ["Confirm / Rebuild Linux image", 'confirm("Rebuild the Linux image?", "This takes a while and pauses new Linux jobs.", "Rebuild Linux image", false)', 360, 220],
    ["Confirm / Reset kinhin", 'confirm("Reset kinhin?", "What should be erased?", "Credentials only", false)', 360, 220], ["Confirm / Reset everything", 'confirm("Reset kinhin — everything?", "Credentials, the daemon, files and VMs. This can\u2019t be undone.", "Continue", true)', 360, 220], ["Confirm / Type reset", 'confirm("Type reset to confirm", null, "Erase", true, true)', 360, 240],
    ["Sheet / Job detail", "jobDetail(false)", 620, 420], ["Sheet / Job steps", "jobDetail(true)", 620, 420], ["Sheet / Test a workflow", "testWorkflow()", 560, 420], ["Sheet / Make a video", "makeVideo()", 560, 420], ["Sheet / Run a Command", "runCommand()", 520, 300],
    ["Sheet / New Task empty", 'newTaskFull("empty")', 640, 760], ["Sheet / New Task filled", 'newTaskFull("filled")', 640, 980], ["Sheet / New Task error", 'newTaskFull("error")', 640, 1020]];
  sh2.forEach(([n, call, w, h], i) => add(n, call, w, h, 12 + Math.floor(i / 6)));
  add("Runtimes / Config problem", 'configProblem("Runtimes", "config.yaml has a problem — runtimes: unknown key \u2018docker.max_slot\u2019. Fix it with Edit YAML…", "Edit YAML…", "Capacity and routing are read-only until config.yaml loads.")', 1000, 360, 15);
  add("Accounts / Config problem", 'configProblem("Accounts", "config.yaml has a problem — accounts: duplicate name \u2018github\u2019. Fix it in Runtimes → Edit YAML.", "Open config", "More accounts… The add form is hidden until config.yaml loads.")', 1000, 360, 15);
  add("Isolation / Engine missing", "isolationEngine()", 1000, 360, 15); add("Isolation / Runners shared", "isolationRunners(0)", 1000, 380, 15); add("Isolation / Runners held", "isolationRunners(1)", 1000, 380, 15);
  add("Fleet / Idle", "fleetIdle()", 1000, 480, 16); add("Fleet / Pinned queue", "fleetPinned()", 1000, 520, 16);
  add("Fleet / German", 'de(fleet("macOS", 1000, 1250))', 1000, 1250, 17); add("Tasks / German", 'de(tasks("macOS"))', 1000, 780, 17);
  add("Fleet / RTL", 'rtl(fleet("macOS", 1000, 1250))', 1000, 1250, 18); add("Tasks / RTL", 'rtl(tasks("macOS"))', 1000, 780, 18); add("Settings / RTL", 'rtl(settings("macOS"))', 1000, 2300, 18);
  for (const os of ["macOS", "Windows", "Linux"]) add(`Shell / ${os}`, `fleet("${os}", 1000, 520, "paused")`, 1000, 520, 8);
  for (const os of ["macOS", "Windows", "Linux"]) [0, 1, 2, 3, 4].forEach((st) => add(`Menu / ${os} / ${["Running", "Needs setup", "Paused", "Tasks", "Update"][st]}`, `menu("${os}", ${st})`, 340, 380, 9 + ["macOS", "Windows", "Linux"].indexOf(os)));
}
const filter = process.argv.slice(2);
const only = (n) => !filter.length || filter.some((f) => n.toLowerCase().startsWith(f.toLowerCase()));
const sh = (args, input) => execFileSync("openpencil", args, { input, encoding: "utf8", stdio: ["pipe", "pipe", "pipe"], maxBuffer: 1 << 26 });

const tmp = mkdtempSync(join(tmpdir(), "kinhin-flutter-"));
if (!filter.length || !existsSync(FIG)) {
  writeFileSync(join(tmp, "seed.html"), '<div style="width:10px;height:10px"></div>');
  sh(["import", join(tmp, "seed.html"), "-o", FIG]);
  sh(["eval", FIG, "-w", "--stdin"], "for (const n of [...figma.currentPage.children]) n.remove(); return 'seeded';");
}
// rows: each light/dark pair sits side by side; row index sets y
const rowY = {}; let y = 0; const rows = [...new Set(PAGES.map((p) => p[5]))];
for (const r of rows) { const h = Math.max(...PAGES.filter((p) => p[5] === r).map((p) => p[4])); rowY[r] = y; y += h + 120; }
const colX = {}; for (const r of rows) { let x = 0; for (const p of PAGES.filter((q) => q[5] === r)) { colX[p[0]] = x; x += p[3] + 80; } }
for (const [name, call, theme] of PAGES) {
  if (!only(name)) continue;
  const row = PAGES.find((p) => p[0] === name)[5];
  const code = `${src}\nawait loadFonts();\nfor (const n of [...figma.currentPage.children]) if (n.name === ${JSON.stringify(name)}) n.remove();\nsetTheme(${JSON.stringify(theme)});\nconst __f = ${call}; __f.name = ${JSON.stringify(name)}; __f.x = ${colX[name]}; __f.y = ${rowY[row]}; return __f.name;`;
  try { sh(["eval", FIG, "-w", "--stdin"], code); console.log("built", name); }
  catch (e) { console.error("FAILED", name, (e.stderr || e.message).split("\n").filter((l) => !/unifont|fetch|cause|ENOTFOUND|hostname|at async|Could not/.test(l)).join("\n")); process.exitCode = 1; }
}
mkdirSync(OUT, { recursive: true });
const tree = sh(["tree", FIG]);
for (const [name] of PAGES) {
  if (!only(name)) continue;
  const m = tree.split("\n").find((l) => l.includes(`"${name}"`)); const id = m && m.match(/\((\d+:\d+)\)/)?.[1];
  if (!id) continue;
  const file = join(OUT, name.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") + ".png");
  sh(["export", FIG, "-f", "png", "-s", "1", "--node", id, "-o", file]); console.log("exported", file);
}
