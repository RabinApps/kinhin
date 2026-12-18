// Task gallery page on the site, desktop 1440 (dark and light). build.mjs appends the call. The card copy is short
// marketing copy; the full table is website/guide/task-gallery.md.
const GALLERY = [
  ["Nightly dependency audit", "Audit a repository's npm dependencies every night.", "Sandboxed", "Daily 03:00"],
  ["Stale branches", "List branches nobody has committed to in months.", "Sandboxed", "Mondays 08:00"],
  ["Outdated dependencies", "Track which npm packages have newer versions.", "Sandboxed", "Tuesdays 07:00"],
  ["Endpoint uptime", "Check that a URL answers with the status you expect.", "Sandboxed", "Every 15 minutes"],
  ["Certificate expiry", "Warn before a host's TLS certificate expires.", "Sandboxed", "Daily 09:00"],
  ["API report", "Fetch a report with a token kept in the Keychain.", "Sandboxed", "Daily 06:00"],
  ["Repository mirror", "Keep a weekly git bundle of a repository.", "Sandboxed", "Sundays 04:00"],
];
function galleryDesktop(themeName) {
  const W = 1440, H = 1000;
  const f = pageFrame(`Task gallery / Desktop / ${themeName}`, W, H, { gridH: 900 });
  nav(f, W, { active: -1 });
  text(f, "Task gallery", 0, 150, { size: 56, weight: 700, ls: -3, w: W, align: "CENTER", lh: 64, name: "H1" });
  text(f, "Ready-made tasks. Add one, customize it, and kinhin runs it on the schedule you choose.", 0, 226, { size: 18, color: K.mut, w: W, align: "CENTER" });
  GALLERY.forEach(([name, purpose, iso, when], i) => {
    const x = 240 + (i % 2) * 480, y = 290 + Math.floor(i / 2) * 200;
    const c = panel(f, "Template " + name, x, y, 440, 170);
    text(c, name, 20, 20, { size: 18, weight: 700, w: 400 });
    text(c, purpose, 20, 50, { size: 14, color: K.mut, lh: 22, w: 400 });
    chip(c, iso, 20, 118);
    chip(c, when, 20 + iso.length * 8 + 28, 118);
  });
  text(f, "Inputs, defaults and the isolation each task needs: the Tasks guide.", 0, 900, { size: 14, color: K.mut, w: W, align: "CENTER" });
  return f;
}
