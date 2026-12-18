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
const src = ["lib.js", "screens.js", "tokens.js"].map((f) => readFileSync(join(here, f), "utf8")).join("\n");

// [frame name, call expression, theme]. Positions are laid out in rows by area below.
const SCREENS = [["Fleet", "fleet", "macOS"], ["Hosts", "hosts", "macOS"], ["Runners", "runners", "macOS"], ["Tasks", "tasks", "macOS"], ["New task sheet", "newTask", "macOS"],
  ["Isolation", "isolation", "macOS"], ["Toolchains", "toolchains", "macOS"], ["Accounts", "accounts", "macOS"], ["Capacity", "capacity", "macOS"], ["Logs", "logs", "macOS"],
  ["Diagnostics", "diagnostics", "macOS"], ["Settings", "settings", "macOS"], ["Setup wizard", "wizard", "macOS"]];
const PAGES = [];
for (const theme of ["light", "dark"]) {
  PAGES.push([`Tokens and components / ${theme}`, "tokensSheet()", theme, 1240, 1180, 0]);
  SCREENS.forEach(([n, fn, os], i) => PAGES.push([`${n} / ${theme}`, `${fn}("${os}")`, theme, 1000, 720, 1 + i]));
  for (const os of ["macOS", "Windows", "Linux"]) PAGES.push([`Shell / ${os} / ${theme}`, `fleet("${os}")`, theme, 1000, 700, 20]);
  PAGES.push([`Shell / compact 650 / ${theme}`, 'fleet("macOS", 650, 700)', theme, 650, 700, 20]);
  for (const [m, l] of [["paused", "Paused"], ["setup", "Needs setup"], ["error", "Not responding"]]) PAGES.push([`Fleet / ${l} / ${theme}`, `fleet("macOS", 1000, 700, "${m}")`, theme, 1000, 700, 21]);
  for (const os of ["macOS", "Windows", "Linux"]) PAGES.push([`Tray / ${os} / ${theme}`, `tray("${os}")`, theme, 320, 340, 22]);
  PAGES.push([`States / ${theme}`, "sheetStates()", theme, 1000, 520, 23]);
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
