// The CLI's goldens (README.md): every scenario of cases.mjs run against the built binary, compared with expected/.
// KINHIN_UPDATE_GOLDEN=1 rewrites expected/. KINHIN_GOLDEN_BIN picks another binary.
import assert from "node:assert/strict";
import { existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { availableParallelism } from "node:os";
import { dirname, join } from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath } from "node:url";
import { scenarios } from "./cases.mjs";
import { commandOf, discover, takesJSON } from "./commands.mjs";
import { makeNormalizer } from "./normalize.mjs";
import { assertSandboxHolds, makeGoldenSandbox } from "./sandbox.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const expected = join(here, "expected");
const update = process.env.KINHIN_UPDATE_GOLDEN === "1";
const exceptions = JSON.parse(readFileSync(join(here, "exceptions.json"), "utf8"));

await assertSandboxHolds();

let version;
let pages;
{
  const box = await makeGoldenSandbox();
  try {
    version = (await box.run(["version"])).stdout.trim().split(" ").at(-1);
    pages = await discover((args) => box.run(args));
  } finally {
    await box.close();
  }
}

const quoted = (arg) => (/^[\w@%+=:,./<>-]+$/.test(arg) ? arg : JSON.stringify(arg));

async function transcript(scenario) {
  const box = await makeGoldenSandbox();
  try {
    await scenario.setup?.(box);
    const normalize = makeNormalizer(box, version, scenario);
    if (scenario.daemon) {
      await box.start();
      await scenario.ready?.(box);
    }
    const blocks = [];
    for (const { args, stdin, env, show } of scenario.steps) {
      if (show) {
        blocks.push(`$ cat ${show}\n${normalize.text(box.read(show)).replace(/\n$/, "")}`);
        continue;
      }
      const result = await box.run(args, { stdin, env });
      const json = args.includes("--json");
      const lines = [`$ kinhin ${args.map(quoted).join(" ")}`.trimEnd()];
      for (const [name, value] of Object.entries(env ?? {})) lines.push(`env: ${name}=${value ? "<set>" : "<unset>"}`);
      if (stdin) lines.push(`stdin: ${JSON.stringify(stdin)}`);
      lines.push(`exit: ${result.signal ?? result.code}`);
      for (const [stream, output] of [
        ["stdout", scenario.jsonLines ? normalize.lines(result.stdout) : normalize.stdout(result.stdout, json)],
        ["stderr", normalize.text(result.stderr)],
      ]) {
        if (output) lines.push(`--- ${stream}`, output.replace(/\n$/, ""));
      }
      blocks.push(lines.join("\n"));
    }
    return blocks.join("\n\n") + "\n";
  } finally {
    await box.close();
  }
}

function compare(file, actual) {
  if (update) {
    mkdirSync(dirname(file), { recursive: true });
    writeFileSync(file, actual);
    return;
  }
  assert.ok(existsSync(file), `no golden ${file}: run with KINHIN_UPDATE_GOLDEN=1 and review it`);
  assert.equal(actual, readFileSync(file, "utf8"));
}

const helpFile = (command) => `${command.replaceAll(" ", "_")}.txt`;
const concurrency = Math.max(2, Math.min(8, availableParallelism() - 2));

describe("cli goldens", { concurrency }, () => {
  for (const scenario of scenarios) {
    it(scenario.name, async () => compare(join(expected, `${scenario.name}.txt`), await transcript(scenario)));
  }
  for (const [command, page] of pages) {
    it(`${command} --help`, () => compare(join(expected, "help", helpFile(command)), page.replaceAll(version, "<VERSION>")));
  }
});

describe("cli golden coverage", () => {
  const run = scenarios.flatMap((scenario) => scenario.steps)
    .filter(({ args }) => args && !args.includes("--help") && !args.includes("-h"))
    .map(({ args }) => ({ args, command: commandOf(args, pages) }));

  it("runs every command", () => {
    const uncovered = [...pages.keys()].filter((command) => !run.some((step) => step.command === command));
    assert.deepEqual(uncovered, [], "commands with no step in scripts/golden/cases.mjs");
  });

  it("runs --json wherever a command takes it", () => {
    const uncovered = [...pages]
      .filter(([command, page]) => takesJSON(page) && !run.some((step) => step.command === command && step.args.includes("--json")))
      .map(([command]) => command);
    assert.deepEqual(uncovered, [], "commands whose --json has no step in scripts/golden/cases.mjs");
  });

  it("lists only real commands as exceptions", () => {
    for (const [command, reason] of Object.entries(exceptions)) {
      assert.ok(pages.has(command), `exceptions.json names an unknown command: ${command}`);
      assert.ok(reason, `${command} needs a reason`);
    }
  });

  it("has no golden without a case", () => {
    const names = new Set([...scenarios.map((s) => `${s.name}.txt`), ...[...pages.keys()].map((c) => join("help", helpFile(c)))]);
    assert.equal(new Set(scenarios.map((s) => s.name)).size, scenarios.length, "two scenarios share a name");
    if (!existsSync(expected)) return;
    const stale = readdirSync(expected, { recursive: true }).filter((file) => file.endsWith(".txt") && !names.has(file));
    if (update) for (const file of stale) rmSync(join(expected, file));
    else assert.deepEqual(stale, [], "goldens nothing produces");
  });
});

