import type { Metadata } from 'next'
import { type CategoryKey, categoryURL, community, newDiscussionURL } from '../../../site.config.ts'
import { giscusReady } from '../../components/Comments'
import { Giscus } from '../../components/Giscus'
import { getManifest } from '../../lib/content'
import { DOCS_VERSION, canonical, ogImage } from '../../lib/seo'

/**
 * /community (design: "Community" frames in design/kinhin-site.fig). A "where to post" guide, then a card per GitHub
 * Discussions category with its newest threads, listed from the build (scripts/content/discussions.ts); ideas and private
 * support are SupDesk, linked only; the General thread is embedded with giscus, which loads on visit because opening this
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

interface Topic {
  key: CategoryKey
  kicker: string
  title: string
  text: string
  all: string
  /** The link that opens GitHub's new-discussion form in this category; none where only maintainers post. */
  start?: string
}
const ANNOUNCEMENTS: Topic = { key: 'announcements', kicker: 'Announcements', title: 'Announcements', text: 'Releases and news from the team. Comment on any post.', all: 'All announcements' }
const TOPICS: Topic[] = [
  { key: 'qa', kicker: 'Q&A', title: 'Questions', text: 'How do I…? Ask, and mark the answer that worked.', all: 'All questions', start: 'Ask one' },
  { key: 'showAndTell', kicker: 'Show and tell', title: 'Show and tell', text: 'Fleets, setups and workflows people run on kinhin.', all: 'All posts', start: 'Share yours' },
  { key: 'developers', kicker: 'Developers', title: 'Developers', text: 'Building on kinhin or contributing: forges, the CLI, help wanted.', all: 'All threads', start: 'Start one' },
  { key: 'polls', kicker: 'Polls', title: 'Polls', text: 'Quick votes on what to build next.', all: 'All polls', start: 'Start one' },
]

function TopicCard({ topic, threads }: { topic: Topic; threads: { title: string; url: string; comments: number }[] }) {
  const c = community.categories[topic.key]
  const id = `topic-${c.slug}`
  return (
    <section className="community-card" aria-labelledby={id}>
      <p className="kicker">{topic.kicker}</p>
      <h3 id={id}>{topic.title}</h3>
      <p className="muted">{topic.text}</p>
      {threads.length > 0 && (
        <ul className="discussion-list">
          {threads.map((t) => (
            <li key={t.url}>
              <a href={t.url}>{t.title}</a>
              <small>
                {t.comments} {t.comments === 1 ? 'reply' : 'replies'}
              </small>
            </li>
          ))}
        </ul>
      )}
      <p className="card-links">
        <a className="arrow-link" href={categoryURL(c)}>
          {topic.all} →
        </a>
        {topic.start && (
          <a className="arrow-link" href={newDiscussionURL(c)}>
            {topic.start} →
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
  const guide: [string, string, string][] = [
    ['A question about using kinhin', 'Q&A', categoryURL(cats.qa)],
    ['Something you built with it', 'Show and tell', categoryURL(cats.showAndTell)],
    ['Building on or contributing to kinhin', 'Developers', categoryURL(cats.developers)],
    ['A feature idea', community.feedbackURL ? 'Feedback board' : 'Ideas', community.feedbackURL || categoryURL(cats.ideas)],
    ['A bug', 'GitHub Issues', community.issuesURL],
    ...(community.supportURL ? [['A private or account question', 'Support', community.supportURL] as [string, string, string]] : []),
    ['Anything else', 'General, below', '#general'],
  ]
  return (
    <div className="plain-shell">
      <article className="article community">
        <p className="kicker">{'// COMMUNITY'}</p>
        <h1>Talk to the people running kinhin.</h1>
        <p className="lede muted">Questions, ideas, and the fleets people built. Threads are GitHub Discussions: sign in with GitHub to post or vote.</p>
        <p className="community-cta">
          <a className="btn btn-primary" href={`${community.discussionsURL}/new/choose`}>
            Start a discussion
          </a>
          <a className="btn" href={community.discussionsURL}>
            Browse on GitHub
          </a>
        </p>

        <section className="community-section" aria-labelledby="where">
          <h2 id="where">Where to post</h2>
          <p className="muted">Pick the place that fits, so the right people see it.</p>
          <ul className="where-list">
            {guide.map(([what, where, href]) => (
              <li key={what}>
                <span>{what}</span>
                <a className="arrow-link" href={href}>
                  {where} →
                </a>
              </li>
            ))}
          </ul>
        </section>

        <section className="community-section" aria-labelledby="topics">
          <h2 id="topics">Topics</h2>
          <p className="muted">The newest threads in each category on GitHub Discussions.</p>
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
            <Giscus category={cats.general.name} categoryId={cats.general.id} />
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
