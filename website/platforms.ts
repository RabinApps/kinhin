/**
 * Where kinhin itself has to run for a page or section to apply: the host, not the jobs (a Mac also runs Linux jobs).
 * Keys are a route (`guide/install`) or a route and heading id (`guide/install#linux-preview`). A section has an entry only
 * where its answer, or its note, differs from what it sits under. Something nobody has confirmed gets no entry.
 * The build fails when a key names a page or heading that does not exist (scripts/content/build.ts), and a release snapshot
 * shows none of this. Like site.config.ts, plain TypeScript with no framework imports.
 */
export type PlatformName = 'mac' | 'linux' | 'both'

export interface Platform {
  on: PlatformName
  /** One short plain sentence, shown beside the badge. */
  note?: string
}

const names: Record<PlatformName, string> = {
  mac: 'macOS',
  linux: 'Linux (preview)',
  both: 'macOS and Linux (preview)',
}

/** The badge's whole text. The words carry the meaning; the colour is the same for every value. */
export const platformLabel = (p: Platform): string => `Runs on: ${names[p.on]}`

/** Said once per page, under the title. */
export const platformScope = 'This is the machine kinhin runs on, not your jobs.'

const mac: Platform = { on: 'mac' }
const linux: Platform = { on: 'linux' }
const both: Platform = { on: 'both' }

export const platforms: Record<string, Platform> = {
  // Get started
  'guide/quick-start': { on: 'mac', note: 'For a Linux host, see Linux (preview) on the Install page.' },
  'guide/install': both,
  'guide/install#linux-preview': linux,
  'guide/install#installing-tart': mac,
  'guide/install#applecontainer-recommended': mac,
  'guide/install#docker': { on: 'both', note: 'These commands are for a Mac. On Linux, install Docker Engine from your distribution.' },
  'guide/install#local-builds-and-keychain-access': mac,
  'guide/install#the-apps-command-line-tool-and-daemon': mac,
  'guide/install#update-checks': mac,
  'guide/forges': both,
  'guide/config': { on: 'both', note: 'On Linux the file is ~/.local/share/Kinhin/config.yaml.' },
  'guide/config#storage-on-another-volume': { on: 'both', note: 'On Linux only toolchain_cache_path is useful; the other keys are for Tart and Apple container.' },

  // Run your fleet
  'guide/runtimes': { on: 'both', note: 'On Linux, jobs run in Docker only.' },
  'guide/runtimes#macos-tart': mac,
  'guide/runtimes#applecontainer': mac,
  'guide/runtimes#start-at-login': mac,
  'guide/runtimes#tart-linux-vms': { on: 'mac', note: 'The VM runs Linux; the machine under it is a Mac.' },
  'guide/runtimes#container-disk-planning': mac,
  'guide/runtimes#build-cache-size': mac,
  'guide/runtimes#host-mode-run-jobs-directly-on-your-mac': mac,
  'guide/scaling': both,
  'guide/scaling#tart-two-macos-vms': mac,
  'guide/scaling#warm-pool': mac,
  'guide/toolchains': both,
  'guide/toolchains#labels-for-what-an-image-bakes': mac,
  'guide/toolchains#per-project-toolchains': { on: 'mac', note: 'Only Tart images get per-project tools. With Docker, use per-job installs.' },
  'guide/toolchains#the-catalog': both,
  'guide/toolchains#the-shared-download-cache': { on: 'both', note: 'On Linux it speeds up Docker image builds. share_cache does not reach Docker jobs.' },
  'guide/toolchains#tarts-pull-cache': mac,
  'guide/runner-images': both,
  'guide/runner-images#macos-with-ios-simulators-and-an-android-emulator': mac,
  'guide/runner-images#more-macos-images': mac,
  'guide/upgrading-xcode-macos-images': mac,
  'guide/upgrading-xcode-macos-images#linux-images': both,
  'guide/requeue-skip': both,
  'guide/requeue-skip#where-it-appears': mac,
  'guide/requeue-skip#ui-and-failure-handling': mac,
  'guide/queue': both,
  'guide/queue#fleet-tab': mac,
  'guide/healing': both,
  'guide/healing#the-on-device-advisor': mac,
  'guide/telemetry': both,
  'guide/telemetry#sampling-severity-credentials-and-tls': { on: 'both', note: 'ca_file works on a Mac only. On Linux, add the CA to the system trust store.' },
  'guide/monitoring': both,
  'guide/monitoring#where-the-evidence-lives': { on: 'both', note: 'On Linux these files are under ~/.local/share/Kinhin.' },
  'guide/monitoring#daily-commands': { on: 'both', note: 'The log-counting script uses the macOS date command and paths.' },
  'guide/alerts': both,
  'guide/alerts#in-the-app': mac,
  'guide/tasks': { on: 'both', note: 'On Linux, a task runs in Docker, in the sandbox or with no isolation. VMs and Apple containers need a Mac.' },
  'guide/tasks#vm-and-container-runs': mac,
  'guide/tasks#sandboxed-runs': mac,
  'guide/tasks#sandboxed-runs-on-linux': linux,
  'guide/workflow-testing': both,
  'guide/benchmarks': { on: 'both', note: 'Tart, Apple container and the Xcode suite need a Mac.' },
  'guide/benchmarks#from-the-app': mac,

  // Mobile releases: both release jobs ask for the Xcode image, a macOS VM
  'guide/mobile-fastlane-tutorial': mac,
  'guide/mobile-fastlane': { on: 'mac', note: 'The iOS and Android release jobs both run on the macOS Xcode image.' },
  'guide/mobile-screenshots': mac,

  // Hardware & hosting
  'guide/hardware': mac,
  'guide/hardware#what-actually-limits-concurrency': { on: 'both', note: 'The limit of two macOS VMs is for Macs.' },
  'guide/rented-mac': mac,

  // Security
  'guide/security': both,
  'guide/security#per-project-toolchains': { on: 'mac', note: 'kinhin reads the repo file only for jobs that run in Tart.' },
  'guide/security#sandboxed-runners': { on: 'mac', note: 'It needs a Tart Linux VM or an Apple container.' },
  'guide/isolation': both,
  'guide/isolation#a-separate-macos-user': mac,
  'guide/isolation#ci-jobs-on-host-routes': mac,
  'guide/isolation#the-network-of-a-strict-container': { on: 'both', note: 'On Linux this is the Docker firewall. It was tested in Docker Desktop and an Ubuntu VM, not on a physical Linux machine.' },
  'guide/isolation#several-strict-runners-in-one-vm': mac,
  'guide/isolation#tier-b-the-task-sandbox': { on: 'both', note: 'On Linux it uses bubblewrap and needs isolation: shared.' },
  'guide/isolation/overview': both,
  'guide/isolation/overview#vms-tart-macos-and-linux': mac,
  'guide/isolation/overview#softnet-and-the-macos-netgate': mac,
  'guide/isolation/overview#strict-runners-per-vm': mac,
  'guide/isolation/overview#sandbox-users-on-the-host-tasks': mac,
  'guide/isolation/macOS-VM-runner-hardening': mac,
  'guide/isolation/linux-tart-runner-hardening': { on: 'mac', note: 'The VM runs Linux; the machine under it is a Mac.' },
  'guide/isolation/sandbox-setup-architecture': mac,

  // Product videos: whether a build works on a Linux host is not confirmed, so only the app's window is marked
  'guide/videos-for-your-project#in-the-app': mac,

  // Reference
  'cli/commands': { on: 'both', note: 'sandbox, video record, image rollback and anything for Tart, Apple container or host mode need a Mac.' },
  'guide/agents': both,
}
