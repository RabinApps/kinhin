// Prints a WiX source file with a component for each file of the staged app, except the two programs, which
// packaging/app/windows/kinhin.wxs describes itself.
//
//   node scripts/app-package/wix-files.mjs <staged folder>
//
// The names of components come from the paths, so they are the same in every build. scripts/app-package/windows.sh runs
// this.
import { createHash } from "node:crypto";
import { existsSync, readdirSync } from "node:fs";
import { join } from "node:path";
import { pathToFileURL } from "node:url";

const OWN = new Set(["kinhin_app.exe", "kinhin.exe"]);

const quoted = (text) =>
    text.replaceAll("&", "&amp;").replaceAll("<", "&lt;").replaceAll('"', "&quot;").replaceAll("$(", "$$$$(");
/** An id has at most 72 characters, and few kinds of them. */
const id = (kind, path) => `${kind}_${createHash("sha256").update(path).digest("hex").slice(0, 32)}`;

/** The files below `folder`, in a fixed order: `{ name }` for a file, `{ name, entries }` for a folder. */
export function tree(folder) {
    return readdirSync(folder, { withFileTypes: true })
        .map((entry) => {
            const inside = entry.isDirectory() ? { entries: tree(join(folder, entry.name)) } : {};
            return { name: entry.name, ...inside };
        })
        .sort((one, other) => (one.name < other.name ? -1 : 1));
}

/** The source file for `entries`, which come from `tree`. */
export function fragment(entries) {
    const components = [];
    const lines = (list, folder, indent) =>
        list.flatMap(({ name, entries: inside }) => {
            const path = folder === "" ? name : `${folder}/${name}`;
            if (inside) {
                const content = lines(inside, path, `${indent}  `);
                if (content.length === 0) return [];
                const opening = `${indent}<Directory Id="${id("d", path)}" Name="${quoted(name)}">`;
                return [opening, ...content, `${indent}</Directory>`];
            }
            if (OWN.has(path)) return [];
            const component = id("c", path);
            components.push(component);
            return [
                `${indent}<Component Id="${component}" Guid="*">`,
                `${indent}  <File Id="${id("f", path)}" Source="$(var.Stage)/${quoted(path)}" KeyPath="yes" />`,
                `${indent}</Component>`,
            ];
        });
    const content = lines(entries, "", "      ");
    return [
        '<?xml version="1.0" encoding="UTF-8"?>',
        '<Wix xmlns="http://schemas.microsoft.com/wix/2006/wi">',
        "  <Fragment>",
        '    <DirectoryRef Id="INSTALLFOLDER">',
        ...content,
        "    </DirectoryRef>",
        "  </Fragment>",
        "  <Fragment>",
        '    <ComponentGroup Id="Files">',
        ...components.map((component) => `      <ComponentRef Id="${component}" />`),
        "    </ComponentGroup>",
        "  </Fragment>",
        "</Wix>",
        "",
    ].join("\n");
}

if (process.argv[1] && existsSync(process.argv[1]) && import.meta.url === pathToFileURL(process.argv[1]).href) {
    process.stdout.write(fragment(tree(process.argv[2])));
}
