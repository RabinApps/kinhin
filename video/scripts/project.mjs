// Loads a video project: script/<name>.json (or .kinhin/videos/<name>.yml in your own repository: see VIDEO_SOURCE), its theme (video/themes/*.json,
// or your own in .kinhin/videos/themes/, plus the project's overrides) and format.
// Library for the other scripts; run it directly to inspect or to export the look to shell scripts:
//   node scripts/project.mjs            summary and validation
//   node scripts/project.mjs --adapter  print the project's adapter name (empty if none)
//   node scripts/project.mjs --env      shell variables for the ffmpeg scripts (eval "$(node scripts/project.mjs --env)")
// Env: VIDEO_PROJECT  project name (default "launch")   VIDEO_THEME / VIDEO_FORMAT / VIDEO_ADAPTER  override the project's choice
//      VIDEO_SOURCE  your repository: projects are read from <it>/.kinhin/videos/<name>.yml|.yaml|.json first, adapters from
//        <it>/.kinhin/videos/adapters/<name>/adapter.yml|.json, themes from <it>/.kinhin/videos/themes/, and local music files relative to it
//      VIDEO_CAPTIONS (on|off|all) / VIDEO_CAPTION_STYLE  override its captions
//      VIDEO_CLIPS  <clip>=<other>[,...]: show another clip of the adapter wherever the project names the first (the output name gets -<other>)
//      VIDEO_SCENES  comma-separated scene ids: build only those scenes (a preview; the output name gets -scene-<ids>)
import {existsSync, readFileSync, readdirSync} from 'node:fs';
import {dirname, join, resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
import {createRequire} from 'node:module';
import {SCENE_TYPES, buildThemes, fitScale, isNarrow, resolveCaptions, resolveFormat, resolveMusic, resolveTheme, selectScenes, validateProject} from '../shared/resolve.mjs';

export const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');

const CONFIG_EXTS = ['.yml', '.yaml', '.json'];
// Folders of .kinhin/videos/ that hold something other than video configs (saved music has .json provenance files).
const RESERVED_FOLDERS = new Set(['adapters', 'out', '.cache', 'fonts', 'music', 'themes']);

/** A user's repository (VIDEO_SOURCE) or null; its video configs live in <repo>/.kinhin/videos/. */
export const sourceDir = () => (process.env.VIDEO_SOURCE ? resolve(process.env.VIDEO_SOURCE) : null);
export const videosDir = () => (sourceDir() ? join(sourceDir(), '.kinhin', 'videos') : null);

// The YAML parser is loaded on first use, so a build or a check that reads only JSON (kinhin's own videos, the CI planner) runs
// with no packages installed.
let yamlParse;
function parseYaml(text, file) {
  if (!yamlParse) {
    try {
      yamlParse = createRequire(import.meta.url)('yaml').parse;
    } catch (e) {
      if (e.code !== 'MODULE_NOT_FOUND') throw e;
      throw new Error(`${file}: reading YAML needs the "yaml" package; run "npm ci" in ${root}`);
    }
  }
  return yamlParse(text);
}

/** Reads a YAML or JSON config file. */
export function readConfig(file) {
  const text = readFileSync(file, 'utf8');
  try {
    return file.endsWith('.json') ? JSON.parse(text) : (parseYaml(text, file) ?? {});
  } catch (e) {
    throw new Error(`${file}: ${e.message}`);
  }
}

const firstExisting = (base) => CONFIG_EXTS.map((e) => base + e).find(existsSync);

/** The names of the projects in <repo>/.kinhin/videos/ (subfolders count: "launch/short"; adapters/, music/, out/, .cache/ and fonts/ do not). */
export function listSourceProjects(dir = videosDir(), prefix = '') {
  if (!dir || !existsSync(dir)) return [];
  return readdirSync(dir, {withFileTypes: true}).flatMap((d) =>
    d.isDirectory() ? (prefix === '' && RESERVED_FOLDERS.has(d.name) ? [] : listSourceProjects(join(dir, d.name), `${prefix}${d.name}/`)) : CONFIG_EXTS.some((e) => d.name.endsWith(e)) ? [prefix + d.name.replace(/\.(ya?ml|json)$/, '')] : [],
  );
}

/** Finds an adapter's manifest: your repository's .kinhin/videos/adapters/<name>/ first, then video/adapters/<name>/. */
export function adapterFile(name) {
  const own = videosDir() && firstExisting(join(videosDir(), 'adapters', name, 'adapter'));
  return own ?? firstExisting(join(root, 'adapters', name, 'adapter'));
}

/** Finds a project file: a path, else <repo>/.kinhin/videos/<name>.yml|.yaml|.json, else video/script/<name>.json. */
export function projectFile(name) {
  if (CONFIG_EXTS.some((e) => name.endsWith(e))) return resolve(name);
  const found = (videosDir() && firstExisting(join(videosDir(), name))) || (existsSync(join(root, 'script', `${name}.json`)) ? join(root, 'script', `${name}.json`) : null);
  if (found) return found;
  const where = videosDir() ? `${videosDir()}/${name}.yml or ` : '';
  const have = listSourceProjects();
  throw new Error(`no video project "${name}" (${where}video/script/${name}.json${have.length ? `; in your repository: ${have.join(', ')}` : ''})`);
}

const builtInThemes = () => {
  const dir = join(root, 'themes');
  return Object.fromEntries(
    readdirSync(dir).filter((f) => f.endsWith('.json')).map((f) => [f.replace(/\.json$/, ''), JSON.parse(readFileSync(join(dir, f), 'utf8'))]),
  );
};

/** Your own themes: <repo>/.kinhin/videos/themes/<name>.json|.yml|.yaml, by file name (raw, before `extends` is applied). */
export function userThemeFiles() {
  const dir = videosDir() && join(videosDir(), 'themes');
  if (!dir || !existsSync(dir)) return {};
  return Object.fromEntries(
    readdirSync(dir)
      .filter((f) => CONFIG_EXTS.some((e) => f.endsWith(e)))
      .sort()
      .map((f) => [f.replace(/\.(json|ya?ml)$/, ''), readConfig(join(dir, f))]),
  );
}

/** The built-in themes plus your own (see buildThemes: a theme of yours may `extend` another, and one with a built-in's name replaces it). */
export function loadThemes() {
  const user = userThemeFiles();
  try {
    return buildThemes(builtInThemes(), user);
  } catch (e) {
    throw new Error(`${join(videosDir(), 'themes')}:\n  - ${e.message.split('\n').join('\n  - ')}`);
  }
}

/** The names of your own themes (the ones that are not built in, plus built-in names you replaced). */
export const userThemeNames = () => Object.keys(userThemeFiles());

/**
 * The scenes with the clips that `swaps` ("app=app-flutter,...") names exchanged, in clip scenes and in the panels of a split. A name that
 * no scene shows is a mistake: the build would show the old clip and nobody would notice.
 */
export function swapClips(scenes, swaps) {
  const pairs = (swaps || '').split(',').filter(Boolean).map((pair) => pair.split('=').map((name) => name.trim()));
  for (const pair of pairs) if (pair.length !== 2 || !pair.every(Boolean)) throw new Error(`a clip swap is <clip>=<other clip>, not "${pair.join('=')}"`);
  const to = new Map(pairs);
  const used = new Set();
  const swapped = (props) => {
    if (!to.has(props?.clip)) return props;
    used.add(props.clip);
    return {...props, clip: to.get(props.clip)};
  };
  const out = scenes.map((s) => ({...s, props: {...swapped(s.props), ...(s.props.left && {left: swapped(s.props.left)}), ...(s.props.right && {right: swapped(s.props.right)})}}));
  for (const name of to.keys()) if (!used.has(name)) throw new Error(`no scene shows the clip "${name}", so it cannot be swapped`);
  return out;
}

export function loadProject(name = process.env.VIDEO_PROJECT || 'launch') {
  const file = projectFile(name);
  const project = readConfig(file);
  const problems = validateProject(project);
  if (problems.length) throw new Error(`${file}:\n  - ${problems.join('\n  - ')}`);
  const themeName = process.env.VIDEO_THEME || project.theme || 'paper';
  const formatName = process.env.VIDEO_FORMAT || project.format || '16:9';
  const theme = resolveTheme(loadThemes(), themeName, project.overrides);
  const format = resolveFormat(formatName);
  // VIDEO_SCENES (`--scene a,b`) builds only those scenes: the whole video was checked above, the build gets the part.
  const chosen = selectScenes(project.scenes, process.env.VIDEO_SCENES);
  const scenes = swapClips(chosen.map((s) => ({...s, ...SCENE_TYPES[s.type], props: s.props ?? {}, minLength: s.minLength ?? SCENE_TYPES[s.type].minLength})), process.env.VIDEO_CLIPS);
  // The project's name relative to video/script/ ("launch", "examples/scene-types"); `slug` is safe in file names.
  const base = [join(root, 'script'), videosDir()].find((d) => d && file.startsWith(d + '/'));
  const stem = (base ? file.slice(base.length + 1) : file.replace(/^.*\//, '')).replace(/\.(json|ya?ml)$/, '');
  const slug = stem.replace(/\//g, '-');
  // out/<stem>.mp4 for the project's own look; a theme or format chosen on the command line is added to the name.
  const only = process.env.VIDEO_SCENES ? `scene-${chosen.map((s) => s.id).join('+').replace(/[^\w+-]/g, '_')}` : '';
  const otherClips = (process.env.VIDEO_CLIPS ?? '').split(',').filter(Boolean).map((pair) => pair.split('=')[1].trim().replace(/[^\w-]/g, '_'));
  const outName = [slug, ...otherClips, process.env.VIDEO_PLATFORM, process.env.VIDEO_THEME, process.env.VIDEO_FORMAT?.replace(':', 'x'), only].filter(Boolean).join('-');
  const adapter = process.env.VIDEO_ADAPTER || project.adapter || null;
  const manifestFile = adapter && adapterFile(adapter);
  const adapterManifest = manifestFile ? readConfig(manifestFile) : {};
  const captions = resolveCaptions({theme, project, adapter: adapterManifest, env: process.env, format: formatName});
  const music = resolveMusic({project, adapter: adapterManifest, env: process.env});
  return {name: project.name ?? stem, stem, slug, outName, adapter, captions, music, file, project, scenes, theme, format, fit: fitScale(format)};
}

const hex = (c) => c.replace('#', '0x');
// ASS colours are &HBBGGRR&.
const ass = (c) => `&H${c.slice(5, 7)}${c.slice(3, 5)}${c.slice(1, 3)}&`.toUpperCase();

/** The look as shell variable assignments for the ffmpeg scripts. */
export function shellEnv({theme, format, fit}) {
  const d = theme.device;
  const vars = {
    VIDEO_W: format.width, VIDEO_H: format.height, VIDEO_FIT: fit.toFixed(4), VIDEO_NARROW: isNarrow(format) ? 1 : 0, TERMINAL_MODE: d.terminal ?? 'light',
    BG_FROM: hex(theme.background.from), BG_TO: hex(theme.background.to),
    WALL_FROM: hex(d.wallpaper.from), WALL_TO: hex(d.wallpaper.to),
    LID_COLOR: hex(d.lid), BASE_FROM: hex(d.baseFrom), BASE_TO: hex(d.baseTo), THUMB_COLOR: hex(d.thumb),
    BAR_COLOR: hex(d.windowBar), BODY_COLOR: hex(d.windowBody), SHADOW_ALPHA: d.shadow,
    CAPTION_FONT: theme.font.family, CAPTION_SIZE: theme.caption.size,
    CAPTION_TEXT: ass(theme.caption.text), CAPTION_OUTLINE: ass(theme.caption.outline),
  };
  return Object.entries(vars).map(([k, v]) => `export ${k}='${v}'`).join('\n');
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  try {
    const p = loadProject();
    if (process.argv.includes('--env')) console.log(shellEnv(p));
    else if (process.argv.includes('--adapter')) console.log(p.adapter ?? '');
    else {
      console.log(`${p.name}: theme ${p.theme.name} (${p.theme.font.family}), ${p.format.name} ${p.format.width}x${p.format.height}`);
      console.log(p.scenes.map((s) => `  ${s.id.padEnd(10)} ${s.type}`).join('\n'));
    }
  } catch (e) {
    console.error(String(e.message));
    process.exit(1);
  }
}
