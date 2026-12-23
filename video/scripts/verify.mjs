#!/usr/bin/env node
// The one definition of "a good video": checks a finished build against its timeline and a set of budgets. The e2e
// tests and the CI `checks` job both use it, so they cannot disagree.
//
//   node scripts/verify.mjs out/<name>/<name>.mp4 [--timeline out/.work/timeline.json] [--max-mb 10] [--max-seconds 90]
//                                          [--loudness -16] [--loudness-tolerance 3] [--no-audio]
// Exit 0 when every check passes; otherwise prints each failure and exits 1. As a library: verifyVideo(file, options).
//
// Checks: video stream with the timeline's frame size (when given); duration within 1 s of the timeline's total; an audio
// stream, with integrated loudness near the target; no black frames (any span of half a second or more); the
// caption file next to the video parses and has one entry per cue; the poster and hero GIF exist and are not blank;
// the file is within the size and duration budgets.
import {execFileSync, spawnSync} from 'node:child_process';
import {existsSync, readFileSync, statSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import {checkLook} from './check-look.mjs';

const probe = (file, entries, select) =>
  JSON.parse(execFileSync('ffprobe', ['-v', 'error', ...(select ? ['-select_streams', select] : []), '-show_entries', entries, '-of', 'json', file]).toString());

/**
 * Integrated loudness (LUFS), loudness range (LU) and true peak (dBTP) of a file's audio, or null when it has none.
 * The range and peak are facts for comparing builds, not checks.
 */
export function loudnessStats(file) {
  const r = spawnSync('ffmpeg', ['-nostdin', '-hide_banner', '-i', file, '-vn', '-af', 'ebur128=peak=true:framelog=quiet', '-f', 'null', '-'], {encoding: 'utf8'});
  const m = r.stderr.match(/Integrated loudness:\s*\n\s*I:\s*(-?[\d.]+) LUFS/);
  if (!m) return null;
  const range = r.stderr.match(/Loudness range:\s*\n\s*LRA:\s*(-?[\d.]+) LU/);
  const peak = r.stderr.match(/True peak:\s*\n\s*Peak:\s*(-?[\d.]+) dBFS/);
  return {lufs: Number(m[1]), lra: range ? Number(range[1]) : null, truePeak: peak ? Number(peak[1]) : null};
}

/** Integrated loudness (LUFS) of a file's audio, or null when it has none. */
export function loudness(file) {
  return loudnessStats(file)?.lufs ?? null;
}

/** Spans of black longer than half a second, as [start, end] seconds. */
export function blackSpans(file) {
  const r = spawnSync('ffmpeg', ['-nostdin', '-hide_banner', '-i', file, '-an', '-vf', 'blackdetect=d=0.5:pic_th=0.98:pix_th=0.02', '-f', 'null', '-'], {encoding: 'utf8'});
  return [...r.stderr.matchAll(/black_start:([\d.]+) black_end:([\d.]+)/g)].map((m) => [Number(m[1]), Number(m[2])]);
}

/**
 * How much of an image is edges (0 to 1): text, shapes, a laptop. A plain backdrop, a fade, or a flat colour has none, so
 * a slide with one sentence on it still scores above a blank frame.
 */
export function edgeFraction(file) {
  // A GIF starts on a fade, so look a second in.
  const seek = file.endsWith('.gif') ? ['-ss', '1'] : [];
  const r = spawnSync('ffmpeg', ['-nostdin', '-v', 'error', ...seek, '-i', file, '-vf', 'scale=480:-2,format=gray,edgedetect=low=0.08:high=0.25', '-frames:v', '1', '-f', 'rawvideo', 'pipe:1'], {maxBuffer: 8 << 20});
  const px = r.stdout;
  if (!px || px.length < 100) return 0;
  let edges = 0;
  for (const v of px) if (v > 128) edges++;
  return edges / px.length;
}

/** True when an image is not blank: it has some edges (a single line of text is enough). */
export const notBlank = (file) => edgeFraction(file) > 0.0004;

export function parseSrt(text) {
  return text.trim() ? text.trim().split(/\n\s*\n/).map((block) => {
    const [n, time, ...lines] = block.split('\n');
    const m = time?.match(/^(\d\d):(\d\d):(\d\d),(\d{3}) --> (\d\d):(\d\d):(\d\d),(\d{3})$/);
    if (!m || !lines.length) throw new Error(`bad caption block: ${block.slice(0, 40)}`);
    const t = (a) => Number(a[0]) * 3600 + Number(a[1]) * 60 + Number(a[2]) + Number(a[3]) / 1000;
    return {n: Number(n), start: t(m.slice(1, 5)), end: t(m.slice(5, 9)), text: lines.join(' ')};
  }) : [];
}

export function verifyVideo(file, {timeline, maxMB, maxSeconds, loudnessTarget = -16, loudnessTolerance = 3, audio = true} = {}) {
  const failures = [];
  const fail = (msg) => failures.push(msg);
  if (!existsSync(file)) return {failures: [`${file} does not exist`], facts: {}};
  const base = file.replace(/\.mp4$/, '');
  const facts = {file, bytes: statSync(file).size};

  const v = probe(file, 'stream=width,height,codec_name', 'v:0').streams?.[0];
  if (!v) fail('no video stream');
  else {
    facts.width = v.width;
    facts.height = v.height;
    if (timeline?.format && (v.width !== timeline.format.width || v.height !== timeline.format.height)) fail(`frame is ${v.width}x${v.height}, expected ${timeline.format.width}x${timeline.format.height}`);
  }
  const duration = Number(probe(file, 'format=duration').format.duration);
  facts.seconds = Math.round(duration * 10) / 10;
  if (duration > 0) facts.kbps = Math.round((facts.bytes * 8) / duration / 1000);
  if (timeline && Math.abs(duration - timeline.total) > 1) fail(`duration ${duration.toFixed(1)} s is not within 1 s of the timeline's ${timeline.total} s`);
  if (maxSeconds && duration > maxSeconds) fail(`duration ${duration.toFixed(1)} s exceeds the ${maxSeconds} s budget`);
  if (maxMB && facts.bytes > maxMB * 1024 * 1024) fail(`size ${(facts.bytes / 1048576).toFixed(1)} MB exceeds the ${maxMB} MB budget`);

  if (audio) {
    const a = probe(file, 'stream=codec_name', 'a:0').streams?.[0];
    if (!a) fail('no audio stream');
    else {
      const stats = loudnessStats(file);
      const lufs = stats?.lufs ?? null;
      facts.lufs = lufs;
      if (stats) {
        facts.lra = stats.lra;
        facts.truePeak = stats.truePeak;
      }
      if (lufs === null) fail('could not measure loudness');
      else if (Math.abs(lufs - loudnessTarget) > loudnessTolerance) fail(`loudness ${lufs} LUFS is more than ${loudnessTolerance} LU from ${loudnessTarget}`);
    }
  }
  // Any half second of black is a bug (the fades at the ends are 0.25 s, through the backdrop, and never register).
  const black = blackSpans(file);
  if (black.length) fail(`black frames at ${black.map(([s, e]) => `${s.toFixed(1)}-${e.toFixed(1)} s`).join(', ')}`);

  // Look checks (scripts/check-look.mjs): the drawn Fleet panel is its card colour.
  if (timeline?.scenes?.fleet) {
    for (const r of checkLook(file, timeline)) if (!r.ok) fail(`${r.name}: ${r.detail}`);
  }

  const srt = `${base}.srt`;
  if (existsSync(srt)) {
    try {
      const entries = parseSrt(readFileSync(srt, 'utf8'));
      facts.captions = entries.length;
      const cues = timeline ? Object.values(timeline.scenes).reduce((n, s) => n + s.cues.length, 0) : null;
      if (cues !== null && entries.length !== cues) fail(`${entries.length} captions for ${cues} cues`);
      if (entries.some((c) => c.end <= c.start)) fail('a caption ends before it starts');
    } catch (e) {
      fail(`captions: ${e.message}`);
    }
  } else fail(`no caption file ${srt}`);
  for (const [suffix, what] of [['-poster.png', 'poster'], ['-hero.gif', 'hero GIF']]) {
    const f = `${base}${suffix}`;
    if (!existsSync(f)) fail(`no ${what} (${f})`);
    else if (!notBlank(f)) fail(`the ${what} is blank`);
  }
  return {failures, facts};
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const args = process.argv.slice(2);
  const opt = (name) => (args.includes(name) ? args[args.indexOf(name) + 1] : undefined);
  const file = args.find((a) => !a.startsWith('--') && a !== opt('--timeline') && a !== opt('--max-mb') && a !== opt('--max-seconds') && a !== opt('--loudness') && a !== opt('--loudness-tolerance'));
  if (!file) {
    console.error('usage: node scripts/verify.mjs <video.mp4> [--timeline out/.work/timeline.json] [--max-mb N] [--max-seconds N] [--no-audio]');
    process.exit(2);
  }
  const timelinePath = opt('--timeline');
  const {failures, facts} = verifyVideo(file, {
    timeline: timelinePath ? JSON.parse(readFileSync(timelinePath, 'utf8')) : undefined,
    maxMB: opt('--max-mb') && Number(opt('--max-mb')),
    maxSeconds: opt('--max-seconds') && Number(opt('--max-seconds')),
    loudnessTarget: opt('--loudness') ? Number(opt('--loudness')) : -16,
    loudnessTolerance: opt('--loudness-tolerance') ? Number(opt('--loudness-tolerance')) : 3,
    audio: !args.includes('--no-audio'),
  });
  console.log(JSON.stringify(facts));
  if (failures.length) {
    console.error(failures.map((f) => `  FAIL ${f}`).join('\n'));
    process.exit(1);
  }
  console.log('ok');
}
