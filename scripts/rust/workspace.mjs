// What cargo says about a workspace, without resolving or downloading any dependency.
import { execFileSync } from "node:child_process";

export function readWorkspace(manifestPath) {
  const args = ["metadata", "--no-deps", "--format-version", "1", "--manifest-path", manifestPath];
  return JSON.parse(execFileSync("cargo", args, { encoding: "utf8", maxBuffer: 64 * 1024 * 1024 }));
}
