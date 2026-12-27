# Plan: learn about queued GitHub jobs with fewer requests

> **Status:** research from 2026-12-25. The finished-runner search is bounded since `48e3f4e2` (2026-12-25), after
> beta 10; nothing else is built. The limits that users meet are in
> [How scaling works](../scaling.md#what-polling-github-costs). The rest of the code was read on `develop` at `82ee283c`.

## Summary

- The poll is expensive, but it is probably not the main reason a busy fleet runs out of requests. A search for finished
  runners (`runnersFinished`) could cost over 200 requests, and in beta 10 it repeats about every second while a runner is
  missing. **Fixed on `develop`**, but the effect on a real budget is not measured yet.
- **Now:** read each list once per poll and once per token.
- **Next:** make scale sets the recommended way to listen on GitHub. GitHub pushes the demand over an outgoing
  connection, so no public address is needed.
- **Later, if needed:** GitHub App sign-in for a separate budget, and webhooks as a hint to poll now.

## What one poll sends

A pass calls `queuedJobs()` and then `runningJobs()` for each account. Both read the same lists.

| Symbol | Meaning |
| --- | --- |
| `N` | Repositories read: 1 for a repository scope, up to 20 (`maxReposPerPoll`) for an organization |
| `R` | Queued and in-progress runs whose jobs are read, up to 50 (`maxRunsPerPoll`) |
| `J` | Pages of jobs over those runs: 1 per run below 100 jobs, more for a larger matrix |

    requests per poll and account = 2 x (2N + J)

The `2N` is one `queued` and one `in_progress` list per repository, with one more request per extra 100 runs. An
organization also lists its repositories every 5 minutes. The jobs of one run cost one request however many there are, up
to 99.

Requests sent per hour, as an upper bound (the wait starts when a pass ends, so real polls are a little rarer):

| Fleet | Per poll | At 20 s | At 60 s |
| --- | --- | --- | --- |
| Repository, no runs | 4 | 720 | 240 |
| Repository, 10 runs | 24 | 4,320 | 1,440 |
| Organization, 20 repositories, no runs | 80 | 14,400 | 4,800 |
| Organization, 20 repositories, 10 runs | 100 | 18,000 | 6,000 |
| That organization plus one of its repositories, 10 runs | 124 | 22,320 | 7,440 |
| The same with 50 runs | 284 | 51,120 | 17,040 |

### Which of those are free

GitHub does not count an authorized request answered with 304
([best practices](https://docs.github.com/en/rest/using-the-rest-api/best-practices-for-using-the-rest-api)). kinhin sends
the last ETag with every GET, so:

- **Free:** lists of repositories where nothing happens, jobs of a run that only waits, and usually the second read in a
  pass.
- **Paid:** a run list after any run in it started, changed or ended; the jobs of a run after a job or step changed; every
  URL not read before; every POST and DELETE.
- **Paid although unchanged:** a list that fell out of `ConditionalGetCache`, which holds 256 answers or 8 MB per account.
  One page of 100 completed runs of a busy public repository was 2.8 MB, so three such pages empty the cache.

Example: an organization and one of its repositories are both accounts, and 10 runs change between all polls. Each account
pays for 2 lists and 10 job reads, so 24 a poll: **about 4,300 an hour at 20 s and 1,400 at 60 s**. This is an estimate,
not a measurement. Long steps change less often and cost less.

### Two accounts share a budget, not answers

Each account has its own `GitHubClient`, with its own ETags, runner list, repository list and last seen rate limit. Jobs
seen twice are counted once, but only after both accounts have paid for them. The slowdown uses the tightest budget of all
accounts.

### Requests that do not follow `poll_interval`

| Request | When | Cost |
| --- | --- | --- |
| Runner list | While an instance is watched, at most every 5 s per account | Up to 720 an hour per 100 runners; 304 if no runner changed |
| Registration token | First runner, then about hourly per account | 1 POST |
| **Finished-runner search** | Once when an instance's runners are gone, and about 7 times in 5 minutes while a runner was never listed (beta 10: on each pass of the 1 s watch) | See below |
| Job result | After a job | 1 to 8 |
| Clean-up | Each delete | 1 runner list per attached account, plus 1 DELETE per leftover runner |
| Orphan sweep | Every 2 minutes | 1 runner list per account |
| Project file | Per repository and commit, with project images | 1 or 2 |
| Live steps | While a job's pipeline is open, cached for 2 s | `2N` plus the jobs of runs until it is found |

The ETA uses kinhin's own history and sends nothing.

### The finished-runner search

A runner can take a short job and be gone between two reads of the runner list. `GitHubClient.runnersFinished` looks for
such a job in the newest 20 runs.

| Scope | Requests per search, beta 10 | Now |
| --- | --- | --- |
| Repository | 3 to 32 | 3 to 22 |
| Organization, 20 repositories | about 41 to 260 | about 41 to 60 |

More than 100 in-progress runs in one repository add a request per extra 100.

**In beta 10** the search arrived with `1e473756` (2026-12-18) and had these problems:

- It followed the list of completed runs to its end, although it used only 20. GitHub returns at most 1,000 runs for a
  status ([workflow runs](https://docs.github.com/en/rest/actions/workflow-runs)), which is 10 pages per repository.
- `awaitRunnerExit` repeated it on every pass while a runner had not been listed. A runner that never registers is watched
  for `vm_boot_timeout` (300 s by default).
- The large pages pushed the poll's own ETags out of the cache, so the next poll paid in full.
- It did not check the remaining budget.
- In an organization the first 20 runs mostly belonged to the most recently pushed repository, so a job elsewhere was
  often not found, after paying for the whole search.

**Since `48e3f4e2`:**

- It reads one page with the 20 newest completed runs of each repository, and looks at the newest of all of them.
- `FinishedLookupPace` waits 10 s before the first search, then twice as long each time up to 60 s, and searches once more
  before the runner is given up on. That is about 7 searches in 300 s, so at most about 420 requests for a runner that
  never registers in an organization with 20 repositories.
- It is skipped while the budget is low.

In-progress runs still come first, so 20 or more of them leave no room for completed ones.

## Why 5,000 requests last 10 to 40 minutes

This section is about beta 10, before the search was bounded.

**Proven by the code:** the costs above. At 60 requests a search, 5,000 are gone after 83 searches; at 260, after 19.

**Seen in one fleet's log** (one organization account and one repository in it, one user, 20 s polls):

- The budget ran low (75% used) in 11 of 12 busy hours, counted from reset to reset. In 10 of them that took 7 to 24
  minutes.
- In the fastest hours, 3,750 requests went in 7 to 9 minutes, which is about 140 to 180 for each 20 s poll. That fleet
  sends at most 284 per poll for the queue, so about half or more would have to be paid every time.
- In 10 of those 11 hours at least one runner had never registered. The busy hour that did not run low had none.
- Only 7 to 23 jobs finished per hour, so the number of jobs does not explain it.
- Polling every 60 s did not help enough. In the six hours read afterwards, the budget ran low 10 to 23 minutes after each
  reset, and each time a runner had not registered shortly before.

**Not proven:** requests were not counted by URL. The poll adds a real share, and one hour ran low with no
registration timeout. Anything else signed in as the same user, such as `gh`, also spends it. Confidence that the search
is the largest part: high, but not certain. The same fleet with the bounded search, or counting requests by path for one
hour, would settle it.
`kinhin.forge.requests` counts only by forge and status class today.

## GitHub's limits

From [rate limits for the REST API](https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api):

| Limit | Value |
| --- | --- |
| Personal access token | 5,000 an hour per **user**, over all their tokens and apps acting for them |
| GitHub App installation | 5,000 an hour, plus 50 for each repository and each user above 20, up to 12,500 |
| App installation on Enterprise Cloud | 15,000 an hour |
| Concurrent requests | 100, REST and GraphQL together |
| REST points | 900 a minute: 1 for a GET, 5 for a write |

kinhin runs at most 5 reads at a time per account, so the secondary limits are unlikely to be the problem. The docs do not
say whether a 304 counts toward them. kinhin only signs in with personal access tokens today.

## Ways to listen

| Way | Delay | Request cost | Setup for the user | Scopes | Work |
| --- | --- | --- | --- | --- | --- |
| Poll (today) | Up to `poll_interval` | High, grows with activity | None | Both | Small fixes |
| **Scale set** | Seconds | Demand is outside the REST lists | New `runs-on` name | Both | Built, needs finishing |
| Webhook to this machine | Seconds | About none | Public HTTPS address, webhook, secret | Both | Medium |
| Webhook through a relay | Seconds | About none | GitHub App or webhook; a service to run | Both | Large |
| App delivery log | One poll | 1 list, plus 1 per delivery | GitHub App | App installations | Medium |
| Idle runners | None | Runner list only | Reserved CPU and memory | Both | Built (`min_idle`) |
| GraphQL | One poll | Separate budget | None | Both | Not possible alone |
| Events API | 30 s to 6 h | Low | None | Both | Not useful |

### Scale sets

GitHub holds a request open for about 50 seconds and answers when there is a job. The connection goes out, so it works
behind NAT.

- **What kinhin has:** `scale_set:` per account, one set per pool and named image, JIT registration, and re-delivery of
  messages that were not acknowledged. The finished-runner search is not used: the message names the runner.
- **What still costs REST requests:** the runner list, clean-up, and `runningJobs()`, which reads all runs and jobs on
  every pass. So today scale sets remove about half of the requests sent by a poll, not all. The messages already carry
  the job and runner, so this read could go.
- **Limits:** workflows must use the set's name in `runs-on`. One session per set, so two machines cannot share one.
  Requeue and skip are not supported, and `runners_per_vm` should stay at 1.
- **Support:** GitHub's docs name the
  [Runner Scale Set Client](https://docs.github.com/en/actions/reference/runners/self-hosted-runners) as a way to build an
  autoscaler. Its repository, [`actions/scaleset`](https://github.com/actions/scaleset), is in public preview and calls the
  API stable, but the HTTP endpoints are not in the REST docs. It is a Go module, so kinhin speaks the protocol itself
  and must follow its changes. It also says that a set can have several labels, while our
  [GitHub page](../forges/github.md#scale-set-mode-in-kinhin) says that github.com keeps only the name. Test this again: with
  labels, workflows would not have to change.
- **Failure:** a lost session is created again, and GitHub can hold the old one for a while (`session conflict`).

### Webhooks

A [`workflow_job`](https://docs.github.com/en/webhooks/webhook-events-and-payloads#workflow_job) event is sent when a job is
queued, starts and ends. Repositories, organizations and GitHub Apps can send it; an App needs read access to Actions.

- **Delivery is not guaranteed.** The receiver must answer within 10 seconds, and GitHub
  [does not retry](https://docs.github.com/en/webhooks/using-webhooks/handling-failed-webhook-deliveries). Deliveries can be
  sent again for [3 days](https://docs.github.com/en/webhooks/testing-and-troubleshooting-webhooks/redelivering-webhooks). A
  slow poll must stay as a safety net. GitHub itself advises scale sets over webhooks for larger volumes.
- **Security.** It opens a port or tunnel on a machine that runs CI. Check the signature and use the event only as a hint
  to poll now (`pollSoon()` exists), so a forged event can cause a poll and nothing else.
- **Relay.** A small public service receives the event and passes it down an outgoing connection from kinhin. This solves
  NAT, but someone must run it, and it sees repository and job names. `gh webhook forward` does this, but GitHub
  [does not support it in production](https://docs.github.com/en/webhooks/testing-and-troubleshooting-webhooks/using-the-github-cli-to-forward-webhooks-for-testing).

### App delivery log

A GitHub App can [list its webhook deliveries](https://docs.github.com/en/rest/apps/webhooks), even failed ones, so a
machine without a public address could read them. The list has no payloads, so each delivery is a second request, and the
App's private key must be on the machine. GitHub offers this for repairs, not as a queue. Scale sets do the same job better.

### Idle runners

[`min_idle`](../scaling.md#idle-runners-per-pool-and-image) removes the wait for the first job, but not the need to see the
rest of the queue. GitHub advises against autoscaling persistent runners, because a job can be given to one that is
shutting down.

### GraphQL and the events API

- GraphQL has its own budget, but [check runs](https://docs.github.com/en/graphql/reference/checks) have no `runs-on` labels
  and no runner name, so kinhin could not tell which jobs are its own.
- The [events API](https://docs.github.com/en/rest/activity/events) can be 30 seconds to 6 hours late, and GitHub says it
  is not meant for real-time use.

## Cheaper polling

| Change | Today | Saves | Work |
| --- | --- | --- | --- |
| Bound the finished-runner search: one page of 20 completed runs per repository, back off while a runner is missing, skip it on a low budget | Done in `48e3f4e2`, after beta 10 | Probably most of the waste | |
| Read runs and jobs once per pass for both the queue and the running jobs | Not done; the second read is often a 304 | Half of the requests sent | Small |
| Share ETags, lists in flight and rate limit between accounts with the same host and token | Not done | Up to half, where scopes overlap | Medium |
| Pace by the budget left and the time to the reset, and keep a reserve for clean-up | Slows at 25% and 10% only | No more dead time | Small |
| Count requests by kind of path in telemetry | By forge and status only | Shows the real cause | Small |
| Read quiet repositories less often | The 20 last pushed, all on every pass | Requests sent, but few paid | Small |
| A budget per account | Works with tokens of different users; App sign-in not built | A separate 5,000 or more | Medium |
| Do not read the jobs of an unchanged run | Done, as a 304 | Few paid requests | Skip |
| Slow down when idle | Done (60 s after 5 minutes) | | |

## Recommendation

1. **Now, in the config:** `poll_interval: 60` cuts the poll's share to a third. It does not touch the search or the runner
   list, and with beta 10 it was not enough for the fleet above. Remove a repository account that its organization account
   already covers, unless the repository falls outside the 20. Find out why runners do not register.
2. **Now, in the code:** the second row above, then the shared answers and the request count. The first row is done.
3. **Next:** finish scale sets: drop the `runningJobs()` read, test several labels on github.com, then recommend them for
   GitHub and keep polling as the fallback.
4. **Later:** GitHub App sign-in. Build webhooks only for users who cannot change `runs-on` and need a start within seconds.

## The Rust version

Read on `feat/rust-rewrite` at `e8f51b00`. It polls the same way: the same two reads per pass, 20 repositories, 50 runs, a
cache of 256 answers and 8 MB per account, the same slowdown, and nothing shared between accounts.

It differs in one way: every run list is one page. A finished-runner search therefore costs at most 60 requests on an
organization with 20 repositories, and 22 on a repository. It has the same back-off and budget check since `026ee22b`.
