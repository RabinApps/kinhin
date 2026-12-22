/**
 * The community settings: GitHub Discussions (giscus), the SupDesk feedback board and the contact form. Kept apart from
 * site.config.ts, which the header and sidebar import into every page's JavaScript; only the community pages, blog comments
 * and /contact need these.
 */
import { repoURL } from './site.config.ts'

/**
 * GitHub Discussions, embedded with giscus (https://giscus.app). Blog posts get a comment thread each (mapped by pathname, in
 * Announcements, where only maintainers can open threads); /community embeds the General thread and lists the newest threads
 * of each category, read at build time (scripts/content/discussions.ts). The IDs come from giscus.app once the giscus app is installed
 * on the repo. While `repoId` is empty, pages show a plain link to Discussions instead of the embed.
 *
 * Feature ideas and private support live in SupDesk (https://supdesk.app). /community links to its feedback board. /contact is
 * our own form: its server action (src/app/contact/actions.ts) runs in the site's Worker, checks Cloudflare Turnstile and sends the
 * message to SupDesk's API, so the reader's browser never talks to SupDesk. An empty URL hides that card.
 */
export interface DiscussionCategory {
  /** The category's node ID (DIC_…), from giscus.app. */
  id: string
  /** Its slug in https://github.com/<repo>/discussions/categories/<slug>. */
  slug: string
  name: string
  /** The heading on its card and its page (/community/<slug>). */
  title: string
  /** One line on what it is for. */
  text: string
  /** Whether anyone may open a thread in it from kinhin.dev (/community/new). Announcements are maintainers only; polls
   * need GitHub's own poll form, which the API cannot create. */
  postable: boolean
  /** The label of its "start a thread" link, where it has one. */
  start?: string
}
export const community = {
  repo: 'RabinApps/kinhin',
  /** The repository's node ID (R_…), from giscus.app. */
  repoId: 'R_kgDOUmrjZg',
  discussionsURL: `${repoURL}/discussions`,
  categories: {
    announcements: { id: 'DIC_kwDOUmrjZs4DOAgm', slug: 'announcements', name: 'Announcements', title: 'Announcements', text: 'Releases and news from the team. Comment on any post.', postable: false },
    general: { id: 'DIC_kwDOUmrjZs4DOAgn', slug: 'general', name: 'General', title: 'General', text: "Say hello, or ask anything that doesn't fit elsewhere.", postable: true, start: 'Start one' },
    developers: { id: 'DIC_kwDOUmrjZs4DOAjG', slug: 'developers', name: 'Developers', title: 'Developers', text: 'Building on kinhin or contributing: forges, the CLI, help wanted.', postable: true, start: 'Start one' },
    qa: { id: 'DIC_kwDOUmrjZs4DOAgo', slug: 'q-a', name: 'Q&A', title: 'Questions', text: 'How do I…? On macOS, Linux or WSL: ask, and mark the answer that worked.', postable: true, start: 'Ask one' },
    showAndTell: { id: 'DIC_kwDOUmrjZs4DOAgq', slug: 'show-and-tell', name: 'Show and tell', title: 'Show and tell', text: 'Fleets, setups and workflows people run on kinhin.', postable: true, start: 'Share yours' },
    polls: { id: 'DIC_kwDOUmrjZs4DOAgr', slug: 'polls', name: 'Polls', title: 'Polls', text: 'Quick votes on what to build next.', postable: false, start: 'Start one' },
  } satisfies Record<string, DiscussionCategory>,
  /** Bug reports: the issue chooser, not Discussions. */
  issuesURL: `${repoURL}/issues/new/choose`,
  /** The SupDesk feedback board (ideas, votes, roadmap). */
  feedbackURL: 'https://kinhin.supdesk.app/feedback',
  /** Private support: the contact form on /contact. */
  supportURL: '/contact',
  /**
   * The Cloudflare Turnstile widget on /contact (public; its secret is the Worker's TURNSTILE_SECRET_KEY). One widget serves
   * kinhin.dev, dev.kinhin.dev and the pull-request previews on workers.dev. CI sets it from the repository variable
   * TURNSTILE_SITE_KEY (.github/workflows/docs.yml). Unset (local builds, e2e) it is Cloudflare's always-pass test key.
   */
  turnstileSiteKey: process.env.NEXT_PUBLIC_TURNSTILE_SITE_KEY || '1x00000000000000000000AA',
}
export type CategoryKey = keyof typeof community.categories
export const categoryURL = (c: DiscussionCategory) => `${community.discussionsURL}/categories/${c.slug}`
/** GitHub's "new discussion" form with the category already picked. */
export const newDiscussionURL = (c: DiscussionCategory) => `${community.discussionsURL}/new?category=${c.slug}`
/** A category's page on the site. */
export const categoryPath = (c: DiscussionCategory) => `/community/${c.slug}`
/** The category key for a slug (`q-a` → `qa`), if there is one. */
export const categoryBySlug = (slug: string): CategoryKey | undefined =>
  (Object.keys(community.categories) as CategoryKey[]).find((k) => community.categories[k].slug === slug)
/** Where "start a thread" goes: the form on the site for a category it can post to, else GitHub's own form. */
export const startThreadURL = (c: DiscussionCategory) => (c.postable ? `/community/new?category=${c.slug}` : newDiscussionURL(c))
