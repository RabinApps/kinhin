// No unsafe code: every crate root forbids it, every crate takes the workspace lints, and no source file holds the
// keyword or another level for the lint. The compiler enforces the `forbid`; this check notices when one is missing.
import { readdirSync, readFileSync } from "node:fs";
import { dirname, join, relative } from "node:path";

const rootKinds = new Set(["lib", "rlib", "dylib", "cdylib", "staticlib", "proc-macro", "bin", "custom-build"]);
const forbid = /#!\s*\[\s*forbid\s*\(\s*unsafe_code\s*\)\s*\]/g;
const blank = (text) => text.replace(/[^\n]/g, " ");

/** Rust source with comments, strings and character literals blanked out. Lines keep their numbers. */
export function codeOnly(source) {
  let out = "";
  let at = 0;
  while (at < source.length) {
    const rest = source.slice(at);
    let length = 1;
    let keep = true;
    let match;
    if (rest.startsWith("//")) {
      length = (rest.indexOf("\n") + 1 || rest.length + 1) - 1;
      keep = false;
    } else if (rest.startsWith("/*")) {
      length = blockCommentLength(rest);
      keep = false;
    } else if ((match = /^(?:b|c)?r(#*)"/.exec(rest))) {
      const end = rest.indexOf(`"${match[1]}`, match[0].length);
      length = end < 0 ? rest.length : end + 1 + match[1].length;
      keep = false;
    } else if ((match = /^"(?:[^"\\]|\\[^])*"?/.exec(rest)) || (match = /^'(?:\\[^][^'\n]*|[^'\\\n])'/u.exec(rest))) {
      length = match[0].length;
      keep = false;
    } else if ((match = /^[\p{L}\p{N}_]+/u.exec(rest))) {
      // A whole word at once, so that the r in `for` does not start a raw string.
      length = match[0].length;
    }
    const piece = rest.slice(0, length);
    out += keep ? piece : blank(piece);
    at += length;
  }
  return out;
}

function blockCommentLength(text) {
  let depth = 0;
  for (const match of text.matchAll(/\/\*|\*\//g)) {
    depth += match[0] === "/*" ? 1 : -1;
    if (depth === 0) return match.index + 2;
  }
  return text.length;
}

/** The line and text of each use of `unsafe`, or of the lint `unsafe_code` other than to forbid it. */
export function unsafeUses(source) {
  const code = codeOnly(source).replace(forbid, blank);
  return [...code.matchAll(/\bunsafe(?:_code)?\b/g)].map((match) => ({
    line: code.slice(0, match.index).split("\n").length,
    word: match[0],
  }));
}

export const forbidsUnsafe = (source) => codeOnly(source).search(forbid) >= 0;

/** The lines of one table of a Cargo.toml, without comments. */
function table(manifest, name) {
  const lines = manifest.split(/\r?\n/).map((line) => line.replace(/#.*/, "").trim());
  const start = lines.indexOf(`[${name}]`);
  if (start < 0) return [];
  const end = lines.findIndex((line, index) => index > start && line.startsWith("["));
  return lines.slice(start + 1, end < 0 ? undefined : end);
}

export function unsafeProblems(metadata) {
  const problems = [];
  const show = (file) => relative(metadata.workspace_root, file).replaceAll("\\", "/");

  const workspaceManifest = join(metadata.workspace_root, "Cargo.toml");
  const lints = table(readFileSync(workspaceManifest, "utf8"), "workspace.lints.rust");
  if (!lints.some((line) => /^unsafe_code\s*=\s*"forbid"$/.test(line))) {
    problems.push(`${show(workspaceManifest)}: [workspace.lints.rust] must set unsafe_code = "forbid"`);
  }

  for (const pkg of metadata.packages) {
    const own = table(readFileSync(pkg.manifest_path, "utf8"), "lints");
    if (!own.some((line) => /^workspace\s*=\s*true$/.test(line))) {
      problems.push(`${show(pkg.manifest_path)}: [lints] must set workspace = true`);
    }
    for (const target of pkg.targets) {
      if (!target.kind.some((kind) => rootKinds.has(kind))) continue;
      if (!forbidsUnsafe(readFileSync(target.src_path, "utf8"))) {
        problems.push(`${show(target.src_path)}:1: this crate root needs #![forbid(unsafe_code)]`);
      }
    }
    const folder = dirname(pkg.manifest_path);
    for (const entry of readdirSync(folder, { recursive: true, withFileTypes: true })) {
      if (!entry.isFile() || !entry.name.endsWith(".rs")) continue;
      const file = join(entry.parentPath, entry.name);
      for (const use of unsafeUses(readFileSync(file, "utf8"))) {
        const why = use.word === "unsafe" ? "unsafe code is not allowed" : "unsafe_code may only be forbidden";
        problems.push(`${show(file)}:${use.line}: ${why}`);
      }
    }
  }
  return problems;
}
