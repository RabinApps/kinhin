// docs/rpc-protocol.md sections 4 and 7 against a running fleet: a busy instance, an idle one and two queued jobs.
import assert from "node:assert/strict";
import { after, before, describe, test } from "node:test";
import { makeSandbox, PREFIX, until } from "./harness.mjs";

const BUSY = `${PREFIX}1700000000-aaaa`;
const IDLE = `${PREFIX}1700000000-bbbb`;
let daemon;

before(async () => {
  daemon = await makeSandbox({ config: { max_runners: 2 } });
  daemon.addBaseImage();
  daemon.seed(BUSY, { busy: true });
  daemon.seed(IDLE);
  daemon.forge.queued.push(daemon.forge.queuedJob(8), daemon.forge.queuedJob(9));
  await daemon.start();
  await until(async () => {
    const status = await daemon.status({ includeUsage: false });
    // The pass over the fleet names the job and the watch of the instance sets the phase, in either order.
    const busy = status.records.find((r) => r.id === BUSY);
    return status.queuedJobs?.length === 2 && busy?.job && busy.phase === "busy";
  }, "the seeded fleet");
});
after(() => daemon.close());

const queued = async () => (await daemon.status({ includeUsage: false })).queuedJobs;
const record = async (id) => (await daemon.status({ includeUsage: false })).records.find((r) => r.id === id);
const capacity = (cap) =>
  until(async () => (await daemon.status({ includeUsage: false })).capacityCap === cap, `capacityCap ${cap}`);
const done = (reply) => assert.deepEqual({ ...reply, id: 0 }, { id: 0, ok: true });

describe("running fleet", () => {
  test("status describes instances and the queue", async () => {
    const busy = await record(BUSY);
    assert.equal(busy.phase, "busy");
    assert.equal(busy.job, "job-7");
    assert.equal(typeof busy.createdAt, "number");
    assert.equal((await record(IDLE)).phase, "ready");
    const status = await daemon.status({ includeUsage: false });
    assert.equal(status.queueDepth, 2);
    assert.deepEqual(status.queueByForge, { gitea: 2 });
    assert.deepEqual(status.queuedJobs.map((job) => [job.name, job.position, job.forge]), [
      ["job-8", 1, "gitea"], ["job-9", 2, "gitea"],
    ]);
  });

  test("pipeline_detail shows the busy instance's job", async () => {
    const reply = await daemon.call("pipeline_detail", { id: BUSY });
    assert.equal(reply.ok, true);
    assert.equal(reply.payload.forge, "gitea");
    assert.equal(reply.payload.state, "running");
    assert.deepEqual(reply.payload.jobs.map((job) => [job.id, job.name, job.state]), [["7", "job-7", "running"]]);
  });

  test("an idle instance has no pipeline: ok with no payload", async () => {
    done(await daemon.call("pipeline_detail", { id: IDLE }));
    done(await daemon.call("pipeline_log", { id: IDLE, jobID: "7" }));
  });

  test("pipeline_log with nothing to show is ok with no payload; a wrong job or step is an error", async () => {
    done(await daemon.call("pipeline_log", { id: BUSY, jobID: "7" }));
    for (const ask of [{ jobID: "99" }, { jobID: "7", stepIndex: 3 }]) {
      const reply = await daemon.call("pipeline_log", { id: BUSY, ...ask });
      assert.equal(reply.ok, false);
      assert.match(reply.error, /is not a job of this VM's pipeline/);
    }
  });

  test("pins reorder the queue; a prefix works when it names one job", async () => {
    const [first, second] = await queued();
    done(await daemon.call("pin_queued_job", { id: second.id }));
    assert.deepEqual((await queued()).map((j) => [j.name, j.pinned]), [["job-9", true], ["job-8", undefined]]);
    // How an engine names a job is its own affair. This is as much of the name as tells it from the other one.
    const differsAt = [...first.id].findIndex((character, at) => character !== second.id[at]);
    done(await daemon.call("pin_queued_job", { id: first.id.slice(0, differsAt + 1), index: 0 }));
    assert.deepEqual((await queued()).map((j) => [j.name, j.pinned]), [["job-8", true], ["job-9", true]]);
    for (const method of ["pin_queued_job", "unpin_queued_job"]) {
      const ambiguous = await daemon.call(method, { id: first.id.slice(0, differsAt) });
      assert.equal(ambiguous.ok, false);
      assert.match(ambiguous.error, /no queued job/);
    }
    done(await daemon.call("unpin_queued_job", { id: first.id }));
    done(await daemon.call("unpin_queued_job", { id: second.id }));
    assert.ok((await queued()).every((job) => job.pinned === undefined));
  });

  test("mutations run one at a time in arrival order; reads do not wait", { timeout: 60_000 }, async () => {
    daemon.slowRemoval({ remove: 3000 });
    const finished = [];
    const tracked = (name, promise) => promise.then((reply) => (finished.push(name), reply));
    const started = Date.now();
    const remove = tracked("delete_vm", daemon.call("delete_vm", { id: IDLE }));
    await until(() => daemon.removalBegan(IDLE), "the delete to reach the runtime");
    const pause = tracked("pause", daemon.call("pause"));
    const read = await tracked("status", daemon.call("status", { includeUsage: false }));
    assert.equal(read.payload.paused, false, "the pause waits behind the delete");
    await tracked("ping", daemon.call("ping"));
    done(await pause);
    assert.ok(Date.now() - started >= 2900, "the pause was answered only once the delete had finished");
    done(await remove);
    // The two gated replies travel on separate connections, so which of them arrives first is not defined.
    assert.deepEqual(finished.slice(0, 2), ["status", "ping"]);
    daemon.slowRemoval();
    done(await daemon.call("resume"));
    assert.equal(await record(IDLE), undefined);
  });
});

describe("reload_config", () => {
  test("a routing edit applies live", async () => {
    daemon.writeConfig({ labels: ["kinhin", "extra"] });
    done(await daemon.call("reload_config"));
    assert.ok(await record(BUSY));
  });

  test("a shape edit rebuilds the engine and keeps the instances", { timeout: 90_000 }, async () => {
    daemon.writeConfig({ max_runners: 1 });
    done(await daemon.call("reload_config"));
    const status = await daemon.status({ includeUsage: false });
    assert.equal(status.running, true);
    await capacity(1);
    assert.ok(status.records.some((r) => r.id === BUSY));
  });

  test("a config that does not load changes nothing", async () => {
    daemon.writeConfig({ max_runners: -1 });
    const reply = await daemon.call("reload_config");
    assert.equal(reply.ok, false);
    assert.match(reply.error, /^reload failed: /);
    await capacity(1);
    daemon.writeConfig({ max_runners: 1 });
  });

  test("a rebuild that cannot start leaves the running engine", { timeout: 90_000 }, async () => {
    daemon.forge.down = 401;
    daemon.writeConfig({ max_runners: 2 });
    const reply = await daemon.call("reload_config");
    daemon.forge.down = 0;
    assert.equal(reply.ok, false);
    assert.match(reply.error, /^restart failed: /);
    const status = await daemon.status({ includeUsage: false });
    assert.equal(status.running, true);
    await capacity(1);
    daemon.writeConfig({ max_runners: 1 });
  });
});

describe("teardown", () => {
  test("stop removes the instances; start runs the fleet again", { timeout: 60_000 }, async () => {
    done(await daemon.call("stop"));
    const stopped = await daemon.status({ includeUsage: false });
    assert.equal(stopped.running, false);
    assert.deepEqual(stopped.records, []);
    assert.ok(daemon.removalBegan(BUSY));
    done(await daemon.call("start"));
    assert.equal((await daemon.status({ includeUsage: false })).running, true);
  });
});
