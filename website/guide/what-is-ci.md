# What is CI?

**CI** stands for *continuous integration*. It is a helper that checks a software project every time someone changes it.

Say a team writes a program. Each time someone saves a change and shares it, CI automatically:

1. **Builds** the program, so it can be run.
2. **Tests** it, by running the checks the team wrote to catch mistakes.
3. **Reports** the result: a green check if everything passed, a red cross if something broke.

The team sees a broken change within minutes, before it reaches anyone who uses the program. That is the whole point.

## Where the work happens

CI needs a computer to do the building and testing. Most teams rent one from a cloud service. kinhin lets you use **your own
computer** for that instead. In kinhin's words: *your machine is your CI.*

Here are the words the rest of this site uses:

- **Forge.** The website that holds the project and its history. Examples are GitHub, GitLab, Gitea and Forgejo.
- **Job.** One run of the checks, started by a change. A project can have many jobs.
- **Runner.** The worker that carries out a job. kinhin starts runners on your Mac or Linux machine.
- **VM** (virtual machine). A computer inside your computer: a separate, complete system that runs in a box of its own.
  By default, kinhin runs each job in a VM on a Mac, or in a Docker container on Linux, which keeps the job apart from
  your files and from other jobs.

## What kinhin does with your jobs

- **Your jobs wait in line.** When every runner is busy, a new job waits. It starts as soon as a runner is free.
- **Each job gets a fresh VM**, or a fresh container on Linux. By default, it is deleted when the job is done. Nothing
  carries over to the next job.
- **Results appear on the forge.** You see the same green check or red cross as you would from a cloud service.

## What you need

A Mac with Apple silicon (an M-series chip). Newer macOS versions unlock more features; the
[macOS requirements table](/guide/install#macos-requirements) lists which feature needs which version.

Or a Linux machine, arm64 or x86_64, with Docker. On Linux, kinhin is the command-line tool only, with no app, and every
job runs in a Docker container. [Linux](/guide/install#linux) lists what it needs.

## Where to go next

- [Why kinhin](/guide/why-kinhin) explains when running CI on your own machine makes sense.
- [Quick start](/guide/quick-start) gets a first fleet running, step by step.
