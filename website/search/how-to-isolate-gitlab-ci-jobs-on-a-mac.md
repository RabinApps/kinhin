---
title: How to isolate GitLab CI jobs on a Mac
description: GitLab's shell executor runs every job as one user on your Mac. Run each job in its own VM instead, with the Tart executor or with kinhin.
head:
  - - link
    - rel: canonical
      href: https://kinhin.dev/how-to-isolate-gitlab-ci-jobs-on-a-mac.html
---

# How to isolate GitLab CI jobs on a Mac

Run each job in its own VM. GitLab's macOS guide uses the shell executor, which runs jobs directly on the Mac as the runner's
user. GitLab warns that such jobs
[can steal code from other projects](https://docs.gitlab.com/runner/security/#usage-of-shell-executor) on the same machine, and
says to use it only for trusted builds.

## Two ways to get a VM per job

- **GitLab Runner with the [Tart executor](https://github.com/cirruslabs/gitlab-tart-executor).** One VM per job, with
  concurrency set by hand. A good fit if you already manage `config.toml` and only use GitLab.
- **kinhin.** It watches the queue, starts a VM with a one-job runner for each waiting job, and deletes both afterwards.

In kinhin the shell executor still runs your script, but inside the VM, so the files it can reach are the VM's and not your
Mac's. Isolation is on by default:

```yaml
isolation: strict # the default
accounts:
  - name: gitlab
    forge: gitlab
    scope: "group/project"
    labels: ["macos"] # runner tags
```

[How to run GitLab CI jobs on a Mac](/how-to-run-gitlab-ci-jobs-on-a-mac) covers the token and the tags.

## What strict changes for GitLab

- **The runner token is revoked before your script starts,** so a job cannot use it to take another job.
- **Each job has a VM to itself.** GitLab runners do not share a strict VM, whatever `runners_per_vm` says.
- **Private addresses are out of reach.** If your GitLab server is on your local network, the VM cannot connect to it. Set
  `isolation: shared` for that fleet, which is weaker.
- **Jobs that use `run:` steps fail.** Use `script:` instead.

## Status

kinhin has run end to end on GitLab CE 18.4. The token revocation was checked against that version too, but not together with
the strict network rules. gitlab.com uses the same API and has not been tested. See
[GitLab notes](/guide/forges/gitlab) and [Isolation](/guide/isolation). The `isolation:` setting needs `v0.0.1-beta-10` or later.

<SearchNextSteps />
