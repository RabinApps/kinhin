#!/usr/bin/env node
'use strict';
// `npx kinhin`: runs the bundled release installer for this package's own version, passing the flags through.
const path = require('node:path');
const { run } = require('../lib/run.js');
const { version } = require('../package.json');

run('bash', [path.join(__dirname, '..', 'install.sh'), ...process.argv.slice(2)], {
    env: { ...process.env, KINHIN_VERSION: `v${version}` },
});
