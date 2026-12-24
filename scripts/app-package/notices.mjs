// Prints the licenses of the crates that are built into the kinhin command.
//
//   node scripts/app-package/notices.mjs <repository>
//
// It asks cargo which crates those are on this system, and copies the license files that each one carries. A crate
// without such a file is listed with the license that it names. scripts/app-package.sh runs this.
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync, readdirSync, statSync } from "node:fs";
import { dirname, join } from "node:path";
import { pathToFileURL } from "node:url";

const LICENSE_FILE = /^(licen[cs]e|copying|notice|unlicense|copyright)/i;

/** The crates that end up in `root`'s program: no build scripts and no tests, and none of our own. */
export function shipped(metadata, root) {
    const packages = new Map(metadata.packages.map((each) => [each.id, each]));
    const nodes = new Map(metadata.resolve.nodes.map((each) => [each.id, each]));
    const start = metadata.packages.find((each) => each.name === root);
    if (!start) throw new Error(`no crate is called ${root}`);
    const seen = new Set([start.id]);
    for (const id of seen) {
        for (const dependency of nodes.get(id).deps) {
            // The kind of a normal dependency is null.
            if (dependency.dep_kinds.some((each) => each.kind === null)) seen.add(dependency.pkg);
        }
    }
    return [...seen]
        .map((id) => packages.get(id))
        .filter((each) => each.source !== null)
        .sort((one, other) => (`${one.name} ${one.version}` < `${other.name} ${other.version}` ? -1 : 1));
}

/** The text of every license file in `folder`. */
function texts(folder) {
    return readdirSync(folder)
        .filter((name) => LICENSE_FILE.test(name) && statSync(join(folder, name)).isFile())
        .sort()
        .map((name) => readFileSync(join(folder, name), "utf8").replaceAll("\r\n", "\n").trim());
}

/** The notices, with a text that several crates share printed once. */
export function notices(crates, read = (crate) => texts(dirname(crate.manifest_path))) {
    const byText = new Map();
    const without = [];
    for (const crate of crates) {
        const name = `${crate.name} ${crate.version}`;
        const found = read(crate);
        if (found.length === 0) without.push(`${name}: ${crate.license ?? "no license named"}`);
        for (const text of found) byText.set(text, [...(byText.get(text) ?? []), name]);
    }
    const parts = ["======== The kinhin command: Rust crates ========"];
    for (const [text, names] of byText) parts.push(`${names.join("\n")}\n\n${text}`);
    if (without.length > 0) parts.push(`Crates that carry no license text of their own:\n\n${without.join("\n")}`);
    return `${parts.join(`\n\n${"-".repeat(80)}\n\n`)}\n`;
}

if (process.argv[1] && existsSync(process.argv[1]) && import.meta.url === pathToFileURL(process.argv[1]).href) {
    const cwd = process.argv[2];
    const host = /^host: (.+)$/m.exec(execFileSync("rustc", ["-vV"], { cwd, encoding: "utf8" }))[1];
    const arguments_ = ["metadata", "--format-version", "1", "--locked", "--filter-platform", host];
    const metadata = JSON.parse(execFileSync("cargo", arguments_, { cwd, encoding: "utf8", maxBuffer: 1 << 28 }));
    process.stdout.write(notices(shipped(metadata, "kinhin-cli")));
}
