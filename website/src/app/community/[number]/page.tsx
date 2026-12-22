import type { Metadata } from 'next'
import Link from 'next/link'
import { notFound } from 'next/navigation'
import { type CategoryKey, categoryURL, community } from '../../../../community.config.ts'
import { Giscus } from '../../../components/Giscus'
import { discussionNumbers, getDiscussion } from '../../../lib/content'
import { renderHast } from '../../../lib/hast'
import { DOCS_VERSION, canonical, metaDescription, metaTitle, ogImage } from '../../../lib/seo'

/**
 * A GitHub Discussions thread on the site (design: "Discussion" frames in design/kinhin-site.fig). The opening post is read
 * at build time (scripts/content/build.ts, rendered by the docs' sanitizing renderer); the replies are giscus, mapped to the
 * discussion's number. Only threads the build read have a page; a new one arrives with the next deploy, which a discussion
 * event triggers (.github/workflows/community-rebuild.yml). A release snapshot builds none.
 */
export const dynamicParams = false

/** A release snapshot reads no threads, but a static export needs at least one page: it gets a placeholder, /community/0,
 * which scripts/build-snapshot.sh deletes. The latest site with no threads (no GITHUB_TOKEN) simply has none. */
const SNAPSHOT_PLACEHOLDER = '0'
export function generateStaticParams() {
  const numbers = discussionNumbers().map((n) => ({ number: String(n) }))
  return numbers.length === 0 && DOCS_VERSION ? [{ number: SNAPSHOT_PLACEHOLDER }] : numbers
}

type Props = { params: Promise<{ number: string }> }

const load = async (params: Props['params']) => getDiscussion(Number((await params).number))
const route = (n: number) => `community/${n}`

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const d = await load(params)
  if (!d) return {}
  const title = metaTitle(d.meta.title)
  const description = metaDescription(d.meta.description || `A ${categoryName(d.meta.category)} thread on kinhin's GitHub Discussions.`)
  const url = canonical(route(d.meta.number))
  return {
    title,
    description,
    alternates: { canonical: url },
    openGraph: { type: 'article', siteName: 'kinhin', locale: 'en_US', title, description, url, images: [ogImage], publishedTime: d.meta.createdAt },
    twitter: { card: 'summary_large_image', title, description, images: [ogImage.url] },
  }
}

const category = (key: string) => community.categories[key as CategoryKey]
const categoryName = (key: string) => category(key)?.name ?? 'Discussions'
const date = (iso: string) => new Date(iso).toLocaleDateString('en-US', { year: 'numeric', month: 'short', day: 'numeric', timeZone: 'UTC' })

export default async function Page({ params }: Props) {
  if (DOCS_VERSION && (await params).number === SNAPSHOT_PLACEHOLDER) return null
  const d = await load(params)
  if (!d) notFound()
  const { meta, tree } = d
  const c = category(meta.category)
  return (
    <div className="plain-shell">
      <article className="article discussion">
        <nav className="kicker" aria-label="Breadcrumb">
          <Link href="/community">COMMUNITY</Link>
          {c ? (
            <>
              {' / '}
              <a href={categoryURL(c)}>{c.name.toUpperCase()}</a>
            </>
          ) : null}
        </nav>
        <h1>{meta.title}</h1>
        <p className="discussion-meta">
          {meta.answered && <span className="discussion-badge">Answered</span>}
          <small>
            {[meta.author ?? 'ghost', meta.createdAt && <time dateTime={meta.createdAt}>{date(meta.createdAt)}</time>, `${meta.comments} ${meta.comments === 1 ? 'reply' : 'replies'}`]
              .filter(Boolean)
              .map((part, i) => (
                <span key={i}>
                  {i > 0 && ' · '}
                  {part}
                </span>
              ))}
          </small>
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
    </div>
  )
}
