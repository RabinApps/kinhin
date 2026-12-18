/**
 * The isometric view of a diagram: zones are floors, nodes are solid pieces standing on them, links are tracks set into the
 * floor, and a link between two floors is a bridge. It is the drawing in design/src/site/lib.js (`iso`), as SVG.
 *
 * Places come from the fence (see types.ts). This file only turns them into boxes, runs each link along the grid, and scales
 * the pieces, never the text, until everything fits the width. A label on top of a piece, a link or another label is an error.
 * iso-draw.ts has the shapes.
 */
import { around, arrow, backToFront, type Box, BRIDGE, CELL, centre, COS, type Dir, draw, edgeOf, f, face, fail, type Floor, grow, heading, type Link, meet, PAD, Pen, type Piece, type Pt, room, segments, SIZE, SLAB, STEP, strip, TRACK } from './iso-draw.ts'
import { movingJobs } from './iso-jobs.ts'
import { WIDTHS, type DiagramSpec, type Drawing, escapeXml, type Placement, type Role, type Side } from './types.ts'

// ---------- text ----------

interface Row {
  text: string
  size: number
  cls: string
}
/** Estimated width in pixels (there is no browser to measure in), erring on the wide side. */
export function textWidth(text: string, size: number, mono = false): number {
  if (mono) return text.length * size * 0.61
  let em = 0
  for (const c of text) em += /[iljtfrI.,:;'|!()[\]/ ]/.test(c) ? 0.4 : /[mwMW@%…]/.test(c) ? 0.92 : /[A-Z0-9&_+<>=→]/.test(c) ? 0.7 : 0.6
  return em * size
}
const isMono = (cls: string) => cls !== 'dg-label' && cls !== 'dg-edge-label'
const rowWidth = (r: Row) => textWidth(r.text, r.size, isMono(r.cls)) + (r.cls === 'dg-zone-label' ? r.text.length * r.size * 0.08 : 0)
const rowHeight = (r: Row) => r.size + 4

/** Breaks a line at spaces, and inside a word only after _ . / or - */
function wrap(text: string, size: number, cls: string, max: number): Row[] {
  const rows: Row[] = []
  let row = ''
  const fits = (s: string) => rowWidth({ text: s.trimEnd(), size, cls }) <= max
  for (const part of text.split(/(?<=\s)/).flatMap((w) => (fits(w) ? [w] : w.split(/(?<=[_./-])/)))) {
    if (row && !fits(row + part)) {
      rows.push({ text: row.trimEnd(), size, cls })
      row = ''
    }
    row += part
  }
  return row.trim() ? [...rows, { text: row.trimEnd(), size, cls }] : rows
}

/** Text at a point of the drawing that moves with the scale, plus a fixed distance in pixels. */
interface Text {
  id: string
  rows: Row[]
  w: number
  h: number
  align: 'start' | 'middle' | 'end'
  /** World point, then pixels from it to the box's near corner. */
  at: [x: number, y: number, z: number]
  dx: number
  dy: number
  attrs: string
  /** A zone's label at the left or right margin of the drawing instead. */
  pin?: 'left' | 'right'
  /** Under the front corner of the floor. */
  low?: true
  /** On a phone, a label under or over a slanted floor edge: 1 if it moves down as it moves inwards, -1 if up. */
  slide?: 1 | -1
}
const textBlock = (rows: Row[]) => ({ rows, w: Math.max(...rows.map(rowWidth)), h: rows.reduce((h, r) => h + rowHeight(r), 0) })

// ---------- layout ----------

function layout(spec: DiagramSpec, phone: boolean) {
  const place = (id: string, t: Placement): Pt => {
    const [col, row] = phone ? [t.pcol ?? t.col, t.prow ?? t.row] : [t.col, t.row]
    if (col === undefined || row === undefined) fail(`"${id}" has no place: add col= and row= to its "%% kinhin:" line`)
    return [col * CELL, row * CELL]
  }
  const only = spec.zones.filter((z) => !z.parent).length === 1 && spec.nodes.every((n) => n.zone)
  const floors = new Map<string, Floor>()
  const origin = new Map<string, Pt>()
  for (const zone of spec.zones) {
    const parent = zone.parent === undefined ? undefined : floors.get(zone.parent)
    const [x, y] = only && zone.col === undefined && !zone.parent ? [0, 0] : place(zone.id, zone)
    const [ox, oy] = (zone.parent && origin.get(zone.parent)) || [0, 0]
    origin.set(zone.id, [x + ox, y + oy])
    floors.set(zone.id, { zone, parent, x: 0, y: 0, w: 0, d: 0, h: 0 })
  }
  const pieces = new Map<string, Piece>()
  for (const node of spec.nodes) {
    if (node.under) continue
    const [x, y] = place(node.id, node)
    const [ox, oy] = (node.zone && origin.get(node.zone)) || [0, 0]
    const [w, h] = SIZE[node.shape]
    pieces.set(node.id, { node, zone: node.zone ? floors.get(node.zone) : undefined, x: ox + x - w / 2, y: oy + y - w / 2, w, d: w, h: node.open ? 0 : h, doors: new Map() })
  }
  // A gate's wall stands across the links that reach it; with links from both directions it is open on all four sides.
  for (const p of pieces.values()) {
    if (p.node.shape !== 'gate') continue
    const c = centre(p)
    const ends = spec.edges.flatMap((e) => (e.from === p.node.id ? [e.to] : e.to === p.node.id ? [e.from] : [])).flatMap((id) => pieces.get(id) ?? [])
    const alongX = ends.map((o) => Math.abs(centre(o)[0] - c[0]) > Math.abs(centre(o)[1] - c[1]))
    if (alongX.every((v) => v) && ends.length) [p.x, p.w] = [c[0] - 7, 14]
    else if (!alongX.includes(true)) [p.y, p.d] = [c[1] - 7, 14]
  }
  const solid = [...pieces.values()]
  for (const [i, a] of solid.entries()) for (const b of solid.slice(i + 1)) if (meet(a, b)) fail(`"${a.node.id}" and "${b.node.id}" stand in the same place`)
  for (const node of spec.nodes) {
    if (!node.under) continue
    const on = node.under.map((id) => pieces.get(id) ?? fail(`"${node.id}" cannot lie under "${id}"`))
    pieces.set(node.id, { node, zone: on[0].zone, ...grow(around(on), 10), doors: new Map() })
  }
  const links = route(spec, pieces, floors)
  // A floor is as large as what stands and runs on it.
  const within = (inner: Floor | undefined, zone: Floor): boolean => !!inner && (inner === zone || within(inner.parent, zone))
  for (const floor of [...floors.values()].reverse()) {
    const parts: Box[] = [...pieces.values()].filter((p) => within(p.zone, floor))
    for (const l of links) {
      const ends = [l.from, l.to].map((b) => ('node' in b ? (b as Piece).zone : (b as Floor)))
      if (ends.every((z) => within(z, floor))) parts.push(...segments(l.path).map((s) => strip(s, TRACK)))
      if (within(ends[0], floor)) parts.push(...l.stubs.flatMap(segments).map((s) => strip(s, TRACK)))
    }
    for (const inner of floors.values()) if (inner.parent === floor) parts.push(inner)
    if (!parts.length) fail(`"${floor.zone.id}" is empty`)
    Object.assign(floor, grow(around(parts), PAD), { h: 0 })
  }
  const top = [...floors.values()].filter((z) => !z.parent)
  for (const [i, a] of top.entries()) for (const b of top.slice(i + 1)) if (meet(a, b)) fail(`the floors "${a.zone.id}" and "${b.zone.id}" overlap: move one with col= or row=`)
  // On a phone a floor is only as wide as what stands on it, which leaves more of the width for the pieces.
  if (phone)
    for (const b of [...floors.values(), ...pieces.values()]) {
      const tile = 'node' in b
      if (tile && !b.node.under) continue
      const on: Box[] = [...solid.filter((p) => meet(p, b)), ...links.flatMap((l) => [...l.stubs, l.path]).flatMap(segments).map((s) => strip(s, TRACK)).filter((t) => meet(t, b))]
      const room = 2 * (tile ? 10 : PAD)
      b.cut = [Math.max(b.x - b.y - b.d, Math.min(...on.map((q) => q.x - q.y - q.d)) - room), Math.min(b.x + b.w - b.y, Math.max(...on.map((q) => q.x + q.w - q.y)) + room)]
    }
  return { pieces: [...pieces.values()], floors: [...floors.values()], links }
}

// ---------- links ----------

/** Whether a piece stands on a floor, or on a floor inside it. */
export const standsOn = (p: Piece, floor: Box): boolean => {
  for (let z = p.zone; z; z = z.parent) if (z === floor) return true
  return false
}

/** Runs every link along the grid: straight, with one bend, or through a trunk it shares with its neighbours. */
function route(spec: DiagramSpec, pieces: Map<string, Piece>, floors: Map<string, Floor>): Link[] {
  const boxOf = (id: string): Box => {
    const p = pieces.get(id)
    if (p) return p
    const zone = floors.get(id) ?? fail(`a link names unknown part "${id}"`)
    const inside = [...pieces.values()].filter((q) => standsOn(q, zone))
    return inside.length ? Object.assign(zone, around(inside)) : fail(`"${id}" is empty`)
  }
  const obstacles = [...pieces.values()].filter((p) => !p.node.under)
  const links: Link[] = []
  for (const edge of spec.edges) {
    const [a, b] = [boxOf(edge.from), boxOf(edge.to)]
    const [[ax, ay], [bx, by]] = [centre(a), centre(b)]
    const inA = (p: Piece) => p === a || standsOn(p, a)
    const inB = (p: Piece) => p === b || standsOn(p, b)
    const clear = (path: Pt[]) =>
      segments(path).every((s) => obstacles.every((p) => inA(p) || inB(p) || !meet(strip(s, TRACK + 2), p))) &&
      links.every((l) => l.edge.from === edge.from || l.edge.to === edge.to || !segments(path).flatMap((s) => outside(s, a).flatMap((t) => outside(t, b))).some((s) => segments(l.path).some((t) => heading(...s)[1] === heading(...t)[1] && meet(strip(s, TRACK), strip(t, TRACK)))))
    /** Coordinate both boxes have room for, so the link can be straight. */
    const shared = (i: 0 | 1): number | undefined => {
      const span = (q: Box): Pt => (i ? [q.y, q.y + q.d] : [q.x, q.x + q.w])
      const fits = (v: number, q: Box) => v > span(q)[0] + 9 && v < span(q)[1] - 9
      const [ca, cb] = [centre(a)[i], centre(b)[i]]
      return fits(cb, a) ? cb : fits(ca, b) ? ca : undefined
    }
    const [sy, sx] = [shared(1), shared(0)]
    /** Whether a neighbour (a link that shares one end) has its other end in line with this one's: those share a trunk. */
    const inLine = (i: 0 | 1) =>
      spec.edges.some((e) => (e.from === edge.from && e.to !== edge.to && Math.abs(centre(boxOf(e.to))[i] - [bx, by][i]) < 1) || (e.to === edge.to && e.from !== edge.from && Math.abs(centre(boxOf(e.from))[i] - [ax, ay][i]) < 1))
    const middle = (i: 0 | 1) => {
      const [p, q] = [a, b].map((v): Pt => (i ? [v.y, v.y + v.d] : [v.x, v.x + v.w])).sort((m, n) => m[0] - n[0])
      return (p[1] + q[0]) / 2
    }
    const trunkX: Pt[] = [[ax, ay], [middle(0), ay], [middle(0), by], [bx, by]]
    const trunkY: Pt[] = [[ax, ay], [ax, middle(1)], [bx, middle(1)], [bx, by]]
    const gap = (i: 0 | 1) => (i ? Math.max(a.y, b.y) - Math.min(a.y + a.d, b.y + b.d) : Math.max(a.x, b.x) - Math.min(a.x + a.w, b.x + b.w)) > 2 * TRACK
    const ways: (Pt[] | false | undefined)[] = [
      sy !== undefined && [[ax, sy], [bx, sy]],
      sx !== undefined && [[sx, ay], [sx, by]],
      gap(0) && inLine(0) && trunkX,
      gap(1) && inLine(1) && trunkY,
      [[ax, ay], [bx, ay], [bx, by]],
      [[ax, ay], [ax, by], [bx, by]],
      gap(0) && trunkX,
      gap(1) && trunkY,
    ]
    const path = ways.find((w): w is Pt[] => !!w && clear(w)) ?? fail(`no clear way for the link from "${edge.from}" to "${edge.to}": move a part`)
    links.push({ edge, from: a, to: b, path, stubs: [], role: 'node' in a ? (a as Piece).node.role : (a as Floor).zone.role })
  }
  for (const l of links) {
    const n = l.path.length
    if (!('node' in l.from)) gather(l, obstacles.filter((p) => standsOn(p, l.from)))
    else l.path[0] = cut(l.from as Piece, l.path[0], l.path[1])
    l.path[n - 1] = 'node' in l.to ? cut(l.to as Piece, l.path[n - 1], l.path[n - 2]) : edgeOf(l.to, l.path[n - 1], heading(l.path[n - 1], l.path[n - 2]))
  }
  return links
}

/** Where a link starts or ends: at the piece's edge, or through a doorway just short of the job in a room. */
function cut(p: Piece, at: Pt, next: Pt): Pt {
  const d = heading(at, next)
  if (p.node.shape !== 'room' || p.node.open) return edgeOf(p, at, d)
  p.doors.set(d, d[1] === 'x' ? at[1] - p.y : at[0] - p.x)
  return [at[0] + STEP[d][0] * 34, at[1] + STEP[d][1] * 34]
}

/** A link out of a zone collects all its nodes, those of the zones inside it too: along its own line if that runs between them, else along a line in front of them. */
function gather(l: Link, nodes: Piece[]): void {
  const d = heading(l.path[0], l.path[1])
  const i = d[1] === 'x' ? 0 : 1
  const sign = STEP[d][i]
  const line = l.path[0][1 - i]
  const at = (along: number, across: number): Pt => (i ? [across, along] : [along, across])
  const mid = (p: Piece) => centre(p)[i]
  const side = nodes.map((p): Pt[] => [at(mid(p), centre(p)[1 - i]), at(mid(p), line)])
  const free = side.every((s, k) => nodes.every((p, m) => m === k || !meet(strip(s as [Pt, Pt], TRACK), p))) && nodes.every((p) => Math.abs(centre(p)[1 - i] - line) > (i ? p.w : p.d) / 2)
  if (free) {
    l.stubs = side
    l.path[0] = at(sign > 0 ? Math.min(...nodes.map(mid)) : Math.max(...nodes.map(mid)), line)
    return
  }
  const front = sign > 0 ? Math.max(...nodes.map((p) => (i ? p.y + p.d : p.x + p.w))) + 26 : Math.min(...nodes.map((p) => (i ? p.y : p.x))) - 26
  const across = nodes.map((p) => centre(p)[1 - i])
  l.stubs = [...nodes.map((p, k): Pt[] => [edgeOf(p, centre(p), d), at(front, across[k])]), [at(front, Math.min(...across)), at(front, Math.max(...across))]]
  l.path[0] = at(front, line)
}

/** What is left of a straight track after taking away the part that lies in `box`. */
function outside([a, b]: [Pt, Pt], box: Box): [Pt, Pt][] {
  const d = heading(a, b)
  const i = d[1] === 'x' ? 0 : 1
  const [lo, hi] = i ? [box.y, box.y + box.d] : [box.x, box.x + box.w]
  const [olo, ohi] = i ? [box.x, box.x + box.w] : [box.y, box.y + box.d]
  if (a[1 - i] < olo - 0.01 || a[1 - i] > ohi + 0.01) return [[a, b]]
  const sign = STEP[d][i]
  const [near, off] = sign > 0 ? [lo, hi] : [hi, lo]
  const at = (v: number): Pt => (i ? [a[0], v] : [v, a[1]])
  const out: [Pt, Pt][] = []
  if ((near - a[i]) * sign > 0.01) out.push([a, at(sign > 0 ? Math.min(near, b[i]) : Math.max(near, b[i]))])
  if ((b[i] - off) * sign > 0.01) out.push([at(sign > 0 ? Math.max(off, a[i]) : Math.min(off, a[i])), b])
  return out
}

/** The bridges of a link: its path where no floor is under it. The first of two that meet at a bend takes the corner. */
function bridges(l: Link, floors: Box[]): Box[] {
  return segments(l.path).flatMap((s, n, all) =>
    floors.reduce((left, z) => left.flatMap((t) => outside(t, z)), [s] as [Pt, Pt][]).map(([a, b]): Box => {
      const [ux, uy] = STEP[heading(a, b)]
      const end: Pt = n < all.length - 1 && b === s[1] ? [b[0] + ux * BRIDGE, b[1] + uy * BRIDGE] : b
      const start: Pt = n && a === s[0] ? [a[0] + ux * BRIDGE, a[1] + uy * BRIDGE] : a
      const r = strip([start, end], 0)
      return ux ? { ...r, y: r.y - BRIDGE, d: 2 * BRIDGE } : { ...r, x: r.x - BRIDGE, w: 2 * BRIDGE }
    }),
  )
}

// ---------- labels ----------

function labels(spec: DiagramSpec, pieces: Piece[], floors: Floor[], phone: boolean, width: number): Text[] {
  const max = phone ? 150 : 200
  const name = width > 800 ? 15 : 14
  const diagonal = (t: Text, side: Side): Text => (phone && side.includes('-') ? { ...t, slide: side.startsWith('b') ? 1 : -1 } : t)
  const put = (id: string, side: Side, rows: Row[], role: Role, b: Box, floor: Box): Text => {
    const t = { id, ...textBlock(rows), attrs: `class="dg-r-${role}" data-node="${escapeXml(id)}"` }
    const [cx, cy] = centre(b)
    const [X, Y] = [floor.x + floor.w, floor.y + floor.d]
    const low = -SLAB
    switch (side) {
      case 'top':
        return { ...t, align: 'middle', at: [b.x, b.y, b.h], dx: 0, dy: -t.h - 7 }
      case 'bottom':
        return { ...t, align: 'middle', at: [X, Y, low], dx: 0, dy: 7, low: true }
      case 'left':
        return { ...t, align: 'end', at: [b.x, cy, b.h], dx: -9, dy: -t.h + 2 }
      case 'right':
        return { ...t, align: 'start', at: [cx, b.y, b.h], dx: 9, dy: -t.h + 2 }
      case 'top-left':
        return { ...t, align: 'end', at: [floor.x, cy, 0], dx: -9, dy: -t.h - 1 }
      case 'top-right':
        return { ...t, align: 'start', at: [cx, floor.y, 0], dx: 9, dy: -t.h - 1 }
      case 'bottom-left':
        return { ...t, align: 'end', at: [cx, Y, low], dx: -7, dy: 3 }
      case 'bottom-right':
        return { ...t, align: 'start', at: [X, cy, low], dx: 7, dy: 3 }
    }
  }
  const sideOf = (t: Placement) => (phone ? (t.pside ?? t.side) : t.side)
  const root = (z?: Floor): Floor | undefined => (z?.parent ? root(z.parent) : z)
  return [
    ...floors.map((z): Text => {
      const side = sideOf(z.zone) ?? 'top-right'
      // Beside the upper corner of the floor, not halfway along its edge.
      const near = { ...z, x: side === 'top-right' ? z.x - z.w * 0.38 : z.x, y: side === 'top-left' ? z.y - z.d * 0.38 : z.y }
      const t = put(z.zone.id, side, wrap(z.zone.label.toUpperCase(), 12, 'dg-zone-label', max * 1.4), z.zone.role, near, z)
      if (side === 'left' || side === 'right') return { ...t, pin: side, align: side === 'left' ? 'start' : 'end', at: [z.x, z.y, 0], dx: 0, dy: -t.h / 2 }
      return { ...t, dy: side.startsWith('top-') ? t.dy - 12 : t.dy }
    }),
    ...pieces.map((p) => {
      const rows = p.node.lines.flatMap((l, i) => wrap(l, i ? 12 : p.node.shape === 'tower' ? name + 2 : name, i ? 'dg-sub' : 'dg-label', max))
      const side = sideOf(p.node) ?? 'top'
      return diagonal(put(p.node.id, side, rows, p.node.role, p, root(p.zone) ?? p), side)
    }),
  ]
}

interface Rect {
  x: number
  y: number
  w: number
  h: number
}
const rectOf = (pen: Pen, t: Text, width: number): Rect => {
  const [px, y] = pen.pt(...t.at)
  if (t.pin) return { x: t.pin === 'left' ? 2 : width - 2 - t.w, y: y + t.dy, w: t.w, h: t.h }
  const x = px + t.dx - (t.align === 'end' ? t.w : t.align === 'middle' ? t.w / 2 : 0)
  if (t.slide) {
    const inside = Math.max(2, Math.min(x, width - 2 - t.w))
    return { x: inside, y: y + t.dy + (Math.abs(inside - x) / 2 / COS) * t.slide, w: t.w, h: t.h }
  }
  return { x, y: y + t.dy, w: t.w, h: t.h }
}
/** Whether a convex shape comes within `pad` of a rectangle (separating axes). */
function touches(pts: Pt[], r: Rect, pad: number): boolean {
  const corners: Pt[] = [[r.x - pad, r.y - pad], [r.x + r.w + pad, r.y - pad], [r.x - pad, r.y + r.h + pad], [r.x + r.w + pad, r.y + r.h + pad]]
  const axes: Pt[] = [[1, 0], [0, 1], ...pts.map((p, i): Pt => [pts[(i + 1) % pts.length][1] - p[1], p[0] - pts[(i + 1) % pts.length][0]])]
  return axes.every(([nx, ny]) => {
    if (!nx && !ny) return true
    const [a, b] = [pts, corners].map((list) => list.map(([x, y]) => x * nx + y * ny))
    return Math.max(...a) > Math.min(...b) && Math.max(...b) > Math.min(...a)
  })
}
const square = (r: Rect): Pt[] => [[r.x, r.y], [r.x + r.w, r.y], [r.x + r.w, r.y + r.h], [r.x, r.y + r.h]]

/** Draws a spec as an isometric picture exactly `width` CSS pixels wide. Throws if it would not be clean. */
export function renderIso(spec: DiagramSpec, width: number): Drawing {
  if (!spec.nodes.length) fail('nothing to draw')
  const phone = width === WIDTHS.phone
  const { pieces, floors, links } = layout(spec, phone)
  const top = floors.filter((z) => !z.parent)
  const spans = links.flatMap((l) => bridges(l, top))
  const texts = labels(spec, pieces, floors, phone, width)
  const boxes: Box[] = [...pieces, ...floors, ...spans]

  // The largest scale at which the parts and their labels fit: parts grow with it, text does not.
  const extent = (pen: Pen, more: Rect[] = []) => {
    const rects = [...texts.filter((t) => !t.pin && !t.slide).map((t) => rectOf(pen, t, width)), ...more]
    const pts = [...boxes.flatMap((b) => pen.hull(b)), ...floors.map((z) => pen.pt(z.x + z.w, z.y + z.d, -SLAB)), ...rects.flatMap(square)]
    const [xs, ys] = [pts.map((p) => p[0]), pts.map((p) => p[1])]
    return { x0: Math.min(...xs), x1: Math.max(...xs), y0: Math.min(...ys), y1: Math.max(...ys) }
  }
  let [lo, hi] = [0.05, width > 800 ? 1.14 : 1]
  for (let i = 0; i < 24; i++) {
    const mid = i ? (lo + hi) / 2 : hi
    const e = extent(new Pen(mid))
    if (e.x1 - e.x0 <= width - 4) lo = mid
    else hi = mid
    if (lo === hi) break
  }
  const pen = new Pen(lo)
  const e = extent(pen)
  if (e.x1 - e.x0 > width) fail(`the labels alone are wider than ${width}px`)
  pen.ox = (width - e.x0 - e.x1) / 2

  // Nothing may lie on a label.
  const taken: { id: string; t?: Text; r: Rect }[] = texts.map((t) => ({ id: t.id, t, r: rectOf(pen, t, width) }))
  const solids = pieces.filter((p) => !p.node.under).map((p) => ({ id: p.node.id, pts: pen.hull(p) }))
  // On a phone labels stack above and below the floor: each moves away from it until it is clear of the parts and the labels before it.
  if (phone) {
    const turn = (t?: Text) => (t?.pin ? 2 : t?.low ? 1 : 0)
    const done: Rect[] = []
    for (const { t, r } of [...taken].sort((m, n) => turn(m.t) - turn(n.t))) {
      const step = t?.pin ? -2 : t?.low ? 2 : (t?.slide ?? 0) * 2
      for (let n = 0; n < 150 && step && (done.some((o) => touches(square(o), r, 5)) || solids.some((o) => touches(o.pts, r, 2))); n++) r.y += step
      done.push(r)
    }
  }
  const bands = links.map((l) => [...segments(l.path), ...l.stubs.flatMap(segments)].map((s) => pen.flat(strip(s, TRACK))))
  const clash = (r: Rect, not?: string): string | undefined =>
    taken.find((t) => t.id !== not && touches(square(t.r), r, 2))?.id ?? solids.find((s) => touches(s.pts, r, 1))?.id ?? links.filter((_, i) => bands[i].some((b) => touches(b, r, 1))).map((l) => `${l.edge.from} → ${l.edge.to}`)[0]
  for (const t of taken) {
    const hit = clash(t.r, t.id)
    if (hit) fail(`at ${width}px the label of "${t.id}" lies on "${hit}": move it with ${phone ? 'pside=, pcol= or prow=' : 'side=, col= or row='}`)
  }

  // A link's label goes beside the link, in the first free spot. Neighbours with the same label show it once.
  const edges = [...floors, ...pieces.filter((p) => p.node.under)].flatMap((b) => pen.flat(b).map((p, i, all) => [p, all[(i + 1) % all.length]]))
  const notes: { l: Link; rows: Row[]; r: Rect }[] = []
  for (const [i, l] of links.entries()) {
    const { label, from, to } = l.edge
    const mates = links.filter((o) => label && o.edge.label === label && (o.edge.from === from || o.edge.to === to))
    if (!label || links.indexOf(mates[0]) < i) continue
    const spots: { rows: Row[]; r: Rect; cost: number }[] = []
    for (const [v, max] of [170, 110, 76].entries()) {
      const b = textBlock(wrap(label, 12, 'dg-edge-label', max))
      for (const [p, q] of mates.flatMap((m) => segments(m.path))) {
        const [a, c] = [pen.pt(...p), pen.pt(...q)]
        const len = Math.hypot(c[0] - a[0], c[1] - a[1])
        const [nx, ny] = [(a[1] - c[1]) / len, (c[0] - a[0]) / len]
        for (const t of [0.5, 0.35, 0.65, 0.2, 0.8])
          for (const [side, far] of [0, 12, 26, 44].flatMap((far) => [[1, far], [-1, far]])) {
            const off = side * ((Math.abs(nx) * b.w + Math.abs(ny) * b.h) / 2 + TRACK * pen.s + 4 + far)
            const at: Pt = [p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t]
            const others = links.filter((o) => !mates.includes(o) && segments(o.path).some((s) => meet(strip(s, TRACK), { x: at[0] - 1, y: at[1] - 1, w: 2, d: 2, h: 0 })))
            const r = { x: a[0] + (c[0] - a[0]) * t + nx * off - b.w / 2, y: a[1] + (c[1] - a[1]) * t + ny * off - b.h / 2, w: b.w, h: b.h }
            const crossed = edges.filter((edge) => touches(edge, r, 1)).length
            spots.push({ rows: b.rows, r, cost: v * 6 + Math.abs(t - 0.5) * 10 - Math.min(len, 90) / 6 + (others.length + crossed) * 9 + far / 2 })
          }
      }
    }
    const spot = spots.sort((a, b) => a.cost - b.cost).find(({ r }) => r.x >= 2 && r.x + r.w <= width - 2 && !clash(r)) ?? fail(`at ${width}px there is no room for the label "${label}"`)
    notes.push({ l, ...spot })
    taken.push({ id: label, r: spot.r })
  }
  const all = extent(pen, [...taken.map((t) => t.r), ...notes.map((n) => n.r)])
  const height = Math.ceil(all.y1 - all.y0 + 4)
  pen.oy = 2 - all.y0

  const group = (role: Role, id: string, inner: string) => `<g class="dg-r-${role}" data-node="${escapeXml(id)}">${inner}</g>`
  const write = (rows: Row[], r: Rect, align: Text['align']) => {
    let y = r.y
    const x = align === 'end' ? r.x + r.w : align === 'middle' ? r.x + r.w / 2 : r.x
    return rows.map((row) => `<text class="${row.cls}" x="${f(x)}" y="${f((y += rowHeight(row)) - 4)}" font-size="${row.size}" text-anchor="${align}">${escapeXml(row.text)}</text>`).join('')
  }
  let svg = backToFront<Box | Floor>([...top, ...spans])
    .map((b) => ('zone' in b ? group(b.zone.role, b.zone.id, b.zone.open ? face('dg-open', pen.flat(b)) : pen.slab(b, SLAB)) : pen.slab(b, 8)))
    .join('')
  for (const z of floors) if (z.parent) svg += group(z.zone.role, z.zone.id, face(z.zone.open ? 'dg-open' : 'dg-floor', pen.flat(z)))
  for (const p of pieces) if (p.node.shape === 'room' && !p.node.open) svg += face('dg-room', pen.flat(p))
  svg += face('dg-track', ...links.filter((l) => !l.edge.dashed).flatMap((l) => [...l.stubs, l.path].flatMap(segments)).map((s) => pen.flat(strip(s, TRACK))))
  // Dashes along each link, once where links share a track.
  const drawn: Box[] = []
  for (const l of links) {
    const runs = [...l.stubs, l.path].flatMap((path) => segments(path).flatMap((s) => drawn.reduce((left, b) => left.flatMap((t) => outside(t, b)), [s] as [Pt, Pt][])))
    drawn.push(...[...l.stubs, l.path].flatMap(segments).map((s) => strip(s, 0.5)))
    let d = ''
    let last: Pt | undefined
    for (const [a, b] of runs) {
      d += (last && last[0] === a[0] && last[1] === a[1] ? '' : `M${pen.pt(...a).map(f).join(' ')}`) + `L${pen.pt(...b).map(f).join(' ')}`
      last = b
    }
    const heads = arrow(pen, l.to, l.path) + (l.edge.both ? arrow(pen, l.from, [...l.path].reverse()) : '')
    svg += `<g class="dg-r-${l.role}" data-from="${escapeXml(l.edge.from)}" data-to="${escapeXml(l.edge.to)}">${d && `<path class="dg-flow" d="${d}"/>`}${heads}</g>`
  }
  // Before the pieces, which hide a job as it leaves one and goes into another.
  if (spec.jobs) svg += movingJobs(pen, spec.jobs, links, pieces)
  const under = pieces.filter((p) => p.node.open)
  for (const p of [...under, ...backToFront(pieces.filter((q) => !q.node.open))]) svg += group(p.node.role, p.node.id, draw(pen, p))
  for (const { t, r } of taken) if (t) svg += `<g ${t.attrs}>${write(t.rows, { ...r, y: r.y + pen.oy }, t.align)}</g>`
  for (const { l, rows, r } of notes) svg += `<g data-from="${escapeXml(l.edge.from)}" data-to="${escapeXml(l.edge.to)}">${write(rows, { ...r, y: r.y + pen.oy }, 'middle')}</g>`
  return { svg: `<svg class="dg-iso" viewBox="0 0 ${width} ${height}" xmlns="http://www.w3.org/2000/svg">${svg}</svg>`, width, height }
}
