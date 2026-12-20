// requeue_queued_jobs and skip_queued_jobs succeeding. Only a GitHub account has them, so this file runs one against
// a GitHub Enterprise stand-in on loopback http.
import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import { createServer } from "node:http";
import { join } from "node:path";
import { after, before, test } from "node:test";
import { makeSandbox } from "./harness.mjs";

const REPO = "/api/v3/repos/contract/repo";
const writes = [];
const run = { id: 8, status: "queued", name: "CI", head_branch: "main", head_sha: "0".repeat(40), event: "push" };
const job = { id: 80, run_id: 8, name: "job-8", status: "queued", labels: ["self-hosted", "macos", "arm64"] };

const server = createServer((request, response) => {
  const url = new URL(request.url, "http://localhost");
  const path = url.pathname.replace(REPO, "");
  const reply = (code, body) => {
    response.writeHead(code, { "content-type": "application/json", "x-ratelimit-remaining": "4900" });
    response.end(JSON.stringify(body));
  };
  request.resume();
  if (request.method === "POST" && path === "/actions/runs/8/cancel") {
    writes.push("cancel");
    Object.assign(run, { status: "completed", conclusion: "cancelled" });
    return reply(202, {});
  }
  if (request.method === "POST" && path === "/actions/runs/8/rerun") {
    writes.push("rerun");
    Object.assign(run, { status: "queued", conclusion: null });
    return reply(201, {});
  }
  if (path === "/actions/runners/registration-token") {
    return reply(201, { token: "contract-registration", expires_at: "2099-01-01T00:00:00Z" });
  }
  if (path === "/actions/runners") return reply(200, { total_count: 0, runners: [] });
  if (path === "/actions/runs") {
    const runs = run.status === url.searchParams.get("status") ? [run] : [];
    return reply(200, { total_count: runs.length, workflow_runs: runs });
  }
  if (path === "/actions/runs/8") return reply(200, run);
  if (path === "/actions/runs/8/jobs") return reply(200, { total_count: 1, jobs: [job] });
  reply(404, { message: "Not Found" });
});

let daemon;
before(async () => {
  await new Promise((done) => server.listen(0, "127.0.0.1", done));
  daemon = await makeSandbox();
  daemon.env.KINHIN_TOKEN_GITHUB = "contract-token";
  const instance = `http://127.0.0.1:${server.address().port}`;
  const account = { name: "github", forge: "github", scope: "contract/repo", instance };
  // An instance may start for the queued job; only the queue matters here.
  writeFileSync(
    join(daemon.support, "config.yaml"),
    JSON.stringify({ ...daemon.settings, max_runners: 1, accounts: [account] })
  );
  await daemon.start();
});
after(async () => {
  await daemon.close();
  server.closeAllConnections();
  server.close();
});

const done = async (method) => {
  const reply = await daemon.call(method, { forge: "github" });
  assert.deepEqual({ ...reply, id: 0 }, { id: 0, ok: true });
};

test("requeue cancels and reruns the queued run; skip cancels it", async () => {
  await done("requeue_queued_jobs");
  assert.deepEqual(writes.splice(0), ["cancel", "rerun"]);
  await done("skip_queued_jobs");
  assert.deepEqual(writes.splice(0), ["cancel"]);
});
