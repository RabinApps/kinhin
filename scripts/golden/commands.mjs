// The list of commands, read from the binary itself: the rows of `kinhin help`, then the COMMANDS section of each
// command's --help, plus the hidden commands the help leaves out (read from the catalog while the Swift CLI exists).
import { existsSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { repo } from "./sandbox.mjs";

export const ALIASES = { ls: "list", rm: "delete", pipelines: "pipeline", sponsor: "support", "--version": "version", "-v": "version", "--help": "help", "-h": "help" };

const WORD = /^[a-z][a-z-]*$/;

function words(label) {
  const out = [];
  for (const token of label.trim().split(/\s+/)) {
    if (!WORD.test(token)) break;
    out.push(token);
  }
  return out;
}

export function overviewCommands(help) {
  const paths = [];
  let inGroup = false;
  for (const line of help.split("\n")) {
    if (/^[A-Z][A-Z ]+:$/.test(line)) inGroup = !/^(USAGE|EXIT CODES):$/.test(line);
    else if (inGroup && /^ {4}\S/.test(line)) paths.push(words(line.slice(4).split(/ {2,}/)[0]));
  }
  return paths;
}

export function subcommands(page) {
  const lines = page.split("\n");
  const start = lines.indexOf("COMMANDS:");
  if (start < 0) return [];
  const names = [];
  for (const line of lines.slice(start + 1)) {
    if (line === "") break;
    if (/^ {4}\S/.test(line)) names.push(line.trim().split(/\s+/)[0]);
  }
  return names;
}

export const takesJSON = (page) => /^OPTIONS:[\s\S]*?^ {4}--json\b/m.test(page);

/** Top-level names declared `hidden: true`: not in the help, still accepted. */
export function hiddenCommands() {
  const catalog = join(repo, "Sources/kinhin/Commands/Spec/CommandCatalog.swift");
  if (!existsSync(catalog)) return [];
  return readFileSync(catalog, "utf8")
    .split(/^ {12}(?=CommandSpec\()/m)
    .slice(1)
    .filter((block) => /^ {16}hidden: true/m.test(block))
    .map((block) => /^ {16}name: "([^"]+)"/m.exec(block)[1]);
}

/** Every command path mapped to its --help page. */
export async function discover(run) {
  const help = (await run(["help"])).stdout;
  const pages = new Map();
  const queue = [...overviewCommands(help), ...hiddenCommands().map((name) => [name])];
  while (queue.length) {
    const path = queue.shift();
    for (let length = 1; length <= path.length; length++) {
      const prefix = path.slice(0, length);
      const key = prefix.join(" ");
      if (pages.has(key)) continue;
      const page = (await run([...prefix, "--help"])).stdout;
      // `help --help` and words that are operands, not subcommands, answer with the same page as their parent.
      pages.set(key, page);
      for (const sub of subcommands(page)) queue.push([...prefix, sub]);
    }
  }
  return pages;
}

/** The command a step runs: the longest known path its leading words name. */
export function commandOf(args, pages) {
  const named = args.map((arg) => ALIASES[arg] ?? arg);
  let found = null;
  for (let length = 1; length <= named.length; length++) {
    const key = named.slice(0, length).join(" ");
    if (pages.has(key)) found = key;
  }
  return found;
}
