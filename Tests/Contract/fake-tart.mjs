// A stand-in `tart` for the contract suite. The harness writes a one-line wrapper that runs this file with the
// sandbox's state directory, and points `tart_path` at it. It never starts a VM: each VM is a file holding its state.
import { appendFileSync, existsSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { setTimeout as sleep } from "node:timers/promises";

const [dir, command, ...args] = process.argv.slice(2);
// A call that outlives its sandbox must not bring the directory back.
if (!existsSync(dir)) process.exit(1);
const vms = join(dir, "vms");
appendFileSync(join(dir, "calls.log"), [command, ...args].join(" ") + "\n");

// Tests change behaviour while the daemon runs: {"cloneFails", "stopDelayMs", "deleteDelayMs"}.
const controlFile = join(dir, "control.json");
const control = existsSync(controlFile) ? JSON.parse(readFileSync(controlFile, "utf8")) : {};
const file = (name) => join(vms, name);
const lastName = () => args.filter((a) => !a.startsWith("-")).at(-1);

switch (command) {
  case "--version":
    console.log("2.30.0");
    break;
  case "list": {
    const entries = readdirSync(vms).map((name) => ({
      Name: name, Source: "local", State: readFileSync(file(name), "utf8"), Disk: 50, Size: 1,
    }));
    if (args.includes("--quiet")) console.log(entries.map((e) => e.Name).join("\n"));
    else console.log(JSON.stringify(entries));
    break;
  }
  case "clone":
    if (control.cloneFails) {
      console.error("contract fake: clone refused");
      process.exit(1);
    }
    writeFileSync(file(args[1]), "stopped");
    break;
  case "run": {
    const name = lastName();
    writeFileSync(file(name), "running");
    // Stay alive like a booted VM, until stopped, deleted or the sandbox is gone.
    while (existsSync(file(name)) && readFileSync(file(name), "utf8") === "running") await sleep(100);
    break;
  }
  case "stop":
    await sleep(control.stopDelayMs ?? 0);
    if (existsSync(file(lastName()))) writeFileSync(file(lastName()), "stopped");
    break;
  case "delete":
    await sleep(control.deleteDelayMs ?? 0);
    rmSync(file(lastName()), { force: true });
    break;
  case "set":
    break;
  default:
    // `ip` and `exec` fail: no guest exists, so the daemon can never open ssh to anything.
    console.error(`contract fake: no guest for ${command}`);
    process.exit(1);
}
