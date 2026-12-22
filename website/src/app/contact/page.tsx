import type { Metadata } from 'next'
import Link from 'next/link'
import { categoryPath, community } from '../../../community.config.ts'
// `@/app/contact/actions`, not './actions': release snapshots alias this path to actions.snapshot.ts (next.config.ts).
import { sendContact } from '@/app/contact/actions'
import { ContactForm } from '../../components/ContactForm'
import { DOCS_VERSION, canonical, ogImage } from '../../lib/seo'

/**
 * /contact (design: the "Contact" frames in design/kinhin-site.fig): private support. Our own form's server action
 * (actions.ts) checks Cloudflare Turnstile and passes the message to SupDesk. Turnstile's script loads on this page only; its origin
 * is allowed by this page's CSP (src/lib/headers.ts).
 */
const title = 'Contact'
const description = 'A private question about your kinhin fleet or your account. Send it here and we reply by email.'

export const metadata: Metadata = {
  title,
  description,
  ...(DOCS_VERSION ? { robots: { index: false, follow: true } } : {}),
  alternates: { canonical: canonical('contact') },
  openGraph: { type: 'website', siteName: 'kinhin', locale: 'en_US', title, description, url: canonical('contact'), images: [ogImage] },
  twitter: { card: 'summary_large_image', title, description, images: [ogImage.url] },
}

export default function Page() {
  return (
    <div className="plain-shell">
      <article className="article contact">
        <p className="kicker">{'// CONTACT'}</p>
        <h1>Contact kinhin.</h1>
        <p className="lede muted">
          A private question about your fleet or your account. We reply by email. A question others could use is better asked in{' '}
          <Link href={categoryPath(community.categories.qa)}>Q&amp;A</Link>.
        </p>
        <ContactForm send={sendContact} siteKey={community.turnstileSiteKey} issuesURL={community.issuesURL} />
      </article>
    </div>
  )
}
