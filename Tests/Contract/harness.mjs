// Starts a real daemon in a throwaway sandbox and speaks its socket protocol (docs/rpc-protocol.md) with nothing
// but Node, so the same suite runs against any implementation: set KINHIN_CONTRACT_BIN to the binary to test.
import { execFile, spawn } from "node:child_process";
import { chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { connect } from "node:net";
import { dirname, join, resolve } from "node:path";
import { setTimeout as sleep } from "node:timers/promises";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";
import { startForge } from "./fake-forge.mjs";
import { exchangeProblems } from "./schema.mjs";

const here = dirname(fileURLToPath(import.meta.url));
export const PREFIX = "kct-";

export function daemonBinary() {
  const root = resolve(here, "../..");
  const candidates = process.env.KINHIN_CONTRACT_BIN
    ? [resolve(process.env.KINHIN_CONTRACT_BIN)]
    : [join(root, ".build/out/Products/Debug/kinhin"), join(root, ".build/debug/kinhin")];
  const found = candidates.find((path) => existsSync(path));
  if (!found) throw new Error(`no daemon binary at ${candidates.join(" or ")}: build it, or set KINHIN_CONTRACT_BIN`);
  // Only a debug build honours the instance prefix and the environment token store. A release build would use the
  // user's Keychain and the `kinhin-` names of their real fleet.
  if (!/\/debug\//i.test(found)) throw new Error(`${found} is not a debug build (no /debug/ in its path)`);
  return found;
}

// MARK: - Sandbox

const running = new Set();
process.on("exit", () => {
  for (const sandbox of running) sandbox.destroy();
});

/** A private support directory, fake tart and fake forge. `daemon.start()` runs the binary inside it. */
export async function makeSandbox({ config = {}, forge } = {}) {
  // Under /tmp: the socket path must stay under 104 bytes.
  const root = mkdtempSync("/tmp/kct-");
  const support = join(root, "s");
  const tartState = join(root, "tart");
  const home = join(root, "home");
  for (const dir of [support, tartState, join(tartState, "vms"), home]) mkdirSync(dir, { mode: 0o700 });
  forge ??= await startForge();

  const tart = join(root, "tart-bin");
  writeFileSync(tart, `#!/bin/sh\nexec "${process.execPath}" "${join(here, "fake-tart.mjs")}" "${tartState}" "$@"\n`);
  chmodSync(tart, 0o755);

  const sandbox = {
    root, support, tartState, forge,
    socket: join(support, "daemon.sock"),
    lock: join(support, "daemon.lock"),
    env: {
      PATH: "/usr/bin:/bin",
      HOME: home,
      CFFIXED_USER_HOME: home,
      TMPDIR: root,
      TART_HOME: join(root, "tart-home"),
      KINHIN_SUPPORT_DIR: support,
      KINHIN_INSTANCE_PREFIX: PREFIX,
      KINHIN_TOKEN_STORE: "env",
      KINHIN_TOKEN_GITEA: "contract-token",
      KINHIN_HEALING_TIMINGS: "fast",
    },
    child: null,
    output: "",
    settings: {
      tart_path: tart,
      min_runners: 0,
      max_runners: 2,
      warm_pool: 0,
      poll_interval: 5,
      // Seeded instances are shared VMs; under the default the daemon would replace idle ones.
      isolation: "shared",
      healing: { auto: "none", ai: "off", idle_reclaim: "off" },
      ...config,
    },

    writeConfig(changes = {}) {
      Object.assign(sandbox.settings, changes);
      const account = { name: "gitea", forge: "gitea", scope: forge.repository, instance: forge.url, labels: ["kinhin"] };
      // JSON is YAML.
      writeFileSync(join(support, "config.yaml"), JSON.stringify({ accounts: [account], ...sandbox.settings }, null, 2));
    },
    control(values) {
      writeFileSync(join(tartState, "control.json"), JSON.stringify(values));
    },
    tartCalls() {
      const log = join(tartState, "calls.log");
      return existsSync(log) ? readFileSync(log, "utf8").split("\n").filter(Boolean) : [];
    },

    /** A CLI command of the implementation's own client, pointed at this sandbox's daemon. */
    cli(...args) {
      const binary = process.env.KINHIN_CONTRACT_CLI ?? daemonBinary();
      return promisify(execFile)(binary, args, { env: sandbox.env, cwd: root, timeout: 60_000 });
    },

    /** Puts an instance on disk and in the fake tart, for the daemon to adopt at start. */
    seed(id, { busy = false } = {}) {
      mkdirSync(join(support, "state"), { recursive: true, mode: 0o700 });
      const file = join(support, "state", "fleet.json");
      const records = existsSync(file) ? JSON.parse(readFileSync(file, "utf8")) : [];
      const at = referenceNow() - 60;
      records.push({ id, phase: "ready", createdAt: at, updatedAt: at, platform: "gitea", runtime: "tart", runnerName: id });
      writeFileSync(file, JSON.stringify(records));
      writeFileSync(join(tartState, "vms", id), "running");
      forge.runners.push({ id: forge.runners.length + 1, name: id, status: "online", busy });
      if (busy) forge.running.push(forge.runningJob(7, id));
    },

    spawn() {
      const child = spawn(daemonBinary(), ["daemon"], { env: sandbox.env, cwd: root, stdio: ["ignore", "pipe", "pipe"] });
      for (const stream of [child.stdout, child.stderr]) stream.on("data", (data) => (sandbox.output += data));
      child.exited = new Promise((done) => child.on("exit", (code, signal) => done({ code, signal })));
      return child;
    },
    async start() {
      if (!existsSync(join(support, "config.yaml"))) sandbox.writeConfig();
      sandbox.child = sandbox.spawn();
      await until(async () => {
        if (sandbox.child.exitCode !== null) throw new Error(`daemon exited early:\n${sandbox.output}`);
        try {
          return (await sandbox.call("ping", undefined, { timeout: 2000 })).ok;
        } catch {
          return false;
        }
      }, "the daemon to answer ping", 30_000);
      return sandbox;
    },
    async stop(signal = "SIGTERM") {
      const child = sandbox.child;
      if (!child || child.exitCode !== null || child.signalCode !== null) return;
      child.kill(signal);
      const timer = setTimeout(() => child.kill("SIGKILL"), 5000);
      await child.exited;
      clearTimeout(timer);
    },
    destroy() {
      sandbox.child?.kill("SIGKILL");
      rmSync(root, { recursive: true, force: true });
      running.delete(sandbox);
    },
    async close() {
      await sandbox.stop();
      sandbox.destroy();
      await forge.close();
    },

    /**
     * One request on its own connection. Resolves the decoded envelope, `payload` parsed from base64 JSON. Throws when
     * an accepted request or an answer does not fit the schema; `validate: false` for a request that is deliberately off.
     */
    async call(method, payload, { timeout = 60_000, id = 1 + Math.floor(Math.random() * 1e6), validate = true } = {}) {
      const request = { id, method };
      if (payload !== undefined) request.payload = Buffer.from(JSON.stringify(payload)).toString("base64");
      const raw = await exchange(sandbox.socket, JSON.stringify(request) + "\n", { timeout });
      const reply = decode(raw, id);
      // Every exchange the daemon accepts is checked against docs/schema/rpc.schema.json.
      const problems = validate ? exchangeProblems(method, payload, reply) : [];
      if (problems.length) throw new Error(`${method} breaks docs/schema/rpc.schema.json:\n${problems.join("\n")}`);
      return reply;
    },
    status: async (payload) => (await sandbox.call("status", payload)).payload,
  };
  running.add(sandbox);
  return sandbox;
}

// MARK: - Wire

/** Writes `bytes` to a new connection and resolves everything read until the daemon closes it. */
export function exchange(path, bytes, { timeout = 60_000 } = {}) {
  return new Promise((done, fail) => {
    const socket = connect(path);
    const chunks = [];
    const timer = setTimeout(() => {
      socket.destroy();
      fail(new Error("timed out waiting for the daemon"));
    }, timeout);
    socket.on("connect", () => bytes && socket.write(bytes));
    socket.on("data", (chunk) => chunks.push(chunk));
    socket.on("error", (error) => {
      // Closing with unread input resets the connection: the same "closed without an answer".
      if (error.code === "EPIPE" || error.code === "ECONNRESET") return;
      clearTimeout(timer);
      fail(error);
    });
    socket.on("close", () => {
      clearTimeout(timer);
      done(Buffer.concat(chunks).toString("utf8"));
    });
  });
}

/** The response line, checked against the envelope rules of docs/rpc-protocol.md section 2. */
export function decode(raw, id) {
  if (!raw.endsWith("\n") || raw.indexOf("\n") !== raw.length - 1) throw new Error(`not one line: ${JSON.stringify(raw)}`);
  const envelope = JSON.parse(raw);
  const keys = Object.keys(envelope);
  if (keys.join() !== [...keys].sort().join()) throw new Error(`envelope keys are not sorted: ${keys}`);
  for (const key of keys) {
    if (!["error", "id", "ok", "payload"].includes(key)) throw new Error(`unknown envelope key ${key}`);
    if (envelope[key] === null) throw new Error(`${key} is null; nil fields are omitted`);
  }
  if (id !== undefined && envelope.id !== id) throw new Error(`id ${envelope.id} does not echo ${id}: ${raw}`);
  if (envelope.payload !== undefined) {
    if (!/^[A-Za-z0-9+/]*={0,2}$/.test(envelope.payload)) throw new Error("payload is not base64");
    envelope.payload = JSON.parse(Buffer.from(envelope.payload, "base64").toString("utf8"));
  }
  return envelope;
}

export async function until(probe, what, timeout = 20_000) {
  const deadline = Date.now() + timeout;
  for (;;) {
    const value = await probe();
    if (value) return value;
    if (Date.now() > deadline) throw new Error(`timed out waiting for ${what}`);
    await sleep(100);
  }
}

/** Seconds since 2001-01-01, Swift's default date encoding. */
export const referenceNow = () => Date.now() / 1000 - 978_307_200;
