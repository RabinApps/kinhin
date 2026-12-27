// A Gitea stand-in on 127.0.0.1, holding only what the daemon reads and writes. Gitea because it is served over
// plain http on loopback; a GitHub account always calls its instance over https. Tests push to `forge.runners`,
// `forge.queued` and `forge.running`; `forge.tokens` records every access token seen, `forge.writes` every
// state-changing request.
import { createServer } from "node:http";

//
// `label` is what the queued jobs ask for: the label of the runners that the daemon under test starts.
export async function startForge({ repository = "contract/repo", label = "kinhin" } = {}) {
  const forge = {
    repository, runners: [], queued: [], running: [], writes: [], tokens: new Set(), unknown: [], down: 0, // an HTTP status to fail every request with
  };
  const base = `/api/v1/repos/${repository}`;

  const server = createServer((request, response) => {
    const url = new URL(request.url, "http://localhost");
    const path = url.pathname.replace(base, "");
    const status = url.searchParams.get("status");
    const reply = (code, body) => {
      response.writeHead(code, { "content-type": "application/json" });
      response.end(body === undefined ? "" : JSON.stringify(body));
    };
    request.resume();
    const token = request.headers.authorization?.split(" ").at(-1);
    if (token) forge.tokens.add(token);
    if (forge.down) return reply(forge.down, { message: "contract fake: down" });
    if (request.method !== "GET") forge.writes.push(`${request.method} ${path}`);

    if (path === "/api/v1/version") return reply(200, { version: "1.25.0" });
    if (path === "/actions/runners/registration-token") return reply(200, { token: "contract-registration" });
    if (path === "/actions/runners") return reply(200, { total_count: forge.runners.length, runners: forge.runners });
    if (path.startsWith("/actions/runners/") && request.method === "DELETE") return reply(204);
    if (path === "/actions/jobs") {
      // Gitea's workflow jobs have GitHub's words for their states, and its tasks have its own.
      const running = forge.running.map((job) => ({ ...job, status: "in_progress", started_at: job.run_started_at }));
      const jobs = { queued: forge.queued, in_progress: running }[status] ?? [];
      return reply(200, { total_count: jobs.length, jobs });
    }
    if (path === "/actions/tasks") {
      const tasks = status === "running" ? forge.running : [];
      return reply(200, { total_count: tasks.length, workflow_runs: tasks });
    }
    if (!path.startsWith("/raw/")) forge.unknown.push(`${request.method} ${url.pathname}`);
    reply(404, { message: "Not Found" });
  });

  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  forge.url = `http://127.0.0.1:${server.address().port}`;
  forge.close = () => new Promise((resolve) => (server.closeAllConnections(), server.close(resolve)));

  forge.queuedJob = (id) => ({ id, name: `job-${id}`, status: "queued", labels: [label] });
  forge.runningJob = (id, runner) => ({
    id, name: `job-${id}`, status: "running", runner_name: runner, run_number: id,
    run_started_at: "2026-01-01T00:00:00Z",
  });
  return forge;
}
