// healing_approve and healing_dismiss on real events: an account whose forge fails at start-up raises a fix that
// waits for approval (`healing.auto: none`).
import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import { join } from "node:path";
import { after, before, test } from "node:test";
import { startForge } from "./fake-forge.mjs";
import { makeSandbox, until } from "./harness.mjs";

let daemon, broken, refusing;

before(async () => {
  daemon = await makeSandbox();
  broken = await startForge();
  // Not 401: a rejected token is a manual fix, a failing server one kinhin can retry.
  broken.down = 500;
  daemon.env.KINHIN_TOKEN_SECOND = "second-token";
  // This one is such a manual fix, which is only shown.
  refusing = await startForge();
  refusing.down = 401;
  daemon.env.KINHIN_TOKEN_THIRD = "third-token";
  const account = (name, forge) => ({ name, forge: "gitea", scope: forge.repository, instance: forge.url });
  writeFileSync(
    join(daemon.support, "config.yaml"),
    JSON.stringify({
      ...daemon.settings,
      accounts: [account("gitea", daemon.forge), account("second", broken), account("third", refusing)],
    })
  );
  await daemon.start();
});
after(async () => {
  await daemon.close();
  await broken.close();
  await refusing.close();
});

const events = async () => (await daemon.call("healing_status")).payload.events;
const open = (outcome) => async () => (await events()).find((event) => event.outcome === outcome);

test("dismiss closes a surfaced or pending event, once", { timeout: 60_000 }, async () => {
  const event = await until(open("surfaced"), "a surfaced event", 30_000);
  assert.deepEqual({ ...(await daemon.call("healing_dismiss", { id: event.id })), id: 0 }, { id: 0, ok: true });
  assert.equal((await events()).find((e) => e.id === event.id).outcome, "dismissed");
  const again = await daemon.call("healing_dismiss", { id: event.id });
  assert.equal(again.ok, false);
  assert.match(again.error, /dismissed/);
  const approve = await daemon.call("healing_approve", { id: event.id });
  assert.equal(approve.ok, false);
});

test("approve carries out a pending fix", { timeout: 90_000 }, async () => {
  const event = await until(open("pending"), "a fix waiting for approval", 45_000);
  broken.down = 0;
  assert.deepEqual({ ...(await daemon.call("healing_approve", { id: event.id })), id: 0 }, { id: 0, ok: true });
  await until(async () => !["pending", "running"].includes((await events()).find((e) => e.id === event.id).outcome),
    "the fix to finish", 45_000);
});
