import type { Metadata } from 'next'
import Link from 'next/link'
import { type CategoryKey, type DiscussionCategory, categoryPath, categoryURL, community, startThreadURL } from '../../../community.config.ts'
import { giscusReady } from '../../components/Comments'
import { Giscus } from '../../components/Giscus'
import { getManifest } from '../../lib/content'
import { DOCS_VERSION, canonical, ogImage } from '../../lib/seo'

/**
 * /community (design: "Community" frames in design/kinhin-site.fig). A card per GitHub Discussions category with its newest threads, listed from the build (scripts/content/discussions.ts); ideas are SupDesk's
 * feedback board, linked only, and private support is /contact; the General thread is embedded with giscus, which loads on visit because opening this
 * page is the reader's choice.
 */
const title = 'Community'
const description = 'Ask questions, share what you built, suggest features and talk to the people running kinhin, on GitHub Discussions.'

export const metadata: Metadata = {
  title,
  description,
  ...(DOCS_VERSION ? { robots: { index: false, follow: true } } : {}),
  alternates: { canonical: canonical('community') },
  openGraph: { type: 'website', siteName: 'kinhin', locale: 'en_US', title, description, url: canonical('community'), images: [ogImage] },
  twitter: { card: 'summary_large_image', title, description, images: [ogImage.url] },
}

/** The cards: their headings, text and start links come from the categories (community.config.ts); `all` is the link to the
 * category's page here. */
interface Topic {
  key: CategoryKey
  kicker: string
  all: string
}
const ANNOUNCEMENTS: Topic = { key: 'announcements', kicker: 'Announcements', all: 'All announcements' }
const TOPICS: Topic[] = [
  { key: 'qa', kicker: 'Q&A', all: 'All questions' },
  { key: 'showAndTell', kicker: 'Show and tell', all: 'All posts' },
  { key: 'developers', kicker: 'Developers', all: 'All threads' },
  { key: 'polls', kicker: 'Polls', all: 'All polls' },
]

function TopicCard({ topic, threads }: { topic: Topic; threads: { number: number; title: string; comments: number }[] }) {
  const c: DiscussionCategory = community.categories[topic.key]
  const id = `topic-${c.slug}`
  return (
    <section className="community-card" aria-labelledby={id}>
      <p className="kicker">{topic.kicker}</p>
      <h3 id={id}>{c.title}</h3>
      <p className="muted">{c.text}</p>
      {threads.length > 0 && (
        <ul className="discussion-list">
          {threads.map((t) => (
            <li key={t.number}>
              <Link href={`/community/${t.number}`}>{t.title}</Link>
              <small>
                {t.comments} {t.comments === 1 ? 'reply' : 'replies'}
              </small>
            </li>
          ))}
        </ul>
      )}
      <p className="card-links">
        <Link className="arrow-link" href={categoryPath(c)}>
          {topic.all} →
        </Link>
        {c.start && (
          <a className="arrow-link" href={startThreadURL(c)}>
            {c.start} →
          </a>
        )}
      </p>
    </section>
  )
}

function LinkCard({ id, kicker, title, text, href, link }: { id: string; kicker: string; title: string; text: string; href: string; link: string }) {
  return (
    <section className="community-card" aria-labelledby={id}>
      <p className="kicker">{kicker}</p>
      <h3 id={id}>{title}</h3>
      <p className="muted">{text}</p>
      <a className="arrow-link" href={href}>
        {link} →
      </a>
    </section>
  )
}

export default function Page() {
  const cats = community.categories
  const threads = getManifest().community?.threads ?? {}
  const listFor = (k: CategoryKey) => (threads[k] ?? []).slice(0, 3)
  return (
    <div className="plain-shell">
      <article className="article community">
        <p className="kicker">{'// COMMUNITY'}</p>
        <h1>Talk to the people running kinhin.</h1>
        <p className="lede muted">Questions, ideas, and the fleets people built. Threads are GitHub Discussions: sign in with GitHub to post or vote.</p>
        <p className="community-cta">
          <Link className="btn btn-primary" href="/community/new">
            Start a discussion
          </Link>
          <a className="btn" href={community.discussionsURL}>
            Browse on GitHub
          </a>
        </p>

        <section className="community-section" aria-labelledby="topics">
          <h2 id="topics">Topics</h2>
          <p className="muted">
            The newest threads in each category on GitHub Discussions. Found a bug? <a href={community.issuesURL}>Open an issue</a>.
          </p>
          <div className="community-topics">
            <TopicCard topic={ANNOUNCEMENTS} threads={listFor('announcements')} />
            <div className="community-cards">
              {TOPICS.map((t) => (
                <TopicCard key={t.key} topic={t} threads={listFor(t.key)} />
              ))}
            </div>
          </div>
        </section>

        {(community.feedbackURL || community.supportURL) && (
          <section className="community-section" aria-labelledby="help-desk">
            <h2 id="help-desk">Ideas and private help</h2>
            <p className="muted">Feature requests and private questions live on our help desk, not on GitHub.</p>
            <div className="community-cards">
              {community.feedbackURL && <LinkCard id="ideas" kicker="Ideas" title="Suggest a feature" text="Post an idea or vote on others, and follow it on the roadmap." href={community.feedbackURL} link="Open the feedback board" />}
              {community.supportURL && <LinkCard id="support" kicker="Support" title="Get help" text="A private question about your fleet or your account. We reply by email." href={community.supportURL} link="Contact support" />}
            </div>
          </section>
        )}

        <section className="community-section community-general" aria-labelledby="general">
          <h2 id="general">General</h2>
          <p className="muted">Say hello, or ask anything that doesn&apos;t fit above.</p>
          {giscusReady(cats.general.id) ? (
            <Giscus repo={community.repo} repoId={community.repoId} category={cats.general.name} categoryId={cats.general.id} />
          ) : (
            <a className="btn btn-primary" href={categoryURL(cats.general)}>
              Open General on GitHub
            </a>
          )}
        </section>
      </article>
    </div>
  )
}
