import assert from 'node:assert/strict';
import {existsSync, mkdirSync, readFileSync, rmSync, writeFileSync} from 'node:fs';
import {execFileSync} from 'node:child_process';
import {join} from 'node:path';
import {test} from 'node:test';
import {listAdapters, loadAdapter, resolveClip, terminalVariant} from '../../scripts/adapter.mjs';
import {loadProject, swapClips} from '../../scripts/project.mjs';
import {has, root, run} from '../helpers.mjs';

test('the kinhin and template adapters exist and name their clips', () => {
  assert.ok(listAdapters().includes('kinhin') && listAdapters().includes('template'));
  const k = loadAdapter('kinhin').manifest;
  assert.equal(k.clips.app.kind, 'app');
  assert.equal(k.clips.install.kind, 'terminal');
  const t = loadAdapter('template').manifest;
  assert.deepEqual(Object.keys(t.clips).sort(), ['app', 'demo', 'site']);
  assert.deepEqual(['app', 'terminal', 'browser'], [t.clips.app.kind, t.clips.demo.kind, t.clips.site.kind]);
});

test('an unknown adapter lists the ones that exist', () => {
  assert.throws(() => loadAdapter('nope'), /no adapter "nope".*kinhin/);
});

test('terminal variants: light or dark, landscape or portrait', () => {
  assert.equal(terminalVariant({}), '');
  assert.equal(terminalVariant({dark: true}), '-dark');
  assert.equal(terminalVariant({narrow: true}), '-portrait');
  assert.equal(terminalVariant({dark: true, narrow: true}), '-dark-portrait');
});

test('reference clips resolve for every variant of every committed terminal clip', () => {
  for (const [name, clip] of [['kinhin', 'install'], ['template', 'demo']]) {
    const a = loadAdapter(name);
    for (const [dark, narrow] of [[false, false], [true, false], [false, true], [true, true]]) {
      const r = resolveClip(a, clip, {dark, narrow});
      assert.ok(r, `${name}/${clip} dark=${dark} narrow=${narrow}`);
      assert.equal(r.note, null, 'the exact variant is committed, so no fallback note');
    }
  }
});

test('your own recording wins over the reference, and a missing variant falls back with a note', () => {
  const a = loadAdapter('template');
  const raw = join(root, 'raw', 'template');
  const marker = join(raw, 'demo-dark.mp4');
  const existed = existsSync(marker);
  mkdirSync(raw, {recursive: true});
  writeFileSync(marker, 'x');
  try {
    assert.equal(resolveClip(a, 'demo', {dark: true}).file, marker, 'raw beats reference');
  } finally {
    if (!existed) rmSync(marker, {force: true});
  }
  // An adapter whose only terminal clip is the plain one falls back to it.
  const fake = {name: 't', dir: root, manifest: {clips: {x: {kind: 'terminal'}}}, rawDir: join(root, 'raw', '__none__'), referenceDir: join(root, 'adapters', 'kinhin', 'reference')};
  fake.manifest.clips.install = fake.manifest.clips.x;
  const r = resolveClip(fake, 'install', {dark: true, narrow: true});
  assert.ok(r.file.endsWith('install-dark-portrait.mp4'));
  assert.equal(resolveClip(fake, 'nothing'), null);
});

test('the app clip metadata says when the story starts', () => {
  const r = resolveClip(loadAdapter('kinhin'), 'app');
  assert.ok(r.meta, 'app.json is committed next to the reference clip');
});

/** Runs `body` with VIDEO_CLIPS set, and puts it back. */
function withClips(value, body) {
  const saved = process.env.VIDEO_CLIPS;
  process.env.VIDEO_CLIPS = value;
  try {
    return body();
  } finally {
    if (saved === undefined) delete process.env.VIDEO_CLIPS;
    else process.env.VIDEO_CLIPS = saved;
  }
}

test('the Flutter clip stands in for the app clip: same targets, a committed recording, and its own output folder', () => {
  const kinhin = loadAdapter('kinhin');
  const {app, 'app-flutter': flutter} = kinhin.manifest.clips;
  assert.deepEqual(Object.keys(flutter.targets), Object.keys(app.targets));
  assert.equal(flutter.cover, false, 'its window has no toolbar buttons to hide');
  const clip = resolveClip({...kinhin, rawDir: join(root, 'raw', '__none__')}, 'app-flutter');
  assert.equal(JSON.parse(readFileSync(clip.meta, 'utf8')).demoStartsAt, 0);

  const shown = (p) => p.scenes.find((s) => s.id === 'app').props;
  const launch = loadProject('launch');
  const swapped = withClips('app=app-flutter', () => loadProject('launch'));
  assert.equal(shown(launch).clip, 'app', 'the launch video shows the shipped app until the cutover');
  assert.deepEqual(shown(swapped), {...shown(launch), clip: 'app-flutter'});
  assert.deepEqual([launch.outName, swapped.outName], ['launch', 'launch-app-flutter']);
  assert.equal(run('node', ['scripts/validate.mjs', '--project', 'launch'], {env: {VIDEO_CLIPS: 'app=app-flutter'}}).status, 0);
});

test('a clip swap reaches both panels of a split, and a wrong one is refused', () => {
  const scenes = [{id: 's', props: {left: {clip: 'a', speed: 2}, right: {clip: 'b'}}}, {id: 't', props: {title: 'x'}}];
  assert.deepEqual(swapClips(scenes, 'a=c,b=d').map((s) => s.props), [{left: {clip: 'c', speed: 2}, right: {clip: 'd'}}, {title: 'x'}]);
  assert.deepEqual(swapClips(scenes, undefined), scenes);
  assert.throws(() => swapClips(scenes, 'nope=c'), /no scene shows the clip "nope"/);
  for (const bad of ['a', 'a=', '=c', 'a=b=c']) assert.throws(() => swapClips(scenes, bad), /a clip swap is/);
});

test('the Flutter clip has the shape of the window in the laptop, so it is not stretched', {skip: !has('ffprobe') && 'needs ffprobe'}, () => {
  const file = join(root, 'adapters/kinhin/reference/app-flutter.mp4');
  const [w, h] = execFileSync('ffprobe', ['-v', 'error', '-show_entries', 'stream=width,height', '-of', 'csv=p=0', file]).toString().split(',').map(Number);
  assert.ok(Math.abs(w / h - 1600 / 1256) < 0.01, `${w}x${h}`);
});
