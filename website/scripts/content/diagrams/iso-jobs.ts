/**
 * The moving jobs of an isometric drawing (`jobs=<node>` on the diagram): small blocks that run along the links into that node
 * and out of it again. Each has one route, so it is the same job all the way. They reach the node one at a time, from each
 * source in turn, and leave it for each target in turn, so every target gets the same number of them.
 *
 * globals.css moves them (.dg-job). A drawing that never runs still shows them standing along the track.
 */
import { centre, f, fail, heading, type Link, meet, Pen, type Piece, type Pt, segments, strip } from './iso-draw.ts'
import { standsOn } from './iso.ts'
import { escapeXml } from './types.ts'

/** World units a second, the seconds between two jobs, and a job's width and height. */
const SPEED = 110
const EVERY = 0.9
const [WIDE, HIGH] = [15, 11]

const length = (path: Pt[]) => segments(path).reduce((n, [a, b]) => n + Math.hypot(b[0] - a[0], b[1] - a[1]), 0)
/** Along the grid from `path`'s end to the middle of the piece it reaches, where the piece hides the job. */
const inside = (path: Pt[], p: Piece): Pt[] => {
  const [a, b] = path.slice(-2)
  const [x, y] = centre(p)
  return heading(a, b)[1] === 'x' ? [...path, [x, b[1]], [x, y]] : [...path, [b[0], y], [x, y]]
}
const reversed = (path: Pt[]) => [...path].reverse()

/** The ways from each node a link collects to the link's end. */
function waysIn(l: Link, pieces: Piece[]): { id: string; path: Pt[] }[] {
  if ('node' in l.from) return [{ id: (l.from as Piece).node.id, path: reversed(inside(reversed(l.path), l.from as Piece)) }]
  return pieces.filter((p) => standsOn(p, l.from)).map((p) => {
    const stub = l.stubs.find(([a]) => meet(strip([a, a], 1), { ...p, x: p.x - 1, y: p.y - 1, w: p.w + 2, d: p.d + 2 })) ?? fail(`"${p.node.id}" has no track for its jobs`)
    const end = stub[1]
    const onLink = meet(strip([end, end], 1), strip([l.path[0], l.path[1]], 1))
    return { id: p.node.id, path: [centre(p), ...stub, ...(onLink ? l.path.slice(1) : l.path)] }
  })
}

const gcd = (a: number, b: number): number => (b ? gcd(b, a % b) : a)

export function movingJobs(pen: Pen, hubId: string, links: Link[], pieces: Piece[]): string {
  const hub = pieces.find((p) => p.node.id === hubId) ?? fail(`jobs=${hubId} is not a part of the drawing`)
  const into = links.filter((l) => l.to === hub).flatMap((l) => waysIn(l, pieces)).map((w) => ({ ...w, path: inside(w.path, hub) }))
  const out = links.filter((l) => l.from === hub && 'node' in l.to).map((l) => ({ id: (l.to as Piece).node.id, path: inside(reversed(inside(reversed(l.path), hub)), l.to as Piece) }))
  if (!into.length || !out.length) fail(`jobs=${hubId} needs links into it and out of it`)
  // One round: every source has been paired with every target, so the next round can start where this one did.
  let count = (into.length * out.length) / gcd(into.length, out.length)
  const longest = Math.max(...into.map((w) => length(w.path))) + Math.max(...out.map((w) => length(w.path)))
  while (count * EVERY * SPEED < longest) count *= 2
  const lap = count * EVERY
  const at = new Pen(pen.s)
  const block = at.box(-WIDE / 2, -WIDE / 2, 0, WIDE, WIDE, HIGH)
  const jobs = Array.from({ length: count }, (_, i) => {
    const [a, b] = [into[i % into.length], out[i % out.length]]
    // Job i reaches the hub at i * EVERY, whatever its way there. Starting a lap or more early puts it on its way already.
    const start = (i * EVERY - length(a.path) / SPEED) % lap
    const d = 'M' + [...a.path, ...b.path.slice(1)].map((p) => pen.pt(...p).map(f).join(' ')).join('L')
    return `<g class="dg-job" data-job="${escapeXml(a.id)} ${escapeXml(b.id)}" style="offset-path:path('${d}');animation-delay:${f(start - lap)}s">${block}</g>`
  })
  // --far is how far a job gets in a lap. That is past the end of its route, where it waits, hidden, for the next lap.
  return `<g class="dg-jobs dg-r-${links.find((l) => l.to === hub)!.role}" style="--lap:${f(lap)}s;--far:${f(lap * SPEED * pen.s)}px">${jobs.join('')}</g>`
}
