// Starts a real daemon in a throwaway sandbox and speaks its socket protocol (docs/rpc-protocol.md) with nothing
// but Node, so the same suite runs against any implementation: set KINHIN_CONTRACT_BIN to the binary to test.
import { execFile, spawn } from "node:child_process";
import { accessSync, chmodSync, constants, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { connect } from "node:net";
import { dirname, join, resolve } from "node:path";
import { setTimeout as sleep } from "node:timers/promises";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";
import { startForge } from "./fake-forge.mjs";
import { ENGINE, exchangeProblems } from "./schema.mjs";

const here = dirname(fileURLToPath(import.meta.url));
export const PREFIX = "kct-";

/**
 * What the daemon under test runs its instances on: `tart`, or `docker` where there is no Tart. Each has a stand-in, and
 * what differs between them is here, so that the tests hold for both.
 */
export const RUNTIME = process.env.KINHIN_CONTRACT_RUNTIME ?? (process.platform === "darwin" ? "tart" : "docker");
if (!["docker", "tart"].includes(RUNTIME)) throw new Error(`KINHIN_CONTRACT_RUNTIME is docker or tart, not ${RUNTIME}`);
const IS_DOCKER = RUNTIME === "docker";

/**
 * The Swift daemon looks for programs in these directories first, whatever the sandbox says. With a real Docker in one of
 * them the tests would start real containers, so they do not run there.
 */
const SWIFT_LOOKS_FIRST = ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"];
if (IS_DOCKER && ENGINE === "swift") {
  const real = SWIFT_LOOKS_FIRST.map((directory) => join(directory, "docker")).find(isExecutable);
  if (real) throw new Error(`the Swift daemon would use the real Docker at ${real}: run the suite where there is none`);
}

function isExecutable(path) {
  try {
    accessSync(path, constants.X_OK);
    return true;
  } catch {
    return false;
  }
}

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

// Small enough for any machine: how many fit is `max_runners`.
const DOCKER_SETTINGS = {
  docker: { image: "contract-runner", cpus: 1, memory_gb: 1 },
  image_updates: { mode: "off" },
  runtimes: { default: "docker", tart: { enabled: false } },
  reserve: { cpu: 0, memory_gb: 0, disk_gb: 0 },
  disk_gb: 1,
};

// The same for the VMs: with the defaults none fits on a small Mac, such as those of GitHub's CI.
const TART_SETTINGS = { vm: { cpu: 1, memory_gb: 2 }, disk_gb: 1, reserve: { cpu: 0, memory_gb: 0, disk_gb: 0 } };

const running = new Set();
process.on("exit", () => {
  for (const sandbox of running) sandbox.destroy();
});

/** A private support directory, fake runtime and fake forge. `daemon.start()` runs the binary inside it. */
export async function makeSandbox({ config = {}, forge } = {}) {
  // Under /tmp: the socket path must stay under 104 bytes.
  const root = mkdtempSync("/tmp/kct-");
  const support = join(root, "s");
  const runtimeState = join(root, "runtime");
  const instances = join(runtimeState, "instances");
  const home = join(root, "home");
  // Where Docker Desktop puts its command: the Swift daemon looks nowhere else that a test may write to.
  const bin = join(home, ".docker", "bin");
  for (const dir of [support, runtimeState, instances, home]) mkdirSync(dir, { mode: 0o700 });
  mkdirSync(bin, { recursive: true });
  // A label that the runners register with: the Rust daemon leaves out jobs that none of them can take. Containers have one
  // of their own, so that no job for a VM gets one.
  forge ??= await startForge({ label: IS_DOCKER ? "kinhin-docker" : "self-hosted" });

  const program = join(bin, RUNTIME);
  const fake = join(here, `fake-${RUNTIME}.mjs`);
  writeFileSync(program, `#!/bin/sh\nexec "${process.execPath}" "${fake}" "${runtimeState}" "$@"\n`);
  chmodSync(program, 0o755);

  const sandbox = {
    root, support, forge,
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
      KINHIN_DOCKER_PATH: join(bin, "docker"),
    },
    child: null,
    output: "",
    lastStatus: undefined,
    settings: {
      ...(IS_DOCKER ? DOCKER_SETTINGS : { tart_path: program, ...TART_SETTINGS }),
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
    /** Makes removing an instance take this long. */
    slowRemoval({ remove = 0 } = {}) {
      writeFileSync(join(runtimeState, "control.json"), JSON.stringify({ deleteDelayMs: remove }));
    },
    /** Whether the runtime was told to remove `id`, done or not. */
    removalBegan(id) {
      const log = join(runtimeState, "calls.log");
      const calls = existsSync(log) ? readFileSync(log, "utf8").split("\n") : [];
      return calls.includes(IS_DOCKER ? `rm --force ${id}` : `delete ${id}`);
    },
    /** Puts the image of the VMs there. Without it the daemon starts none and takes no jobs. A fake Docker has every image. */
    addBaseImage() {
      if (!IS_DOCKER) writeFileSync(join(instances, "tahoe-base"), "stopped");
    },

    /** A CLI command of the implementation's own client, pointed at this sandbox's daemon. */
    cli(...args) {
      const binary = process.env.KINHIN_CONTRACT_CLI ?? daemonBinary();
      return promisify(execFile)(binary, args, { env: sandbox.env, cwd: root, timeout: 60_000 });
    },

    /** Puts an instance on disk and in the fake runtime, for the daemon to adopt at start. */
    seed(id, { busy = false } = {}) {
      mkdirSync(join(support, "state"), { recursive: true, mode: 0o700 });
      const file = join(support, "state", "fleet.json");
      const records = existsSync(file) ? JSON.parse(readFileSync(file, "utf8")) : [];
      const at = referenceNow() - 60;
      records.push({ id, phase: "ready", createdAt: at, updatedAt: at, platform: "gitea", runtime: RUNTIME, runnerName: id });
      writeFileSync(file, JSON.stringify(records));
      writeFileSync(join(instances, id), "running");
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
      if (method === "status") sandbox.lastStatus = reply;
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

/** What each running daemon said last: a wait that ran out is of no use without it. */
function whatDaemonsSaid() {
  const said = [...running].filter((sandbox) => sandbox.child);
  return said.map(({ lastStatus, output }) => `\nlast status: ${JSON.stringify(lastStatus)}\ndaemon output:\n${output.slice(-8000)}`);
}

export async function until(probe, what, timeout = 20_000) {
  const deadline = Date.now() + timeout;
  for (;;) {
    const value = await probe();
    if (value) return value;
    if (Date.now() > deadline) throw new Error(`timed out waiting for ${what}${whatDaemonsSaid().join("")}`);
    await sleep(100);
  }
}

/** Seconds since 2001-01-01, Swift's default date encoding. */
export const referenceNow = () => Date.now() / 1000 - 978_307_200;
