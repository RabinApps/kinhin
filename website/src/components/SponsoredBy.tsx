import Link from 'next/link'
import { sponsors } from '../data/sponsors'
import { withBase } from '../lib/base'

/** The companies that sponsor kinhin, by logo, or by name until there is one. */
export function SponsoredBy() {
  if (sponsors.length === 0) return null
  return (
    <section className="section sponsored-by" aria-labelledby="sponsored-by-h">
      <div className="sponsored-by-panel">
        <h2 id="sponsored-by-h" className="kicker">{'// SPONSORED BY'}</h2>
        <div className="sponsor-logos">
          <ul>
            {sponsors.map(({ name, url, logo }) => (
              <li key={name}>
                <a href={url} target="_blank" rel="noopener sponsored">
                  {logo ? (
                    <>
                      {/* The stylesheet shows the one for the current theme; the other is neither loaded nor read out. */}
                      <img className="logo-on-light" src={withBase(logo.onLight)} alt={name} width={logo.width} height={28} loading="lazy" />
                      <img className="logo-on-dark" src={withBase(logo.onDark)} alt={name} width={logo.width} height={28} loading="lazy" />
                    </>
                  ) : name}
                </a>
              </li>
            ))}
          </ul>
          <Link href="/guide/support#become-a-sponsor" className="btn btn-sm">Become a sponsor</Link>
        </div>
      </div>
    </section>
  )
}
