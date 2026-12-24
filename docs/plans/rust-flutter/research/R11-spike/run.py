#!/usr/bin/env python3
"""Times a kinhin binary against a local Gitea and prints one JSON object. See README.md for the setup.

Usage: run.py cli|http|daemon|jobs
Environment: KINHIN_BIN (the release binary), GITEA_URL (as containers reach it), GITEA_TOKEN_FILE, GITEA_REPO
(owner/name with Actions on), GITEA_CONTAINER (its Docker name, to count requests), RUNNER_IMAGE.
"""
import base64, http.client, json, os, shutil, signal, socket, statistics, subprocess, sys, tempfile, time, urllib.request

BIN = os.environ["KINHIN_BIN"]
URL = os.environ["GITEA_URL"]
REPO = os.environ["GITEA_REPO"]
IMAGE = os.environ["RUNNER_IMAGE"]
CONTAINER = os.environ["GITEA_CONTAINER"]
with open(os.environ["GITEA_TOKEN_FILE"]) as handle:
    TOKEN = handle.read().strip()

root = tempfile.mkdtemp(prefix="kbase-", dir="/tmp")
support = root + "/s"
os.mkdir(support, 0o700)
ENV = dict(os.environ, KINHIN_SUPPORT_DIR=support, KINHIN_TOKEN_GITEA=TOKEN, HOME=root)
opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))


def config(max_runners=3, poll=5):
    with open(support + "/config.yaml", "w") as out:
        out.write(f"""version: 1
accounts:
  - name: gitea
    forge: gitea
    scope: "{REPO}"
    instance: "{URL}"
    allow_insecure_http: true
min_runners: 0
max_runners: {max_runners}
poll_interval: {poll}
labels: ["self-hosted", "linux", "x64"]
isolation: shared
reserve:
  cpu: 1
  memory_gb: 1
runtimes:
  default: docker
docker:
  image: "{IMAGE}"
  cpus: 1
  memory_gb: 2
  max_slots: {max_runners}
""")
    os.chmod(support + "/config.yaml", 0o600)


def summary(samples):
    ordered = sorted(samples)
    return {
        "n": len(ordered), "min": round(ordered[0], 2), "median": round(statistics.median(ordered), 2),
        "p95": round(ordered[min(len(ordered) - 1, int(len(ordered) * 0.95))], 2), "max": round(ordered[-1], 2),
    }


# MARK: - Daemon

def rpc(method, payload=None):
    request = {"id": 1, "method": method}
    if payload is not None:
        request["payload"] = base64.b64encode(json.dumps(payload).encode()).decode()
    with socket.socket(socket.AF_UNIX) as connection:
        connection.settimeout(30)
        connection.connect(support + "/daemon.sock")
        connection.sendall(json.dumps(request).encode() + b"\n")
        data = b""
        while not data.endswith(b"\n"):
            chunk = connection.recv(65536)
            if not chunk:
                break
            data += chunk
    reply = json.loads(data)
    if not reply["ok"]:
        raise SystemExit(f"{method}: {reply['error']}")
    return json.loads(base64.b64decode(reply["payload"])) if "payload" in reply else None


def start_daemon():
    began = time.perf_counter()
    log = open(root + "/daemon.out", "ab")
    process = subprocess.Popen([BIN, "daemon"], env=ENV, stdout=log, stderr=log)
    while True:
        try:
            rpc("ping")
            return process, (time.perf_counter() - began) * 1000
        except (OSError, ValueError):
            if process.poll() is not None or time.perf_counter() - began > 60:
                raise SystemExit("the daemon did not start:\n" + open(root + "/daemon.out").read()[-2000:])
            time.sleep(0.002)


def stop_daemon(process):
    process.send_signal(signal.SIGTERM)
    process.wait(60)


def memory(process):
    fields = dict(line.split(":", 1) for line in open(f"/proc/{process.pid}/status") if ":" in line)
    return {key: round(int(fields[key].split()[0]) / 1024, 1) for key in ("VmRSS", "VmHWM")} | {
        "threads": int(fields["Threads"])}


def cpu_seconds(process):
    fields = open(f"/proc/{process.pid}/stat").read().rsplit(")", 1)[1].split()
    return (int(fields[11]) + int(fields[12])) / os.sysconf("SC_CLK_TCK")


def requests_since(start):
    log = subprocess.run(["docker", "logs", "--since", str(start), CONTAINER], capture_output=True, text=True)
    paths = [line.split("completed ")[1].split(" for ")[0] for line in (log.stdout + log.stderr).splitlines()
             if "router: completed" in line]
    return {path: paths.count(path) for path in sorted(set(paths))}


# MARK: - Suites

def cli():
    config()
    commands = [["version"], ["help"], ["config", "validate"], ["status", "--json"], ["auth", "status", "--json"],
                ["doctor", "--json"]]
    results = {}
    for command in commands:
        rounds = 10 if command[0] in ("doctor", "auth") else 40
        wall, cpu, peak, codes = [], [], [], set()
        for index in range(rounds + 1):
            began = time.perf_counter()
            pid = os.posix_spawn(BIN, [BIN, *command], ENV, file_actions=[
                (os.POSIX_SPAWN_OPEN, fd, "/dev/null", os.O_RDWR, 0) for fd in (0, 1, 2)])
            _, status, usage = os.wait4(pid, 0)
            if index == 0:
                continue  # warms the page cache
            wall.append((time.perf_counter() - began) * 1000)
            cpu.append((usage.ru_utime + usage.ru_stime) * 1000)
            peak.append(usage.ru_maxrss / 1024)
            codes.add(os.waitstatus_to_exitcode(status))
        results[" ".join(command)] = {
            "wall ms": summary(wall), "cpu ms": summary(cpu), "peak MB": summary(peak), "exit codes": sorted(codes)}
    return results


def http_floor():
    """The same requests the Swift client makes, over one kept-alive connection: what the server itself costs."""
    connection = http.client.HTTPConnection(URL.removeprefix("http://"))
    headers = {"Authorization": "token " + TOKEN}

    def call(method, path):
        connection.request(method, path, headers=headers)
        response = connection.getresponse()
        json.loads(response.read())
        return response.status

    actions = f"/api/v1/repos/{REPO}/actions"
    search = "/api/v1/repos/search?limit=50&private=true&sorted=updated&page="
    cases = {
        "version": [("GET", "/api/v1/version")],
        # Gitea 1.26 refuses the GET the client tries first.
        "registration token": [(method, actions + "/runners/registration-token") for method in ("GET", "POST")],
        "list runners": [("GET", actions + "/runners?page=1&limit=50")],
        "list 201 repositories (5 pages)": [("GET", search + str(page)) for page in range(1, 6)],
    }
    results = {}
    for name, calls in cases.items():
        samples = []
        for _ in range(20 if len(calls) == 5 else 200):
            began = time.perf_counter()
            for method, path in calls:
                call(method, path)
            samples.append((time.perf_counter() - began) * 1000)
        results[name + " ms"] = summary(samples)
    return results


def daemon():
    config()
    starts = []
    for _ in range(10):
        process, elapsed = start_daemon()
        starts.append(elapsed)
        stop_daemon(process)
    results = {"start to first answer ms": summary(starts)}
    process, _ = start_daemon()
    try:
        time.sleep(5)
        results["memory after 5 s MB"] = memory(process)
        for name, method, payload in [("ping", "ping", None), ("status", "status", {"includeUsage": False}),
                                      ("status with usage", "status", {"includeUsage": True}), ("logs", "logs", None)]:
            samples = []
            for _ in range(300):
                began = time.perf_counter()
                rpc(method, payload)
                samples.append((time.perf_counter() - began) * 1000)
            results[f"rpc {name} ms"] = summary(samples)
        window = 60
        since, before = time.time(), cpu_seconds(process)
        time.sleep(window)
        results["idle"] = {
            "window s": window, "poll_interval s": 5, "cpu %": round((cpu_seconds(process) - before) / window * 100, 2),
            "requests to Gitea": requests_since(since), "memory MB": memory(process)}
    finally:
        stop_daemon(process)
    return results


def gitea(method, path, body=None):
    request = urllib.request.Request(
        URL + "/api/v1" + path, method=method, data=json.dumps(body).encode() if body else None,
        headers={"Authorization": "token " + TOKEN, "Content-Type": "application/json"})
    with opener.open(request) as response:
        return json.load(response)


def push_jobs(name, count):
    lines = [f"name: {name}", "on: [push]", "jobs:"]
    for index in range(count):
        lines += [f"  job{index}:", "    runs-on: kinhin-docker", "    steps:", "      - run: echo ok"]
    text = base64.b64encode("\n".join(lines).encode()).decode()
    path = f"/repos/{REPO}/contents/.gitea/workflows/bench.yml"
    try:
        sha = gitea("GET", path)["sha"]
        reply = gitea("PUT", path, {"content": text, "message": name, "sha": sha})
    except urllib.error.HTTPError as error:
        if error.code != 404:
            raise
        reply = gitea("POST", path, {"content": text, "message": name})
    return reply["commit"]["sha"]


def wait_jobs(sha, count, began):
    """Seconds from the push until each job was running and until each was done, seen by polling every 100 ms."""
    started, finished = {}, {}
    while len(finished) < count:
        if time.perf_counter() - began > 600:
            raise SystemExit(f"jobs did not finish: {finished}")
        for job in gitea("GET", f"/repos/{REPO}/actions/jobs?limit=50")["jobs"]:
            if job["head_sha"] != sha:
                continue
            now = time.perf_counter() - began
            if job["status"] in ("in_progress", "completed"):
                started.setdefault(job["id"], now)
            if job["status"] == "completed":
                finished.setdefault(job["id"], now)
                if job["conclusion"] != "success":
                    raise SystemExit(f"job failed: {job}")
        time.sleep(0.1)
    return sorted(started.values()), sorted(finished.values())


def wait_empty(began):
    while rpc("status", {"includeUsage": False})["records"]:
        time.sleep(0.2)
    return time.perf_counter() - began


def jobs():
    config()
    process, _ = start_daemon()
    results = {}
    try:
        started, done, gone = [], [], []
        for index in range(6):
            time.sleep(index * 0.83)  # spreads the push over the 5 s poll interval
            began = time.perf_counter()
            begin, end = wait_jobs(push_jobs(f"single-{index}-{os.getpid()}", 1), 1, began)
            started.append(begin[0])
            done.append(end[0])
            gone.append(wait_empty(began))
        results["one job"] = {"push to running s": summary(started), "push to done s": summary(done),
                              "push to runner removed s": summary(gone)}
        since, before = time.time(), cpu_seconds(process)
        began = time.perf_counter()
        begin, end = wait_jobs(push_jobs(f"burst-{os.getpid()}", 12), 12, began)
        results["12 jobs, 3 runners"] = {
            "running s": [round(value, 1) for value in begin], "done s": [round(value, 1) for value in end],
            "runners removed s": round(wait_empty(began), 1), "daemon cpu s": round(cpu_seconds(process) - before, 2),
            "requests by kinhin and this script": sum(requests_since(since).values())}
        results["memory MB"] = memory(process)
    finally:
        stop_daemon(process)
    return results


if __name__ == "__main__":
    suites = {"cli": cli, "http": http_floor, "daemon": daemon, "jobs": jobs}
    try:
        print(json.dumps(suites[sys.argv[1]](), indent=2))
    finally:
        if os.environ.get("KEEP"):
            print("kept " + root, file=sys.stderr)
        else:
            shutil.rmtree(root)
