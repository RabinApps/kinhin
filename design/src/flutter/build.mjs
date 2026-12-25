#!/usr/bin/env node
// Builds design/kinhin-flutter.fig (the shared Flutter UI for macOS, Linux and Windows) and design/exports/flutter/*.png headlessly
// with the OpenPencil CLI (npm i -g @open-pencil/cli). Only Inter is bundled with the CLI: that is the typeface used throughout.
//   node design/src/flutter/build.mjs [name-prefix ...]      (no args = every frame)
import { execFile, execFileSync } from "node:child_process";
import { promisify } from "node:util";
import { readFileSync, writeFileSync, mkdirSync, mkdtempSync, existsSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { tmpdir } from "node:os";

const here = dirname(fileURLToPath(import.meta.url));
const design = resolve(here, "../..");
const FIG = join(design, "kinhin-flutter.fig");
const OUT = join(design, "exports/flutter");
const src = ["lib.js", "screens.js", "tokens.js", "sheets.js", "narrow.js", "wide.js", "launch.js", "updates.js", "daemon.js", "setup.js", "unchecked.js", "answers.js", "checks.js", "signals.js"].map((f) => readFileSync(join(here, f), "utf8")).join("\n");

// [frame name, call expression, theme, width, height, row]. Only pages that exist in the app (see design/kinhin-app.fig): Fleet, Tasks,
// Runtimes, Accounts, Toolchains, Isolation, Diagnostics (6 tabs), Settings, the setup wizard, sheets and the menu bar.
const PAGES = [];
for (const theme of ["light", "dark"]) {
  const add = (name, call, w, h, row) => PAGES.push([`${name} / ${theme}`, call, theme, w, h, row]);
  add("Tokens and components", "tokensSheet()", 1240, 1180, 0);
  add("Fleet", 'fleet("macOS", 1000, 1720)', 1000, 1720, 1); add("Fleet / Paused", 'fleet("macOS", 1000, 520, "paused")', 1000, 520, 1); add("Fleet / Needs setup", 'fleet("macOS", 1000, 520, "setup")', 1000, 520, 1); add("Fleet / Not responding", 'fleet("macOS", 1000, 520, "error")', 1000, 520, 1); add("Fleet / compact 650", 'fleet("macOS", 650, 1830)', 650, 1830, 1);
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
    ["Sheet / Job detail", "jobDetail(false)", 620, 420], ["Sheet / Job steps", "jobDetail(true)", 620, 420], ["Sheet / Test a workflow", "testWorkflow(false)", 560, 520], ["Sheet / Test of a workflow ended", "testWorkflow(true)", 560, 520], ["Sheet / Make a video", "makeVideo()", 560, 640], ["Sheet / Run a Command", "runCommand()", 520, 300],
    ["Sheet / New Task empty", 'newTaskFull("empty")', 640, 760], ["Sheet / New Task filled", 'newTaskFull("filled")', 640, 980], ["Sheet / New Task error", 'newTaskFull("error")', 640, 1020]];
  sh2.forEach(([n, call, w, h], i) => add(n, call, w, h, 12 + Math.floor(i / 6)));
  add("Runtimes / Config problem", 'configProblem("Runtimes", "config.yaml has a problem — runtimes: unknown key \u2018docker.max_slot\u2019. Fix it with Edit YAML…", "Edit YAML…", "Capacity and routing are read-only until config.yaml loads.")', 1000, 360, 15);
  add("Accounts / Config problem", 'configProblem("Accounts", "config.yaml has a problem — accounts: duplicate name \u2018github\u2019. Fix it in Runtimes → Edit YAML.", "Open config", "More accounts… The add form is hidden until config.yaml loads.")', 1000, 360, 15);
  add("Isolation / Engine missing", "isolationEngine()", 1000, 560, 15); add("Isolation / Runners shared", "isolationRunners(0)", 1000, 380, 15); add("Isolation / Runners held", "isolationRunners(1)", 1000, 380, 15);
  add("Fleet / Idle", "fleetIdle()", 1000, 480, 16); add("Fleet / Queue ETA states", "fleetEta()", 1000, 960, 16); add("Fleet / Pinned queue", "fleetPinned()", 1000, 520, 16);
  add("Fleet / German", 'nDe(() => fleet("macOS", 1000, 1720))', 1000, 1720, 17); add("Tasks / German", 'nDe(() => tasks("macOS"))', 1000, 780, 17);
  add("Fleet / RTL", 'rtl(fleet("macOS", 1000, 1720))', 1000, 1720, 18); add("Tasks / RTL", 'rtl(tasks("macOS"))', 1000, 780, 18); add("Settings / RTL", 'rtl(settings("macOS"))', 1000, 2300, 18);
  // Narrow class: every page at 350, the minimum width. "min window" frames are the whole 350 x 500 minimum window.
  const n = (name, call, h, row) => add(`Narrow 350 / ${name}`, call, 350, h, row);
  n("Fleet", "nFleet()", 2100, 19); n("Tasks", "nTasks()", 1300, 19); n("Tasks detail", "nTaskDetail()", 1900, 19); n("Runtimes", "nRuntimes()", 2900, 19); n("Accounts", "nAccounts()", 1900, 19);
  n("Toolchains", "nToolchains()", 1700, 20); n("Isolation", "nIsolation()", 2100, 20); n("Settings", "nSettings()", 1900, 20);
  ["Health", "Logs", "Benchmarks", "Containers", "Tools", "Isolation tab"].forEach((t, i) => n(`Diagnostics ${t}`, `nDiagnostics(${i})`, 1300, 21));
  n("min window Fleet", "nFleet({ h: 500 })", 500, 22); for (const os of ["macOS", "Windows", "Linux"]) n(`min window drawer ${os}`, `nDrawer("${os}")`, 500, 22); n("min window Runtimes", "nRuntimes({ h: 500 })", 500, 22); n("min window sheet", "nNewTask(500)", 500, 22); n("min window dialog", "nDialog()", 500, 22); n("min window ETA help", "nEtaHelp()", 500, 22); for (const st of ["building", "empty", "off"]) n(`min window ETA ${st}`, `nEta("${st}")`, 500, 22);
  [1, 2, 3].forEach((s) => n(`min window setup ${s}`, `nWizard(${s})`, 500, 22)); n("New Task sheet", "nNewTask()", 900, 20); n("Isolation Engine missing", "isolationEngine(350)", 760, 20); n("Run a Command", "runCommand(350)", 340, 20); n("Test a workflow", "testWorkflow(false, 350)", 620, 20); n("Toolchains images", "toolchainImages(350)", 900, 20);
  add("Toolchains / Images", "toolchainImages(1000)", 1000, 760, 15);
  n("Fleet German", "nDe(() => nFleet())", 2100, 23); n("Fleet RTL", "nRtl(nFleet())", 2100, 23); n("drawer RTL", 'nRtl(nDrawer())', 500, 23);
  // Larger classes from the same builders: Compact 650, Wide 1440 (two columns), Extra wide 1920 (three columns).
  const big = [["Fleet", "nFleet()"], ["Tasks", "nTasks()"], ["Runtimes", "nRuntimes()"], ["Accounts", "nAccounts()"], ["Toolchains", "nToolchains()"], ["Isolation", "nIsolation()"], ["Diagnostics Health", "nDiagnostics(0)"], ["Diagnostics Logs", "nDiagnostics(1)", ", { one: true }"], ["Settings", "nSettings()"]];
  const call = (w, h, [name, fn, o = ""]) => (name === "Tasks" && w >= 1240 ? `tasksSplit(${w}, ${h})` : `at(${w}, ${h}, () => ${fn}${o})`);
  for (const b of big) { if (b[0] !== "Fleet") add(`Compact 650 / ${b[0]}`, call(650, 700, b), 650, 2400, 24); add(`Wide 1440 / ${b[0]}`, call(1440, 900, b), 1440, 2000, 25); if (/Fleet|Tasks|Runtimes|Settings/.test(b[0])) add(`Wide 1920 / ${b[0]}`, call(1920, 1080, b), 1920, 1600, 26); }
  for (const os of ["macOS", "Windows", "Linux"]) add(`Shell / ${os}`, `fleet("${os}", 1000, 520, "paused")`, 1000, 520, 8);
  for (const os of ["macOS", "Windows", "Linux"]) ["Running", "Needs setup", "Paused", "Tasks", "Update", "Stopped", "Not responding"].forEach((name, st) => add(`Menu / ${os} / ${name}`, `menu("${os}", ${st})`, 340, 640, 9 + ["macOS", "Windows", "Linux"].indexOf(os)));
  // What a state adds to a page: an action under way, find in the log, setup once the tools are there.
  add("Fleet / Pausing", 'fleet("macOS", 1000, 520, "pausing")', 1000, 520, 31); add("Diagnostics / Logs find", 'diagnostics("macOS", "find")', 1000, 640, 31); add("Setup wizard / Step 2 images", "setupImages(720)", 720, 1700, 31); add("Narrow 350 / Setup step 2 images", "setupImages(350)", 350, 2300, 31); add("Narrow 350 / Diagnostics Logs find", 'nDiagnostics("find")', 350, 900, 31);
  // Settings > Launch: every state at the three window widths, the login alert; notifications and the Mac app menu.
  for (const [w, fw, h] of [[1000, 1584, 1574], [650, 1188, 1795], [350, 1464, 1134]]) add(`Settings launch / States ${w}`, `launchStates(${w})`, fw, h, 27);
  add("Settings launch / Login alerts", "loginAlerts()", 1328, 526, 28); add("Alert / Launch at login", "loginAlertWin()", 1000, 520, 28); add("Narrow 350 / min window launch alert", "nLoginAlert()", 350, 500, 28);
  // Settings > Updates in every state, and the navigation while a release waits.
  add("Settings updates / States 1000", "updatesStates(1000)", 1584, 1009, 30); add("Settings updates / States 350", "updatesStates(350)", 1106, 788, 30); add("Settings updates / Navigation", "updatesSidebar()", 920, 368, 30);
  // The app without a daemon: the banner of every page, and Settings > Daemon mode, at the three window widths.
  for (const [w, fw, h1, h2] of [[1000, 1584, 859, 1316], [650, 1188, 921, 1347], [350, 1464, 714, 977]]) { add(`Connection banners / States ${w}`, `connectionStates(${w})`, fw, h1, 32); add(`Settings daemon / States ${w}`, `daemonStates(${w})`, fw, h2, 33); }
  add("Notifications", "notifications()", 896, 560, 29); add("Menu / macOS / App menu", "appMenu()", 696, 420, 29);
  // What a daemon cannot tell or do, and accounts that strict refuses. Rows 34 and 35 are at the end, so no other frame moves.
  add("Isolation / Not checked", 'isolationState(1000, "unchecked")', 1000, 2000, 34); add("Isolation / Account refused", 'isolationState(1000, "refused")', 1000, 2600, 34); add("Accounts / Account refused", "accountsRefused(1000)", 1000, 1700, 34); add("Setup wizard / Step 1 refused", "setupRefused(720, 1)", 720, 900, 34); add("Setup wizard / Step 3 refused", "setupRefused(720, 3)", 720, 700, 34);
  add("Settings / Sandbox not checked", "settingsUnchecked()", 1000, 560, 34); add("Confirm / Remove sandbox users too", "settingsUnchecked(true)", 1000, 560, 34); add("Sheet / New Task users not checked", "newTaskUnchecked()", 640, 1300, 34); add("Fleet / Isolation alert", "fleetRefusal()", 1000, 640, 34); add("Diagnostics / Health not checked", "healthUnchecked()", 1000, 640, 34); add("Tasks / Edit YAML", "tasksUnsaved(1000)", 1000, 900, 34); add("Tasks / Cannot run", "taskCannotRun(1000)", 1000, 800, 34);
  n("Isolation not checked", 'isolationState(350, "unchecked")', 2800, 35); n("Isolation account refused", 'isolationState(350, "refused")', 3600, 35); n("Accounts account refused", "accountsRefused(350)", 2600, 35); n("Setup step 1 refused", "setupRefused(350, 1)", 1300, 35); n("Setup step 3 refused", "setupRefused(350, 3)", 900, 35); n("Tasks Edit YAML", "tasksUnsaved(350)", 1500, 35); n("Tasks cannot run", "taskCannotRun(350)", 1200, 35);
  // A daemon on Linux. Rows 36 and 37, after everything else.
  add("Isolation / Linux sandbox missing", "isolationLinux(1000, false)", 1000, 1700, 36); add("Isolation / Linux sandbox ready", "isolationLinux(1000, true)", 1000, 1500, 36); add("Sheet / Sandbox reach on Linux", "reachLinux()", 440, 520, 36); add("Sheet / Add Route host on Linux", "hostRoute(460)", 460, 420, 36); add("Runtimes / Host on Linux", "runtimesHost(1000)", 1000, 420, 36);
  add("Accounts / Refused by the daemon", "forgeRefusal(1000)", 1000, 700, 36); add("Diagnostics / Health on Linux", "doctorLinux(1000, 0)", 1000, 1100, 36); add("Diagnostics / Isolation tab on Linux", "doctorLinux(1000, 1)", 1000, 800, 36);
  add("Runtimes / Docker on Intel", "dockerOnIntel(1000)", 1000, 420, 36);
  n("Isolation Linux sandbox missing", "isolationLinux(350, false)", 2400, 37); n("Add Route host on Linux", "hostRoute(350)", 520, 37); n("Accounts refused by the daemon", "forgeRefusal(350)", 900, 37); n("Diagnostics Health on Linux", "doctorLinux(350, 0)", 1600, 37); n("Diagnostics Isolation tab on Linux", "doctorLinux(350, 1)", 1200, 37);
  // What newer daemons answer, and words where the daemon or an administrator decides. Rows 38 and 39, after everything else.
  const answers = [["Diagnostics / Health with Apple container", "doctorAnswers", 1200], ["Diagnostics / Logs matching", "logsFound", 560], ["Diagnostics / Tools unavailable", "toolsUnavailable", 560], ["Isolation / Waiting and removal", "isolationAnswers", 1300],
    ["Settings / Remove sandbox users", "settingsRemoval", 560], ["Fleet / Paused and empty", "fleetQuiet", 560], ["Runtimes / Apple container", "appleContainer", 560], ["Settings / Words on Linux", "settingsLinux", 560]];
  for (const [name, fn, h] of answers) { add(name, `${fn}(1000)`, 1000, h, 38); n(name.replace(" / ", " "), `${fn}(350)`, h, 39); }
  add("Confirm / Reset with sandbox users", "resetByHand(480)", 480, 420, 38); n("Confirm reset with sandbox users", "resetByHand(330)", 480, 39); n("Setup broken config", "setupBroken()", 560, 39);
  // A source and a check in the form of a task. Rows 40 and 41, after everything else.
  add("Sheet / New Task from a source", "taskSource(640)", 640, 900, 40); add("Sheet / Check states", "taskChecks(640)", 640, 1400, 40); add("Confirm / Stop the check", 'confirm("Stop the check?", "Closing the form stops the check. It is a real run, so what it has done until now stays done.", "Stop and Close", true)', 360, 220, 40);
  add("Confirm / Use the new settings", 'confirm("Use the new settings now?", "The fleet is running. Its jobs and instances go on; none is stopped.", "Use now", false)', 360, 220, 40);
  n("New Task from a source", "taskSource(350)", 1100, 41); n("Check states", "taskChecks(350)", 1500, 41);
  // Starts and settings that wait, runs without a slot, connections to repair, Tart without images; updates on Linux and Windows. Rows 42 to 44.
  const signals = [["Fleet / Tries again by itself", "fleetRetries", 560], ["Fleet / Changed config", "fleetConfigChanged", 560], ["Tasks / Waiting for a slot", "tasksWaiting", 760], ["Accounts / Address or token", "probeAnswers", 760], ["Runtimes / Tart without images", "tartWithoutImages", 560], ["Diagnostics / Health with Tart", "doctorTart", 760], ["Fleet / Missing images", "fleetMissingImages", 560]];
  for (const [name, fn, h] of signals) { add(name, `${fn}(1000)`, 1000, h, 42); n(name.replace(" / ", " "), `${fn}(350)`, h, 43); }
  add("Setup wizard / Step 2 without images", "setupWithoutImages(720)", 720, 520, 42); n("Setup step 2 without images", "setupWithoutImages(350)", 560, 43);
  add("Updates by command / States 1000", "updatesSteps(1000)", 1584, 1300, 44); add("Updates by command / States 350", "updatesSteps(350)", 1106, 1300, 44);
  add("Confirm / Install an update", 'confirm("Install kinhin 0.9.3?", "The daemon restarts with the new version. Jobs of the fleet go on. " + UPD_LOSE, "Install", false)', 360, 240, 44); add("Confirm / Restart kinhin", 'confirm("Restart kinhin?", "Work that the app does itself is still going, such as installing a tool. It would stop.", "Restart kinhin", false)', 360, 220, 44);
  // The two questions before a command that is about every runner. Row 45, after everything else.
  add("Confirm / Stop fleet", 'confirm("Stop the fleet?", "This removes every runner and cancels any job running on one. To let running jobs finish, pause the fleet instead.", "Stop Fleet", true)', 360, 240, 45); add("Confirm / Pause fleet", 'confirm("Pause the fleet?", "Running jobs finish, but no new ones start until you resume.", "Pause Fleet", false)', 360, 220, 45);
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
// All frames in one eval: each call loads and saves the whole file. A frame that throws is reported and the rest still build.
const jobs = PAGES.filter(([name]) => only(name));
const steps = jobs.map(([name, call, theme, , , row]) => `try { drop(${JSON.stringify(name)}); setTheme(${JSON.stringify(theme)}); const f = ${call}; f.name = ${JSON.stringify(name)}; f.x = ${colX[name]}; f.y = ${rowY[row]}; } catch (e) { failed.push(${JSON.stringify(name)} + ": " + e.message); }`);
const code = `${src}\nawait loadFonts();\nconst failed = [], drop = (n) => { for (const k of [...figma.currentPage.children]) if (k.name === n) k.remove(); };\n${steps.join("\n")}\nreturn "FAILED=" + JSON.stringify(failed);`;
const failed = JSON.parse(JSON.parse(JSON.stringify(sh(["eval", FIG, "-w", "--stdin"], code))).match(/FAILED=(\[.*\])/)[1].replace(/\\"/g, '"'));
console.log(`built ${jobs.length - failed.length} frames`); if (failed.length) { console.error("FAILED", failed.join("\n")); process.exitCode = 1; }
mkdirSync(OUT, { recursive: true });
const tree = sh(["tree", FIG]);
const queue = jobs.map(([name]) => name);
async function exporter() {
  for (let name; (name = queue.shift()); ) {
    const m = tree.split("\n").find((l) => l.includes(`"${name}"`)); const id = m && m.match(/\((\d+:\d+)\)/)?.[1];
    if (!id) continue;
    const file = join(OUT, name.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") + ".png");
    await promisify(execFile)("openpencil", ["export", FIG, "-f", "png", "-s", "1", "--node", id, "-o", file]); console.log("exported", file);
  }
}
await Promise.all([exporter(), exporter(), exporter()]);
