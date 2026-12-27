// A stand-in `docker` for the contract suite, where the daemon has no Tart: on Linux. The harness writes a one-line
// wrapper that runs this file with the sandbox's state directory. A container is a file; nothing runs in it.
import { appendFileSync, existsSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { setTimeout as sleep } from "node:timers/promises";

const [dir, command, ...args] = process.argv.slice(2);
// A call that outlives its sandbox must not bring the directory back.
if (!existsSync(dir)) process.exit(1);
const instances = join(dir, "instances");
appendFileSync(join(dir, "calls.log"), [command, ...args].join(" ") + "\n");

// Tests change behaviour while the daemon runs: {"deleteDelayMs"}.
const controlFile = join(dir, "control.json");
const control = existsSync(controlFile) ? JSON.parse(readFileSync(controlFile, "utf8")) : {};
const fail = (message) => {
  console.error(`contract fake: ${message}`);
  process.exit(1);
};

switch (command) {
  case "--version":
    console.log("Docker version 29.0.0, build contract");
    break;
  case "info":
    console.log("29.0.0");
    break;
  case "ps":
    console.log(readdirSync(instances).join("\n"));
    break;
  case "run": {
    const name = args[args.indexOf("--name") + 1];
    writeFileSync(join(instances, name), "running");
    console.log(name);
    break;
  }
  case "rm":
    await sleep(control.deleteDelayMs ?? 0);
    rmSync(join(instances, args.at(-1)), { force: true });
    break;
  case "images":
    console.log("contract-runner:latest");
    break;
  case "image":
    // Every image is there, for this machine.
    if (args[0] !== "inspect") fail(`no answer to image ${args[0]}`);
    if (args.includes("{{.Os}}/{{.Architecture}}")) console.log(`linux/${process.arch === "x64" ? "amd64" : "arm64"}`);
    else if (args.includes("{{.Architecture}}")) console.log(process.arch === "x64" ? "amd64" : "arm64");
    else console.log(`sha256:${"0".repeat(64)}`);
    break;
  default:
    // `exec` fails: no guest exists. Neither is there a version, a network or a build.
    fail(`no guest for ${command}`);
}
