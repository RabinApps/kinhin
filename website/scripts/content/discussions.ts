/**
 * Recent GitHub Discussions threads for /community, read once per build so visitors' browsers never call GitHub (the same
 * reasoning as the star count in build.ts). GitHub's GraphQL API refuses anonymous calls, so without GITHUB_TOKEN, with an
 * unset category ID, or on any error, this returns null and the page shows only the link to the category.
 */
export interface DiscussionSummary {
  title: string
  url: string
  author: string | null
  comments: number
  createdAt: string
}

const QUERY = `query($owner: String!, $name: String!, $category: ID!, $n: Int!) {
  repository(owner: $owner, name: $name) {
    discussions(first: $n, categoryId: $category, orderBy: { field: CREATED_AT, direction: DESC }) {
      nodes { title url createdAt author { login } comments { totalCount } }
    }
  }
}`

/** The GraphQL response body as a list, or null when it holds no discussion list (an error, a bad category). */
export function parseDiscussions(body: unknown): DiscussionSummary[] | null {
  const nodes = (body as { data?: { repository?: { discussions?: { nodes?: unknown } } } })?.data?.repository?.discussions?.nodes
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

export async function recentDiscussions(repo: string, categoryId: string, n = 5, token = process.env.GITHUB_TOKEN): Promise<DiscussionSummary[] | null> {
  if (!token || !categoryId) return null
  const [owner, name] = repo.split('/')
  try {
    const res = await fetch('https://api.github.com/graphql', {
      method: 'POST',
      headers: { 'content-type': 'application/json', 'user-agent': 'kinhin-site-build', authorization: `Bearer ${token}` },
      body: JSON.stringify({ query: QUERY, variables: { owner, name, category: categoryId, n } }),
      signal: AbortSignal.timeout(8000),
    })
    return res.ok ? parseDiscussions(await res.json()) : null
  } catch {
    return null
  }
}
