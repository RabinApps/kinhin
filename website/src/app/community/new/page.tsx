import type { Metadata } from 'next'
import { type CategoryKey, community, newDiscussionURL } from '../../../../community.config.ts'
import { NewThreadForm, type PostableCategory } from '../../../components/NewThreadForm'
import { canonical } from '../../../lib/seo'

/**
 * /community/new (design: "New thread" frames): start a GitHub Discussions thread without leaving kinhin.dev. The reader
 * signs in with kinhin's GitHub App and the thread is posted as them (src/lib/community-api.ts, through worker.ts). The page
 * is a prerendered shell; the form asks /api/me who is signed in. A form, not content: kept out of search and the sitemap.
 */
export const metadata: Metadata = {
  title: 'Start a thread',
  description: 'Start a thread on kinhin’s GitHub Discussions, from kinhin.dev.',
  robots: { index: false, follow: true },
  alternates: { canonical: canonical('community/new') },
}

export default function Page() {
  const categories: PostableCategory[] = (Object.keys(community.categories) as CategoryKey[])
    .map((k) => community.categories[k] as (typeof community.categories)[CategoryKey] & { postable: boolean })
    .filter((c) => c.postable)
    .map((c) => ({ slug: c.slug, name: c.name, id: c.id, githubURL: newDiscussionURL(c) }))
  return (
    <div className="plain-shell">
      <NewThreadForm
        categories={categories}
        repo={community.repo}
        repoId={community.repoId}
        issuesURL={community.issuesURL}
        githubURL={`${community.discussionsURL}/new/choose`}
      />
    </div>
  )
}
