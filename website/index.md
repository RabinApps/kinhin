---
layout: home

hero:
  name: "kinhin ○"
  text: "Every job in its own clean room, on your own machine."
  tagline: "Run **GitHub Actions, GitLab, Gitea, Forgejo, Azure Pipelines, Buildkite and Bitbucket** jobs on your own Apple Silicon Mac or Linux machine. By default, each gets a fresh VM or container. Free and open source."
  actions:
    - theme: brand
      text: Get started
      link: /guide/quick-start
    - theme: alt
      text: Why kinhin?
      link: /guide/why-kinhin
    - theme: alt
      text: What is CI?
      link: /guide/what-is-ci

isolationNote:
  link: /guide/isolation/overview#sandbox-users-on-the-host-tasks
  linkText: How sandboxed tasks run

# The line under "Parallel jobs, not a queue."
fleetNote:
  text: "Apple allows two macOS VMs per Mac at a time."
  link: /how-many-macos-vms-can-run-at-once
  linkText: How to run more jobs

# The tabs of the install terminal; the first one shows first. A line starts with its prompt ("$ ", "> "), "# " for a
# comment or "✓ " for the result. The note goes under the terminal.
# `lines` is what the first method shows. Under it, one tab per method: `methods` lists them in order, and each swaps
# line number `at` (0 unless said) of `lines` for its own `line`. `open` names the one open to begin with; `lines` shows it.
setups:
  - name: macOS
    methods:
      - name: Homebrew
        line: "$ brew install --cask rabinapps/tap/kinhin"
      - name: npx
        line: "$ npx kinhin"
      - name: Script
        line: "$ curl -fsSL https://github.com/RabinApps/kinhin/releases/latest/download/install.sh | bash"
    open: Homebrew
    lines:
      - "$ brew install --cask rabinapps/tap/kinhin"
      - "$ kinhin setup repair tart"
      - "$ kinhin config init && kinhin auth set"
      - "$ kinhin image prepare && kinhin start"
      - "✓ fleet online"
    note:
      text: "**First time?** Softnet needs a one-time setup."
      link: /guide/quick-start
      linkText: Quick start
  - name: Linux
    methods:
      - name: Homebrew
        line: "$ brew install rabinapps/tap/kinhin-cli"
      - name: npx
        line: "$ npx kinhin --cli-only"
      - name: Script
        line: "$ curl -fsSL https://github.com/RabinApps/kinhin/releases/latest/download/install.sh | bash -s -- --cli-only"
    open: npx
    lines:
      - "$ npx kinhin --cli-only"
      - "$ kinhin config init && kinhin auth set"
      - "$ kinhin image prepare --docker"
      - "$ kinhin start"
      - "✓ fleet online"
    note:
      text: "**CLI only on Linux:** there is no app. It also needs Docker, Node.js and a few packages."
      link: /guide/install#linux
      linkText: Set it up on Linux
  # Nobody has run this one yet, so it shows no result.
  - name: WSL
    methods:
      - name: npx
        line: "$ npx kinhin --cli-only"
      - name: Script
        line: "$ curl -fsSL https://github.com/RabinApps/kinhin/releases/latest/download/install.sh | bash -s -- --cli-only"
    at: 3
    open: npx
    lines:
      - "# PowerShell as administrator, then restart"
      - "> wsl --install"
      - "# In Ubuntu, with Docker running"
      - "$ npx kinhin --cli-only"
      - "$ kinhin config init && kinhin auth set"
      - "$ kinhin image prepare --docker"
      - "$ kinhin start"
    note:
      text: "**Not tested yet.** CLI only, with no app. WSL also needs a setting that keeps it running."
      link: /guide/install#windows-through-wsl
      linkText: Set it up in WSL

features:
  - icon: { src: /icons/parallel.svg }
    title: Parallel jobs, not a queue
    details: A fleet of ephemeral runners scales to your queue, so jobs run side by side.
    link: /guide/why-kinhin
    linkText: Why kinhin
  - icon: { src: /icons/clean.svg }
    title: Clean every time
    details: By default, each job gets a fresh VM or container that is deleted when the job ends. Host mode has no isolation, and setting `vm.ephemeral` to false keeps a VM between jobs.
    link: /guide/security
    linkText: Security
  - icon: { src: /icons/clock.svg }
    title: Scheduled tasks
    details: Cron jobs and one-off commands on your machine. In a fresh VM, a sandbox or Docker on a Mac; in Docker or a sandbox on Linux.
    link: /guide/tasks
    linkText: Tasks
  - icon: { src: /icons/shield.svg }
    title: Isolation you can choose (new in beta-10)
    details: A VM per job by default, a sandbox or Docker for tasks, or none, with the limits of each written down. Hostile test jobs were run live on a Mac and an Ubuntu VM, and some attacks succeed; real forges and physical Linux machines were not tested.
    link: /guide/isolation
    linkText: Isolation
  - icon: { src: /icons/forge.svg }
    title: Multi-forge, multi-runtime
    details: GitHub, GitLab, Gitea, Forgejo, Azure Pipelines, Buildkite and Bitbucket served from one fleet, on Tart, apple/container, Docker or host mode.
    link: /guide/runtimes
    linkText: Runtimes & routing
  - icon: { src: /icons/screenshot.svg }
    title: Store screenshots
    details: One fastlane lane captures localized App Store and Play screenshots in CI.
    link: /guide/mobile-screenshots
    linkText: Store screenshots
  - icon: { src: /icons/video.svg }
    title: Launch videos from a config
    details: Write the story in YAML. Get narration, captions, music and a vertical cut on every release.
    link: /guide/videos-for-your-project
    linkText: Add videos
  - icon: { src: /icons/menubar.svg }
    title: Menu bar or headless
    details: The same engine as a macOS app or a LaunchAgent daemon, with one config and one fleet.
    link: /guide/install
    linkText: Install
---

<div class="home-section">

## Up and running

[Read the quick start](/guide/quick-start)

</div>

<div class="home-section">

## Find your way around

<p class="lead">Jump to the part of kinhin you need.</p>

<DocsGrid />

</div>

<div class="home-section">

## Common questions

<p class="lead">Answers to the questions people ask before they try kinhin.</p>

**Mac CI runners**

- [How to run GitHub Actions on a self-hosted Mac](/how-to-run-github-actions-on-a-self-hosted-mac)
- [How to autoscale GitHub Actions runners on a Mac](/how-to-autoscale-github-actions-runners-on-a-mac)
- [How to run GitLab CI jobs on a Mac](/how-to-run-gitlab-ci-jobs-on-a-mac)
- [How to run Gitea or Forgejo Actions on a Mac](/how-to-run-gitea-or-forgejo-actions-on-a-mac)
- [How many macOS VMs can run at once?](/how-many-macos-vms-can-run-at-once)

**Isolation and security**

- [Are self-hosted runners safe for public repositories?](/are-self-hosted-runners-safe-for-public-repositories)
- [What is an ephemeral self-hosted runner?](/what-is-an-ephemeral-self-hosted-runner)
- [Can you run multiple self-hosted runners on one machine?](/can-you-run-multiple-self-hosted-runners-on-one-machine)
- [VM vs container isolation for CI jobs](/vm-vs-container-isolation-for-ci-jobs)
- [How to isolate GitLab CI jobs on a Mac](/how-to-isolate-gitlab-ci-jobs-on-a-mac)
- [How to sandbox an AI agent or script on a Mac](/how-to-sandbox-an-ai-agent-on-a-mac)

**Store screenshots**

- [How to take App Store screenshots automatically](/how-to-take-app-store-screenshots-automatically)
- [How to run fastlane screenshots in CI on a Mac](/how-to-run-fastlane-screenshots-in-ci-on-a-mac)
- [How to generate localized app store screenshots](/how-to-generate-localized-app-store-screenshots)

**Launch videos**

- [How to make a product launch video from code](/how-to-make-a-product-launch-video-from-code)

**Alternatives**

- [Self-hosted alternative to GitHub-hosted macOS runners](/self-hosted-alternative-to-github-hosted-macos-runners)
- [Alternatives to Orchard for CI on a Mac](/alternatives-to-orchard-for-ci-on-a-mac)

</div>
