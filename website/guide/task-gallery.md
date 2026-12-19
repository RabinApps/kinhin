# Task gallery

Ready-made tasks you add to your setup, then customize before they run. Open **Tasks → Gallery…** in the app. Each one
fills in the New Task sheet, and nothing is added until you press **Add Task**.

| Task | What it does | Runs in | Default schedule |
| ---- | ------------ | ------- | ---------------- |
| Nightly dependency audit | Clones a public repository and runs `npm audit`. Fails at the level you choose. | sandbox | Daily 03:00 |
| Stale branches | Lists branches with no commit in the days you set, as `stale-branches.txt`. It only reports. | sandbox | Mondays 08:00 |
| Outdated dependencies | Saves what `npm outdated` finds as `outdated.json`. Outdated packages do not fail the run. | sandbox | Tuesdays 07:00 |
| Endpoint uptime | Requests a URL and fails when the status is not the one you expect, or the request times out. | sandbox | Every 15 minutes |
| Certificate expiry | Fails when a host's TLS certificate expires within the days you set. | sandbox | Daily 09:00 |
| API report | Fetches an HTTPS report with a token from the Keychain. | sandbox | Daily 06:00 |
| Repository mirror | Keeps a `git clone --mirror` as a bundle, copied out as an artifact. | sandbox | Sundays 04:00 |

The inputs, the limits and what each one runs are in the [Tasks guide](/guide/tasks#start-from-the-gallery).
Sandbox tasks need `sudo kinhin sandbox install` once.
