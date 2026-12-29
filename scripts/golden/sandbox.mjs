// Runs the binary under test where it cannot reach anything real. On top of the contract harness's temp directory,
// private HOME and environment token store, every process is wrapped in macOS `sandbox-exec`: the harness's PATH alone
// is not enough, because kinhin also searches /opt/homebrew, /usr/local and ~/.docker for tools and calls
// /usr/bin/open, /bin/launchctl and the Keychain by absolute path or API.
import { execFileSync, spawn } from "node:child_process";
import { chmodSync, existsSync, readFileSync, realpathSync, symlinkSync, writeFileSync, mkdirSync } from "node:fs";
import { dirname, join, resolve, sep } from "node:path";
import { fileURLToPath } from "node:url";
import { startForge } from "../../Tests/Contract/fake-forge.mjs";
import { daemonBinary, makeSandbox } from "../../Tests/Contract/harness.mjs";

export const repo = resolve(dirname(fileURLToPath(import.meta.url)), "../..");

export function binary() {
  // The harness looks for KINHIN_CONTRACT_BIN and refuses anything but a debug build.
  if (process.env.KINHIN_GOLDEN_BIN) process.env.KINHIN_CONTRACT_BIN = resolve(process.env.KINHIN_GOLDEN_BIN);
  return realpathSync(daemonBinary());
}

const quote = (path) => JSON.stringify(path);

function ancestors(path) {
  const all = [];
  for (let dir = dirname(path); dir !== sep; dir = dirname(dir)) all.push(dir);
  return all;
}

/** The sandbox profile for one temp directory. Later rules win. */
function profile(root) {
  const bin = binary();
  const node = realpathSync(process.execPath);
  // What must stay readable inside the denied trees: the build, the fake tart (a Node script) and Node itself.
  const readable = [dirname(bin), join(repo, ".build"), join(repo, "Tests/Contract")].filter(existsSync).map((p) => realpathSync(p));
  const literals = [node, bin];
  // A Homebrew node loads its libraries from the Cellar; the tools themselves (bin/) stay hidden.
  for (const prefix of ["/opt/homebrew", "/usr/local"]) {
    if (node.startsWith(prefix + sep)) readable.push(...["Cellar", "opt", "lib"].map((name) => join(prefix, name)));
  }
  // Foundation writes its atomic-save and script temp files to the per-user temp folder whatever TMPDIR says.
  const userTemp = realpathSync(execFileSync("/usr/bin/getconf", ["DARWIN_USER_TEMP_DIR"], { encoding: "utf8" }).trim());
  const allowed = [...readable.map((p) => `(subpath ${quote(p)})`), ...literals.map((p) => `(literal ${quote(p)})`)].join(" ");
  const parents = [...new Set([...readable, ...literals].flatMap(ancestors))];
  const services = [
    "com.apple.SecurityServer", "com.apple.securityd.xpc", "com.apple.secd", // the Keychain
    "com.apple.pasteboard.1", "com.apple.coreservices.launchservicesd", "com.apple.coreservices.quarantine-resolver",
    "com.apple.tccd", "com.apple.tccd.system", "com.apple.windowserver.active", "com.apple.replayd", // no permission prompts
  ];
  const programs = [
    "/usr/bin/open", "/bin/launchctl", "/usr/bin/security", "/usr/bin/afplay", "/usr/bin/pbcopy", "/usr/bin/osascript",
    "/usr/bin/ssh", "/usr/bin/sudo", "/usr/sbin/screencapture",
  ];
  // The user's files, their tools, and the state other installs leave on the machine.
  const hidden = [
    "/Users", "/Volumes", "/Applications", "/opt", "/usr/local", "/Library/Developer",
    "/private/var/kinhin-sandbox", "/private/etc/sudoers.d",
  ];
  return [
    "(version 1)",
    "(allow default)",
    "(deny network*)",
    '(allow network* (local ip "localhost:*"))',
    '(allow network-outbound (remote ip "localhost:*"))',
    `(allow network* (local unix-socket (subpath ${quote(root)})))`,
    `(allow network-outbound (remote unix-socket (subpath ${quote(root)})))`,
    `(deny mach-lookup ${services.map((s) => `(global-name ${quote(s)})`).join(" ")})`,
    "(deny file-write*)",
    `(allow file-write* (subpath ${quote(root)}) (subpath "/dev"))`,
    `(allow file-write* (regex #"^${userTemp}/(kinhin-|TemporaryItems)"))`,
    // `file-test-existence` too: without it access(2) still says a hidden tool is executable.
    `(deny file-read* file-test-existence process-exec* ${hidden.map((p) => `(subpath ${quote(p)})`).join(" ")})`,
    `(allow file-read-metadata file-test-existence ${parents.map((p) => `(literal ${quote(p)})`).join(" ")})`,
    `(allow file-read* file-test-existence process-exec* ${allowed})`,
    `(deny process-exec ${programs.map((p) => `(literal ${quote(p)})`).join(" ")})`,
  ].join("\n");
}

/** Stand-ins for the tools kinhin looks up on PATH. `tart` is the contract suite's fake; the rest only refuse. */
const REFUSING = ["docker", "launchctl", "security", "gh", "pbcopy", "open", "brew", "container"];

export async function makeGoldenSandbox() {
  // Its own forge, so that the jobs keep the label the goldens were recorded with.
  const box = await makeSandbox({ forge: await startForge() });
  box.real = realpathSync(box.root);
  box.cwd = join(box.real, "work");
  const bin = join(box.real, "bin");
  mkdirSync(bin);
  mkdirSync(box.cwd);
  symlinkSync(realpathSync(box.settings.tart_path), join(bin, "tart"));
  for (const name of REFUSING) {
    writeFileSync(join(bin, name), `#!/bin/sh\necho "golden fake: ${name} is not available" >&2\nexit 1\n`);
    chmodSync(join(bin, name), 0o755);
  }
  const profileFile = join(box.real, "sandbox.sb");
  writeFileSync(profileFile, profile(box.real));
  box.profileFile = profileFile;

  const home = join(box.real, "home");
  box.env = {
    ...box.env,
    PATH: bin,
    HOME: home,
    CFFIXED_USER_HOME: home,
    TMPDIR: box.real,
    TZ: "UTC",
    LANG: "en_US.UTF-8",
    KINHIN_SUPPORT_DIR: join(box.real, "s"),
    KINHIN_LAUNCH_AGENTS_DIR: join(box.real, "agents"),
  };
  // The contract config points at the fake tart by path; a CLI case finds it on PATH too.
  box.settings.tart_path = join(bin, "tart");
  // One small VM, so capacity is the config's on any machine and never the host's cores or memory.
  Object.assign(box.settings, { max_runners: 1, vm: { cpu: 1, memory_gb: 2 } });

  const launch = (args, env) =>
    spawn("/usr/bin/sandbox-exec", ["-f", box.profileFile, binary(), ...args], {
      env: { ...box.env, ...env },
      cwd: box.cwd,
      stdio: ["pipe", "pipe", "pipe"],
    });

  // The harness's daemon, inside the same sandbox.
  box.spawn = () => {
    const child = launch(["daemon"]);
    child.stdin.end();
    for (const stream of [child.stdout, child.stderr]) stream.on("data", (data) => (box.output += data));
    child.exited = new Promise((done) => child.on("exit", (code, signal) => done({ code, signal })));
    return child;
  };

  /** One run of the CLI: `{ code, signal, stdout, stderr }`. A run past `timeout` is killed. */
  box.run = (args, { env = {}, stdin = "", timeout = 60_000 } = {}) =>
    new Promise((done, fail) => {
      const child = launch(args, env);
      const out = [];
      const err = [];
      child.stdout.on("data", (chunk) => out.push(chunk));
      child.stderr.on("data", (chunk) => err.push(chunk));
      child.stdin.on("error", () => {}); // it may exit without reading
      child.stdin.end(stdin);
      const timer = setTimeout(() => child.kill("SIGKILL"), timeout);
      child.on("error", fail);
      child.on("close", (code, signal) => {
        clearTimeout(timer);
        done({ code, signal, stdout: Buffer.concat(out).toString("utf8"), stderr: Buffer.concat(err).toString("utf8") });
      });
    });

  box.write = (relative, content) => {
    const path = join(box.cwd, relative);
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, content);
  };
  box.read = (relative) => readFileSync(join(box.cwd, relative), "utf8");
  return box;
}

/** Proves the wrapper holds before anything is run through it: no Keychain tool, no user files, no network. */
export async function assertSandboxHolds() {
  if (process.platform !== "darwin" || !existsSync("/usr/bin/sandbox-exec")) {
    throw new Error("the CLI golden suite needs macOS sandbox-exec; it refuses to run the binary unconfined");
  }
  const box = await makeGoldenSandbox();
  try {
    const probe = (command) =>
      new Promise((done) => {
        const child = spawn("/usr/bin/sandbox-exec", ["-f", box.profileFile, "/bin/sh", "-c", command], {
          env: box.env,
          stdio: "ignore",
        });
        child.on("exit", (code) => done(code));
      });
    for (const command of ["/bin/ls /Users", "/bin/launchctl version", "/usr/bin/security help", "echo x > /private/tmp/kct-golden-probe"]) {
      if ((await probe(command)) === 0) throw new Error(`the sandbox does not hold: \`${command}\` succeeded`);
    }
  } finally {
    await box.close();
  }
}
