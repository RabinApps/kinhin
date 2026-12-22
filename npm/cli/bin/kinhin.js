#!/usr/bin/env node
'use strict';
// Starts the kinhin binary from the platform package npm installed next to this one.
const { run } = require('../lib/run.js');

const SUPPORTED = ['darwin-arm64', 'linux-arm64', 'linux-x64'];
const platform = `${process.platform}-${process.arch}`;

function fail(message) {
    console.error(`kinhin: ${message}`);
    process.exit(1);
}

if (!SUPPORTED.includes(platform)) {
    fail(`no build for ${platform}; supported: ${SUPPORTED.join(', ')} (on Apple Silicon, use an arm64 Node)`);
}

let binary;
try {
    binary = require.resolve(`@kinhin/cli-${platform}/bin/kinhin`);
} catch {
    fail(`the package @kinhin/cli-${platform} is missing; reinstall @kinhin/cli without --omit=optional`);
}

run(binary, process.argv.slice(2));
