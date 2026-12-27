// The 120 s handler limit (docs/rpc-protocol.md section 1). Takes about 2.5 minutes; KINHIN_CONTRACT_SKIP_SLOW=1 skips it.
import assert from "node:assert/strict";
import { test } from "node:test";
import { makeSandbox, PREFIX, until } from "./harness.mjs";

const skip = process.env.KINHIN_CONTRACT_SKIP_SLOW === "1";

test("a slow operation is answered with a timeout and still completes", { skip, timeout: 240_000 }, async (t) => {
  const first = `${PREFIX}1700000000-aaaa`;
  const id = `${PREFIX}1700000000-bbbb`;
  const daemon = await makeSandbox();
  daemon.seed(first, { busy: true });
  daemon.seed(id, { busy: true });
  t.after(() => daemon.close());
  await daemon.start();
  // Each delete is under the 120 s limit of one command. The second one waits for the first, and its caller's time runs.
  daemon.slowRemoval({ remove: 70_000 });
  const ahead = daemon.call("delete_vm", { id: first }, { timeout: 180_000 });
  await until(() => daemon.removalBegan(first), "the first delete to reach the runtime");
  const started = Date.now();
  const reply = await daemon.call("delete_vm", { id }, { timeout: 180_000 });
  assert.equal((await ahead).ok, true);
  const elapsed = (Date.now() - started) / 1000;
  assert.equal(reply.ok, false);
  assert.equal(reply.error, "daemon timed out handling delete_vm");
  assert.ok(elapsed > 118 && elapsed < 135, `answered after ${elapsed} s`);
  await until(async () => (await daemon.status({ includeUsage: false })).records.every((r) => r.id !== id),
    "the delete to finish anyway", 60_000);
});
