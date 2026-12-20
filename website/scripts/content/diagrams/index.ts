import { renderFlat } from './flat.ts'
import { renderIso } from './iso.ts'
import { describe, parseDiagram } from './parse.ts'
import { WIDTHS, type DiagramSpec } from './types.ts'

/** One diagram, drawn once per width the page can give it, plus the same facts as text. Props of src/components/Diagram.tsx. */
export interface DrawnDiagram {
  title: string
  /** A list under the drawing (the forges a fleet supports). */
  legend?: { heading: string; items: string[] }
  view: DiagramSpec['view']
  drawings: { width: number; svg: string }[]
  /** "A → B: label" for every link, and the parts of every zone. Read by screen readers and shown under "Read as text". */
  text: string[]
}

export async function drawDiagram(source: string, where: string, widths: readonly number[] = [WIDTHS.docs, WIDTHS.phone]): Promise<DrawnDiagram> {
  const spec = parseDiagram(source, where)
  if (!spec.title) throw new Error(`${where}: a diagram needs a title: add  %% kinhin: title="…"  to the fence`)
  const render = spec.view === 'iso' ? renderIso : renderFlat
  const drawings = []
  for (const width of widths) drawings.push({ width, svg: (await render(spec, width)).svg })
  return { title: spec.title, view: spec.view, drawings, text: describe(spec), ...(spec.legend && { legend: spec.legend }) }
}
