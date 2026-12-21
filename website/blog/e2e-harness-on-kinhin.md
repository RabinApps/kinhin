---
date: "2026-12-22"
title: "An e2e harness for your app, and running it on kinhin"
description: How to build an end-to-end test harness that starts its own PostgreSQL and app for every run, bake the image it needs, and run it on a kinhin Linux pool. With a runnable example, the failures I hit, and what I did not run.
sidebar: false
aside: false
---

# An e2e harness for your app, and running it on kinhin

<!-- byline -->

**kinhin** watches your CI queue and, for each queued job, starts a fresh VM or container on your Apple Silicon Mac,
registers a one-job runner, lets it run, then deletes it. This post builds one thing that suits that model well: an
end-to-end test harness that brings its own database and browser, so a job needs nothing from the machine it lands on.
The code is a small notes app in [`examples/linux-web-ci`](https://github.com/RabinApps/kinhin/tree/main/examples/linux-web-ci).
You can copy the pieces into your own project.

## Why a throwaway runner suits e2e

End-to-end tests fail for boring reasons: a row left by the last run, a port someone else holds, a browser profile with
stale cookies. A runner that is deleted after one job removes most of them. Each job starts with an empty filesystem, no
database server running, and a browser that has never seen your app.

That only works if the job builds what it needs. A shared test database on the host, or a service started by hand, brings
the old problems back. So the harness owns its whole environment, and the runner image carries only what needs root:
PostgreSQL's binaries and the libraries a browser links against. Nothing in the image is running, and nothing in it
remembers a previous job.

## The harness: start, wait, test, tear down

[`e2e/harness.js`](https://github.com/RabinApps/kinhin/blob/main/examples/linux-web-ci/e2e/harness.js) does four things,
in this order:

1. **Start.** `initdb` creates a cluster in a new temp directory, then `postgres` starts on a port the kernel says is free,
   listening on loopback only. `fsync` is off, because the data is thrown away.
2. **Load.** It connects, runs [`schema.sql`](https://github.com/RabinApps/kinhin/blob/main/examples/linux-web-ci/schema.sql),
   then starts the app on its own free port with `DATABASE_URL` pointing at that database.
3. **Wait.** It polls the app's `/health` route, which runs `SELECT 1`. An open port is not a ready app, so the check
   asks the database through the app.
4. **Tear down.** It stops the app, then Postgres, then deletes the temp directory. This also runs when step 1 to 3 fail
   half way, so a broken schema does not leave a database running.

The binaries are found without assuming where they are. Ubuntu's package puts them under `/usr/lib/postgresql/<major>/bin`
and not on `PATH`. A Mac with Homebrew has them on `PATH`. The harness looks in the first place, then the second:

```js
function findPostgresBin() {
  const base = '/usr/lib/postgresql'
  if (fs.existsSync(base)) {
    const majors = fs.readdirSync(base).filter((d) => /^\d+$/.test(d)).sort((a, b) => Number(b) - Number(a))
    for (const major of majors) {
      const dir = path.join(base, major, 'bin')
      if (fs.existsSync(path.join(dir, 'initdb'))) return dir
    }
  }
  for (const dir of (process.env.PATH || '').split(path.delimiter)) {
    if (dir && fs.existsSync(path.join(dir, 'initdb')) && fs.existsSync(path.join(dir, 'postgres'))) return dir
  }
  throw new Error('PostgreSQL server binaries (initdb, postgres) not found ...')
}
```

Playwright runs the harness through [`e2e/global-setup.js`](https://github.com/RabinApps/kinhin/blob/main/examples/linux-web-ci/e2e/global-setup.js).
Whatever that function returns is run after the tests, pass or fail, and that is where `stop()` goes. It also stops what it
started when the process gets `SIGINT` or `SIGTERM`, which is what a cancelled CI job sends. The URLs go to the tests
through `process.env`, because Playwright starts its workers after setup finishes.

Two details cost me time:

- **Pin the locale.** On my Mac, Postgres refused to start with `postmaster became multithreaded during startup` and the
  hint `Set the LC_ALL environment variable to a valid locale`. The harness now runs `initdb --locale=C` and starts
  Postgres with `LC_ALL=C`. A throwaway cluster has no use for your locale.
- **One database means one worker.** The tests share one database and truncate it before each test, so
  [`playwright.config.js`](https://github.com/RabinApps/kinhin/blob/main/examples/linux-web-ci/playwright.config.js) sets
  `workers: 1`. To go parallel, create one database per worker. Do not just raise the number.

The config also sets `trace: 'retain-on-failure'`. That one line is what makes a red run on a machine you cannot sit at
debuggable (see [When it fails](#when-it-fails)).

## Baking the image: libraries need root, browsers do not

A job on a kinhin Linux pool does not run as root and has no `sudo`. Two things your tests need cannot be done from inside
the job as a result:

| Needs | Why a job cannot do it | Where it goes |
| --- | --- | --- |
| PostgreSQL's server binaries | `apt-get install` needs root | The image |
| The system libraries Chromium links against (`libnss3`, `libgbm1`, GTK and others) | `playwright install-deps` runs `apt-get` | The image |
| The browser itself | Downloads into the runner user's own `~/.cache` | The job: `npx playwright install chromium` |

[`provision-web-ci.sh`](https://github.com/RabinApps/kinhin/blob/main/examples/linux-web-ci/provision-web-ci.sh) bakes the
first two. It installs PostgreSQL, Node and npm, then asks Playwright for the exact package list for this distribution
with `install-deps`. That also covers Firefox and WebKit, so adding them to the suite later needs no new bake. It drops the
cluster the package starts, because an image should not carry a running database, and ends by checking that the files the
harness needs exist, so a bad bake fails at bake time and not in your first job.

It refuses any release but Ubuntu 24.04, since it names that release's packages, and it pins the Playwright release whose
dependency list it uses to the one in `package.json` (1.55.0, which runs on Ubuntu 24.04's apt Node 18).

Point a pool at the script and bake:

```yaml
container:
  pools:
    web-e2e:
      image: kinhin-ci-web
      base_image: "ubuntu:24.04"
      labels: [linux, web-e2e]
      cpus: 4
      memory_gb: 8
      flags: ["--shm-size", "2g"]
      provision_script: "~/kinhin/provision-web-ci.sh"
```

```bash
kinhin image prepare --container --pool web-e2e
```

The `--shm-size` flag gives Chromium a larger `/dev/shm`. Without it, browser tabs can crash under load. The
[image recipes](/guide/runner-images) and [toolchains](/guide/toolchains#what-a-no-sudo-linux-runner-must-have-baked) pages
cover what else a no-sudo runner needs baked.

## The pool and the exact `runs-on:` label

The workflow, [`ci/e2e.yml`](https://github.com/RabinApps/kinhin/blob/main/examples/linux-web-ci/ci/e2e.yml), is
ordinary:

```yaml
jobs:
  e2e:
    runs-on: kinhin-container-web-e2e
    steps:
      - uses: actions/checkout@v4
      - run: npm ci
      - run: npx playwright install chromium
      - run: npm test
      - uses: actions/upload-artifact@v4
        if: failure()
        with:
          name: playwright-report
          path: |
            playwright-report/
            test-results/
```

The label is the part to get exactly right. kinhin registers each pool's runners under `kinhin-container-<pool name>`.
The pool is called `web-e2e`, so the label is `kinhin-container-web-e2e`. It is not `web-e2e`, and it is not the image's
name. On a GitHub [scale set](/guide/forges/github#scale-set-mode-in-kinhin) a label that no scale set carries is not an
error. The job sits **Queued** and nothing says why. I wrote about losing an afternoon to this in
[Three repos on one M5 Mac mini](/blog/m5-mac-mini-three-repos).

Use one exact label per job, and copy it from the `listens on scale sets` line in the daemon log. A pool added while kinhin
runs gets its scale set only after a restart.

## When it fails

**The trace.** Run `npx playwright show-trace test-results/<test>/trace.zip` on the file from the uploaded artifact. It
replays the page with the DOM, network and console at each step. To check that the harness leaves one behind, I changed
one expected string in the spec and ran it: the test failed, `trace.zip` was in `test-results/`, and no `postgres`
process or temp directory remained afterwards.

**The missing-dependencies error.** On an Ubuntu 24.04 container with Node but none of the baked libraries, launching
Chromium as a normal user fails with:

```text
browserType.launch:
╔══════════════════════════════════════════════════════╗
║ Host system is missing dependencies to run browsers. ║
║ Please install them with the following command:      ║
║                                                      ║
║     sudo npx playwright install-deps                 ║
```

Do not follow its advice in the job. There is no `sudo`. Running `npx playwright install-deps` as that user fails too,
with `su: Authentication failure` and `Failed to install browser dependencies`. The fix is in the image: re-run
`provision-web-ci.sh` through `kinhin image prepare`. The harness has the same kind of message for Postgres. With no server
binaries it stops at once and names the two places it looked, and it does not fail later with a confusing connection error.

**A job stuck Queued.** Check the label before anything else. A fixed workflow needs a new run, since a re-run keeps the
workflow file from the commit it started on.

## What was run, and what was not

I ran these, on December 20 and 21, 2026:

- **On a Mac (macOS 27.2, Homebrew PostgreSQL 16):** the four tests pass, a deliberately broken assertion fails and keeps
  a trace, and no Postgres process or temp directory is left. A failed start (the locale error above) was also cleaned up.
  One caveat: the download of the pinned Chromium build kept stalling here, so this run used a newer Chromium that was
  already in my Playwright cache. The pinned build was used in the next run.
- **In a throwaway `ubuntu:24.04` container under apple/container (arm64):** `provision-web-ci.sh` as root, then
  `npm ci`, `npx playwright install chromium` and `npm test` as a new non-root user, with no sudo. All four tests pass,
  with PostgreSQL taken from `/usr/lib/postgresql/*/bin`. The same container without the bake reproduces the two failures
  above.
- **The config:** `kinhin config validate` on `0.0.1-beta-10` accepts `ci/kinhin-config.yaml` merged into a minimal config,
  and rejects an unknown key in the pool.

I did **not** run:

- **The workflow on a real kinhin fleet.** That needs the example in a repository your kinhin serves, and I did not do it.
  The container run above is plain apple/container, not a kinhin runner. The `kinhin-container-web-e2e` label follows
  [the rule in the docs](/guide/runtimes#several-container-pools) and my earlier post, and I have not seen this
  pool's scale set pick up a job.
- **Firefox or WebKit.** The bake installs their libraries. The suite only runs Chromium.
- **x86_64, Docker or Tart pools,** or any Ubuntu release but 24.04.
- **Parallel workers.** The suite runs one at a time on purpose.

**If your repository is public**, a pull request from a fork would run this job on your Mac, with your network. Keep fork
pull requests on hosted runners and use kinhin for your own branches. The
[open-source guide](/guide/open-source) shows the three settings to change.

The whole example, with a README for running it locally and on kinhin, is in
[`examples/linux-web-ci`](https://github.com/RabinApps/kinhin/tree/main/examples/linux-web-ci). If you run it on your
fleet, I would like to hear whether the label and the bake worked the first time.
