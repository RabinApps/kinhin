/**
 * Site-wide configuration: navigation, the docs sidebar and footer text. Imported by both the Next.js app
 * and the content pipeline (scripts/content), so it stays plain TypeScript with no framework imports.
 * Adding a page to the docs: put the markdown under docs/ and add one line to `sidebar` below
 * (docs/adding-a-forge.md has the full checklist for a forge).
 */
export interface SidebarItem {
  text: string
  link?: string
  /** Start collapsed; opens when it holds the current page. */
  collapsed?: boolean
  items?: SidebarItem[]
}

/**
 * The address the site is built for: canonical links, the sitemap, feed and version links. kinhin.dev, unless the build
 * is run with KINHIN_SITE_URL set to another address.
 */
export const siteURL = process.env.KINHIN_SITE_URL || 'https://kinhin.dev'
export const repoURL = 'https://github.com/RabinApps/kinhin'
export const siteTitle = 'kinhin'
export const siteDescription =
  'Your machine is your CI and your repo is your video studio. Autoscaling ephemeral runners for GitHub, GitLab, ' +
  'Gitea and Forgejo, plus narrated launch videos built from a config.'

export const nav = [
  { text: 'Guide', link: '/guide/quick-start' },
  { text: 'Blog', link: '/blog' },
  { text: 'Docs', link: '/guide/why-kinhin' },
  { text: 'Calculator', link: '/calculator' },
  { text: 'Community', link: '/community' },
  { text: 'Contact', link: '/contact' },
]

/** App routes outside the markdown manifest that should be in the sitemap (thread pages, /community/<number>, are added there too). */
export const staticRoutes = ['calculator', 'community', 'contact']


export const sidebar: SidebarItem[] = [
  {
    text: 'Get started',
    items: [
      { text: 'What is CI?', link: '/guide/what-is-ci' },
      { text: 'Why kinhin', link: '/guide/why-kinhin' },
      { text: 'Install & updates', link: '/guide/install' },
      { text: 'Quick start', link: '/guide/quick-start' },
      { text: 'Forge support', link: '/guide/forges' },
      { text: 'Configuration', link: '/guide/config' },
      { text: 'Compare to other CI', link: '/guide/compare' },
    ],
  },
  {
    text: 'Run your fleet',
    items: [
      { text: 'Runtimes & routing', link: '/guide/runtimes' },
      { text: 'How scaling works', link: '/guide/scaling' },
      { text: 'Toolchains & shared cache', link: '/guide/toolchains' },
      { text: 'Runner image recipes', link: '/guide/runner-images' },
      { text: 'iOS builds on Linux (experimental)', link: '/guide/ios-on-linux-builds' },
      { text: 'Upgrading Xcode or macOS images', link: '/guide/upgrading-xcode-macos-images' },
      { text: 'Requeue and skip queued jobs', link: '/guide/requeue-skip' },
      { text: 'Queue ETA', link: '/guide/eta' },
      { text: 'Kinhin Relay (opt-in)', link: '/guide/relay' },
      { text: 'The healing agent', link: '/guide/healing' },
      { text: 'Telemetry (OpenTelemetry)', link: '/guide/telemetry' },
      { text: 'Monitoring the fleet', link: '/guide/monitoring' },
      { text: 'Alerts (webhooks)', link: '/guide/alerts' },
      { text: 'Test workflows locally', link: '/guide/workflow-testing' },
      { text: 'Benchmarks', link: '/guide/benchmarks' },
    ],
  },
  {
    text: 'Mobile releases',
    items: [
      { text: 'Tutorial: first build', link: '/guide/mobile-fastlane-tutorial' },
      { text: 'Reference', link: '/guide/mobile-fastlane' },
      { text: 'Credentials', link: '/guide/mobile-credentials' },
      { text: 'Store screenshots', link: '/guide/mobile-screenshots' },
      { text: 'Troubleshooting', link: '/guide/mobile-fastlane-troubleshooting' },
    ],
  },
  {
    text: 'Hardware & hosting',
    items: [
      { text: 'Hardware & sizing', link: '/guide/hardware' },
      { text: 'Running on a rented Mac', link: '/guide/rented-mac' },
    ],
  },
  {
    text: 'Security',
    items: [
      { text: 'Security', link: '/guide/security' },
      { text: 'Isolation', link: '/guide/isolation' },
      { text: 'Tasks', link: '/guide/tasks' },
      { text: 'Task gallery', link: '/guide/task-gallery' },
      { text: 'Architecture diagrams', link: '/guide/architecture-diagrams' },
      { text: 'Open-source projects', link: '/guide/open-source' },
    ],
  },
  {
    text: 'Product videos',
    collapsed: true,
    items: [
      { text: 'Add videos to your project', link: '/guide/videos-for-your-project' },
      { text: 'Video config reference', link: '/guide/video-config' },
      { text: 'Recordings of your product', link: '/guide/video-adapters' },
      { text: 'Video troubleshooting', link: '/guide/video-troubleshooting' },
      { text: 'Video gallery', link: '/guide/video-gallery' },
      { text: 'Marketing video in CI', link: '/guide/ci-video' },
    ],
  },
  {
    text: 'Help',
    items: [
      { text: 'Troubleshooting', link: '/guide/troubleshooting' },
      { text: 'Beta roadmap', link: '/guide/beta-roadmap' },
      { text: 'Support & sponsors', link: '/guide/support' },
      { text: 'Who uses kinhin', link: '/guide/used-by' },
    ],
  },
  {
    text: 'Reference',
    items: [
      { text: 'CLI commands', link: '/cli/commands' },
      { text: 'AI agents & MCP', link: '/guide/agents' },
      { text: 'Architecture', link: '/guide/architecture' },
      {
        text: 'Forge API notes',
        collapsed: true,
        items: [
          { text: 'Overview', link: '/guide/forges/overview' },
          { text: 'GitHub', link: '/guide/forges/github' },
          { text: 'Gitea & Forgejo', link: '/guide/forges/gitea' },
          { text: 'GitLab', link: '/guide/forges/gitlab' },
          { text: 'Buildkite', link: '/guide/forges/buildkite' },
          { text: 'Azure DevOps', link: '/guide/forges/azuredevops' },
          { text: 'Bitbucket', link: '/guide/forges/bitbucket' },
          { text: 'Kinhin Relay (experimental)', link: '/guide/forges/kinhin-relay' },
        ],
      },
    ],
  },
  {
    text: 'Contributing',
    collapsed: true,
    items: [
      { text: 'Contributing', link: '/guide/contributing' },
      { text: 'End-to-end testing', link: '/guide/e2e-testing' },
      { text: 'Setting up the hosted e2e lanes', link: '/guide/e2e-hosted-forges' },
      { text: 'Setting up the e2e Mac', link: '/guide/e2e-runner-mac' },
      { text: "Making kinhin's demo video", link: '/guide/making-a-video' },
      { text: 'Debugging races (TSan)', link: '/guide/debugging-races' },
      { text: 'Cutting a release', link: '/guide/releasing' },
    ],
  },
]

export const footer = {
  license: 'Released under the Apache License 2.0.',
  copyright: 'Copyright © 2026 Rabin Apps, LLC',
  links: [
    { text: 'Support kinhin', href: '/guide/support' },
    { text: 'Who uses kinhin', href: '/guide/used-by' },
    { text: 'Contact', href: '/contact' },
    { text: 'SupDesk', href: 'https://supdesk.app/en' },
    { text: 'Privacy', href: '/privacy' },
    { text: 'Terms', href: '/terms' },
    { text: 'Code signing policy', href: '/code-signing-policy' },
  ],
}

/** Flat list of sidebar links in reading order (for prev/next and llms.txt). */
export function flattenSidebar(items: SidebarItem[] = sidebar): { text: string; link: string }[] {
  return items.flatMap((i) => [...(i.link ? [{ text: i.text, link: i.link }] : []), ...flattenSidebar(i.items ?? [])])
}

/** Closing block on every search-intent page (also emitted into the markdown copies). */
export const searchNextSteps = [
  { text: 'Quick start', href: '/guide/quick-start', note: 'From zero to a working fleet' },
  { text: 'Install', href: '/guide/install', note: 'Pinned versions, updates and uninstall' },
  { text: 'Forge support', href: '/guide/forges', note: 'What has been run against a real server' },
  { text: 'Why kinhin', href: '/guide/why-kinhin', note: 'Why most runners do one job at a time' },
]
