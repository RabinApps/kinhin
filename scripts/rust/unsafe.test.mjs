import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { it } from "node:test";
import { codeOnly, forbidsUnsafe, unsafeProblems, unsafeUses } from "./unsafe.mjs";

it("finds unsafe code and every level of the lint but forbid", () => {
  const source = [
    "#![forbid(unsafe_code)]",
    "#[allow(unsafe_code)]",
    "#[cfg_attr(windows, expect(unsafe_code, reason = \"x\"))]",
    "fn f<'a>(x: &'a u8) -> u8 { unsafe { *x } }",
    "unsafe extern \"C\" {}",
  ].join("\n");
  assert.deepEqual(unsafeUses(source), [
    { line: 2, word: "unsafe_code" },
    { line: 3, word: "unsafe_code" },
    { line: 4, word: "unsafe" },
    { line: 5, word: "unsafe" },
  ]);
});

it("ignores comments, strings and longer names", () => {
  const source = [
    "// unsafe",
    "/* unsafe /* nested */ unsafe */",
    'let a = "unsafe \\" unsafe";',
    'let b = r#"unsafe " unsafe"#; let c = br"unsafe\\";',
    "let d = ['\"', '\\'', '\\u{41}']; let unsafely = 1;",
    'let e = "two',
    'unsafe lines";',
  ].join("\n");
  assert.deepEqual(unsafeUses(source), []);
  assert.equal(codeOnly(source).split("\n").length, source.split("\n").length);
  assert.deepEqual(unsafeUses(`${source}\nunsafe {}`), [{ line: 8, word: "unsafe" }]);
});

it("takes only a real attribute as the forbid", () => {
  assert.equal(forbidsUnsafe("//! Docs.\n#![forbid(unsafe_code)]"), true);
  assert.equal(forbidsUnsafe("// #![forbid(unsafe_code)]"), false);
  assert.equal(forbidsUnsafe("#![deny(unsafe_code)]"), false);
});

it("checks the crate roots, the manifests and every source file of a workspace", () => {
  const root = mkdtempSync(join(tmpdir(), "kinhin-unsafe-"));
  const write = (path, text) => {
    mkdirSync(dirname(join(root, path)), { recursive: true });
    writeFileSync(join(root, path), text);
  };
  const metadata = {
    workspace_root: root,
    packages: [
      {
        manifest_path: join(root, "crates/a/Cargo.toml"),
        targets: [
          { kind: ["lib"], src_path: join(root, "crates/a/src/lib.rs") },
          { kind: ["bin"], src_path: join(root, "crates/a/src/main.rs") },
          { kind: ["test"], src_path: join(root, "crates/a/tests/t.rs") },
        ],
      },
    ],
  };
  try {
    write("Cargo.toml", '[workspace.lints.rust]\r\nunsafe_code = "forbid"\r\n');
    write("crates/a/Cargo.toml", "[lints]\nworkspace = true\n");
    write("crates/a/src/lib.rs", "#![forbid(unsafe_code)]\n");
    write("crates/a/src/main.rs", "#![forbid(unsafe_code)]\nfn main() {}\n");
    write("crates/a/tests/t.rs", "\n");
    assert.deepEqual(unsafeProblems(metadata), []);

    write("Cargo.toml", '[workspace.lints.rust]\nunsafe_code = "deny"\n[other]\nunsafe_code = "forbid"\n');
    write("crates/a/Cargo.toml", "[lints]\n# workspace = true\n");
    write("crates/a/src/main.rs", "fn main() {}\n");
    write("crates/a/tests/t.rs", "\nfn f() { unsafe {} }\n");
    assert.deepEqual(unsafeProblems(metadata), [
      'Cargo.toml: [workspace.lints.rust] must set unsafe_code = "forbid"',
      "crates/a/Cargo.toml: [lints] must set workspace = true",
      "crates/a/src/main.rs:1: this crate root needs #![forbid(unsafe_code)]",
      "crates/a/tests/t.rs:2: unsafe code is not allowed",
    ]);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});
