// Replaces only what differs between two runs or two machines: paths, times, ids, the version and the host's size.
// A --json document is re-serialized (sorted keys, two spaces) so that a golden does not pin one encoder's spacing
// or `\/` escapes; stdout that is not JSON under --json is kept as written and marked.
import { hostname } from "node:os";
import { repo, binary } from "./sandbox.mjs";

/** JSON keys whose values the host or the clock decides, at any depth. */
const HOST_KEYS = new Set(["logicalCores", "memoryTotalGB", "freeDiskGB", "bindingConstraint"]);
const TIME_KEY = /[a-z](At|Since|Until)$|^(date|timestamp)$/;

function scrub(value, keys, key = "") {
  if (keys.has(key)) return `<${key}>`;
  if (TIME_KEY.test(key) && (typeof value === "number" || typeof value === "string")) return "<TIME>";
  if (Array.isArray(value)) return value.map((item) => scrub(item, keys));
  if (value && typeof value === "object") {
    return Object.fromEntries(
      Object.keys(value)
        .sort()
        .map((name) => [name, scrub(value[name], keys, name)])
    );
  }
  return value;
}

export function makeNormalizer(box, version, { keys = [], replace = [] } = {}) {
  const volatile = new Set([...HOST_KEYS, ...keys]);
  const literals = [
    [box.real, "<ROOT>"],
    [box.root, "<ROOT>"],
    [binary(), "<BIN>"],
    [repo, "<REPO>"],
    [box.forge.url, "<FORGE>"],
    [box.forge.url.replace("http://", ""), "<FORGE-HOST>"],
    [version, "<VERSION>"],
    [hostname(), "<HOSTNAME>"],
  ];

  const text = (input) => {
    let out = input;
    for (const [from, to] of literals) out = out.replaceAll(from, to).replaceAll(from.replaceAll("/", "\\/"), to);
    out = out
      // Foundation's own complaints when a Mac has no URL cache for kinhin yet, which the sandbox does not let it make.
      .replace(/^\S+ \S+ kinhin\[\d+:\d+\] (NetworkStorageDB:|The read-connection to the DB=|DEBUG: there is no SQL cache DB |writeDBwithCachedResponse-ERROR:).*\n/gm, "")
      .replace(/\b\d{4}-\d{2}-\d{2}[T ]\d{2}[:-]\d{2}[:-]\d{2}(\.\d+)?(Z|[+-]\d{2}:?\d{2})?/g, "<TIME>")
      .replace(/\b[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}\b/gi, "<UUID>")
      .replace(/\b\d{4}-\d{2}-\d{2} \d{2}:\d{2}\b/g, "<TIME>")
      // macOS's own wording for a connection it could not make.
      .replace(/(token endpoint unreachable: ).*/g, "$1<OS error>")
      // The host's size and OS, as `doctor` and `status` print them.
      .replace(/\b\d+ cores · \d+ GB RAM · \d+ GB free disk/g, "<N> cores · <N> GB RAM · <N> GB free disk")
      .replace(/^( *(?:cores|memory|free disk): +)\d+/gm, "$1<N>")
      // Which of CPU, memory or disk binds capacity, and by how much. The cap itself is the config's.
      .replace(/\b(cpu|memory|free disk) \((need )?\d+[^()\n]*(per VM)[^()\n]*\)/g, "<HOST-BINDING>")
      .replace(/\bRAM [\d.]+\/\d+ GB/g, "RAM <N>/<N> GB")
      .replace(/(macOS:? +)(Version )?[\d.]+ \(Build \w+\)/g, "$1$2<OS>");
    for (const [pattern, to] of replace) out = out.replace(pattern, to);
    return out;
  };

  return {
    text,
    /** Newline-delimited JSON (`mcp`): each line re-serialized. */
    lines: (output) =>
      output
        .split("\n")
        .map((line) => (line.startsWith("{") ? text(JSON.stringify(scrub(JSON.parse(line), volatile))) : text(line)))
        .join("\n"),
    stdout(output, json) {
      if (!json || output === "") return text(output);
      try {
        return text(JSON.stringify(scrub(JSON.parse(output), volatile), null, 2) + "\n");
      } catch {
        return `<NOT JSON>\n${text(output)}`;
      }
    },
  };
}
