'use strict';
// node --test npm/test/*.test.js
// Builds the packages from a fake release (stub binaries) and runs the launcher and the installer.
const test = require('node:test');
const assert = require('node:assert');
const { execFileSync, spawn, spawnSync } = require('node:child_process');
const crypto = require('node:crypto');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const VERSION = '9.9.9-beta-10';
const NPM = path.resolve(__dirname, '..');
const HOST = `${process.platform}-${process.arch}`;
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'kinhin-npm-test.'));
const dist = path.join(tmp, 'dist');
const out = path.join(tmp, 'out');
test.after(() => fs.rmSync(tmp, { recursive: true, force: true }));

const STUB = `#!/bin/sh
case "$1" in
  exit) exit "$2" ;;
  die) kill -"$2" $$ ;;
  wait)
    trap 'echo got-INT; exit 10' INT
    trap 'echo got-TERM; exit 11' TERM
    trap 'echo got-HUP; exit 12' HUP
    echo ready
    while :; do sleep 0.05; done ;;
  *) printf '%s\\n' "$@" ;;
esac
`;

function release(installer) {
    fs.rmSync(dist, { recursive: true, force: true });
    fs.mkdirSync(path.join(dist, 'stage'), { recursive: true });
    fs.writeFileSync(path.join(dist, 'stage', 'kinhin'), STUB, { mode: 0o755 });
    const stage = path.join(dist, 'stage');
    const archives = [`kinhin-cli-${VERSION}-linux-arm64.tar.gz`, `kinhin-cli-${VERSION}-linux-x86_64.tar.gz`];
    for (const name of archives) execFileSync('tar', ['-czf', path.join(dist, name), '-C', stage, 'kinhin']);
    const zip = `kinhin-cli-${VERSION}-arm64.zip`;
    execFileSync('zip', ['-qj', path.join(dist, zip), path.join(stage, 'kinhin')]);
    fs.writeFileSync(path.join(dist, 'install.sh'), installer);
    const sums = [...archives, zip, 'install.sh'].map((name) => {
        const hash = crypto.createHash('sha256').update(fs.readFileSync(path.join(dist, name))).digest('hex');
        return `${hash}  ${name}\n`;
    });
    fs.writeFileSync(path.join(dist, 'checksums.txt'), sums.join(''));
}

function build() {
    return spawnSync('bash', [path.join(NPM, 'build.sh'), VERSION, dist, out], { encoding: 'utf8' });
}

// The layout npm gives a global install: the platform package nested under the launcher.
function launcher() {
    const nested = path.join(out, 'cli', 'node_modules', '@kinhin', `cli-${HOST}`);
    fs.cpSync(path.join(out, `cli-${HOST}`), nested, { recursive: true });
    return path.join(out, 'cli', 'bin', 'kinhin.js');
}

function waitFor(args, signal) {
    return new Promise((resolve) => {
        // Pipes, not a terminal: every signal sent to the launcher alone must reach the child.
        // Its own process group, so a launcher that loses its child fails the test instead of hanging the run.
        const child = spawn(process.execPath, args, { stdio: ['pipe', 'pipe', 'pipe'], detached: true });
        const deadline = setTimeout(() => process.kill(-child.pid, 'SIGKILL'), 10_000);
        let output = '';
        child.stdout.on('data', (data) => {
            output += data;
            if (output === 'ready\n') child.kill(signal);
        });
        child.on('close', (code) => {
            clearTimeout(deadline);
            resolve({ code, output });
        });
    });
}

const INSTALLER = '#!/bin/bash\nTEAM_ID="ABCDE12345"\necho "$KINHIN_VERSION $*"\nexit 7\n';

test('build.sh refuses a tampered file and an unstamped installer', () => {
    release(INSTALLER);
    fs.appendFileSync(path.join(dist, 'install.sh'), '# changed\n');
    assert.match(build().stderr, /checksum mismatch for install\.sh/);
    release('#!/bin/bash\nTEAM_ID="@TEAM_ID@"\n');
    assert.match(build().stderr, /not stamped/);
});

test('build.sh stamps the version everywhere and pins the platform packages', () => {
    release(INSTALLER);
    const result = build();
    assert.strictEqual(result.status, 0, result.stderr);
    const cli = require(path.join(out, 'cli', 'package.json'));
    assert.strictEqual(cli.version, VERSION);
    assert.deepStrictEqual(Object.values(cli.optionalDependencies), [VERSION, VERSION, VERSION]);
    for (const dir of fs.readdirSync(out)) {
        assert.strictEqual(require(path.join(out, dir, 'package.json')).version, VERSION);
        const readme = fs.readFileSync(path.join(out, dir, 'README.md'), 'utf8');
        assert.match(readme, /kinhin\.dev/);
        assert.match(readme, /Sponsored by \[SupDesk\]/);
        assert.doesNotMatch(readme, /@NAME@|@PLATFORM@/);
    }
});

test('the launcher passes arguments and exit codes through', () => {
    const bin = launcher();
    const echo = spawnSync(process.execPath, [bin, 'a b', '--flag'], { encoding: 'utf8' });
    assert.strictEqual(echo.stdout, 'a b\n--flag\n');
    assert.strictEqual(echo.status, 0);
    assert.strictEqual(spawnSync(process.execPath, [bin, 'exit', '42']).status, 42);
});

test('the launcher dies of the signal that killed the binary', () => {
    assert.strictEqual(spawnSync(process.execPath, [launcher(), 'die', 'KILL']).signal, 'SIGKILL');
    assert.strictEqual(spawnSync(process.execPath, [launcher(), 'die', 'TERM']).signal, 'SIGTERM');
});

test('the launcher forwards signals', async () => {
    for (const [signal, code, line] of [['SIGINT', 10, 'INT'], ['SIGTERM', 11, 'TERM'], ['SIGHUP', 12, 'HUP']]) {
        const result = await waitFor([launcher(), 'wait'], signal);
        assert.deepStrictEqual(result, { code, output: `ready\ngot-${line}\n` });
    }
});

test('the launcher explains a missing platform package', () => {
    launcher();
    fs.rmSync(path.join(out, 'cli', 'node_modules'), { recursive: true });
    const result = spawnSync(process.execPath, [path.join(out, 'cli', 'bin', 'kinhin.js')], { encoding: 'utf8' });
    assert.strictEqual(result.status, 1);
    assert.match(result.stderr, new RegExp(`@kinhin/cli-${HOST} is missing`));
});

test('the installer pins its own version, passes flags and the exit code through', () => {
    const env = { ...process.env, KINHIN_VERSION: 'v0.0.1' };
    const script = path.join(out, 'kinhin', 'bin', 'install.js');
    const result = spawnSync(process.execPath, [script, '--cli-only'], { encoding: 'utf8', env });
    assert.strictEqual(result.stdout, `v${VERSION} --cli-only\n`);
    assert.strictEqual(result.status, 7);
});
