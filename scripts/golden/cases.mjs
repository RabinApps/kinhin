// The scenarios. Each runs its steps in order in one fresh sandbox and is one file, expected/<name>.txt. A step is
// a command line (an array), or { args, stdin, env }. `daemon` starts the binary's own daemon first, on the contract
// suite's fake tart and forge. Anything added to the CLI needs a step here (coverage in golden.test.mjs).
import { writeFileSync, mkdirSync } from "node:fs";
import { join } from "node:path";
import { until } from "../../Tests/Contract/harness.mjs";

const step = (line, extra = {}) => ({ args: line.split(" ").filter(Boolean), ...extra });
const steps = (...lines) => lines.map((line) => (typeof line === "string" ? step(line) : line));

/** A config with one Gitea account on the fake forge. */
const gitea = (changes) => (box) => box.writeConfig(changes);
const giteaToken = { env: { KINHIN_TOKEN_GITEA: "golden-token" } };
const noToken = { env: { KINHIN_TOKEN_GITEA: "" } };

const logLines = ["2026-01-01 10:00:00 [info] [fleet] first line", "2026-01-01 10:00:01 [warn] [forge] second line", "2026-01-01 10:00:02 [error] [tart] third line"];
const writeLog = (box) => {
  mkdirSync(join(box.support, "logs"), { recursive: true });
  writeFileSync(join(box.support, "logs", "kinhin.log"), logLines.join("\n") + "\n");
};

const workflow = `name: Golden
on: push
jobs:
  build:
    runs-on: self-hosted
    steps:
      - name: Say hello
        run: echo hello from the workflow
`;

const oldConfig = `repo: owner/name
toolchains:
  cache:
    max_gb: 20
`;

const tasks = `tasks:
  - name: greet
    run: echo hello from the task
    isolation: none
`;

const host = { keys: ["memoryGB"] }; // `doctor --json` reports the Mac's

/** Records a file a step wrote. */
const show = (file) => ({ show: file });

// The contract config is JSON; the commands that edit a config rewrite lines, so they get block-style YAML.
// `disk_gb: 0` keeps the host's free disk out of the capacity: unset, a Tart VM counts as 50 GB.
const editable = (extra = "") => (box) =>
  writeFileSync(
    join(box.support, "config.yaml"),
    `accounts:
  - name: gitea
    forge: gitea
    scope: ${box.forge.repository}
    instance: ${box.forge.url}
    labels: [kinhin]
tart_path: ${box.settings.tart_path}
min_runners: 0
max_runners: 1
vm:
  cpu: 1
  memory_gb: 2
disk_gb: 0
${extra}`
  );

/** The daemon has polled the forge and adopted the seeded instance. */
const busyFleet = async (box) => {
  // The seeded instance fills the cap of one, so the daemon never clones another at a moment of its own choosing.
  box.seed("kct-busy", { busy: true });
  box.forge.queued.push(box.forge.queuedJob(11), box.forge.queuedJob(12));
};
const polled = (box) =>
  until(async () => {
    const { stdout } = await box.run(["jobs", "--json"]);
    const healing = (await box.run(["heal", "--json"])).stdout;
    return stdout.includes("job-11") && stdout.includes("job-7") && healing.includes("tahoe-base");
  }, "the daemon to list the jobs", 30_000);

export const scenarios = [
  // MARK: help, version and dispatch
  {
    name: "dispatch",
    steps: [
      ...steps("", "help", "--help", "-h", "help status", "help image list", "help nosuch", "nosuch", "statsu", "status --nope", "image frobnicate", "status --json=1"),
      { args: ["image digest", "nosuch"] },
    ],
    ...host,
  },
  { name: "version", steps: steps("version", "--version", "-v") },
  { name: "support", steps: steps("support", "sponsor") },
  { name: "issue", steps: steps("issue --print", "issue --json") },
  { name: "keychain-verify", steps: steps("keychain-verify", "--keychain-verify") },

  // MARK: config
  {
    name: "config",
    steps: steps(
      "config validate", "config validate --json", "config reload", "config init", "config init", "config init --force",
      "config", "config validate", "config validate --json", "config validate nosuch.yaml", "config validate nosuch.yaml --json"
    ),
  },
  {
    name: "config-invalid",
    setup: (box) => box.write("bad.yaml", "max_runners: lots\nnot_a_key: 1\n"),
    steps: steps("config validate bad.yaml", "config validate bad.yaml --json"),
  },
  {
    name: "config-migrate",
    setup: (box) => writeFileSync(join(box.support, "config.yaml"), oldConfig),
    steps: [...steps("config migrate", "config migrate --write"), show("../s/config.yaml"), step("config migrate")],
  },
  {
    name: "config-export-import",
    setup: gitea(),
    steps: [
      ...steps("config export", "config export out.yaml", "config export out.yaml", "config export out.yaml --force"),
      show("out.yaml"), ...steps("config import out.yaml"),
      step("config import -", { stdin: "max_runners: 3\n" }), step("config import - --yes", { stdin: "max_runners: 3\n" }),
      ...steps( "config import nosuch.yaml", "config import"),
      step("config import -", { stdin: "max_runners: lots\n" }),
    ],
  },
  { name: "config-reload-daemon", daemon: true, steps: steps("config reload", "config reload --yes") },

  // MARK: auth
  {
    name: "auth",
    setup: editable(),
    steps: [
      step("auth list", noToken), step("auth list --json", noToken),
      step("auth status", noToken), step("auth status --json", noToken), step("auth status --quiet", noToken),
      step("auth list", giteaToken), step("auth list --json", giteaToken),
      step("auth status --json --account gitea", giteaToken), step("auth status --account nosuch --json", giteaToken),
      step("auth add second --gitea --scope owner/other --instance http://127.0.0.1:1"),
      step("auth add second --gitea --scope owner/other"), step("auth add third --scope owner/other"), step("auth add"),
      step("auth list"),
      step("auth set --account second --token-stdin", { stdin: "golden-second\n" }),
      step("auth set --account nosuch --token-stdin", { stdin: "golden-second\n" }),
      step("auth set --account second --token-stdin"),
      step("auth clear --account second"), step("auth remove second"), step("auth remove nosuch"), step("auth remove"),
      step("auth --nope"), step("auth repair --nope"),
    ],
  },

  // MARK: doctor and setup
  {
    name: "doctor-fresh",
    steps: steps("doctor", "doctor --json", "doctor --quiet", "doctor --nope"),
    ...host,
  },
  {
    name: "doctor-configured",
    setup: gitea(),
    steps: [step("doctor --check-tokens --json", giteaToken), step("doctor --bundle bundle.txt"), show("bundle.txt")],
    ...host,
  },
  {
    name: "setup",
    steps: steps(
      "setup", "setup status", "setup status --json", "setup status --quiet", "setup-status", "setup-status --json",
      "setup repair", "setup repair nosuch", "setup repair host-agent --nope", "setup repair docker --method nosuch",
      "setup repair container --nope", "setup repair tart --nope"
    ),
    ...host,
  },

  // MARK: runtimes
  {
    name: "runtimes",
    setup: editable(),
    steps: steps(
      "runtimes --no-health", "runtimes --no-health --json", "runtimes route", "runtimes route add owner/repo tart",
      "runtimes route add owner/repo@Build host", "runtimes route add owner/repo@Build host --consent",
      "runtimes route add owner/repo nosuch", "runtimes route add", "runtimes --no-health",
      "runtimes route remove owner/repo", "runtimes route remove owner/repo", "runtimes route remove",
      "runtimes size", "runtimes size --json", "runtimes size tart --cpu 2 --memory 4", "runtimes size tart --json",
      "runtimes size nosuch", "runtimes size nosuch --json", "runtimes size tart --cpu lots"
    ),
  },

  // MARK: images and toolchains
  { name: "image-prepare", steps: steps("image prepare --all --target x", "image prepare --nope", "image --nope"), setup: gitea() },
  {
    name: "image-list",
    setup: gitea(),
    steps: steps(
      "image list", "image list --json", "image ls --json", "image list --runtime tart --json", "image list --runtime nosuch",
      "image delete", "image delete nosuch", "image rm nosuch", "image delete nosuch --yes", "image prune",
      "image digest", "image digest 127.0.0.1:1/golden/image:1", "image rollback", "image rollback --image nosuch",
      "image update --image nosuch", "image update --nope"
    ),
  },
  {
    name: "toolchains",
    setup: (box) => {
      box.writeConfig();
      box.write("project/package.json", JSON.stringify({ name: "golden", engines: { node: "22" } }));
      box.write("project/go.mod", "module golden\n\ngo 1.24\n");
    },
    steps: steps(
      "toolchains", "toolchains --json", "toolchains detect project", "toolchains detect project --json",
      "toolchains detect project --write", "toolchains detect project --write", "toolchains detect nosuch",
      "toolchains list-images", "toolchains prune --dry-run", "toolchains prune", "toolchains helper",
      "toolchains helper --linux", "toolchains add", "toolchains add nosuch-tool",
      "toolchains inspect", "toolchains inspect --json", "toolchains inspect --project nosuch/repo"
    ),
  },
  {
    name: "mobile",
    setup: (box) => {
      box.write("app/App.xcodeproj/project.pbxproj", "// golden\n");
      box.write("empty/README.md", "nothing\n");
    },
    steps: steps(
      "mobile", "mobile init app --dry-run", "mobile init app --ci github", "mobile init app --ci github",
      "mobile init empty", "mobile init nosuch", "mobile init app --framework nosuch", "mobile init app --ci nosuch"
    ),
  },

  // MARK: running, no daemon
  {
    name: "no-daemon",
    setup: gitea(),
    steps: steps(
      "status", "status --json", "status --quiet", "pause", "pause --json", "resume", "resume --json", "stop", "stop --json",
      "stop --quiet", "jobs", "jobs --json", "queue", "queue --json", "queue next 11", "queue clear 11", "pipeline",
      "pipeline --json", "pipelines", "heal", "heal --json", "heal --quiet", "heal approve x", "heal dismiss x",
      "telemetry", "telemetry --json", "telemetry --quiet", "requeue", "requeue gitea", "skip", "skip gitea",
      "eta", "eta --json", "eta status", "eta status --json", "eta status --quiet", "eta nosuch",
      "eta clear", "eta clear --json", "eta clear --yes", "eta rebuild", "eta rebuild --json", "eta rebuild --yes"
    ),
  },
  { name: "start-unconfigured", steps: steps("start", "start --nope") },
  {
    name: "daemon",
    steps: steps("daemon --nope", "daemon nosuch", "daemon restart", "daemon restart --force", "daemon install --nope", "daemon uninstall --nope"),
  },
  { name: "logs", setup: writeLog, steps: steps("logs", "logs -n 2", "logs -n lots", "logs --nope") },
  { name: "watch", steps: steps("watch --nope") },

  // MARK: running, with a daemon
  {
    name: "daemon-reads",
    setup: busyFleet,
    daemon: true,
    ready: polled,
    steps: steps(
      "status", "status --json", "status --quiet", "jobs", "jobs --running", "jobs --queued", "jobs --json",
      "jobs --forge gitea --json", "jobs --forge nosuch", "queue", "queue --json", "pipeline", "pipeline --json",
      "pipeline kct-busy", "pipeline kct-busy --json", "pipeline nosuch --json", "heal", "heal --json", "heal approve nosuch",
      "heal dismiss nosuch", "telemetry", "telemetry --json", "requeue gitea", "skip gitea", "requeue nosuch",
      "eta status", "eta status --json"
    ),
    // How full this Mac is, how old the last poll is, and the random ids of healing events.
    keys: ["memoryUsedGB", "queueAgeSeconds"],
    replace: [[/\bh-[0-9a-f]{8}\b/g, "h-<ID>"], [/\b\d+(h\d+m|d|h \d+m|m \d+s|s|m|h)\b( ago| old)?/g, "<AGE>"]],
  },
  {
    name: "daemon-control",
    setup: busyFleet,
    daemon: true,
    ready: polled,
    steps: steps(
      "queue next job-nosuch", "queue next gitea/contract/repo/job-12[kinhin]", "queue next gitea/contract/repo/job-11[kinhin] --at 1",
      "queue --json", "queue clear gitea/contract/repo/job-12[kinhin]", "queue clear job-nosuch",
      "pause", "pause --json", "resume", "resume --json", "eta clear --yes", "eta clear --yes --json",
      "eta rebuild --yes", "eta rebuild --yes --json", "start", "stop --json", "start", "stop", "stop --quiet"
    ),
  },

  // MARK: alerts and sandbox
  { name: "alerts-unconfigured", setup: gitea(), steps: steps("alerts", "alerts test", "alerts set-token") },
  {
    name: "alerts",
    setup: (box) => box.writeConfig({ alerts: { enabled: false, webhooks: [{ name: "local", url: `${box.forge.url}/hook`, format: "generic" }] } }),
    steps: [
      ...steps("alerts test --webhook nosuch", "alerts test", "alerts test --webhook local"),
      step("alerts set-token local --token-stdin", { stdin: "golden-alert\n" }),
      step("alerts set-token local --token-stdin"),
    ],
  },
  {
    name: "sandbox",
    steps: steps(
      "sandbox", "sandbox status", "sandbox status --json", "sandbox status --quiet", "sandbox install --users lots",
      "sandbox setup --users lots", "sandbox uninstall --dry-run", "sandbox install --nope", "sandbox setup --nope",
      "sandbox allow-own-user --nope", "sandbox refuse-own-user --nope"
    ),
  },

  // MARK: tasks
  {
    name: "tasks",
    setup: (box) => {
      editable(tasks)(box);
      box.write("job.sh", "#!/bin/sh\njq . data.json\n");
    },
    steps: [
      ...steps("task", "task list", "task list --json", "task history", "task history --json", "task logs greet", "task logs greet --json"),
      ...steps("task run greet", "task run greet --json", "task history greet", "task history greet --limit 1 --json"),
      ...steps("task logs greet", "task logs greet --json", "task logs greet --tail 1", "task run nosuch", "task run nosuch --json"),
      ...steps("task check greet", "task check greet --json", "task check nosuch"),
      ...steps("task disable greet", "task enable greet", "task disable greet --json", "task enable greet --json", "task enable nosuch"),
      ...steps("task analyze job.sh", "task analyze job.sh --json", "task analyze nosuch"),
      step("task add nightly --run true --cron 0_3_* --json"),
      { args: ["task", "add", "nightly", "--run", "true", "--cron", "0 3 * * *", "--timezone", "UTC", "--isolation", "none"] },
      { args: ["task", "add", "hourly", "--run", "true", "--every", "1h", "--isolation", "none", "--json"] },
      ...steps("task add nightly --run true", "task add", "task list --json"),
    ],
    keys: ["duration", "durationSeconds", "nextRun", "lastRun", "started", "finished"],
    // Run ids are eight hex digits; the history table ends its rows with how long each run took.
    replace: [[/\b(?=[0-9a-f]*\d)[0-9a-f]{8}\b/g, "<RUN-ID>"], [/(<TIME> {2})\d+(\.\d+)? ?(ms|s|m|h)\b */g, "$1<DURATION>"]],
  },
  {
    name: "task-secrets",
    setup: gitea(),
    steps: [
      step("task set-secret api --token-stdin", { stdin: "golden-secret\n" }),
      step("task set-secret api --token-stdin"),
      ...steps("task set-secret", "task secrets", "task secrets list", "task secrets check api", "task secrets rotate", "task secrets delete api", "task secrets nosuch"),
    ],
  },

  // MARK: disk, benchmarks and reset
  {
    name: "cleanup",
    setup: (box) => {
      box.writeConfig();
      box.seed("kct-leftover");
    },
    steps: steps("cleanup", "cleanup --json", "cleanup --vms --json", "cleanup --image --cache", "cleanup --nope"),
  },
  { name: "bench", setup: gitea(), steps: steps("bench nosuch", "bench nosuch --json", "bench --iterations 99", "bench --runtime nosuch --json") },
  { name: "reset", setup: gitea(), steps: steps("reset", "reset --scope nosuch", "reset --nope") },

  // MARK: workflows
  {
    name: "workflow-test",
    setup: (box) => box.write(".github/workflows/golden.yml", workflow),
    steps: steps(
      "workflow", "workflow test --list", "workflow test --list --json", "workflow test", "workflow test --json",
      "workflow test --job nosuch", "workflow test nosuch.yml"
    ),
    keys: ["duration", "durationSeconds", "seconds"],
    replace: [[/\b\d+(\.\d+)?s\b/g, "<DURATION>"]],
  },
  {
    name: "workflow-route",
    setup: (box) => {
      box.writeConfig();
      box.write(".github/workflows/golden.yml", workflow);
    },
    steps: steps(
      "workflow route .github/workflows/golden.yml docker --dry-run", "workflow route .github/workflows/golden.yml docker --dry-run --json",
      "workflow route .github/workflows/golden.yml host", "workflow route Golden tart --json", "workflow route nosuch docker", "workflow route"
    ),
  },

  // MARK: video
  {
    name: "video",
    steps: steps(
      "video list", "video list --json", "video init demo", "video init demo", "video list", "video list --json",
      "video theme", "video theme list", "video theme list --json", "video theme new mine", "video theme new mine",
      "video theme new", "video theme list --json", "video validate demo", "video validate --all", "video build demo",
      "video build nosuch", "video build demo --theme", "video record --seconds 0", "video record --seconds 0 --json",
      "video record --nope", "video", "video music",
      "video music list", "video music list --json", "video music search calm --limit 0", "video music search calm --limit 0 --json",
      "video music preview", "video music add",
      "video music add nosuch-track", "video music add 1 --volume 9"
    ),
  },

  // MARK: agents and updates
  {
    name: "mcp",
    setup: gitea(),
    steps: [
      step("mcp", {
        stdin: [
          { jsonrpc: "2.0", id: 1, method: "initialize", params: { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "golden", version: "0" } } },
          { jsonrpc: "2.0", method: "notifications/initialized" },
          { jsonrpc: "2.0", id: 2, method: "tools/list" },
          { jsonrpc: "2.0", id: 3, method: "tools/call", params: { name: "nosuch", arguments: {} } },
        ]
          .map((message) => JSON.stringify(message) + "\n")
          .join(""),
      }),
      step("mcp --nope"),
    ],
    jsonLines: true,
  },
  { name: "update", steps: steps("update --version nosuch", "update --version", "update --nope") },
];
