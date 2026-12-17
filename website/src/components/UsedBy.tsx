import { contributors } from '../data/sponsors'
import { withBase } from '../lib/base'

/** One row naming the projects that have a logo in data/sponsors.ts, or nothing when none has. */
export function UsedBy() {
  const projects = contributors.flatMap(({ project }) => (project?.logo ? [{ ...project, logo: project.logo }] : []))
  if (projects.length === 0) return null
  return (
    <section className="section used-by" aria-labelledby="used-by-h">
      <div className="used-by-row">
        <h2 id="used-by-h" className="kicker">{'// USED BY'}</h2>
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
      </div>
    </section>
  )
}
