/** The marker in blog/index.md where the list of posts goes. The build writes the list in its place. */
export const BLOG_LIST_MARKER = '<!-- blog-posts -->'

/** One published post, read from its own frontmatter. `date` is "YYYY-MM-DD". */
export interface BlogPost {
  slug: string
  title: string
  description: string
  date: string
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
    .map((p) => `- **${longDate(p.date)}: [${p.title}](/blog/${p.slug})**\n  ${p.description}`)
    .join('\n\n')
}
