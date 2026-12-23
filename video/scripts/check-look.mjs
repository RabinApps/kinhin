#!/usr/bin/env node
// Look checks for a finished build: pixel checks at fixed places in the frames, read from the timeline. They catch what
// the structural checks in verify.mjs cannot, such as a panel drawn in the wrong colour.
//
//   node scripts/check-look.mjs out/<name>/<name>.mp4 [--timeline out/.work/timeline.json]
// Exit 0 when every look check passes; otherwise prints each failure and exits 1.
//
// Checks (frames are 1920x1080; positions are in frame pixels):
//   fleet-panel  the drawn Fleet panel's margin is its card colour (not the backdrop's)
import {execFileSync} from 'node:child_process';
import {existsSync, readFileSync} from 'node:fs';
import {fileURLToPath} from 'node:url';

/** Average RGB of a rectangle in a frame at time t (seconds), as [r, g, b]. */
export function averageRgb(file, t, {x, y, w, h}) {
  const out = execFileSync('ffmpeg', [
    '-v', 'error', '-ss', String(t), '-i', file, '-frames:v', '1',
    '-vf', `crop=${w}:${h}:${x}:${y},scale=1:1:flags=area`, '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-',
  ], {maxBuffer: 1 << 20});
  if (out.length < 3) throw new Error(`no pixel at ${t}s in ${file}`);
  return [out[0], out[1], out[2]];
}

/** The largest per-channel difference between two colours. */
export const colourGap = (a, b) => Math.max(...a.map((v, i) => Math.abs(v - b[i])));

// The drawn Fleet panel (scenes/fleet.tsx): a point in its margin, left of the rows, is the panel's card colour. The
// check reads a moment after the panel has faded in, so it is the panel's own colour and not the backdrop's.
const PANEL_MARGIN = {x: 296, y: 496, w: 10, h: 10}; // a 10 px block: ffmpeg's crop fails on a 1 px one
const PANEL_CARD = [13, 16, 25]; // the theme's card colour (video/themes/kinhin-site.json, colors.card)
const MAX_GAP = 16;

/** Look checks for a build. Returns {name, ok, detail} for each check. */
export function checkLook(file, timeline) {
  const fleet = timeline?.scenes?.fleet;
  if (!fleet) return [{name: 'fleet-panel', ok: false, detail: 'no fleet scene in the timeline'}];
  const cover = averageRgb(file, fleet.start + 3, PANEL_MARGIN);
  const gap = colourGap(cover, PANEL_CARD);
  const hex = (c) => '#' + c.map((v) => v.toString(16).padStart(2, '0')).join('');
  return [{name: 'fleet-panel', ok: gap <= MAX_GAP, detail: `panel ${hex(cover)} vs card ${hex(PANEL_CARD)}, gap ${gap} (max ${MAX_GAP})`}];
}

const isMain = process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1];
if (isMain) {
  const args = process.argv.slice(2);
  const file = args.find((a) => !a.startsWith('--'));
  const tIdx = args.indexOf('--timeline');
  const timelinePath = tIdx >= 0 ? args[tIdx + 1] : 'out/.work/timeline.json';
  if (!file) {
    console.error('usage: check-look.mjs <video.mp4> [--timeline out/.work/timeline.json]');
    process.exit(2);
  }
  const timeline = existsSync(timelinePath) ? JSON.parse(readFileSync(timelinePath, 'utf8')) : undefined;
  const results = checkLook(file, timeline);
  for (const r of results) console.log(`${r.ok ? 'ok  ' : 'FAIL'} ${r.name}: ${r.detail}`);
  process.exit(results.every((r) => r.ok) ? 0 : 1);
}
