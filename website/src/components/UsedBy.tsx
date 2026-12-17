import Link from 'next/link'
import { contributors } from '../data/sponsors'
import { withBase } from '../lib/base'

/** The logos of the projects that have one in data/sponsors.ts, and how to add yours; nothing when none has. */
export function UsedBy() {
  const projects = contributors.flatMap(({ project }) => (project?.logo ? [{ ...project, logo: project.logo }] : []))
  if (projects.length === 0) return null
  return (
    <section className="section used-by" aria-labelledby="used-by-h">
      <div className="used-by-panel">
        <h2 id="used-by-h" className="kicker">{'// USED BY'}</h2>
        <div className="used-by-logos">
          <ul>
            {projects.map(({ name, url, logo }) => (
              <li key={name}>
                <a href={url} target="_blank" rel="noopener">
                  {/* The stylesheet shows the one for the current theme; the other is neither loaded nor read out. */}
                  <img className="logo-on-light" src={withBase(logo.onLight)} alt={name} width={logo.width} height={28} loading="lazy" />
                  <img className="logo-on-dark" src={withBase(logo.onDark)} alt={name} width={logo.width} height={28} loading="lazy" />
                </a>
              </li>
            ))}
          </ul>
          <Link href="/guide/used-by#add-your-project" className="btn btn-sm">Add your logo here</Link>
        </div>
      </div>
    </section>
  )
}
