import type { Metadata } from 'next'
import { CostCalculator } from '../../components/CostCalculator'
import { minutesToSlider, SETTINGS } from '../../lib/ci-cost'
import { initialForm, scenarioFromForm } from '../../lib/ci-cost-form'
import { DOCS_VERSION, canonical, metaDescription, ogImage } from '../../lib/seo'

const title = 'CI cost calculator'
const description = metaDescription(
  'Compare GitHub and Blacksmith list prices with a self-hosted runner fleet. Enter your CI minutes and see monthly and yearly savings.',
)

export const metadata: Metadata = {
  title,
  description,
  ...(DOCS_VERSION ? { robots: { index: false, follow: true } } : {}), // an explicit `robots: undefined` would erase the layout's
  alternates: { canonical: canonical('calculator') },
  openGraph: { type: 'website', siteName: 'kinhin', locale: 'en_US', title, description, url: canonical('calculator'), images: [ogImage] },
  twitter: { card: 'summary_large_image', title, description, images: [ogImage.url] },
}

function checkedDate(date: string): string {
  return new Date(`${date}T00:00:00Z`).toLocaleDateString('en-US', {
    year: 'numeric',
    month: 'long',
    day: 'numeric',
    timeZone: 'UTC',
  })
}

export default function Page() {
  const initial = initialForm()
  const ticks = [1000, 10000, 100000, 500000].map((v) => ({
    label: `${v / 1000}k`,
    at: (minutesToSlider(v) / SETTINGS.slider.steps) * 100,
  }))
  return (
    <div className="plain-shell">
      <article className="article cc-page">
        <h1>What would your CI cost?</h1>
        <p className="cc-intro">Hosted CI bills by the minute. Enter yours and compare with your own machines.</p>
        <CostCalculator
          initialForm={initial}
          initialResult={scenarioFromForm(initial)}
          osRunners={SETTINGS.osRunners}
          sliderSteps={SETTINGS.slider.steps}
          ticks={ticks}
        />
        <div className="cc-after">
          <div className="cc-fine-print">
            <p className="cc-fine">
              GitHub list prices from <a href={SETTINGS.pricesSource}>Actions runner pricing</a>, checked {checkedDate(SETTINGS.pricesChecked)}, and Blacksmith list prices from <a href={SETTINGS.blacksmith.source}>Blacksmith pricing</a>, checked {checkedDate(SETTINGS.blacksmith.checked)}. Both are before included usage, such as Blacksmith&apos;s {SETTINGS.blacksmith.freeMinutes.toLocaleString('en-US')} free minutes a month. Machines only, not power or your time. Nothing you enter leaves this page. Prices can change. Check the source links before you rely on the number.
            </p>
          </div>

          <details className="cc-how">
            <summary>How we calculate this</summary>
            <ul>
              <li>
                <strong>Hosted cost:</strong> billed minutes × the chosen runner&apos;s GitHub price per minute. GitHub counts each job in whole minutes. Larger runners (Linux and Windows above 2 cores, macOS 12-core and M2 Pro) need a Team or Enterprise plan; standard runners cost nothing on public repositories.
              </li>
              <li>
                <strong>Blacksmith:</strong> the same billed minutes × Blacksmith&apos;s list price for the closest runner size. Its {SETTINGS.blacksmith.freeMinutes.toLocaleString('en-US')} free 2-vCPU minutes a month per organization are not deducted, as with GitHub&apos;s included usage. Flex scheduling (40% off, jobs may wait up to 24 hours) is not assumed.
              </li>
              <li>
                <strong>Savings:</strong> your machines&apos; monthly cost against the cheaper hosted bill, GitHub or Blacksmith.
              </li>
              <li>
                <strong>Runners:</strong> minutes ÷ average job length gives jobs per month. The busiest-hour rate spreads busy-hour jobs over the busy hours and applies the busiest-hour factor, while the rest spread over the other hours; the higher rate sets the load. Erlang C then finds the fewest runners that stay within both queue targets.
              </li>
              <li>
                <strong>Machines:</strong> runners ÷ runners per machine, rounded up to whole Mac minis or Linux computers.
              </li>
              <li>
                <strong>Asset note:</strong> a financed Mac mini (about $75 a month at 0% APR) or Linux computer (about $60 a month) becomes yours when paid off. It is an asset, not a per-minute bill.
              </li>
            </ul>
          </details>

          <noscript>
            <p className="cc-fine">The calculator needs JavaScript.</p>
          </noscript>
        </div>
      </article>
    </div>
  )
}
