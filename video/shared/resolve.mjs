// Resolves a project's look: the named theme with the project's overrides on top, and the output format.
// Plain JavaScript with no Node APIs, so the Node scripts and the Motion Canvas scenes (in the browser) share it.

export const FORMATS = {
  '16:9': {width: 1920, height: 1080, label: 'YouTube, the web, a site hero'},
  '9:16': {width: 1080, height: 1920, label: 'Shorts, Reels, TikTok'},
  '4:5': {width: 1080, height: 1350, label: 'Instagram and LinkedIn feeds'},
  '1:1': {width: 1080, height: 1080, label: 'Square'},
};

// The scene types and how long each one's animation lasts at least (seconds) when a scene gives no `minLength`.
// `designWidth` is how wide a canvas scene's content is in narrow (portrait and square) frames, in design pixels: the
// scene is scaled so that width fills the frame.
export const SCENE_TYPES = {
  title: {kind: 'canvas', minLength: 4.2, designWidth: 1100},
  statement: {kind: 'canvas', minLength: 3, designWidth: 1500},
  queue: {kind: 'canvas', minLength: 7.9, designWidth: 1100},
  parallel: {kind: 'canvas', minLength: 4.6, designWidth: 1350},
  map: {kind: 'canvas', minLength: 6, designWidth: 1700},
  iso: {kind: 'canvas', minLength: 5, designWidth: 1700},
  fleet: {kind: 'canvas', minLength: 6, designWidth: 1500},
  diagram: {kind: 'canvas', minLength: 5, designWidth: 1920},
  outro: {kind: 'canvas', minLength: 5.8, designWidth: 1300},
  stats: {kind: 'canvas', minLength: 4.5, designWidth: 1100},
  steps: {kind: 'canvas', minLength: 5, designWidth: 1560},
  code: {kind: 'canvas', minLength: 6, designWidth: 1640},
  compare: {kind: 'canvas', minLength: 6, designWidth: 1560},
  device: {kind: 'clip', minLength: 0},
  terminal: {kind: 'clip', minLength: 0},
  split: {kind: 'clip', minLength: 0},
};

/**
 * The scene types whose narration is burned in together, each group in the placement that suits it: the laptop scenes, the window
 * scenes, and every drawn scene (a new scene type is a drawn one unless it says `kind: 'clip'`, so it is never left out).
 */
export const CAPTION_GROUPS = [['device'], ['terminal', 'split'], Object.keys(SCENE_TYPES).filter((t) => SCENE_TYPES[t].kind === 'canvas')];

// How one scene hands over to the next. `fade` (the default) dips through the backdrop colour; the others are ffmpeg `xfade`
// transitions centred on the cut, so the scenes and the voice keep their places. A project's `transition` is the default
// for every cut; a scene's own `transition` is how it comes in from the scene before it.
export const TRANSITIONS = {
  fade: {xfade: null, description: 'dip through the backdrop colour (the default)'},
  dissolve: {xfade: 'dissolve', description: 'cross-dissolve'},
  push: {xfade: 'slideleft', description: 'the next scene pushes the last one out to the left'},
  slide: {xfade: 'slideup', description: 'the next scene slides up over the last one'},
  wipe: {xfade: 'wipeleft', description: 'a hard-edged wipe from the right'},
  circle: {xfade: 'circleopen', description: 'the next scene opens from the middle in a circle'},
};
export const TRANSITION_LENGTH = 0.5;

// The most characters each on-screen text of a scene may have (a list prop counts each item; `facts` counts the joined row).
// The scene wraps and shrinks what it is given (src/stage.ts fitText), but a text this long stops being readable on one
// slide, so a project over the limit fails the build and asks for a shorter line or another slide.
export const TEXT_LIMITS = {
  title: {title: 40, subtitle: 60},
  statement: {text: 90, sub: 80},
  outro: {line: 90, url: 60, facts: 100},
  steps: {title: 60, steps: 60},
  compare: {'left.title': 40, 'right.title': 40, 'left.items': 60, 'right.items': 60},
};

export function deepMerge(base, extra) {
  if (extra === undefined || extra === null) return base;
  if (typeof base !== 'object' || base === null || Array.isArray(base)) return extra;
  const out = {...base};
  for (const [key, value] of Object.entries(extra)) {
    if (key === '__proto__' || key === 'constructor' || key === 'prototype') continue;
    out[key] = key in base && typeof value === 'object' && value !== null && !Array.isArray(value) ? deepMerge(base[key], value) : value;
  }
  return out;
}

// ---- Themes -----------------------------------------------------------------------------------------------------------

const THEME_HEX = /^#[0-9a-f]{6}$/i;
const THEME_NAME = /^[a-z0-9][a-z0-9_-]*$/i;

/** What is missing or wrong in a finished theme (every colour, the font, the backdrop, the device look and the captions), in words. */
export function validateTheme(t) {
  const problems = [];
  const object = (v) => typeof v === 'object' && v !== null && !Array.isArray(v);
  const hex = (path, v) => { if (!THEME_HEX.test(v ?? '')) problems.push(`${path} must be a colour like #1a2b3c`); };
  if (!object(t)) return ['a theme must be an object'];
  if (!object(t.font) || typeof t.font.family !== 'string' || !t.font.family) problems.push('font.family is missing');
  else if (typeof t.font.fallback !== 'string' || !t.font.fallback) problems.push('font.fallback is missing (for example "Helvetica, Arial, sans-serif")');
  if (!object(t.colors)) problems.push('colors is missing');
  else for (const k of ['ink', 'muted', 'paper', 'accent', 'card', 'track', 'line']) hex(`colors.${k}`, t.colors[k]);
  if (!object(t.background)) problems.push('background is missing');
  else for (const k of ['from', 'to']) hex(`background.${k}`, t.background[k]);
  if (!object(t.device)) problems.push('device is missing');
  else {
    for (const k of ['lid', 'baseFrom', 'baseTo', 'thumb', 'windowBar', 'windowBody']) hex(`device.${k}`, t.device[k]);
    if (!object(t.device.wallpaper)) problems.push('device.wallpaper is missing');
    else for (const k of ['from', 'to']) hex(`device.wallpaper.${k}`, t.device.wallpaper[k]);
    if (!(t.device.shadow > 0 && t.device.shadow < 1)) problems.push('device.shadow must be a number between 0 and 1');
    if (!['light', 'dark'].includes(t.device.terminal)) problems.push('device.terminal must be "light" or "dark"');
  }
  if (!object(t.caption)) problems.push('caption is missing');
  else {
    hex('caption.text', t.caption.text);
    hex('caption.outline', t.caption.outline);
    if (!(t.caption.size > 0)) problems.push('caption.size must be a number above 0');
  }
  return problems;
}

/**
 * The themes a build can use: the built-in ones plus the user's own (`user` is an object of file name -> theme). A user theme
 * may name another theme in `extends` (a built-in or another of the user's) and then only needs the values it changes; without
 * `extends` it must be complete. A user theme with a built-in's name replaces that one. Every problem is reported together.
 */
export function buildThemes(builtIn, user = {}) {
  const problems = [];
  const own = {};
  for (const [name, theme] of Object.entries(user)) {
    if (!THEME_NAME.test(name)) problems.push(`theme "${name}": use letters, digits, - and _ in the file name`);
    else own[name] = theme;
  }
  const done = {};
  const busy = [];
  const available = () => [...new Set([...Object.keys(builtIn), ...Object.keys(own)])].sort().join(', ');

  const resolve = (name) => {
    if (name in done) return done[name];
    const theme = own[name];
    if (typeof theme !== 'object' || theme === null || Array.isArray(theme)) throw new Error(`theme "${name}" must be an object`);
    if (busy.includes(name)) throw new Error(`theme "${name}": "extends" goes in a circle (${[...busy, name].join(' -> ')})`);
    busy.push(name);
    const {extends: parent, ...changes} = theme;
    let base = {};
    if (parent !== undefined) {
      if (typeof parent !== 'string' || !parent) throw new Error(`theme "${name}": "extends" must name a theme`);
      if (parent === name) {
        // `paper` extending `paper` means: the built-in paper, with these changes.
        if (!(parent in builtIn)) throw new Error(`theme "${name}": "extends" names itself, and there is no built-in theme with that name`);
        base = builtIn[parent];
      } else if (parent in own) base = resolve(parent);
      else if (parent in builtIn) base = builtIn[parent];
      else throw new Error(`theme "${name}": extends "${parent}", which does not exist (available: ${available()})`);
    }
    busy.pop();
    const merged = {...deepMerge(base, changes), name};
    const missing = validateTheme(merged);
    if (missing.length) {
      const hint = parent === undefined ? ' (add "extends": "paper" to start from a built-in theme and change only what you want)' : '';
      throw new Error(`theme "${name}": ${missing.join('; ')}${hint}`);
    }
    return (done[name] = merged);
  };

  for (const name of Object.keys(own)) {
    try {
      resolve(name);
    } catch (e) {
      problems.push(e.message);
      busy.length = 0;
    }
  }
  if (problems.length) throw new Error(problems.join('\n'));
  return {...builtIn, ...done};
}

/** The theme named `name` (from `themes`, an object of name -> theme) with `overrides` merged on top. */
export function resolveTheme(themes, name, overrides = {}) {
  const theme = themes[name ?? 'paper'];
  if (!theme) {
    throw new Error(`unknown theme "${name}" (available: ${Object.keys(themes).sort().join(', ')}; add your own as .kinhin/videos/themes/${name}.json in your repository)`);
  }
  const merged = deepMerge(theme, overrides);
  const family = merged.font.family;
  return {...merged, font: {...merged.font, css: `${quote(family)}, ${merged.font.fallback}`}};
}

const quote = (family) => (/^[\w-]+$/.test(family) ? family : `"${family}"`);

export function resolveFormat(name = '16:9') {
  const format = FORMATS[name];
  if (!format) throw new Error(`unknown format "${name}" (available: ${Object.keys(FORMATS).join(', ')})`);
  return {name, ...format};
}

/**
 * Scale from the 1920x1080 design space to a format's frame. Landscape frames fit the whole design; narrow frames
 * (portrait and square) fit `designWidth` (default 1700: the widest content) by width, so the content fills the frame
 * instead of floating in it. The frame scripts (laptop, terminal window) use the default.
 */
export const fitScale = (format, designWidth = 1700) =>
  !isNarrow(format) ? Math.min(format.width / 1920, format.height / 1080) : format.width / designWidth;

// ---- Captions ---------------------------------------------------------------------------------------------------------

/** The caption looks a project can pick with `captions.style` (or `--caption-style`). */
export const CAPTION_STYLES = {
  outline: {border: 'outline', description: 'text with a contrasting outline (the default)'},
  box: {border: 'box', description: 'text on a semi-transparent box'},
  shadow: {border: 'shadow', description: 'text with a soft drop shadow, no outline'},
  bold: {border: 'outline', bold: true, size: 1.25, description: 'larger, bold text with an outline'},
  minimal: {border: 'none', size: 0.85, description: 'small, plain text'},
  karaoke: {border: 'outline', bold: true, size: 1.15, karaoke: true, description: 'bold outlined text whose words light up as they are spoken'},
};
export const CAPTION_POSITIONS = ['auto', 'bottom', 'top', 'middle'];
const HEX = /^#[0-9a-f]{6}([0-9a-f]{2})?$/i;

/** What is wrong with a project's "captions" block, in words. */
export function validateCaptions(cfg) {
  const problems = [];
  if (cfg === undefined) return problems;
  if (typeof cfg !== 'object' || cfg === null || Array.isArray(cfg)) return ['"captions" must be an object'];
  const formatList = Array.isArray(cfg.burn) && cfg.burn.every((f) => typeof f === 'string' && f in FORMATS);
  if ('burn' in cfg && typeof cfg.burn !== 'boolean' && !formatList) problems.push(`captions.burn must be true or false, or the formats to burn them in, such as ["9:16", "1:1"] (${Object.keys(FORMATS).join(', ')})`);
  if ('sidecar' in cfg && typeof cfg.sidecar !== 'boolean') problems.push('captions.sidecar must be true or false');
  if ('style' in cfg && !(cfg.style in CAPTION_STYLES)) problems.push(`captions.style "${cfg.style}" is not one of ${Object.keys(CAPTION_STYLES).join(', ')}`);
  if ('position' in cfg && !CAPTION_POSITIONS.includes(cfg.position)) problems.push(`captions.position "${cfg.position}" is not one of ${CAPTION_POSITIONS.join(', ')}`);
  if ('scenes' in cfg && !(cfg.scenes === 'clips' || cfg.scenes === 'all' || (Array.isArray(cfg.scenes) && cfg.scenes.every((x) => typeof x === 'string')))) problems.push('captions.scenes must be "clips", "all" or a list of scene ids');
  if ('size' in cfg && !(typeof cfg.size === 'number' && cfg.size > 0 && cfg.size <= 3)) problems.push('captions.size must be a number above 0 and up to 3 (a multiplier)');
  for (const k of ['color', 'outlineColor', 'boxColor', 'highlightColor']) if (k in cfg && !HEX.test(cfg[k])) problems.push(`captions.${k} must be a hex colour like #ffffff (or #000000b3 with opacity)`);
  return problems;
}

/** `#rrggbb` or `#rrggbbaa` as libass's `&HAABBGGRR&` (its alpha is inverted: 00 is opaque). */
export function assColor(hex) {
  const h = hex.replace('#', '');
  const alpha = h.length === 8 ? 255 - parseInt(h.slice(6, 8), 16) : 0;
  const hh = (n) => n.toString(16).padStart(2, '0').toUpperCase();
  return `&H${hh(alpha)}${h.slice(4, 6)}${h.slice(2, 4)}${h.slice(0, 2)}&`.toUpperCase();
}

/**
 * The caption settings a build uses. Later wins: the theme's caption look, the adapter's "captions", the project's
 * "captions", then the environment (VIDEO_CAPTIONS=on|off|all, VIDEO_CAPTION_STYLE, CAPTION_SCENES, and the older
 * NO_CAPTIONS). `burn: false` leaves the picture clean; the caption file for a player (out/<name>.srt) is written either way.
 * `burn` may also be a list of formats (`["9:16", "1:1"]`): burned in those formats, clean in the others. `format` is the
 * output format's name, 16:9 by default.
 */
export function resolveCaptions({theme, project = {}, adapter = {}, env = {}, format = '16:9'}) {
  const cfg = deepMerge(deepMerge({}, adapter.captions ?? {}), project.captions ?? {});
  const problems = [...validateCaptions(adapter.captions), ...validateCaptions(project.captions)];
  if (problems.length) throw new Error(problems.join('; '));
  let burn = Array.isArray(cfg.burn) ? cfg.burn.includes(format) : cfg.burn ?? true;
  let scenes = cfg.scenes ?? 'clips';
  const mode = (env.VIDEO_CAPTIONS || '').toLowerCase();
  if (mode && !['on', 'off', 'all'].includes(mode)) throw new Error(`VIDEO_CAPTIONS must be on, off or all, not "${env.VIDEO_CAPTIONS}"`);
  if (env.NO_CAPTIONS || mode === 'off') burn = false;
  if (mode === 'on') burn = true;
  if (mode === 'all') {
    burn = true;
    scenes = 'all';
  }
  if (env.CAPTION_SCENES) scenes = env.CAPTION_SCENES.split(',');
  const style = env.VIDEO_CAPTION_STYLE || cfg.style || (theme.caption.box ? 'box' : 'outline');
  if (!(style in CAPTION_STYLES)) throw new Error(`unknown caption style "${style}" (${Object.keys(CAPTION_STYLES).join(', ')})`);
  const preset = CAPTION_STYLES[style];
  return {
    burn,
    scenes,
    style,
    border: preset.border,
    bold: cfg.bold ?? preset.bold ?? false,
    scale: (cfg.size ?? 1) * (preset.size ?? 1),
    position: cfg.position ?? 'auto',
    font: cfg.font ?? theme.font.family,
    text: cfg.color ?? theme.caption.text,
    outline: cfg.outlineColor ?? theme.caption.outline,
    box: cfg.boxColor ?? theme.caption.boxColor ?? '#000000b3',
    karaoke: preset.karaoke ?? false,
    highlight: cfg.highlightColor ?? cfg.color ?? theme.caption.text, // spoken words; the unspoken ones are this text colour, dimmed
    sidecar: cfg.sidecar !== false,
  };
}

// ---- Music ------------------------------------------------------------------------------------------------------------

const normalizeMusic = (x) => (x === false ? {enabled: false} : x === true || x === undefined || x === null ? {} : typeof x === 'string' ? {track: x} : x);

/** What is wrong with a "music" setting (false, a track name or path, or an object), in words. */
export function validateMusic(raw) {
  const problems = [];
  if (raw === undefined || typeof raw === 'boolean' || typeof raw === 'string') return problems;
  if (typeof raw !== 'object' || raw === null || Array.isArray(raw)) return ['"music" must be false, a track, or an object'];
  if ('enabled' in raw && typeof raw.enabled !== 'boolean') problems.push('music.enabled must be true or false');
  if ('track' in raw && (typeof raw.track !== 'string' || !raw.track)) problems.push('music.track must be a catalog name, a file path or an https URL');
  if (typeof raw.track === 'string' && /^https?:\/\//.test(raw.track)) {
    if (!raw.track.startsWith('https://')) problems.push('music.track: a URL must be https');
    if (!/^[0-9a-f]{64}$/i.test(raw.sha256 ?? '')) problems.push('music.sha256 (64 hex digits) is required with a URL, so the file is checked');
  }
  if ('sha256' in raw && !/^[0-9a-f]{64}$/i.test(raw.sha256)) problems.push('music.sha256 must be 64 hex digits');
  if ('volume' in raw && !(typeof raw.volume === 'number' && raw.volume >= 0 && raw.volume <= 1.5)) problems.push('music.volume must be a number from 0 to 1.5');
  for (const k of ['fadeIn', 'fadeOut']) if (k in raw && !(typeof raw[k] === 'number' && raw[k] >= 0 && raw[k] <= 30)) problems.push(`music.${k} must be seconds from 0 to 30`);
  if ('start' in raw && !(typeof raw.start === 'number' && raw.start >= 0)) problems.push('music.start must be seconds into the track, 0 or more');
  for (const k of ['duck', 'loop']) if (k in raw && typeof raw[k] !== 'boolean') problems.push(`music.${k} must be true or false`);
  if ('credit' in raw && typeof raw.credit !== 'string') problems.push('music.credit must be text');
  return problems;
}

/**
 * The music a build uses. Later wins: the adapter's "music", the project's, then the environment (VIDEO_MUSIC = a track,
 * a path, or off; VIDEO_MUSIC_VOLUME; and the older NO_MUSIC). A project's `"music": false` turns off what an adapter
 * selects. With no track selected there is no music. `credit` is written next to the video when a track has one.
 */
export function resolveMusic({project = {}, adapter = {}, env = {}}) {
  const problems = [...validateMusic(adapter.music), ...validateMusic(project.music)];
  if (problems.length) throw new Error(problems.join('; '));
  const cfg = deepMerge(deepMerge({}, normalizeMusic(adapter.music)), normalizeMusic(project.music));
  let enabled = cfg.enabled !== false;
  let track = cfg.track;
  let sha256 = cfg.sha256;
  const mode = (env.VIDEO_MUSIC ?? '').trim();
  if (env.NO_MUSIC || ['off', 'none', 'false'].includes(mode.toLowerCase())) enabled = false;
  else if (mode) {
    track = mode;
    enabled = true;
    if (/^https?:\/\//.test(mode)) sha256 = env.VIDEO_MUSIC_SHA256 || undefined;
  }
  if (/^https?:\/\//.test(track ?? '') && !/^[0-9a-f]{64}$/i.test(sha256 ?? '')) throw new Error('a music URL needs its sha256 (music.sha256, or VIDEO_MUSIC_SHA256), so the file is checked');
  let volume = cfg.volume ?? 0.35;
  if (env.VIDEO_MUSIC_VOLUME) {
    volume = Number(env.VIDEO_MUSIC_VOLUME);
    if (!(volume >= 0 && volume <= 1.5)) throw new Error('VIDEO_MUSIC_VOLUME must be a number from 0 to 1.5');
  }
  return {enabled: enabled && !!track, track: track ?? null, sha256: sha256 ?? null, volume, duck: cfg.duck ?? true, fadeIn: cfg.fadeIn ?? 2, fadeOut: cfg.fadeOut ?? 3, start: cfg.start ?? 0, loop: cfg.loop ?? true, credit: cfg.credit ?? null};
}

/** True for portrait and square frames, which get their own layouts. */
export const isNarrow = (format) => format.width / format.height < 1.2;

const isUnit = (v) => typeof v === 'number' && v >= 0 && v <= 1;
const point = (v) => Array.isArray(v) && v.length === 2 && v.every(isUnit);
// A point or a box may be the name of one of the clip's `targets` in its adapter (checked when the video is validated and built).
const isName = (v) => typeof v === 'string' && v.length > 0;
const isObject = (v) => typeof v === 'object' && v !== null && !Array.isArray(v);

/** What is wrong with a clip scene's `camera`, `focus`, `cursor` and `autoZoom` props, in words ("" for the place if the scene is fine). */
export function validateCamera(props, where) {
  const problems = [];
  const {camera, focus, cursor, autoZoom} = props ?? {};
  if (autoZoom !== undefined) {
    if (camera !== undefined) problems.push(`${where}: "autoZoom" and "camera" both move the camera; keep one`);
    if (autoZoom !== true && !isObject(autoZoom)) problems.push(`${where}: "autoZoom" must be true, or { zoom, lead, hold, gap, reach }`);
    else if (isObject(autoZoom)) {
      if ('zoom' in autoZoom && !(typeof autoZoom.zoom === 'number' && autoZoom.zoom >= 1 && autoZoom.zoom <= 4)) problems.push(`${where}: autoZoom.zoom must be a number from 1 to 4`);
      for (const key of ['lead', 'hold', 'gap', 'reach']) {
        if (key in autoZoom && !(typeof autoZoom[key] === 'number' && autoZoom[key] >= 0)) problems.push(`${where}: autoZoom.${key} must be seconds (or a fraction of the picture, for reach), 0 or more`);
      }
      // Only these settings are read; anything else (such as move, which is the camera's own) is named rather than passed on.
      const known = ['zoom', 'lead', 'hold', 'gap', 'reach'];
      for (const key of Object.keys(autoZoom).filter((k) => !known.includes(k))) problems.push(`${where}: autoZoom.${key} is not a setting; use ${known.join(', ')}`);
    }
  }
  const times = (list, name) => {
    let last = -1;
    for (const [i, k] of list.entries()) {
      if (!isObject(k)) continue; // reported by the caller, with what the entry should look like
      if (!(typeof k.at === 'number' && k.at >= 0)) problems.push(`${where}: ${name}[${i}].at must be seconds into the scene, 0 or more`);
      else if (k.at <= last) problems.push(`${where}: ${name}[${i}].at must be later than the one before it`);
      else last = k.at;
    }
  };
  if (camera !== undefined) {
    if (!Array.isArray(camera) || camera.length === 0) problems.push(`${where}: "camera" must be a list of keyframes: { at, zoom, to }`);
    else {
      times(camera, 'camera');
      for (const [i, k] of camera.entries()) {
        if (!isObject(k)) { problems.push(`${where}: camera[${i}] must be a keyframe: { at, zoom, to }`); continue; }
        if ('zoom' in k && !(typeof k.zoom === 'number' && k.zoom >= 1 && k.zoom <= 4)) problems.push(`${where}: camera[${i}].zoom must be a number from 1 to 4`);
        if ('to' in k && !point(k.to) && !isName(k.to)) problems.push(`${where}: camera[${i}].to must be [x, y], each from 0 to 1 (a point on the recording), or the name of a target`);
        if ('target' in k && !isName(k.target)) problems.push(`${where}: camera[${i}].target must be the name of a target of the clip`);
        if ('target' in k && 'to' in k) problems.push(`${where}: camera[${i}] has both "target" and "to"; give one`);
        if ('move' in k && !(typeof k.move === 'number' && k.move > 0 && k.move <= 5)) problems.push(`${where}: camera[${i}].move must be seconds above 0 and up to 5`);
      }
    }
  }
  if (focus !== undefined) {
    const list = Array.isArray(focus) ? focus : [focus];
    for (const [i, f] of list.entries()) {
      const name = Array.isArray(focus) ? `focus[${i}]` : 'focus';
      if (!isObject(f)) { problems.push(`${where}: ${name} must be { from, to, box }`); continue; }
      const box = f.box;
      if (!(typeof f?.from === 'number' && typeof f?.to === 'number' && f.from >= 0 && f.to > f.from)) problems.push(`${where}: ${name} needs "from" and "to" seconds, with "to" after "from"`);
      if (!isName(box) && !(Array.isArray(box) && box.length === 4 && box.every(isUnit) && box[2] > box[0] && box[3] > box[1])) problems.push(`${where}: ${name}.box must be [x0, y0, x1, y1], each from 0 to 1, with x1 > x0 and y1 > y0, or the name of a target`);
      if ('dim' in f && !(typeof f.dim === 'number' && f.dim > 0 && f.dim <= 0.9)) problems.push(`${where}: ${name}.dim must be a number above 0 and up to 0.9`);
    }
  }
  if (cursor !== undefined) {
    if (!Array.isArray(cursor) || cursor.length === 0) problems.push(`${where}: "cursor" must be a list of points: { at, to, click }`);
    else {
      times(cursor, 'cursor');
      for (const [i, k] of cursor.entries()) {
        if (!isObject(k)) { problems.push(`${where}: cursor[${i}] must be a point: { at, to, click }`); continue; }
        if (!point(k.to) && !isName(k.to)) problems.push(`${where}: cursor[${i}].to must be [x, y], each from 0 to 1 (a point on the recording), or the name of a target`);
        if ('click' in k && typeof k.click !== 'boolean') problems.push(`${where}: cursor[${i}].click must be true or false`);
      }
    }
  }
  return problems;
}

/** What is wrong with a clip's `speed`: a positive number, or a list of {until, speed} segments (source seconds from where the story starts; each speed 0.1 to 30). */
export function validateSpeed(props, where) {
  const problems = [];
  const {speed, ramp} = props ?? {};
  const rate = (v) => typeof v === 'number' && v >= 0.1 && v <= 30;
  // A constant speed has always been any positive number (a long time-lapse may be 60x); the limits are for a segment's speed.
  if (speed !== undefined && !Array.isArray(speed) && !(typeof speed === 'number' && speed > 0 && Number.isFinite(speed))) problems.push(`${where}: speed must be a positive number, or a list of { until, speed } segments`);
  if (Array.isArray(speed)) {
    if (speed.length === 0) problems.push(`${where}: "speed" must not be an empty list`);
    let last = 0;
    for (const [i, seg] of speed.entries()) {
      if (!isObject(seg)) { problems.push(`${where}: speed[${i}] must be a segment: { until, speed }`); continue; }
      if (!rate(seg.speed)) problems.push(`${where}: speed[${i}].speed must be a number from 0.1 to 30`);
      if (i === speed.length - 1) {
        if ('until' in seg) problems.push(`${where}: the last speed segment has no "until"; it runs to the end of the scene`);
      } else if (!(typeof seg.until === 'number' && seg.until > last)) problems.push(`${where}: speed[${i}].until must be source seconds, later than the segment before it`);
      else last = seg.until;
    }
  }
  if (ramp !== undefined && !(typeof ramp === 'number' && ramp >= 0 && ramp <= 2)) problems.push(`${where}: ramp must be seconds from 0 to 2`);
  if (ramp !== undefined && !Array.isArray(speed)) problems.push(`${where}: ramp only applies when speed is a list of segments`);
  return problems;
}

/**
 * Everything a recording's props can say about how it plays: the camera work and the speed, and for a panel of a split scene
 * (`panel`) a `delay` before it starts.
 */
export function validateClipSpec(props, where, {panel = false} = {}) {
  const problems = [...validateCamera(props, where), ...validateSpeed(props, where)];
  const delay = props?.delay;
  if (delay !== undefined && !panel) problems.push(`${where}: "delay" works on the panels of a split scene only`);
  else if (delay !== undefined && !(typeof delay === 'number' && delay >= 0 && delay <= 30)) problems.push(`${where}: delay must be seconds from 0 to 30`);
  return problems;
}

/** What is wrong with a `transition` value (a name from TRANSITIONS), in words. */
export function validateTransition(value, where) {
  return value === undefined || value in TRANSITIONS ? [] : [`${where}: transition "${value}" is not one of ${Object.keys(TRANSITIONS).join(', ')}`];
}

/**
 * The scenes named in `ids` (comma-separated, or a list), in the project's own order; all of them when `ids` is empty. Builds one or
 * two scenes for a quick preview (`--scene`); an id the project does not have is an error that lists the ones it has.
 */
export function selectScenes(scenes, ids) {
  const wanted = (Array.isArray(ids) ? ids : String(ids ?? '').split(',')).map((id) => String(id).trim()).filter(Boolean);
  if (!wanted.length) return scenes;
  const known = scenes.map((s) => s.id);
  const unknown = wanted.filter((id) => !known.includes(id));
  if (unknown.length) throw new Error(`no scene ${unknown.map((id) => `"${id}"`).join(', ')} in this video (its scenes: ${known.join(', ')})`);
  return scenes.filter((s) => wanted.includes(s.id));
}

/** Checks a project file and says what is wrong in words. */
export function validateProject(project) {
  const problems = [];
  if (!Array.isArray(project.scenes) || project.scenes.length === 0) problems.push('a project needs a "scenes" list');
  problems.push(...validateCaptions(project.captions), ...validateMusic(project.music), ...validateTransition(project.transition, 'the project'));
  const ids = new Set();
  for (const [i, scene] of (project.scenes ?? []).entries()) {
    const where = `scene ${i + 1}${scene.id ? ` ("${scene.id}")` : ''}`;
    if (!scene.id) problems.push(`${where} has no "id"`);
    else if (ids.has(scene.id)) problems.push(`${where}: the id is used twice`);
    ids.add(scene.id);
    if (!(scene.type in SCENE_TYPES)) problems.push(`${where}: unknown type "${scene.type}" (${Object.keys(SCENE_TYPES).join(', ')})`);
    if (!scene.narration && !scene.cues) problems.push(`${where} has neither "narration" nor "cues"`);
    problems.push(...validateTransition(scene.transition, where));
    if (scene.type === 'split') {
      for (const side of ['left', 'right']) {
        if (typeof scene.props?.[side] !== 'object' || scene.props[side] === null || Array.isArray(scene.props[side])) problems.push(`${where}: a split scene needs "${side}": { clip, ... }`);
        else problems.push(...validateClipSpec(scene.props[side], `${where}: ${side}`, {panel: true}));
      }
      if ('ratio' in (scene.props ?? {}) && !(typeof scene.props.ratio === 'number' && scene.props.ratio >= 0.3 && scene.props.ratio <= 0.7)) problems.push(`${where}: ratio must be a number from 0.3 to 0.7 (the left or top panel's share)`);
    } else if (SCENE_TYPES[scene.type]?.kind === 'clip') problems.push(...validateClipSpec(scene.props, where));
    else if (['camera', 'focus', 'cursor', 'autoZoom', 'ramp'].some((k) => k in (scene.props ?? {}))) problems.push(`${where}: "camera", "focus", "cursor" and "autoZoom" work on device, terminal and split scenes only`);
    for (const [key, max] of Object.entries(TEXT_LIMITS[scene.type] ?? {})) {
      // A key may name a nested prop with dots, such as "left.items".
      const value = key.split('.').reduce((node, part) => node?.[part], scene.props);
      const texts = key === 'facts' ? [(Array.isArray(value) ? value : []).join(' · ')] : Array.isArray(value) ? value : [value ?? ''];
      for (const text of texts) {
        if (typeof text === 'string' && text.length > max) problems.push(`${where}: "${key}" is ${text.length} characters, the limit is ${max}; shorten it or split it across slides`);
      }
    }
  }
  return problems;
}
