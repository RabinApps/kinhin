'use strict';
// Runs a child as if it were this process: same stdio, signals and exit status. npm/build.sh copies this file into the
// packages that need it, so none of them has a dependency.
const { spawn } = require('node:child_process');
const os = require('node:os');
const tty = require('node:tty');

const FORWARDED = ['SIGHUP', 'SIGINT', 'SIGQUIT', 'SIGTERM', 'SIGUSR1', 'SIGUSR2'];
// A terminal sends these to the whole foreground process group, so the child already has them. Forwarding would deliver
// them twice, and kinhin treats a second Ctrl-C as "exit now, skip the cleanup".
const FROM_TERMINAL = new Set(['SIGINT', 'SIGQUIT']);

function run(command, args, { env = process.env } = {}) {
    const interactive = [0, 1, 2].some((fd) => tty.isatty(fd));
    let child;
    // Listening before the child starts: a signal that arrives in between would kill this process and orphan the child.
    // Handlers run from the event loop, so `child` is set by then.
    const handlers = FORWARDED.map((signal) => {
        const handler = () => {
            if (!(interactive && FROM_TERMINAL.has(signal))) child.kill(signal);
        };
        process.on(signal, handler);
        return [signal, handler];
    });
    const release = () => handlers.forEach(([signal, handler]) => process.removeListener(signal, handler));
    child = spawn(command, args, { stdio: 'inherit', env });

    child.on('error', (error) => {
        release();
        console.error(`kinhin: cannot run ${command}: ${error.message}`);
        process.exitCode = 127;
    });
    child.on('exit', (code, signal) => {
        release();
        if (signal) {
            // Die of the same signal, so the caller sees what happened. The code is for signals Node ignores.
            process.exitCode = 128 + os.constants.signals[signal];
            process.kill(process.pid, signal);
        } else {
            process.exitCode = code;
        }
    });
}

module.exports = { run };
