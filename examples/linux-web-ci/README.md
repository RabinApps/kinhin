# Web CI example: a notes app and an end-to-end harness

A small Node app on PostgreSQL, a Playwright test suite, and the harness that starts a database and the app for each run
and removes them afterwards. It is the code behind the post
[An e2e harness for your app, and running it on kinhin](../../website/blog/e2e-harness-on-kinhin.md).

| File | What it is |
| --- | --- |
| `server.js`, `public/index.html`, `schema.sql` | The app: list and add notes, stored in PostgreSQL |
| `e2e/harness.js` | `initdb` into a temp dir, start Postgres on a free port, load the schema, start the app, wait for `/health`, tear all of it down |
| `e2e/global-setup.js` | Runs the harness around Playwright's run and passes the app and database URLs to the tests |
| `e2e/notes.spec.js`, `playwright.config.js` | Chromium tests; the trace of a failed test is kept |
| `provision-web-ci.sh` | Image recipe: PostgreSQL and Playwright's system libraries, baked as root |
| `ci/e2e.yml` | The workflow to copy to `.github/workflows/` |
| `ci/kinhin-config.yaml` | The apple/container pool and image to merge into kinhin's `config.yaml` |

## Run it on your machine

You need Node 18 or newer and the PostgreSQL server binaries (`initdb`, `postgres`) on your `PATH`, for example
`brew install postgresql@16`. Nothing runs as a service: the harness starts its own cluster in a temp directory.

```bash
cd examples/linux-web-ci
npm ci
npx playwright install chromium
npm test
```

After a failed run, open the trace of the failing test:

```bash
npx playwright show-trace test-results/<test-folder>/trace.zip
```

## Run it on kinhin

1. Copy `provision-web-ci.sh` to `~/kinhin/` and merge `ci/kinhin-config.yaml` into your `config.yaml`.
2. Check it, bake the image, and reload:

   ```bash
   kinhin config validate
   kinhin image prepare --container --pool web-e2e
   kinhin config reload
   ```

   A pool added to a running scale-set setup only gets its scale set after kinhin restarts.
3. Copy `ci/e2e.yml` to `.github/workflows/e2e.yml` in a repository kinhin serves. Its `runs-on:` is
   `kinhin-container-web-e2e`: `kinhin-container-` plus the pool's name.

For a public repository, read [Running kinhin for an open-source project](../../docs/open-source.md) first: a pull request
from a fork should not run on your Mac.
