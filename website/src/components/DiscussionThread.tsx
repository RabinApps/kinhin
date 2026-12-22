import Link from 'next/link'
import type { Root } from 'hast'
import { type CategoryKey, categoryPath, community } from '../../community.config.ts'
import type { DiscussionMeta } from '../lib/content'
import { renderHast } from '../lib/hast'
import { Giscus } from './Giscus'

const date = (iso: string) => new Date(iso).toLocaleDateString('en-US', { year: 'numeric', month: 'short', day: 'numeric', timeZone: 'UTC' })
export const replies = (n: number) => `${n} ${n === 1 ? 'reply' : 'replies'}`
/** "author · date · n replies", as on a thread page and in a category's list. */
export function ThreadMeta({ author, createdAt, comments }: { author: string | null; createdAt: string; comments: number }) {
  return (
    <small>
      {[author ?? 'ghost', createdAt && <time dateTime={createdAt}>{date(createdAt)}</time>, replies(comments)]
        .filter(Boolean)
        .map((part, i) => (
          <span key={i}>
            {i > 0 && ' · '}
            {part}
          </span>
        ))}
    </small>
  )
}

/** A thread page (/community/<number>, design: "Discussion" frames): the opening post read at build time, then its replies in
 * giscus, mapped to the discussion's number. */
export function DiscussionThread({ meta, tree }: { meta: DiscussionMeta; tree: Root }) {
  const c = community.categories[meta.category as CategoryKey]
  return (
    <article className="article discussion">
      <nav className="kicker" aria-label="Breadcrumb">
        <Link href="/community">COMMUNITY</Link>
        {c ? (
          <>
            {' / '}
            <Link href={categoryPath(c)}>{c.name.toUpperCase()}</Link>
          </>
        ) : null}
      </nav>
      <h1>{meta.title}</h1>
      <p className="discussion-meta">
        {meta.answered && <span className="discussion-badge">Answered</span>}
        <ThreadMeta author={meta.author} createdAt={meta.createdAt} comments={meta.comments} />
      </p>
      <div className="prose">{renderHast(tree)}</div>
      <p>
        <a className="arrow-link" href={meta.url}>
          View on GitHub →
        </a>
      </p>
      <section className="comments" aria-labelledby="replies">
        <h2 id="replies">Replies</h2>
        <p className="muted">Replies are GitHub Discussions comments: sign in with GitHub to reply or react.</p>
        {community.repoId && c?.id ? (
          <Giscus repo={community.repo} repoId={community.repoId} category={c.name} categoryId={c.id} term={meta.number} />
        ) : (
          <a className="btn btn-primary" href={meta.url}>
            Reply on GitHub
          </a>
        )}
      </section>
    </article>
  )
}
