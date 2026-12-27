// docs/rpc-protocol.md section 4 against a fleet with no instances.
import assert from "node:assert/strict";
import { after, before, describe, test } from "node:test";
import { makeSandbox, PREFIX, RUNTIME, until } from "./harness.mjs";
import { ENGINE } from "./schema.mjs";

let daemon;
before(async () => {
  daemon = await makeSandbox();
  // The base image the boot benchmark wants. It must be there before the daemon's first `tart list`, which it caches.
  daemon.addBaseImage();
  await daemon.start();
});
after(() => daemon.close());

const ok = async (method, payload) => {
  const reply = await daemon.call(method, payload);
  assert.deepEqual({ ok: reply.ok, error: reply.error }, { ok: true, error: undefined }, method);
  return reply.payload;
};
const noPayload = async (method, payload) => assert.equal(await ok(method, payload), undefined, method);
const fails = async (method, payload, error) => {
  const reply = await daemon.call(method, payload);
  assert.equal(reply.ok, false, method);
  assert.match(reply.error, error, method);
  assert.equal(reply.payload, undefined, method);
};

const RUST_FIELDS = ENGINE === "rust" ? ["configChanged", "machineJob", "startRetryAt"] : [];
const STATUS_FIELDS = new Set(
  ("running paused draining runningTasks autoResume pollInterval currentPollInterval pollSlowdown rateLimitResetAt " +
    "queuePolledAt queueDepth desired capacityCap jobCapacity queueByRepo queueByForge queuedJobs runningByRepo " +
    "records alerts updatedAt runtime imageNotice diskPressureNotice host capacityByRuntime healing lastError forges").split(" ").concat(RUST_FIELDS)
);

describe("reads", () => {
  test("status carries the documented fields, with and without usage", async () => {
    const full = await ok("status");
    const light = await ok("status", { includeUsage: false });
    for (const status of [full, light]) {
      for (const key of Object.keys(status)) assert.ok(STATUS_FIELDS.has(key), `undocumented status field ${key}`);
      for (const key of ["running", "paused", "queueDepth", "desired", "capacityCap", "jobCapacity", "records",
        "updatedAt", "runningTasks"]) assert.ok(key in status, key);
      assert.equal(status.running, true);
      assert.deepEqual(status.records, []);
      assert.ok(status.forges.length > 0, "forges");
      for (const forge of status.forges) {
        assert.deepEqual(Object.keys(forge).sort(), ["account", "attributesByRepo", "forge"]);
      }
    }
    assert.ok(full.host.memoryTotalGB > 0);
    assert.equal(light.host, undefined);
  });

  test("logs returns at most 300 entries, oldest first", async () => {
    const entries = await ok("logs");
    assert.ok(entries.length > 0 && entries.length <= 300);
    for (const entry of entries) {
      assert.deepEqual(Object.keys(entry).sort(), ["component", "level", "message", "seq", "timestamp"]);
    }
    assert.ok(entries.every((e, i) => i === 0 || e.seq > entries[i - 1].seq));
    assert.ok(!JSON.stringify(entries).includes("contract-token"));
  });

  test("healing_status is a snapshot", async () => {
    const snapshot = await ok("healing_status");
    assert.equal(snapshot.enabled, true);
    assert.equal(snapshot.automatic, false);
    assert.ok(Array.isArray(snapshot.events));
  });

  test("telemetry_status answers with no credentials", async () => {
    const status = await ok("telemetry_status");
    assert.equal(typeof status, "object");
    assert.ok(!JSON.stringify(status).includes("contract-token"));
  });

  test("the queue ETA is off without `eta:` in the config, and its methods still answer", async () => {
    const status = await ok("eta_status");
    assert.equal(status.enabled, false);
    assert.equal(status.queueClear, undefined);
    await noPayload("eta_clear", {});
    assert.deepEqual(await ok("eta_rebuild", {}), { enabled: false, rebuilt: false });
  });

  test("an instance the fleet does not have is an error", async () => {
    const id = `${PREFIX}1700000000-dead`;
    const unknown = new RegExp(`'${id}' is not a VM managed by kinhin`);
    await fails("pipeline_detail", { id }, unknown);
    await fails("pipeline_log", { id, jobID: "1" }, unknown);
    await fails("delete_vm", { id }, unknown);
  });
});

describe("fleet controls", () => {
  const flags = async () => {
    const { running, paused, draining } = await daemon.status({ includeUsage: false });
    return { running, paused, draining };
  };

  test("pause, drain and their ways back", async () => {
    await noPayload("pause");
    assert.equal((await flags()).paused, true);
    await noPayload("drain");
    assert.equal((await flags()).draining, true);
    await noPayload("undrain");
    assert.deepEqual(await flags(), { running: true, paused: true, draining: false });
    await noPayload("drain");
    await noPayload("resume");
    assert.deepEqual(await flags(), { running: true, paused: false, draining: false }, "resume also clears a drain");
  });

  test("stop and start", async () => {
    await noPayload("stop");
    assert.equal((await flags()).running, false);
    await noPayload("start");
    assert.equal((await flags()).running, true);
  });

  test("cancel_tasks with none in flight", async () => {
    await noPayload("cancel_tasks");
  });

  test("token swaps answer ok with no payload and are never logged", async () => {
    await noPayload("replace_token", { pat: "secret-pat-value" });
    await noPayload("replace_forgejo_token", { token: "secret-forgejo-value" });
    await noPayload("replace_account_token", { account: "nobody", token: "secret-nobody-value" });
    assert.ok(!JSON.stringify(await ok("logs")).includes("secret-"));
    assert.ok(!daemon.output.includes("secret-"));
  });

  for (const [method, token] of [
    ["replace_gitea_token", { token: "token-by-legacy-method" }],
    ["replace_account_token", { account: "gitea", token: "token-by-account-method" }],
  ]) {
    test(`${method} changes the token the forge is called with`, async () => {
      await noPayload(method, token);
      await until(() => daemon.forge.tokens.has(token.token), "a request with the new token");
    });
  }
});

describe("queue and healing errors", () => {
  test("requeue and skip say when a forge has no queue operations", async () => {
    for (const method of ["requeue_queued_jobs", "skip_queued_jobs"]) {
      for (const forge of ["gitea", "github"]) await fails(method, { forge }, /^no queue implementation for /);
    }
  });

  test("pinning an unknown job fails; unpinning one is ok", async () => {
    await fails("pin_queued_job", { id: "gitea/none" }, /no queued job 'gitea\/none'/);
    await noPayload("unpin_queued_job", { id: "gitea/none" });
    await fails("unpin_queued_job", { id: "" }, /no queued job/);
  });

  test("an unknown healing event is an error", async () => {
    for (const method of ["healing_approve", "healing_dismiss"]) {
      await fails(method, { id: "h-00000000" }, /'h-00000000' is not a healing event/);
    }
  });
});

describe("benchmarks", () => {
  const options = {
    suites: ["boot"], intensity: "quick", runtimes: [RUNTIME], toolchains: [], allToolchains: false,
    includeHost: false, keep: false, force: false, confirmed: true,
  };
  const iso = /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$/;

  test("status and cancel with no run", async () => {
    for (const method of ["bench_status", "bench_cancel"]) {
      await fails(method, undefined, /no benchmark run/);
      await fails(method, { runID: "bench-none" }, /no benchmark run/);
    }
  });

  test("a run starts at once, reports ISO 8601 dates, and can be cancelled", { timeout: 120_000 }, async () => {
    // No guest ever answers, so the boot suite stays up until cancelled.
    const { runID } = await ok("bench_start", options);
    assert.match(runID, /^bench-/);
    await fails("bench_start", options, new RegExp(runID));
    const live = await ok("bench_status", { runID });
    assert.equal(live.runID, runID);
    assert.equal(live.state, "running");
    assert.match(live.startedAt, iso);
    assert.equal((await ok("bench_status")).runID, runID, "absent runID: the latest");
    await until(async () => {
      const { state, progress, error } = await ok("bench_status", { runID });
      assert.equal(state, "running", error);
      return progress.phase !== "preflight";
    }, "preflight", 30_000);
    await noPayload("bench_cancel", { runID });
    const done = await until(async () => {
      const status = await ok("bench_status", { runID });
      return status.state !== "running" && status;
    }, "the run to stop", 90_000);
    assert.equal(done.state, "cancelled", done.error);
  });

  test("a cancel during preflight ends the run as cancelled", { timeout: 60_000 }, async () => {
    const { runID } = await ok("bench_start", options);
    await noPayload("bench_cancel", { runID });
    const done = await until(async () => {
      const status = await ok("bench_status", { runID });
      return status.state !== "running" && status;
    }, "the run to stop", 30_000);
    assert.equal(done.state, "cancelled", done.error);
  });
});
