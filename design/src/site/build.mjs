#!/usr/bin/env node
// Builds design/kinhin-site.fig and design/exports/site/*.png headlessly with the OpenPencil CLI (npm i -g @open-pencil/cli).
// The CLI only bundles Inter and cannot read system fonts. Geist (`Geist`) and Geist Mono (`GeistMono`, one word) must be
// added to its bundled fonts: copy the static .ttf files from the `geist` npm package into
// <cli>/node_modules/@open-pencil/core/assets/ and add `"Geist|Regular": "/Geist-Regular.ttf"` style entries (Regular, Medium,
// Bold; GeistMono likewise) to BUNDLED_FONTS in <cli>/node_modules/@open-pencil/core/dist/text/fonts.js.
//   node design/src/site/build.mjs [page ...]      (no args = every page)
//   node design/src/site/build.mjs "Open Graph"    the social image, also copied to website/public/og.png
// Each page script defines frame builders; PAGES below says which to call, with which theme.
import { execFileSync } from "node:child_process";
import { readFileSync, writeFileSync, mkdirSync, mkdtempSync, existsSync, copyFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { tmpdir } from "node:os";
import { icons, marks } from "./marks.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const design = resolve(here, "../..");
const FIG = join(design, "kinhin-site.fig");
const OUT = join(design, "exports/site");
// Frames the site serves as they are: their export is also copied here.
const PUBLISH = { "Open Graph / dark": join(design, "../website/public/og.png") };
// The logos the site shows in "Sponsored by" (website/src/data/sponsors.ts), as base64: [name, for light pages, for dark pages]
const logo = (file) => readFileSync(join(design, "../website/public/sponsors", file)).toString("base64");
const SPONSORS = [["SupDesk", logo("supdesk-on-light.png"), logo("supdesk-on-dark.png")]];
const lib = `const SPONSORS = ${JSON.stringify(SPONSORS)};\nconst MARKS = ${JSON.stringify(marks(["github", "gitlab", "gitea", "forgejo", "buildkite", "azuredevops", "bitbucket"]))};\nconst ICONS = ${JSON.stringify(icons(["parallel", "clean", "clock", "shield", "forge", "screenshot", "video", "menubar"]))};\n${readFileSync(join(here, "lib.js"), "utf8")}`;

// [file, call expression, theme, frame name, width]
const PAGES = [
  ["home.js", 'desktop("dark")', "dark", "Home / Desktop / dark", 1440],
  ["home.js", 'mobile("dark")', "dark", "Home / Mobile / dark", 390],
  ["home.js", 'desktop("light")', "light", "Home / Desktop / light", 1440],
  ["docs.js", 'desktop("dark")', "dark", "Docs / Desktop / dark", 1440],
  ["docs.js", 'mobile("dark")', "dark", "Docs / Mobile / dark", 390],
  ["docs.js", 'desktop("light")', "light", "Docs / Desktop / light", 1440],
  ["more.js", 'blog("dark")', "dark", "Blog / Desktop / dark", 1440],
  ["more.js", 'cli("dark")', "dark", "CLI / Desktop / dark", 1440],
  ["more.js", 'search("dark")', "dark", "Search / Desktop / dark", 1440],
  ["more.js", 'notFound("dark")', "dark", "404 / Desktop / dark", 1440],
  ["more.js", 'version("dark")', "dark", "Version banner / Desktop / dark", 1440],
  ["tokens.js", 'sheet("dark")', "dark", "Tokens and components", 1440],
  ["tasks.js", 'desktop("dark")', "dark", "Tasks / Desktop / dark", 1440],
  ["tasks.js", 'desktop("light")', "light", "Tasks / Desktop / light", 1440],
  ["home.js", 'tablet("dark")', "dark", "Home / Tablet / dark", 768],
  ["docs.js", 'tablet("dark")', "dark", "Docs / Tablet / dark", 768],
  ["more.js", 'blogMobile("dark")', "dark", "Blog / Mobile / dark", 390],
  ["more.js", 'cliMobile("dark")', "dark", "CLI / Mobile / dark", 390],
  ["more.js", 'searchMobile("dark")', "dark", "Search / Mobile / dark", 390],
  ["more.js", 'notFoundMobile("dark")', "dark", "404 / Mobile / dark", 390],
  ["more.js", 'versionMobile("dark")', "dark", "Version banner / Mobile / dark", 390],
  ["tasks.js", 'mobile("dark")', "dark", "Tasks / Mobile / dark", 390],
  ["gallery.js", 'galleryDesktop("dark")', "dark", "Task gallery / Desktop / dark", 1440],
  ["gallery.js", 'galleryDesktop("light")', "light", "Task gallery / Desktop / light", 1440],
  ["home.js", 'terminals("dark")', "dark", "Home / Terminal tabs / dark", 1440],
  ["calculator.js", 'desktop("dark")', "dark", "Calculator / Desktop / dark", 1440],
  ["calculator.js", 'desktop("light")', "light", "Calculator / Desktop / light", 1440],
  ["calculator.js", 'desktopCustomise("dark")', "dark", "Calculator / Customise / Desktop / dark", 1440],
  ["calculator.js", 'tablet("dark")', "dark", "Calculator / Tablet / dark", 768],
  ["calculator.js", 'mobile("dark")', "dark", "Calculator / Mobile / dark", 390],
  ["og.js", 'og("dark")', "dark", "Open Graph / dark", 1200],

  ["community.js", 'communityDesktop("dark")', "dark", "Community / Desktop / dark", 1440],
  ["community.js", 'communityTablet("dark")', "dark", "Community / Tablet / dark", 768],
  ["community.js", 'communityMobile("dark")', "dark", "Community / Mobile / dark", 390],
  ["community.js", 'communityDesktop("light")', "light", "Community / Desktop / light", 1440],
  ["community.js", 'postEndDesktop("dark")', "dark", "Blog comments / Desktop / dark", 1440],
  ["community.js", 'postEndTablet("dark")', "dark", "Blog comments / Tablet / dark", 768],
  ["community.js", 'postEndMobile("dark")', "dark", "Blog comments / Mobile / dark", 390],
  ["community.js", 'discussionDesktop("dark")', "dark", "Discussion / Desktop / dark", 1440],
  ["community.js", 'discussionTablet("dark")', "dark", "Discussion / Tablet / dark", 768],
  ["community.js", 'discussionMobile("dark")', "dark", "Discussion / Mobile / dark", 390],
  ["community.js", 'discussionDesktop("light")', "light", "Discussion / Desktop / light", 1440],
  ["community.js", 'contactDesktop("dark")', "dark", "Contact / Desktop / dark", 1440],
  ["community.js", 'contactTablet("dark")', "dark", "Contact / Tablet / dark", 768],
  ["community.js", 'contactMobile("dark")', "dark", "Contact / Mobile / dark", 390],
  ["community.js", 'contactDesktop("light")', "light", "Contact / Desktop / light", 1440],
  ["community.js", 'contactStates("dark")', "dark", "Contact / States / dark", 2880],
  ["legal.js", 'privacyDesktop("dark")', "dark", "Privacy / Desktop / dark", 1440],
  ["legal.js", 'privacyMobile("dark")', "dark", "Privacy / Mobile / dark", 390],
  ["legal.js", 'privacyDesktop("light")', "light", "Privacy / Desktop / light", 1440],
  ["legal.js", 'termsDesktop("dark")', "dark", "Terms / Desktop / dark", 1440],
  ["community.js", 'categoryDesktop("dark")', "dark", "Category / Desktop / dark", 1440],
  ["community.js", 'categoryMobile("dark")', "dark", "Category / Mobile / dark", 390],
  ["community.js", 'categoryDesktop("light")', "light", "Category / Desktop / light", 1440],
  ["community.js", 'newThreadDesktop("dark", "signed out")', "dark", "New thread / Desktop / signed out / dark", 1440],
  ["community.js", 'newThreadDesktop("dark", "form")', "dark", "New thread / Desktop / form / dark", 1440],
  ["community.js", 'newThreadDesktop("dark", "posted")', "dark", "New thread / Desktop / posted / dark", 1440],
  ["community.js", 'newThreadMobile("dark", "form")', "dark", "New thread / Mobile / form / dark", 390],
  ["community.js", 'newThreadDesktop("light", "form")', "light", "New thread / Desktop / form / light", 1440],
];

const filter = process.argv.slice(2);
const sh = (args, input) => execFileSync("openpencil", args, { input, encoding: "utf8", stdio: ["pipe", "pipe", "pipe"], maxBuffer: 1 << 26 });
const only = (name) => !filter.length || filter.some((f) => name.toLowerCase().startsWith(f.toLowerCase()));

const tmp = mkdtempSync(join(tmpdir(), "kinhin-site-"));
if (!filter.length || !existsSync(FIG)) {
  writeFileSync(join(tmp, "seed.html"), '<div style="width:10px;height:10px"></div>');
  sh(["import", join(tmp, "seed.html"), "-o", FIG]);
  sh(["eval", FIG, "-w", "--stdin"], "for (const n of [...figma.currentPage.children]) n.remove(); return 'seeded';");
}
let x = 0;
for (const [file, call, theme, name, w] of PAGES) {
  const at = x; x += w + 160;
  if (!only(name)) continue;
  if (!existsSync(join(here, file))) { console.log("skip (missing)", file); continue; }
  // replace an existing frame of the same name so a single page can be rebuilt
  const code = `${lib}\nawait loadFonts();\nfor (const n of [...figma.currentPage.children]) if (n.name === ${JSON.stringify(name)}) n.remove();\nsetTheme(${JSON.stringify(theme)});\n${readFileSync(join(here, file), "utf8")}\nconst __f = ${call}; __f.name = ${JSON.stringify(name)}; __f.x = ${at}; __f.y = 0; return __f.name;`;
  try { sh(["eval", FIG, "-w", "--stdin"], code); console.log("built", name); }
  catch (e) { console.error("FAILED", name, (e.stderr || e.message).split("\n").filter((l) => !/unifont|fetch|cause|ENOTFOUND|hostname|at async|Could not/.test(l)).join("\n")); process.exitCode = 1; }
}
mkdirSync(OUT, { recursive: true });
const tree = sh(["tree", FIG]);
for (const [, , , name] of PAGES) {
  if (!only(name)) continue;
  const m = tree.split("\n").find((l) => l.includes(`"${name}"`)); const id = m && m.match(/\((\d+:\d+)\)/)?.[1];
  if (!id) continue;
  const file = join(OUT, name.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") + ".png");
  sh(["export", FIG, "-f", "png", "-s", "1", "--node", id, "-o", file]); console.log("exported", file);
  if (PUBLISH[name]) { copyFileSync(file, PUBLISH[name]); console.log("copied to", PUBLISH[name]); }
}
