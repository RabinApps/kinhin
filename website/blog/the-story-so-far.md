---
release: v0.0.1-beta-10
title: "The story of kinhin so far, and where it is going"
description: How kinhin started, three months and ten betas in, where it stands with beta 10, and what comes next, including a Rust core and CLI and one Flutter app for macOS, Linux and Windows.
sidebar: false
aside: false
---

# The story of kinhin so far, and where it is going

<!-- byline -->

kinhin is three months old. The first commit landed on September 22, the first public beta on October 11, and
[beta 10](/blog/beta-10) is out today. The site now has a [community](/community) too, so this is a good moment to write
down where kinhin came from, where it stands, and where it is going. The same post is pinned in
[Announcements](https://github.com/RabinApps/kinhin/discussions/305): reply there with anything you want to ask.

## Where it came from

At my day job I set up a self-hosted Gitea runner for a Flutter app. One Mac had to build for iOS, Android and the web,
so I installed every toolchain by hand. It worked, and it took far longer than it should have.

Then my own projects ran out of free GitHub Actions minutes. Mac minutes are the expensive ones, and anything
Apple-related needs them. Self-hosting fixed the cost, but it meant doing all that setup again on a different forge, and
a plain self-hosted runner still runs one job at a time on a machine that keeps everything the last job left behind.

kinhin is the tool I wanted both times: it watches your CI queue, starts a fresh VM or container for each job, registers
a one-job runner, lets it run, then deletes it. One engine, whichever forge the jobs come from. The longer version is in
[Introducing the kinhin beta](/blog/introducing-kinhin-beta) and [Why kinhin](/guide/why-kinhin).

## Ten betas in ten weeks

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

[Beta 10](/blog/beta-10) is the biggest release yet:

- **Jobs are isolated by default.** A job in a VM or container can no longer reach your Mac's ports or your local network
  unless you allow it. This can stop runners that worked in beta 9, so read
  [Upgrading](/blog/beta-10#upgrading) first.
- **Tasks.** kinhin runs your own scripts on a schedule, with no forge involved.
- **Linux.** The `kinhin` command line runs on Linux, arm64 and x86_64, with jobs in Docker. There is no Linux app yet,
  and macOS jobs still need a Mac. WSL has not been tried, so reports from it are especially welcome.
- **Seven forges.** Azure DevOps Services, Buildkite and Bitbucket Cloud join GitHub, Gitea, Forgejo and GitLab CE as
  supported, each after running real jobs against the real service.

## What comes next

Before v0.1.0: mixed fleets on one pool, a nightly end-to-end run on a dedicated Mac, and a release candidate with a long
soak test. The [beta roadmap](/guide/beta-roadmap) has the detail.

After that comes a bigger change in how kinhin is built. kinhin is written in Swift today, which ties it to the Mac. The
plan is to move it to:

- **A Rust core and CLI**, for speed: a faster `kinhin` command and daemon, and one engine that builds the same way on
  macOS, Linux and Windows. The first step measures it before anything is ported.
- **One Flutter app** for macOS, Linux and Windows, from one design, so the app is no longer Mac only.
- **A small Swift helper** on the Mac, for what only Apple's APIs do, such as the Keychain.

It will not be a rewrite you have to migrate to. Your `config.yaml`, state, tokens and images keep working, the commands,
flags and output of `kinhin` stay the same, a running fleet survives the upgrade, and you can switch back to the Swift
engine until it is removed. The new engine arrives as an opt-in beta next to the current one, one piece at a time, and
becomes the default only once it has passed the same tests. Nothing about this changes beta 10: it is a plan, and no
Rust or Flutter code ships yet.

## How it is built

I build kinhin with AI agents. I decide what gets built, and I review and test the result; the agents type the code.
That is why the checks carry so much weight: every change passes the build, thousands of unit tests, linting and docs
checks, and the end-to-end suite runs real forges against real VMs and containers. It is also why "live-tested" and
"unit-tested only" mean different things on this site, and why the move to Rust starts with contracts and tests, not
code.

## Come talk

The [community page](/community) is new: questions, setups and ideas in one place, backed by GitHub Discussions. You can
read and reply to threads right here on kinhin.dev.

- **Questions:** ask in [Q&A](https://github.com/RabinApps/kinhin/discussions/categories/q-a), whether you run kinhin
  on macOS, Linux or WSL, and mark the answer that worked.
- **Your fleet:** [Show and tell](https://github.com/RabinApps/kinhin/discussions/categories/show-and-tell) what you run
  and on which machine.
- **Building on kinhin:** [Developers](https://github.com/RabinApps/kinhin/discussions/categories/developers) is for
  forges, the CLI, contributing, and the Rust and Flutter work when it starts.
- **Bugs:** [open an issue](https://github.com/RabinApps/kinhin/issues/new/choose), with `kinhin doctor --bundle`.
- **Something private:** [contact me](/contact), or use the Chat button on any page.

Thank you to everyone who has tried a beta or filed a report. kinhin is better for every one of them.

_Alex_
