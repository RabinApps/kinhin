// docs/rpc-protocol.md "Socket and lock lifecycle". Not covered: a peer of another uid (it needs a second user).
import assert from "node:assert/strict";
import { chmodSync, lstatSync, mkdirSync, readFileSync, readlinkSync, renameSync, symlinkSync, writeFileSync } from "node:fs";
import { createServer } from "node:net";
import { join } from "node:path";
import { describe, test } from "node:test";
import { exchange, makeSandbox } from "./harness.mjs";

const mode = (path) => lstatSync(path).mode & 0o777;

/** A sandbox that is closed with the test. */
async function sandbox(t) {
  const daemon = await makeSandbox();
  daemon.writeConfig();
  t.after(() => daemon.close());
  return daemon;
}

/** Starts a daemon that must give up, and returns how it exited. */
async function refused(daemon) {
  const child = daemon.spawn();
  const timer = setTimeout(() => child.kill("SIGKILL"), 30_000);
  const { code, signal } = await child.exited;
  clearTimeout(timer);
  assert.equal(signal, null, `still running after 30 s:\n${daemon.output}`);
  assert.notEqual(code, 0);
}

describe("socket and lock", { concurrency: true }, () => {
  test("modes are 0700 and 0600, and the lock file holds the pid", async (t) => {
    const daemon = await sandbox(t);
    chmodSync(daemon.support, 0o755);
    await daemon.start();
    assert.equal(mode(daemon.support), 0o700);
    assert.equal(mode(daemon.socket), 0o600);
    assert.equal(mode(daemon.lock), 0o600);
    assert.equal(Number(readFileSync(daemon.lock, "utf8").trim()), daemon.child.pid);
  });

  test("a second daemon fails and the first keeps serving", async (t) => {
    const daemon = await (await sandbox(t)).start();
    await refused(daemon);
    assert.match(daemon.output, /already (running|serving)/);
    assert.equal((await daemon.call("ping")).ok, true);
  });

  for (const signal of ["SIGTERM", "SIGKILL"]) {
    test(`the socket left by ${signal} is replaced`, async (t) => {
      const daemon = await (await sandbox(t)).start();
      await daemon.stop(signal);
      // A daemon that ends in order may remove its socket: the Rust one does, the Swift one leaves it.
      const left = lstatSync(daemon.socket, { throwIfNoEntry: signal === "SIGKILL" });
      assert.ok(left === undefined || left.isSocket(), "left behind");
      await daemon.start();
      assert.equal((await daemon.call("ping")).ok, true);
    });
  }

  test("a live socket is never replaced", async (t) => {
    const daemon = await sandbox(t);
    const other = createServer((socket) => socket.on("error", () => {}).end("other\n"));
    await new Promise((done) => other.listen(daemon.socket, done));
    t.after(() => other.close());
    await refused(daemon);
    assert.equal(await exchange(daemon.socket, "x\n", { timeout: 2000 }), "other\n");
  });

  test("a regular file, a directory or a symlink at the socket path is left alone", async (t) => {
    const file = await sandbox(t);
    writeFileSync(file.socket, "mine");
    await refused(file);
    assert.equal(readFileSync(file.socket, "utf8"), "mine");

    const directory = await sandbox(t);
    mkdirSync(directory.socket);
    await refused(directory);
    assert.ok(lstatSync(directory.socket).isDirectory());

    const link = await sandbox(t);
    symlinkSync(join(link.root, "elsewhere"), link.socket);
    await refused(link);
    assert.equal(readlinkSync(link.socket), join(link.root, "elsewhere"));
  });

  test("a symlinked support directory is refused", async (t) => {
    const daemon = await sandbox(t);
    const real = join(daemon.root, "real");
    renameSync(daemon.support, real);
    symlinkSync(real, daemon.support);
    await refused(daemon);
    assert.throws(() => lstatSync(join(real, "daemon.sock")));
  });
});

describe("autostart", () => {
  const running = async (daemon) => (await daemon.status({ includeUsage: false })).running;

  test("true, the default, starts the fleet", async (t) => {
    const daemon = await sandbox(t);
    await daemon.start();
    assert.equal(await running(daemon), true);
  });

  test("false leaves it stopped, until a crash of a fleet that was running", async (t) => {
    const daemon = await makeSandbox({ config: { autostart: false } });
    daemon.writeConfig();
    t.after(() => daemon.close());
    await daemon.start();
    assert.equal(await running(daemon), false);

    assert.equal((await daemon.call("start")).ok, true);
    await daemon.stop("SIGKILL");
    await daemon.start();
    assert.equal(await running(daemon), true, "a crashed daemon takes its fleet back");

    assert.equal((await daemon.call("stop")).ok, true);
    await daemon.stop("SIGKILL");
    await daemon.start();
    assert.equal(await running(daemon), false, "a stopped fleet stays stopped");
  });
});
