import type { Metadata } from 'next'
import { categoryURL, community } from '../../../site.config.ts'
import { giscusReady } from '../../components/Comments'
import { Giscus } from '../../components/Giscus'
import { getManifest } from '../../lib/content'
import { DOCS_VERSION, canonical, ogImage } from '../../lib/seo'

/**
 * /community (design: "Community" frames in design/kinhin-site.fig). Ideas and private support are SupDesk, linked only;
 * developer threads are GitHub Discussions, listed from the build (scripts/content/discussions.ts); the General thread is
 * embedded with giscus, which loads on visit because opening this page is the reader's choice.
 */
const title = 'Community'
const description = 'Suggest a feature, get help, and talk to the people running kinhin, on GitHub Discussions.'

export const metadata: Metadata = {
  title,
  description,
  ...(DOCS_VERSION ? { robots: { index: false, follow: true } } : {}),
  alternates: { canonical: canonical('community') },
  openGraph: { type: 'website', siteName: 'kinhin', locale: 'en_US', title, description, url: canonical('community'), images: [ogImage] },
  twitter: { card: 'summary_large_image', title, description, images: [ogImage.url] },
}

function LinkCard({ id, kicker, title, text, href, link }: { id: string; kicker: string; title: string; text: string; href: string; link: string }) {
  return (
    <section className="community-card" aria-labelledby={id}>
      <p className="kicker">{kicker}</p>
      <h2 id={id}>{title}</h2>
      <p className="muted">{text}</p>
      <a className="arrow-link" href={href}>
        {link} →
      </a>
    </section>
  )
}

export default function Page() {
  const devs = community.categories.developers
  const general = community.categories.general
  const threads = getManifest().community?.developers ?? []
  return (
    <div className="plain-shell">
      <article className="article community">
        <p className="kicker">{'// COMMUNITY'}</p>
        <h1>Talk to the people running kinhin.</h1>
        <p className="lede muted">Ideas, help, and the fleets people built. Threads are GitHub Discussions: sign in with GitHub to post.</p>

        {(community.feedbackURL || community.supportURL) && (
          <div className="community-cards">
            {community.feedbackURL && <LinkCard id="ideas" kicker="Ideas" title="Suggest a feature" text="Post an idea or vote on others, and follow it on the roadmap." href={community.feedbackURL} link="Open the feedback board" />}
            {community.supportURL && <LinkCard id="support" kicker="Support" title="Get help" text="A private question about your fleet or your account. We reply by email." href={community.supportURL} link="Contact support" />}
          </div>
        )}

        <section className="community-card" aria-labelledby="developers">
          <p className="kicker">Developers · GitHub Discussions</p>
          <h2 id="developers">Developers</h2>
          <p className="muted">Help wanted, and show and tell.</p>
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
          <a className="arrow-link" href={categoryURL(devs)}>
            All threads on GitHub →
          </a>
        </section>

        <section className="community-general" aria-labelledby="general">
          <h2 id="general">General</h2>
          <p className="muted">Say hello, or ask anything that doesn&apos;t fit above.</p>
          {giscusReady(general.id) ? (
            <Giscus category={general.name} categoryId={general.id} />
          ) : (
            <a className="btn btn-primary" href={categoryURL(general)}>
              Open General on GitHub
            </a>
          )}
        </section>
      </article>
    </div>
  )
}
