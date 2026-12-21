/**
 * Recent GitHub Discussions threads for /community, read once per build so visitors' browsers never call GitHub (the same
 * reasoning as the star count in build.ts). GitHub's GraphQL API refuses anonymous calls, so without GITHUB_TOKEN, with an
 * or on any error, this returns null and each card shows only its links.
 */
export interface DiscussionSummary {
  title: string
  url: string
  author: string | null
  comments: number
  createdAt: string
}

/** One request for every category: an aliased `discussions` field per category, so the build makes a single call. */
export function buildQuery(keys: string[]): string {
  const vars = keys.map((_, i) => `$c${i}: ID!`).join(', ')
  const fields = keys
    .map((k, i) => `    ${k}: discussions(first: $n, categoryId: $c${i}, orderBy: { field: CREATED_AT, direction: DESC }) {
      nodes { title url createdAt author { login } comments { totalCount } }
    }`)
    .join('\n')
  return `query($owner: String!, $name: String!, $n: Int!, ${vars}) {\n  repository(owner: $owner, name: $name) {\n${fields}\n  }\n}`
}

function toSummaries(nodes: unknown): DiscussionSummary[] | null {
  if (!Array.isArray(nodes)) return null
  return nodes
    .filter((n): n is Record<string, any> => !!n && typeof n.title === 'string' && typeof n.url === 'string' && n.url.startsWith('https://github.com/'))
    .map((n) => ({
      title: n.title,
      url: n.url,
      author: typeof n.author?.login === 'string' ? n.author.login : null,
      comments: typeof n.comments?.totalCount === 'number' ? n.comments.totalCount : 0,
      createdAt: typeof n.createdAt === 'string' ? n.createdAt : '',
    }))
}

/** The GraphQL response body as threads per category key; a key whose list is missing (a bad category) is left out. Null when
 * the body holds no repository (an error). */
export function parseDiscussions(body: unknown, keys: string[]): Record<string, DiscussionSummary[]> | null {
  const repo = (body as { data?: { repository?: Record<string, { nodes?: unknown } | null> } })?.data?.repository
  if (!repo || typeof repo !== 'object') return null
  const out: Record<string, DiscussionSummary[]> = {}
  for (const k of keys) {
    const list = toSummaries(repo[k]?.nodes)
    if (list) out[k] = list
  }
  return out
}

/** The newest `n` threads in each category with an ID, keyed like `categories`. */
export async function recentDiscussions(
  repo: string,
  categories: Record<string, { id: string }>,
  n = 3,
  token = process.env.GITHUB_TOKEN,
): Promise<Record<string, DiscussionSummary[]> | null> {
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
