// Which crate may depend on which: `cargo metadata` compared with crates/allowed-dependencies.json, the list form of
// the table in docs/plans/rust-flutter/rust-core.md section 2.

const testkit = "kinhin-testkit";

/** Returns one message per edge, crate or list entry that breaks the rules; an empty list means all is well. */
export function dependencyProblems(metadata, allowed) {
  const problems = [];
  const crates = new Set(metadata.packages.map((pkg) => pkg.name));

  for (const [name, targets] of Object.entries(allowed)) {
    if (!crates.has(name)) problems.push(`${name} is in the list but is not a crate of the workspace`);
    for (const target of targets) {
      if (target === testkit) problems.push(`the list lets ${name} depend on ${testkit}, which is for tests only`);
      else if (!crates.has(target)) problems.push(`the list lets ${name} depend on ${target}, which is not a crate`);
    }
  }

  for (const pkg of metadata.packages) {
    if (!Object.hasOwn(allowed, pkg.name)) {
      problems.push(`${pkg.name} is not in the list`);
      continue;
    }
    for (const dependency of pkg.dependencies) {
      if (!crates.has(dependency.name)) {
        if (dependency.path) problems.push(`${pkg.name} depends on ${dependency.name} by a path outside the workspace`);
        continue;
      }
      const kind = dependency.kind ?? "normal";
      if (dependency.name === testkit) {
        if (kind !== "dev") {
          problems.push(`${pkg.name} has a ${kind} dependency on ${testkit}, which is for tests only`);
        }
      } else if (!allowed[pkg.name].includes(dependency.name)) {
        problems.push(`${pkg.name} must not depend on ${dependency.name} (${kind} dependency)`);
      }
    }
  }
  return problems;
}
