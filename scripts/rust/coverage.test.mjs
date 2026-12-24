import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { it } from "node:test";
import { fileURLToPath } from "node:url";
import { exclusionProblems, generatedFolder, isCounted, uncovered } from "./coverage.mjs";

const here = dirname(fileURLToPath(import.meta.url));

it("accepts the checked-in exclusion list", () => {
  const list = JSON.parse(readFileSync(join(here, "..", "..", "crates", "coverage-exclusions.json"), "utf8"));
  assert.deepEqual(exclusionProblems(list), []);
});

it("refuses to exclude anything but generated code, or without a reason", () => {
  const refused = [
    "crates/kinhin-core/src/lib.rs",
    "crates/kinhin-schema/src/",
    "crates/kinhin-schema/src/generated",
    `${generatedFolder}../lib.rs`,
    `${generatedFolder}..\\lib.rs`,
    `/${generatedFolder}`,
    "",
  ];
  for (const path of refused) assert.equal(exclusionProblems([{ path, reason: "because" }]).length, 1, path);
  assert.deepEqual(exclusionProblems([{ path: generatedFolder, reason: " " }]), [
    `${generatedFolder}: an exclusion needs a reason`,
  ]);
  assert.equal(exclusionProblems([null]).length, 2);
  assert.equal(exclusionProblems({}).length, 1);
});

it("counts the crates' own code only", () => {
  const root = resolve("/repo");
  const pkg = (name) => ({ name, manifest_path: join(root, "crates", name, "Cargo.toml") });
  const packages = [pkg("a"), pkg("b")];
  const metadata = { workspace_root: root, target_directory: resolve("/build"), packages };
  const exclusions = [{ path: "crates/a/src/generated/" }, { path: "crates/a/src/one.rs" }];
  const counted = (file, selected = packages) => isCounted(resolve(root, file), metadata, selected, exclusions);

  assert.equal(counted("crates/a/src/lib.rs"), true);
  assert.equal(counted("crates/a/src/tests/helper.rs"), true);
  assert.equal(counted("crates/a/build.rs"), true);
  assert.equal(counted("shared/by_path.rs"), true);
  assert.equal(counted("/build/debug/build/a/out/made.rs"), true);
  assert.equal(counted("crates/a/tests/it.rs"), false);
  assert.equal(counted("crates/a/src/generated/rpc.rs"), false);
  assert.equal(counted("crates/a/src/one.rs"), false);
  assert.equal(counted("crates/b/src/one.rs"), true);
  assert.equal(counted("/home/me/.cargo/registry/src/serde/src/lib.rs"), false);
  assert.equal(counted("crates/b/src/lib.rs", [packages[0]]), false);
  assert.equal(counted("shared/by_path.rs", [packages[0]]), false);
});

it("adds up the copies of a function and reports each gap once", () => {
  const region = (line, column, count, kind = 0) => [line, column, line, column + 1, count, 0, 0, kind];
  const copy = (...regions) => ({ filenames: ["a.rs"], regions });
  const functions = [
    copy(region(1, 1, 1), region(2, 1, 1), region(3, 1, 0), region(4, 1, 0)),
    copy(region(1, 1, 1), region(2, 1, 0), region(3, 1, 1), region(4, 1, 0), region(5, 1, 0, 3)),
    copy(region(8, 1, 0), region(9, 1, 0)),
    { filenames: ["skipped.rs"], regions: [region(1, 1, 0)] },
  ];
  const { total, missed } = uncovered({ data: [{ functions }] }, (file) => file === "a.rs");
  assert.equal(total, 6);
  assert.deepEqual(
    missed.map(({ line, isFunction }) => ({ line, isFunction })),
    [
      { line: 4, isFunction: false },
      { line: 8, isFunction: true },
    ],
  );
});
