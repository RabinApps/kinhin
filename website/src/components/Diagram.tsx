import type { ReactNode } from 'react'
import { DiagramControls } from './DiagramControls'

/** What scripts/content/diagrams draws from a ```mermaid fence at build time. */
export interface DrawnDiagram {
  title: string
  /** A list under the drawing: the forges a fleet supports. */
  legend?: { heading: string; items: string[] }
  view: 'iso' | 'flat'
  drawings: { width: number; svg: string }[]
  text: string[]
}

/**
 * The site's one diagram component, used by the homepage and every docs page. The drawings are finished SVG, one per width, and
 * CSS container queries show the one that fits, so a diagram needs no JavaScript: DiagramControls only adds motion and Expand.
 */
export function Diagram({ title, view, drawings, text, legend, note, size = 'docs' }: DrawnDiagram & { note?: ReactNode; size?: 'docs' | 'home' }) {
  return (
    <figure className={`diagram diagram-${size}`} data-view={view}>
      <div className="dg-stage">
        {drawings.map((d) => (
          <div key={d.width} className="dg-drawing" data-width={d.width} role="img" aria-label={title} style={{ maxWidth: Math.round(d.width * 1.3) }} dangerouslySetInnerHTML={{ __html: d.svg }} />
        ))}
      </div>
      {legend && (
        <div className="dg-legend">
          {legend.heading && <span className="dg-legend-heading">{legend.heading}</span>}
          <ul>{legend.items.map((item) => <li key={item}>{item}</li>)}</ul>
        </div>
      )}
      <figcaption>
        <span>{title}{note && <small>{note}</small>}</span>
        <DiagramControls title={title} moving={drawings.some((d) => d.svg.includes('dg-jobs'))} />
      </figcaption>
      <details className="dg-text">
        <summary>Read as text</summary>
        <ul>{text.map((t, i) => <li key={i}>{t}</li>)}</ul>
      </details>
    </figure>
  )
}

/** An old release's fence that this site cannot draw. */
export function DiagramSource({ source }: { source: string }) {
  return (
    <figure className="diagram diagram-source">
      <pre tabIndex={0} role="region" aria-label="Diagram source">{source}</pre>
    </figure>
  )
}
