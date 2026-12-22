import Link from 'next/link'
import { categoryURL, community } from '../../community.config.ts'
import { DOCS_VERSION } from '../lib/base'
import { Giscus } from './Giscus'

/** True once the giscus IDs are filled in community.config.ts. A release snapshot never embeds: it is old docs. */
export const giscusReady = (categoryId: string): boolean => !DOCS_VERSION && !!community.repoId && !!categoryId

/** A blog post's comment thread: a GitHub Discussion in Announcements, loaded only when the reader clicks. */
export function Comments() {
  const c = community.categories.announcements
  return (
    <section className="comments" aria-labelledby="comments">
      <h2 id="comments">Comments</h2>
      <p className="muted">Comments are GitHub Discussions, loaded from giscus.app only when you ask.</p>
      <div className="comments-actions">
        {giscusReady(c.id) ? <Giscus repo={community.repo} repoId={community.repoId} category={c.name} categoryId={c.id} lazy /> : <a className="btn btn-primary" href={categoryURL(c)}>Discuss on GitHub</a>}
        <Link href="/community" className="arrow-link">
          Join the discussion →
        </Link>
      </div>
    </section>
  )
}
