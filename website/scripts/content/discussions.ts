/**
 * GitHub Discussions threads for /community and its thread pages (/community/<number>), read once per build so visitors'
 * browsers never call GitHub (the same reasoning as the star count in build.ts). GitHub's GraphQL API refuses anonymous
 * calls, so without GITHUB_TOKEN, or on any error, this returns null: each card shows only its links and no thread pages
 * are built. A new or edited thread reaches the site through .github/workflows/community-rebuild.yml.
 */
export interface DiscussionSummary {
  number: number
  title: string
  url: string
  author: string | null
  comments: number
  createdAt: string
  updatedAt: string
  upvotes: number
  /** Q&A only: whether a reply is marked as the answer. */
  answered: boolean
}
/** A thread as the build reads it: the summary plus its opening post's markdown, which becomes its page. */
export interface Discussion extends DiscussionSummary {
  body: string
}

/** One request for every category: an aliased `discussions` field per category, so the build makes a single call. */
export function buildQuery(keys: string[]): string {
  const vars = keys.map((_, i) => `$c${i}: ID!`).join(', ')
  const fields = keys
    .map((k, i) => `    ${k}: discussions(first: $n, categoryId: $c${i}, orderBy: { field: CREATED_AT, direction: DESC }) {
      nodes { number title url createdAt updatedAt upvoteCount isAnswered body author { login } comments { totalCount } }
    }`)
    .join('\n')
  return `query($owner: String!, $name: String!, $n: Int!, ${vars}) {\n  repository(owner: $owner, name: $name) {\n${fields}\n  }\n}`
}

function toDiscussions(nodes: unknown): Discussion[] | null {
  if (!Array.isArray(nodes)) return null
  return nodes
    .filter(
      (n): n is Record<string, any> =>
        !!n && typeof n.title === 'string' && typeof n.url === 'string' && n.url.startsWith('https://github.com/') && Number.isInteger(n.number) && n.number > 0,
    )
    .map((n) => ({
      number: n.number,
      title: n.title,
      url: n.url,
      author: typeof n.author?.login === 'string' ? n.author.login : null,
      comments: typeof n.comments?.totalCount === 'number' ? n.comments.totalCount : 0,
      createdAt: typeof n.createdAt === 'string' ? n.createdAt : '',
      updatedAt: typeof n.updatedAt === 'string' ? n.updatedAt : '',
      upvotes: typeof n.upvoteCount === 'number' ? n.upvoteCount : 0,
      answered: n.isAnswered === true,
      body: typeof n.body === 'string' ? n.body : '',
    }))
}

/** GitHub-hosted images (uploads, camo) would break the site's same-origin image rule; each becomes a link to the image. */
export function imagesToLinks(md: string): string {
  return md
    .replace(/!\[([^\]]*)\]\(\s*<?(https?:\/\/[^\s)>]+)>?(?:\s+"[^"]*")?\s*\)/g, (_, alt: string, url: string) => `[${alt.trim() || 'Image'}](${url})`)
    .replace(/<img\b[^>]*>/gi, (tag) => {
      const src = /\bsrc\s*=\s*["']([^"']+)["']/i.exec(tag)?.[1]
      const alt = /\balt\s*=\s*["']([^"']*)["']/i.exec(tag)?.[1]
      return src && /^https?:\/\//.test(src) ? `[${alt?.trim() || 'Image'}](${src})` : ''
    })
}

/** The GraphQL response body as threads per category key; a key whose list is missing (a bad category) is left out. Null when
 * the body holds no repository (an error). */
export function parseDiscussions(body: unknown, keys: string[]): Record<string, Discussion[]> | null {
  const repo = (body as { data?: { repository?: Record<string, { nodes?: unknown } | null> } })?.data?.repository
  if (!repo || typeof repo !== 'object') return null
  const out: Record<string, Discussion[]> = {}
  for (const k of keys) {
    const list = toDiscussions(repo[k]?.nodes)
    if (list) out[k] = list
  }
  return out
}

/** The newest `n` threads in each category with an ID, keyed like `categories`. Each becomes a page; cards show the first few. */
export async function recentDiscussions(
  repo: string,
  categories: Record<string, { id: string }>,
  n = 50,
  token = process.env.GITHUB_TOKEN,
): Promise<Record<string, Discussion[]> | null> {
  const keys = Object.keys(categories).filter((k) => categories[k].id)
  if (!token || keys.length === 0) return null
  const [owner, name] = repo.split('/')
  const variables: Record<string, string | number> = { owner, name, n }
  keys.forEach((k, i) => (variables[`c${i}`] = categories[k].id))
  try {
    const res = await fetch('https://api.github.com/graphql', {
      method: 'POST',
      headers: { 'content-type': 'application/json', 'user-agent': 'kinhin-site-build', authorization: `Bearer ${token}` },
      body: JSON.stringify({ query: buildQuery(keys), variables }),
      signal: AbortSignal.timeout(8000),
    })
    return res.ok ? parseDiscussions(await res.json(), keys) : null
  } catch {
    return null
  }
}
