import Link from 'next/link'
import { type DiscussionCategory, categoryURL, startThreadURL } from '../../community.config.ts'
import type { DiscussionSummary } from '../lib/content'
import { ThreadMeta } from './DiscussionThread'

/** A category page (/community/<slug>, design: "Category" frames): every thread the build read in it, newest first, each
 * linking to its page on the site. Null threads = the build could not read Discussions (no token, or a snapshot). */
export function CategoryList({ category: c, threads }: { category: DiscussionCategory; threads: DiscussionSummary[] | null }) {
  return (
    <article className="article community category">
      <nav className="kicker" aria-label="Breadcrumb">
        <Link href="/community">COMMUNITY</Link>
        {' / '}
        <span aria-current="page">{c.name.toUpperCase()}</span>
      </nav>
      <h1>{c.title}</h1>
      <p className="lede muted">{c.text}</p>
      <p className="community-cta">
        {c.start && (
          <a className="btn btn-primary" href={startThreadURL(c)}>
            {c.slug === 'q-a' ? 'Ask a question' : 'Start a thread'}
          </a>
        )}
        <a className="arrow-link" href={categoryURL(c)}>
          View on GitHub →
        </a>
      </p>
      {threads === null ? (
        <p className="muted">
          The threads are on <a href={categoryURL(c)}>GitHub Discussions</a>.
        </p>
      ) : threads.length === 0 ? (
        <p className="muted">No threads yet. Be the first.</p>
      ) : (
        <section aria-labelledby="threads">
          <h2 id="threads" className="category-count">
            {threads.length} {threads.length === 1 ? 'thread' : 'threads'}
          </h2>
          <ul className="category-list">
            {threads.map((t) => (
              <li key={t.number}>
                <Link href={`/community/${t.number}`}>{t.title}</Link>
                <ThreadMeta author={t.author} createdAt={t.createdAt} comments={t.comments} />
                {t.answered && <span className="discussion-badge">Answered</span>}
              </li>
            ))}
          </ul>
        </section>
      )}
      <p>
        <Link className="arrow-link" href="/community">
          ← All topics
        </Link>
      </p>
    </article>
  )
}
