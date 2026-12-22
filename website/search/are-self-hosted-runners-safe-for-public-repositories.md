---
title: Are self-hosted runners safe for public repositories?
description: Not by default. A fork's pull request can run code on your machine. Here is what GitHub advises, what a VM per job changes, and what it does not.
head:
  - - link
    - rel: canonical
      href: https://kinhin.dev/are-self-hosted-runners-safe-for-public-repositories.html
---

# Are self-hosted runners safe for public repositories?

Not by default. Anyone can open a pull request, and a workflow that runs on it runs the pull request's code on your machine.
GitHub says self-hosted runners should
[almost never be used for public repositories](https://docs.github.com/en/actions/reference/security/secure-use#hardening-for-self-hosted-runners).
The safe pattern is to run trusted code on your own runner and fork pull requests on hosted ones.

## Keep fork pull requests off your runner

Do all of these, because each one alone has a gap:

1. **Route by event.** Send fork pull requests to a hosted runner. `kinhin` stands for your fleet's label:

   ```yaml
   runs-on: ${{ (github.event_name != 'pull_request' || github.event.pull_request.head.repo.full_name == github.repository) && 'kinhin' || 'macos-latest' }}
   ```

2. **Limit the runner group.** Do not allow public repositories, or list only the one you mean.
3. **Require approval** for all external contributors, and read the diff before you approve.
4. **Never check out pull request code under `pull_request_target`.** It runs with your secrets.

[Open-source projects](/guide/open-source) has the steps for GitHub, GitLab, Gitea and Forgejo.

## What a fresh VM per job adds

Code you trust can still pull in a bad dependency. By default kinhin runs each job in its own VM or container and deletes it
afterwards, so the next job does not start from what the last one left. A macOS VM under `isolation: strict`, the default,
reaches the internet but not your local network, other VMs, or this Mac beyond DNS and DHCP.

Run `kinhin doctor` to see which of these settings are in force.

## What it does not fix

- A job can still use your bandwidth and CPU, and send anything it can read to the internet.
- A job may be able to read the token its own runner registered with. Keep token scopes narrow.
- A VM is a boundary, not a guarantee. kinhin's tests check that known ways out are closed, but a new bug in the kernel or
  hypervisor could still let a job out.

The `isolation:` setting needs `v0.0.1-beta-10` or later. [Security](/guide/security#known-limits) lists the known limits.

<SearchNextSteps />
