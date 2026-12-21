/** The marker in blog/index.md where the list of posts goes. The build writes the list in its place. */
export const BLOG_LIST_MARKER = '<!-- blog-posts -->'

/** A post line that is nothing but this is replaced by the post's date and author. */
export const BLOG_BYLINE_MARKER = '<!-- byline -->'

/** The time zone a post's day is counted in: a `date` goes live at its midnight, and a release's day is read in it. */
export const BLOG_TIME_ZONE = 'America/Denver'

const RELEASE_TAG = /^v\d+\.\d+\.\d+(-[0-9A-Za-z.-]+)?$/

/** The calendar day of an instant in BLOG_TIME_ZONE, as "YYYY-MM-DD". */
export function blogDay(instant: Date): string {
  return new Intl.DateTimeFormat('en-CA', { timeZone: BLOG_TIME_ZONE, year: 'numeric', month: '2-digit', day: '2-digit' }).format(instant)
}

/** What GitHub's "list releases" answers, reduced to the fields read here. */
export interface GitHubRelease {
  tag_name: string
  draft: boolean
  published_at: string | null
}

/** Tag → the day its release was published. A draft release is not published yet. */
export function releaseDays(releases: GitHubRelease[]): Map<string, string> {
  return new Map(releases.flatMap((r) => (!r.draft && r.published_at ? [[r.tag_name, blogDay(new Date(r.published_at))] as const] : [])))
}

/** Whether a post is published, and the date it carries. `waiting` says why it is not; `error` is a bad frontmatter. */
export type Publication = { date: string; waiting?: undefined; error?: undefined } | { date?: string; waiting: string; error?: undefined } | { error: string }

/**
 * A post is dated one of two ways: `date: "YYYY-MM-DD"` (hidden until that day) or `release: <tag>` (hidden until
 * GitHub publishes that release, and dated by it). `draft: true` hides it whatever the date says.
 */
export function publication(data: Record<string, unknown>, today: string, releases: ReadonlyMap<string, string>): Publication {
  const { date, release, draft } = data
  if (date !== undefined && release !== undefined) return { error: 'has both a date and a release; a post takes its date from one of them' }
  if (release !== undefined) {
    if (typeof release !== 'string' || !RELEASE_TAG.test(release)) return { error: 'release must be a tag such as v0.0.1-beta-9' }
    const day = releases.get(release)
    if (!day) return { waiting: `waiting for release ${release}` }
    return draft === true ? { date: day, waiting: 'draft: true' } : { date: day }
  }
  // Round-tripped through Date, so a day that does not exist (2026-02-30) is refused.
  if (typeof date !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(date) || Number.isNaN(Date.parse(date)) || new Date(date).toISOString().slice(0, 10) !== date) {
    return { error: 'needs a date written as "YYYY-MM-DD" in quotes, or a release tag' }
  }
  if (draft === true) return { date, waiting: 'draft: true' }
  return date > today ? { date, waiting: `scheduled for ${date}` } : { date }
}

/** The line under a post's title. A post previewed before its release has no date yet. */
export function byline(iso: string | undefined): string {
  if (!iso) return '_Unreleased · Alex Rabin_'
  const weekday = new Date(`${iso}T12:00:00Z`).toLocaleDateString('en-US', { weekday: 'long', timeZone: 'UTC' })
  return `_${weekday}, ${longDate(iso)} · Alex Rabin_`
}

/** The notice on an unpublished post in a build that shows it. */
export function unpublishedNotice(waiting: string): string {
  return `:::warning[Not published yet]\nkinhin.dev does not show this post: ${waiting}.\n:::`
}

/** One published post, read from its own frontmatter. `date` is "YYYY-MM-DD". */
export interface BlogPost {
  slug: string
  title: string
  description: string
  date: string
  /** Only listed by a build that shows unpublished posts (BLOG_DRAFTS), and marked there. */
  unpublished?: boolean
}

/** "2026-12-18" → "December 18, 2026". */
export function longDate(iso: string): string {
  const [y, m, d] = iso.split('-').map(Number)
  return new Date(Date.UTC(y, m - 1, d)).toLocaleDateString('en-US', { month: 'long', day: 'numeric', year: 'numeric', timeZone: 'UTC' })
}

/** The blog index's list: every post, newest first, in the same shape the index used to be written in. */
export function blogList(posts: BlogPost[]): string {
  return [...posts]
    .sort((a, b) => b.date.localeCompare(a.date) || a.slug.localeCompare(b.slug))
    .map((p) => `- **${p.unpublished ? 'Not published yet' : longDate(p.date)}: [${p.title}](/blog/${p.slug})**\n  ${p.description}`)
    .join('\n\n')
}
