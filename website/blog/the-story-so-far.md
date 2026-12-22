---
title: "The story of kinhin so far, and where it is today"
description: How kinhin started, three months and nine betas in, what is on its way in beta 10, and where to talk about it now that there is a community.
sidebar: false
aside: false
---

# The story of kinhin so far, and where it is today

_Monday, December 21, 2026 · Alex Rabin_

kinhin is three months old. The first commit landed on September 22, the first public beta on October 11, and there have
been nine betas since. The site now has a [community](/community), so this is a good moment to write down where kinhin
came from, where it stands, and where it is going. It is the first post in Announcements, and the place to ask me
anything about the project.

## Where it came from

At my day job I set up a self-hosted Gitea runner for a Flutter app. One Mac had to build for iOS, Android and the web,
so I installed every toolchain by hand. It worked, and it took far longer than it should have.

Then my own projects ran out of free GitHub Actions minutes. Mac minutes are the expensive ones, and anything
Apple-related needs them. Self-hosting fixed the cost, but it meant doing all that setup again on a different forge, and
a plain self-hosted runner still runs one job at a time on a machine that keeps everything the last job left behind.

kinhin is the tool I wanted both times: it watches your CI queue, starts a fresh VM or container on your Apple Silicon
Mac for each job, registers a one-job runner, lets it run, then deletes it. One engine, whichever forge the jobs come
from. The longer version is in [Introducing the kinhin beta](/blog/introducing-kinhin-beta) and
[Why kinhin](/guide/why-kinhin).

## Nine betas in eight weeks

Each beta came from running kinhin on real projects, mine and yours:

- **Beta 1** (October 11): GitHub, Gitea, Forgejo and GitLab CE, on Tart VMs, Apple containers, Docker and host mode.
- **Betas 2 and 3:** a fleet that heals itself, warm pools, an updater that installs releases itself, restarts that leave
  running jobs alone, and the app in seven more languages.
- **Betas 4 to 6:** opt-in telemetry and alerts, macOS 27 images, Apple container pools, Docker inside containers,
  x86_64 runners, and a fix for a kernel panic on a Mac running eight VMs.
- **Betas 7 to 9:** a redesigned app, storage on any volume, images that follow their registry, a live queue with live
  job output, runner sizing, placement, and tools baked into images.

Every release post lists what was run for real and what was not. That honesty is the rule, not a phase.

## Where it is today

The current release is `v0.0.1-beta-9`. GitHub, Gitea, Forgejo and GitLab CE are supported and live-tested. Buildkite,
Azure Pipelines and Bitbucket Pipelines are experimental: implemented, unit-tested, and not run by the project. The
[beta roadmap](/guide/beta-roadmap) has the full table.

Beta 10 is the biggest release yet, and it is still being tested. What is in it so far:

- **Strict isolation by default.** Unless you choose otherwise, each runner VM or container gets one job and is cut off
  from your Mac, your network and other jobs, and runners whose credentials could be reused for another job are refused.
  Some of this changes existing setups, and the release notes will say exactly what.
- **Tasks.** Cron jobs and one-off commands that kinhin runs for you with no forge in the loop, each in its own fresh VM,
  container or sandbox.
- **New ways to install and update:** Homebrew, npm, a CLI-only install, and `kinhin update`.
- **A Linux preview.** The engine and CLI build on Linux, where jobs run in Docker. kinhin started as a Mac tool and the
  Mac stays the focus. Linux is new ground and WSL has not been tried yet, so reports from either are especially welcome.

After beta 10 come mixed fleets on one pool, a nightly end-to-end run on a dedicated Mac, a release candidate with a long
soak test, and then v0.1.0.

## How it is built

I build kinhin with AI agents. I decide what gets built, and I review and test the result; the agents type the code.
That is why the checks carry so much weight: every change passes the build, thousands of unit tests, linting and docs
checks, and the end-to-end suite runs real forges against real VMs and containers. It is also why "live-tested" and
"unit-tested only" mean different things on this site.

## Come talk

The [community page](/community) is new: questions, setups and ideas in one place, backed by GitHub Discussions. You can
read and reply to threads right here on kinhin.dev.

- **Questions:** ask in [Q&A](https://github.com/RabinApps/kinhin/discussions/categories/q-a), whether you run kinhin
  on macOS, Linux or WSL, and mark the answer that worked.
- **Your fleet:** [Show and tell](https://github.com/RabinApps/kinhin/discussions/categories/show-and-tell) what you run
  and on which Mac.
- **Building on kinhin:** [Developers](https://github.com/RabinApps/kinhin/discussions/categories/developers) is for
  forges, the CLI and contributing.
- **Bugs:** [open an issue](https://github.com/RabinApps/kinhin/issues/new/choose), with `kinhin doctor --bundle`.
- **Something private:** [contact me](/contact), or use the Chat button on any page.

Thank you to everyone who has tried a beta or filed a report. kinhin is better for every one of them.

_Alex_
