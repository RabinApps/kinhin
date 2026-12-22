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
 * The address the site is built for: canonical links, the sitemap, feed and version links. Production uses kinhin.dev. A
 * preview build sets KINHIN_SITE_URL to its own workers.dev address (the preview job in .github/workflows/docs.yml), so it
 * links to itself instead of to the apex.
 */
export const siteURL = process.env.KINHIN_SITE_URL || 'https://kinhin.dev'
export const repoURL = 'https://github.com/RabinApps/kinhin'
export const siteTitle = 'kinhin'
export const siteDescription =
  'Your Mac is your CI and your repo is your video studio. Autoscaling ephemeral runners for GitHub, GitLab, ' +
  'Gitea and Forgejo, plus narrated launch videos built from a config.'

export const nav = [
  { text: 'Guide', link: '/guide/quick-start' },
  { text: 'Blog', link: '/blog' },
  { text: 'Docs', link: '/guide/why-kinhin' },
  { text: 'Community', link: '/community' },
  { text: 'Contact', link: '/contact' },
]

/**
 * GitHub Discussions, embedded with giscus (https://giscus.app). Blog posts get a comment thread each (mapped by pathname, in
 * Announcements, where only maintainers can open threads); /community embeds the General thread and lists the newest threads
 * of each category, read at build time (scripts/content/discussions.ts). The IDs come from giscus.app once the giscus app is installed
 * on the repo. While `repoId` is empty, pages show a plain link to Discussions instead of the embed.
 *
 * Feature ideas and private support live in SupDesk (https://supdesk.app): /community links to its feedback board, /contact
 * embeds its contact form, and every page has a Chat button for its live chat. Each SupDesk script loads only when the
 * reader asks (the chat on click, the form on /contact), so a page load still makes no third-party call. An empty URL hides
 * that card.
 */
export interface DiscussionCategory {
  /** The category's node ID (DIC_…), from giscus.app. */
  id: string
  /** Its slug in https://github.com/<repo>/discussions/categories/<slug>. */
  slug: string
  name: string
}
export const community = {
  repo: 'RabinApps/kinhin',
  /** The repository's node ID (R_…), from giscus.app. */
  repoId: 'R_kgDOUmrjZg',
  discussionsURL: `${repoURL}/discussions`,
  categories: {
    announcements: { id: 'DIC_kwDOUmrjZs4DOAgm', slug: 'announcements', name: 'Announcements' },
    general: { id: 'DIC_kwDOUmrjZs4DOAgn', slug: 'general', name: 'General' },
    developers: { id: 'DIC_kwDOUmrjZs4DOAjG', slug: 'developers', name: 'Developers' },
    qa: { id: 'DIC_kwDOUmrjZs4DOAgo', slug: 'q-a', name: 'Q&A' },
    showAndTell: { id: 'DIC_kwDOUmrjZs4DOAgq', slug: 'show-and-tell', name: 'Show and tell' },
    polls: { id: 'DIC_kwDOUmrjZs4DOAgr', slug: 'polls', name: 'Polls' },
  } satisfies Record<string, DiscussionCategory>,
  /** Bug reports: the issue chooser, not Discussions. */
  issuesURL: `${repoURL}/issues/new/choose`,
  /** kinhin's SupDesk portal: chat.js and embed.js are served from it (src/components/SupportChat.tsx, src/app/contact). */
  supdesk: 'https://kinhin.supdesk.app',
  /** The SupDesk feedback board (ideas, votes, roadmap). */
  feedbackURL: 'https://kinhin.supdesk.app/feedback',
  /** Private support: the contact form, embedded on /contact. */
  supportURL: '/contact',
}
export type CategoryKey = keyof typeof community.categories
export const categoryURL = (c: DiscussionCategory) => `${community.discussionsURL}/categories/${c.slug}`
/** GitHub's "new discussion" form with the category already picked. */
export const newDiscussionURL = (c: DiscussionCategory) => `${community.discussionsURL}/new?category=${c.slug}`

export const sidebar: SidebarItem[] = [
  {
    text: 'Get started',
    items: [
      { text: 'Why kinhin', link: '/guide/why-kinhin' },
      { text: 'Compare to other CI', link: '/guide/compare' },
      { text: 'Quick start', link: '/guide/quick-start' },
      { text: 'Install & updates', link: '/guide/install' },
      { text: 'Forge support', link: '/guide/forges' },
      { text: 'Configuration', link: '/guide/config' },
    ],
  },
  {
    text: 'Run your fleet',
    items: [
      { text: 'Runtimes & routing', link: '/guide/runtimes' },
      { text: 'How scaling works', link: '/guide/scaling' },
      { text: 'Toolchains & shared cache', link: '/guide/toolchains' },
      { text: 'Runner image recipes', link: '/guide/runner-images' },
      { text: 'Upgrading Xcode or macOS images', link: '/guide/upgrading-xcode-macos-images' },
      { text: 'Requeue and skip queued jobs', link: '/guide/requeue-skip' },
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
          { text: 'Buildkite (experimental)', link: '/guide/forges/buildkite' },
          { text: 'Azure DevOps (experimental)', link: '/guide/forges/azuredevops' },
          { text: 'Bitbucket (experimental)', link: '/guide/forges/bitbucket' },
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
