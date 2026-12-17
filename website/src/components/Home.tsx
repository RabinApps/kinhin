import Link from 'next/link'
import { Fragment } from 'react'
import { withBase } from '../lib/base'
import type { HomeData } from '../lib/content'
import { Banners } from './Banners'
import { Diagram, type DrawnDiagram } from './Diagram'
import { LaunchVideo } from './LaunchVideo'

const accents = ['a', 'b', 'a', 'b', 'a', 'b']

/** A long URL may wrap after a slash, and copies as it was. */
const slashes = (line: string) => line.split(/(?<=\w\/)/).map((part, i) => <Fragment key={i}>{i > 0 && <wbr />}{part}</Fragment>)

export function Home({ data, isolation, fleet }: { data: HomeData; isolation: DrawnDiagram; fleet: DrawnDiagram }) {
  const install = data.install ?? []
  // The last sentence, or the end of a single one after its comma, takes the accent colour.
  const text = data.hero.text
  const words = text.split(/(?<=\.)\s+/.test(text) ? /(?<=\.)\s+/ : /(?<=,)\s+/)
  const last = words.pop()
  return (
    <>
      <section className="hero">
        <div className="orbits" aria-hidden>
          <i /> <i /> <i />
        </div>
        <p className="pill"><span className="dot" /> macOS · Linux preview · 4 forges · beta</p>
        <h1>
          {words.join(' ')} <span className="accent">{last}</span>
        </h1>
        <p className="lead">{data.hero.tagline}</p>
        <div className="cta">
          {(data.hero.actions ?? []).filter((a) => a.link).map((a) => (
            <Link key={a.link} href={a.link} className={`btn ${a.theme === 'brand' ? 'btn-primary' : ''}`}>
              {a.text}
            </Link>
          ))}
        </div>
      </section>

      <section className="section" aria-labelledby="isolation-h">
        <p className="kicker">{'// HOW JOBS ARE ISOLATED'}</p>
        <h2 id="isolation-h" className="section-h">What keeps jobs apart.</h2>
        <div className={install.length > 0 ? 'start' : undefined}>
          <Diagram {...isolation} note={data.isolationNote && <Link href={data.isolationNote.link}>{data.isolationNote.linkText} →</Link>} />
          {install.length > 0 && (
            <div>
              <div className="terminal">
                <div className="terminal-bar"><i /><i /><i /><span>up and running</span></div>
                <pre>
                  {install.map((l, i) => (
                    <span key={i} className="cmd"><b>$</b> {slashes(l)}{'\n'}</span>
                  ))}
                  <em>✓ fleet online</em>
                </pre>
              </div>
              {data.setupNote && (
                <p className="install-note">{data.setupNote.text} <Link href={data.setupNote.link}>{data.setupNote.linkText} →</Link></p>
              )}
              {data.installNote && (
                <p className="install-note">{data.installNote.text} <Link href={data.installNote.link}>{data.installNote.linkText} →</Link></p>
              )}
            </div>
          )}
        </div>
      </section>

      <section className="section" aria-labelledby="how-h">
        <p className="kicker">{'// THE CI SYSTEM'}</p>
        <h2 id="how-h" className="section-h">Parallel jobs, not a queue.</h2>
        {data.fleetNote && <p className="muted">{data.fleetNote.text} <Link href={data.fleetNote.link}>{data.fleetNote.linkText} →</Link></p>}
        <Diagram {...fleet} size="home" note={<>Host mode runs jobs on the Mac itself. Docker on a Mac needs <code>isolation: shared</code>.</>} />
      </section>

      <section className="section"><Banners /></section>

      <LaunchVideo />

      <section className="section" aria-labelledby="what-h">
        <p className="kicker">{'// WHAT YOU GET'}</p>
        <h2 id="what-h" className="sr-only">What you get</h2>
        <div className="features">
          {(data.features ?? []).map((f, i) => {
            const body = (
              <>
                {f.icon && <span className="icon" aria-hidden><i style={{ maskImage: `url(${withBase(f.icon.src)})` }} /></span>}
                <h3>{f.title}</h3>
                <p>{f.details}</p>
                {f.link && <span className="more">{f.linkText ?? 'Read more'} →</span>}
              </>
            )
            // A release snapshot renders that release's own index.md, whose cards may have no link.
            return f.link ? (
              <Link key={f.title} href={f.link} className={`feature ${accents[i % 6]}`}>{body}</Link>
            ) : (
              <div key={f.title} className={`feature ${accents[i % 6]}`}>{body}</div>
            )
          })}
        </div>
      </section>

      <section className="section agents" aria-labelledby="agents-h">
        <div>
          <p className="kicker">{'// FOR AGENTS'}</p>
          <h2 id="agents-h" className="section-h">Every page is also markdown.</h2>
          <p className="muted">
            Ask for any URL with <code>Accept: text/markdown</code>, append <code>.md</code>, or start at <a href="/llms.txt">llms.txt</a>. Agent skills ship in the repo.{' '}
            <Link href="/guide/agents">AI agents &amp; MCP →</Link>
          </p>
        </div>
        <div className="terminal small">
          <pre>
            <span><b>$</b> curl -H &apos;Accept: text/markdown&apos; \{'\n'}</span>
            <span>    https://kinhin.dev/guide/quick-start{'\n'}</span>
            <em># Quick start …</em>
          </pre>
        </div>
      </section>

      {(data.questions ?? []).length > 0 && (
        <section className="section" aria-labelledby="faq-h">
        <p className="kicker">{'// COMMON QUESTIONS'}</p>
        <h2 id="faq-h" className="section-h">Answers before you try it.</h2>
        <div className="faq">
          {data.questions.map((q) => (
            <div key={q.group}>
              <h3>{q.group}</h3>
              <ul>{q.links.map((l) => <li key={l.href}><Link href={l.href}>{l.text}</Link></li>)}</ul>
            </div>
          ))}
        </div>
        </section>
      )}
    </>
  )
}
