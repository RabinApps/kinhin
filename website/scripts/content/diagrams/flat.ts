import mermaid from 'mermaid'
import { escapeXml, MIN_TEXT, type DiagramNode, type DiagramSpec, type DiagramZone, type Drawing, type Icon, type Role } from './types.ts'

/**
 * The flat view: mermaid decides where things go, this file decides how they look.
 *
 * Mermaid never sees the fence's words. It gets the same graph with made-up ids and filler labels that make each box exactly as big
 * as our card, and only coordinates are read back from its SVG. So nothing it writes (colours, ids, styles, label markup) can reach
 * the page, and every size is ours. What comes back is matched to the spec one to one; anything missing, extra or in a form this file
 * does not know is an error, never a silently thinner diagram.
 */
export async function renderFlat(spec: DiagramSpec, width: number): Promise<Drawing> {
  const name = `diagram "${spec.title || spec.source.slice(0, 60)}"`
  if (!spec.nodes.length) throw new Error(`${name}: nothing to draw`)
  const { best, narrowest } = await choose(spec, width, name)
  if (!best)
    throw new Error(`${name}: does not fit ${width}px at a readable text size (the narrowest layout needs ${Math.ceil(narrowest)}px). Shorten or split its labels.`)
  return { svg: draw(spec, best, width), width, height: Math.ceil(best.height) }
}

/** The cheapest layout that fits. On a phone that is always the single column, if the words allow it. */
async function choose(spec: DiagramSpec, width: number, name: string): Promise<{ best?: Placed; narrowest: number }> {
  if (width < 420) {
    const best = column(spec, width)
    if (best) return { best, narrowest: width }
  }
  let best: Placed | undefined
  let narrowest = Infinity
  for (const placed of snakes(spec, width)) if (!best || placed.cost < best.cost) best = placed
  for (const plan of plans(spec)) {
    const placed = await layOut(spec, plan, name)
    narrowest = Math.min(narrowest, placed.width)
    if (placed.width <= width && (!best || placed.cost < best.cost)) best = placed
  }
  return { best, narrowest }
}

// ---- Text ----

const NAME = 14
const SUB = MIN_TEXT
const NAME_LINE = 18
const SUB_LINE = 16
const ZONE = 13

/** Advance widths of ASCII 32-126 in Geist 600, per 1000 units: the widest weight a label may use. */
// prettier-ignore
const ADVANCE = [236,243,376,553,657,818,678,195,307,307,425,567,225,418,225,509,684,428,642,638,643,657,616,538,645,619,307,307,549,549,549,581,944,710,696,724,709,616,600,726,719,291,618,673,587,903,748,764,665,758,689,668,584,699,710,992,661,613,578,376,486,376,450,560,269,580,622,581,622,591,430,621,602,269,308,629,298,893,602,604,622,622,410,554,428,597,585,840,629,570,568,402,285,402,523]
export const textWidth = (s: string, size: number): number =>
  ([...s].reduce((sum, c) => sum + (ADVANCE[c.codePointAt(0)! - 32] ?? 1000), 0) * size) / 1000

/**
 * Breaks at spaces, and inside a word that is too long on its own (a path, an identifier) after `/`, `_` or `-`. Never anywhere else:
 * a part that is still too long makes its line longer. Lines come out about equally long, so no word is left alone on the last one.
 */
export function wrap(text: string, size: number, max: number): string[] {
  const pieces = text.split(/\s+/).filter(Boolean).flatMap((word) => {
    const parts = textWidth(word, size) <= max ? [word] : word.match(/[^/_-]*[/_-]+|[^/_-]+/g)!
    return parts.map((part, i) => ({ part, space: i === 0 }))
  })
  const fill = (limit: number) => {
    const lines: string[] = []
    for (const { part, space } of pieces) {
      const longer = lines.length ? lines.at(-1)! + (space ? ' ' : '') + part : ''
      if (longer && textWidth(longer, size) <= limit) lines[lines.length - 1] = longer
      else lines.push(part)
    }
    return lines
  }
  let best = fill(max)
  for (let limit = max - 4; limit > max / 2; limit -= 4) {
    const lines = fill(limit)
    if (lines.length > best.length) break
    best = lines
  }
  return best
}

// ---- Cards ----

const PAD = 12
const TILE = 28
/** Between the tile and the text. */
const GUTTER = 10
/** The darker edge under a card, the flat cousin of an isometric block's side. */
const LIP = 3

interface Card {
  name: string[]
  sub: string[]
  w: number
  h: number
}
function card(x: DiagramNode, text: number): Card {
  const name = wrap(x.lines[0], NAME, text)
  const sub = x.lines.slice(1).flatMap((l) => wrap(l, SUB, text))
  const widest = Math.max(...name.map((l) => textWidth(l, NAME)), ...sub.map((l) => textWidth(l, SUB)))
  // A question has round ends, which need a little more room on the right.
  const w = Math.ceil(PAD + TILE + GUTTER + widest + PAD + (x.decision ? 6 : 0))
  return { name, sub, w, h: Math.max(TILE, name.length * NAME_LINE + sub.length * SUB_LINE) + 2 * PAD + LIP }
}
/** What is wrong with how a card's words are broken, as if it were extra height. */
const raggedness = (x: DiagramNode, c: Card): number =>
  (c.name.length - 1) * 14 + Math.max(0, c.name.length - 2) * 40 + Math.max(0, c.sub.length - 2) * 14 + (c.name.join(' ') === x.lines[0].replace(/\s+/g, ' ') ? 0 : 60)

const PILL = { line: 15, x: 9, y: 4 }
const pillSize = (lines: string[]) => ({ w: Math.max(...lines.map((l) => textWidth(l, SUB))) + 2 * PILL.x, h: lines.length * PILL.line + 2 * PILL.y })

// ---- Layout ----

/** The clear row above a zone's cards, for its title. Mermaid keeps it free for nine lines of filler. */
const TITLE_ROW = 34
/** What each further line of a title adds. */
const TITLE_LINE = 16

interface Plan {
  dir: 'LR' | 'TB'
  /** Widest a line of a card's text may be. */
  text: number
  /** Widest a line of a link's label may be. */
  tag: number
  /** Gap between neighbours, and between steps. */
  gap: number
  step: number
  /** Every card as wide as the widest one. */
  even: boolean
  /** Most parts side by side in one step, where the flow runs down. The rest go underneath. 0 is one column, whatever the steps. */
  across: number
}

/** The ways to lay a diagram out. All are tried; the cheapest that fits wins (see `cost`). */
function* plans(spec: DiagramSpec): Generator<Plan> {
  for (const [dir, across] of [['LR', Infinity], ['TB', Infinity], ['TB', 3], ['TB', 2], ['TB', 1], ['TB', 0]] as const)
    for (const text of [190, 165, 145, 125, 105, 90, 76])
      for (const even of [true, false])
        for (const [gap, step] of [[28, 28], [16, 24]]) yield { dir, text, tag: Math.min(text, 130), gap, step, even, across }
}

/** Pairs of neighbours to put one under the other, so that no step of any zone holds more than `across` parts (0: one part after another). */
function stack(spec: DiagramSpec, across: number): [string, string][] {
  if (across === Infinity) return []
  const parent = new Map<string, string | undefined>([...spec.nodes.map((x) => [x.id, x.zone] as const), ...spec.zones.map((z) => [z.id, z.parent] as const)])
  const pairs: [string, string][] = []
  for (const zone of [undefined, ...spec.zones.map((z) => z.id)]) {
    // Nodes before zones: a link has less to go around when the small parts come first.
    const parts = [...parent.keys()].filter((id) => parent.get(id) === zone)
    /** The part of this zone that holds `id`. */
    const part = (id: string | undefined): string | undefined => {
      while (id !== undefined && parent.get(id) !== zone) id = parent.get(id)
      return id
    }
    const next = new Map<string, string[]>(parts.map((p) => [p, []]))
    for (const e of spec.edges) {
      const [from, to] = [part(e.from), part(e.to)]
      if (from !== undefined && to !== undefined && from !== to) next.get(from)!.push(to)
    }
    // Longest path from a start, ignoring links that go back.
    const step = new Map(parts.map((p) => [p, 0]))
    const visit = (p: string, depth: number, trail: string[]) => {
      if (depth < step.get(p)!) return
      step.set(p, depth)
      for (const q of next.get(p)!) if (!trail.includes(q) && q !== p) visit(q, depth + 1, [...trail, p])
    }
    const starts = parts.filter((p) => !parts.some((q) => next.get(q)!.includes(p)))
    for (const p of starts.length ? starts : parts.slice(0, 1)) visit(p, 0, [])
    const steps = new Map<number, string[]>()
    for (const p of parts) steps.set(step.get(p)!, [...(steps.get(step.get(p)!) ?? []), p])
    if (across) for (const same of steps.values()) for (let i = across; i < same.length; i++) pairs.push([same[i - across], same[i]])
    else [...steps].sort((a, b) => a[0] - b[0]).flatMap(([, same]) => same).forEach((p, i, all) => i && pairs.push([all[i - 1], p]))
  }
  // Mermaid drops a hidden link between parts that are linked already.
  return pairs.filter(([a, b]) => !spec.edges.some((e) => (e.from === a && e.to === b) || (e.from === b && e.to === a)))
}

interface Box {
  x: number
  y: number
  w: number
  h: number
}
interface Point {
  x: number
  y: number
}
interface Link {
  /** Corners of the line, from tip to tip. */
  points: Point[]
  tag?: Box & { lines: string[] }
}
interface Placed {
  width: number
  height: number
  cards: (Box & Card)[]
  zones: (Box & { title: string[]; tx: number })[]
  links: Link[]
  /** Roughly its height in px, plus a price for what makes a drawing harder to read. */
  cost: number
}

/**
 * Four or more steps in one plain row: laid out here, left to right and back again, because a single column wastes the width and a
 * single row does not fit.
 */
function* snakes(spec: DiagramSpec, width: number): Generator<Placed> {
  const n = spec.nodes.length
  const next = new Map(spec.edges.map((e) => [e.from, e.to]))
  const start = spec.nodes.find((x) => !spec.edges.some((e) => e.to === x.id))
  const plain = !spec.zones.length && spec.edges.length === n - 1 && next.size === n - 1 && spec.edges.every((e) => !e.label && !e.both)
  if (n < 4 || !plain || !start) return
  const order = [start.id]
  while (next.has(order.at(-1)!) && order.length <= n) order.push(next.get(order.at(-1)!)!)
  if (order.length !== n) return
  const gap = 36
  for (const columns of [2, 3, 4]) {
    const w = Math.min(250, Math.floor((width - 2 - (columns - 1) * gap) / columns))
    const text = w - (2 * PAD + TILE + GUTTER)
    if (text < 76 || columns > n) continue
    const cards = new Map(spec.nodes.map((x) => [x.id, card(x, text)]))
    if ([...cards.values()].some((c) => c.w > w)) continue
    const at = new Map<string, Box & Card>()
    let y = 1
    for (let row = 0; row * columns < n; row++) {
      const ids = order.slice(row * columns, (row + 1) * columns)
      const h = Math.max(...ids.map((id) => cards.get(id)!.h))
      ids.forEach((id, i) => at.set(id, { ...cards.get(id)!, x: 1 + (row % 2 ? columns - 1 - i : i) * (w + gap), y, w, h }))
      y += h + 30
    }
    const links = spec.edges.map((e): Link => {
      const [a, b] = [at.get(e.from)!, at.get(e.to)!]
      if (a.y !== b.y) return { points: [{ x: a.x + w / 2, y: a.y + a.h }, { x: b.x + w / 2, y: b.y }] }
      const right = b.x > a.x
      const my = a.y + (a.h - LIP) / 2
      return { points: [{ x: right ? a.x + w : a.x, y: my }, { x: right ? b.x : b.x + w, y: my }] }
    })
    const height = y - 30 + 1
    const ragged = spec.nodes.reduce((sum, x) => sum + raggedness(x, cards.get(x.id)!), 0)
    yield { width: columns * w + (columns - 1) * gap + 2, height, cards: spec.nodes.map((x) => at.get(x.id)!), zones: [], links, cost: height + ragged }
  }
}

/**
 * The phone's layout, made here: one column of equally wide cards. A link to the next part is a straight line; every other link runs
 * down a rail on the right, inside the innermost zone that holds both its ends. Undefined when a card or a label is too wide.
 */
function column(spec: DiagramSpec, width: number): Placed | undefined {
  const GAP = 26
  const LIST_GAP = 12
  const ZONE_PAD = 12
  const LANE = 12
  const parent = new Map<string, string | undefined>([...spec.nodes.map((x) => [x.id, x.zone] as const), ...spec.zones.map((z) => [z.id, z.parent] as const)])
  const path = (id: string): string[] => {
    const up = parent.get(id)
    return up === undefined ? [id] : [...path(up), id]
  }

  // The parts of each zone, each after what leads to it, and as soon after as can be.
  const order = new Map<string | undefined, string[]>()
  for (const zone of [undefined, ...spec.zones.map((z) => z.id)]) {
    const left = [...parent.keys()].filter((id) => parent.get(id) === zone)
    const within = (id: string) => path(id).find((p) => parent.get(p) === zone && left.includes(p))
    const before = new Map(left.map((p) => [p, new Set<string>()]))
    for (const e of spec.edges) {
      const [a, b] = [within(e.from), within(e.to)]
      if (a && b && a !== b) before.get(b)!.add(a)
    }
    const done: string[] = []
    while (left.length) {
      const ready = left.filter((p) => [...before.get(p)!].every((q) => done.includes(q)))
      const last = (p: string) => Math.max(-1, ...[...before.get(p)!].map((q) => done.indexOf(q)))
      const pick = ready.length ? ready.reduce((a, b) => (last(b) > last(a) ? b : a)) : left[0]
      done.push(...left.splice(left.indexOf(pick), 1))
    }
    order.set(zone, done)
  }

  // Which links are straight, and which zone's rail takes the others.
  const straight = new Map<string, number>()
  const rails: { i: number; home: string | undefined }[] = []
  for (const [i, e] of spec.edges.entries()) {
    const [a, b] = [path(e.from), path(e.to)]
    if (a.includes(e.to) || b.includes(e.from)) return undefined
    const siblings = order.get(parent.get(e.from))!
    const [ka, kb] = [siblings.indexOf(e.from), siblings.indexOf(e.to)]
    const upper = siblings[Math.min(ka, kb)]
    if (kb >= 0 && Math.abs(ka - kb) === 1 && !straight.has(upper)) straight.set(upper, i)
    else rails.push({ i, home: a.filter((p) => b.includes(p)).at(-1) })
  }
  // Lanes are given out by place in the column, before anything has a height.
  const place: string[] = []
  const list = (zone: string | undefined) => order.get(zone)!.forEach((p) => (place.push(p), order.has(p) && list(p)))
  list(undefined)
  const lanes = new Map<string | undefined, { i: number; from: number; to: number }[][]>()
  const laneOf = new Map<number, number>()
  const span = (i: number) => {
    const ends = [place.indexOf(spec.edges[i].from), place.indexOf(spec.edges[i].to)]
    return { i, from: Math.min(...ends), to: Math.max(...ends) }
  }
  const length = (i: number) => span(i).to - span(i).from
  rails.sort((a, b) => length(a.i) - length(b.i) || a.i - b.i)
  for (const { i, home } of rails) {
    const own = lanes.get(home) ?? []
    lanes.set(home, own)
    const s = span(i)
    let k = own.findIndex((lane) => lane.every((o) => o.to < s.from || s.to < o.from))
    if (k < 0) k = own.push([]) - 1
    own[k].push(s)
    laneOf.set(i, k)
  }
  const railRoom = (zone: string | undefined) => (lanes.get(zone)?.length ?? 0) * LANE + (lanes.has(zone) ? 2 : 0)

  // Each rail's label goes in a gap it passes, right-aligned over its line; each straight link's label sits on that link.
  const below = new Map<string, number>()
  for (const { i } of rails) {
    if (!spec.edges[i].label) continue
    const { from, to } = span(i)
    const gap = place.findIndex((p, k) => {
      const siblings = order.get(parent.get(p))!
      const after = siblings[siblings.indexOf(p) + 1]
      return after !== undefined && !below.has(p) && place.indexOf(after) > from && place.indexOf(after) <= to && (k >= from || path(place[from]).includes(p))
    })
    if (gap < 0) return undefined
    below.set(place[gap], i)
  }
  const shared = below.size > 0
  const boxes = new Map<string, Box>()
  const cards = new Map<string, Box & Card>()
  const titles = new Map<string, string[]>()
  const tags = new Map<number, Box & { lines: string[] }>()
  const lineX = (left: number, right: number) => (shared ? left + PAD + TILE + 14 : (left + right) / 2)
  let tooWide = false

  const fill = (zone: string | undefined, left: number, right: number, top: number): number => {
    const inner = right - railRoom(zone)
    let y = top
    const parts = order.get(zone)!
    for (const [k, id] of parts.entries()) {
      const node = spec.nodes.find((x) => x.id === id)
      if (node) {
        const w = inner - left
        const c = card(node, w - (2 * PAD + TILE + GUTTER) - (node.decision ? 6 : 0))
        if (c.w > w + 0.5) tooWide = true
        const b = { ...c, x: left, y, w }
        cards.set(id, b)
        boxes.set(id, b)
        y += c.h
      } else {
        const title = wrap(spec.zones.find((z) => z.id === id)!.label, ZONE, inner - left - 28)
        if (title.some((l) => textWidth(l, ZONE) > inner - left - 28)) tooWide = true
        titles.set(id, title)
        const end = fill(id, left + ZONE_PAD, inner - ZONE_PAD, y + TITLE_ROW + 2 + (title.length - 1) * TITLE_LINE) + ZONE_PAD + 2
        boxes.set(id, { x: left, y, w: inner - left, h: end - y })
        y = end
      }
      if (k === parts.length - 1) break
      const [link, rail] = [straight.get(id), below.get(id)]
      const x = lineX(left, inner)
      let h = link === undefined ? LIST_GAP : GAP
      const put = (i: number, text: string[], at: (w: number) => number) => {
        const size = pillSize(text)
        tags.set(i, { ...size, x: at(size.w), y: 0, lines: text })
        h = Math.max(h, size.h + (i === link ? 30 : 14))
      }
      const label = link === undefined ? undefined : spec.edges[link].label
      if (label) put(link!, wrap(label, SUB, rail === undefined ? 150 : 88), (w) => (rail === undefined && !shared ? x - w / 2 : Math.max(left, x - w / 2)))
      if (rail !== undefined) {
        const used = label ? tags.get(link!)!.x + tags.get(link!)!.w + 6 : link === undefined ? left : x + 10
        const end = Math.min(railX(rail) + LANE - 4, width - 1)
        const room = end - used
        put(rail, wrap(spec.edges[rail].label!, SUB, Math.min(150, room - 2 * PILL.x)), (w) => end - w)
        if (tags.get(rail)!.w > room) tooWide = true
      }
      for (const i of [link, rail]) if (i !== undefined && tags.has(i)) tags.get(i)!.y = y + (h - tags.get(i)!.h) / 2
      y += h
    }
    return y
  }
  /** Where a zone's parts end on the right, worked out from the outside in. */
  const rightOf = (zone: string | undefined): number => (zone === undefined ? width - 1 : rightOf(parent.get(zone)) - railRoom(parent.get(zone)) - ZONE_PAD)
  const railX = (i: number) => {
    const home = rails.find((q) => q.i === i)!.home
    return rightOf(home) - railRoom(home) + 2 + (laneOf.get(i)! + 0.5) * LANE
  }
  const height = fill(undefined, 1, width - 1, 1) + 1
  if (tooWide) return undefined

  // Rails that share a card's side are spread over it, those going up above those going down.
  const ends = new Map<string, { i: number; far: number }[]>()
  for (const { i } of rails)
    for (const [me, other] of [[spec.edges[i].from, spec.edges[i].to], [spec.edges[i].to, spec.edges[i].from]])
      ends.set(me, [...(ends.get(me) ?? []), { i, far: place.indexOf(other) - place.indexOf(me) }])
  const port = (id: string, i: number): Point => {
    const b = boxes.get(id)!
    // Up first; then, so that lines do not cross, the farther one is nearer the middle of the turn.
    const all = ends.get(id)!.toSorted((p, q) => Math.sign(p.far) - Math.sign(q.far) || q.far - p.far)
    const middle = cards.has(id) ? b.y + (b.h - LIP) / 2 : b.y + 18
    return { x: b.x + b.w, y: middle + (all.findIndex((q) => q.i === i) - (all.length - 1) / 2) * 14 }
  }
  const links = spec.edges.map((e, i): Link => {
    const tag = tags.get(i)
    const [a, b] = [boxes.get(e.from)!, boxes.get(e.to)!]
    if ([...straight.values()].includes(i)) {
      const x = lineX(a.x, a.x + a.w)
      return { points: a.y < b.y ? [{ x, y: a.y + a.h }, { x, y: b.y - 0.5 }] : [{ x, y: a.y }, { x, y: b.y + b.h + 0.5 }], tag }
    }
    const [from, to, x] = [port(e.from, i), port(e.to, i), railX(i)]
    return { points: [from, { x, y: from.y }, { x, y: to.y }, { ...to, x: to.x + 0.5 }], tag }
  })
  const zones = spec.zones.map((z) => ({ ...boxes.get(z.id)!, title: titles.get(z.id)!, tx: boxes.get(z.id)!.x + 14 }))
  return { width, height, cards: spec.nodes.map((x) => cards.get(x.id)!), zones, links, cost: height }
}

/**
 * Filler text that mermaid measures as `w` by `h`. At this font size its `n` is 1.11 wide, `i` 0.44, a line 2.3 high, so a box comes
 * out within about 2px of what was asked for. `ROOM` is what mermaid itself adds around a card's and a link's label.
 */
const FONT = 2
const ROOM = { card: { w: 32, h: 24 }, tag: { w: 16, h: 8 } }
function filler(size: { w: number; h: number }, room: { w: number; h: number }): string {
  const w = Math.max(0, size.w - room.w)
  const n = Math.floor(w / 1.1112)
  const lines = Math.max(1, Math.ceil((size.h - room.h) / 2.3))
  return ['n'.repeat(n) + 'i'.repeat(Math.ceil((w - n * 1.1112) / 0.4442) + 1), ...Array(lines - 1).fill('i')].join('<br>')
}

const zoneTitle = (z: DiagramZone) => wrap(z.label, ZONE, 240)

async function layOut(spec: DiagramSpec, plan: Plan, name: string): Promise<Placed> {
  const fail = (message: string): never => {
    throw new Error(`${name}: ${message}`)
  }
  const ref = new Map<string, string>()
  spec.zones.forEach((z, i) => ref.set(z.id, `z${i}`))
  spec.nodes.forEach((x, i) => (ref.has(x.id) ? fail(`"${x.id}" is both a node and a zone`) : ref.set(x.id, `n${i}`)))
  const at = (id: string) => ref.get(id) ?? fail(`a link or a part names "${id}", which is not in the diagram`)

  const cards = spec.nodes.map((x) => card(x, plan.text))
  if (plan.even) {
    const w = Math.max(...cards.map((c) => c.w))
    for (const c of cards) c.w = w
  }
  if (plan.dir === 'LR') {
    const h = Math.max(...cards.map((c) => c.h))
    for (const c of cards) c.h = h
  }
  const tags = spec.edges.map((e) => (e.label ? wrap(e.label, SUB, plan.tag) : undefined))
  const hidden = stack(spec, plan.across)

  const place = async () => {
    // The same graph, in mermaid's words.
    const out: string[] = [`flowchart ${plan.dir}`]
    const write = (zone: string | undefined) => {
      spec.zones.forEach((z) => {
        if (z.parent !== zone) return
        out.push(`subgraph ${at(z.id)}["${Array(9 + (zoneTitle(z).length - 1) * 7).fill('i').join('<br>')}"]`)
        write(z.id)
        out.push('end')
      })
      spec.nodes.forEach((x, i) => x.zone === zone && out.push(`n${i}["${filler(cards[i], ROOM.card)}"]`))
    }
    write(undefined)
    spec.edges.forEach((e, i) => {
      const tag = tags[i]
      out.push(`${at(e.from)} ${e.both ? '<-->' : '-->'}${tag ? `|"${filler(pillSize(tag), ROOM.tag)}"|` : ''} ${at(e.to)}`)
    })
    for (const [above, below] of hidden) out.push(`${at(above)} ~~~ ${at(below)}`)
    const { svg, warnings } = await mermaid.render('d', out.join('\n'), {
      config: {
        themeVariables: { fontSize: `${FONT}px` },
        flowchart: {
          nodeSpacing: plan.gap,
          rankSpacing: plan.step,
          diagramPadding: 2,
          wrappingWidth: 5000,
          minNodeWidth: 0,
          curve: 'rounded',
          groupTitlePosition: 'top-left',
        },
      },
    })
    if (warnings.length) fail(`mermaid warns: ${JSON.stringify(warnings)}`)
    return readLayout(svg, spec, ref, cards, tags, hidden, fail)
  }

  let placed = await place()
  if (plan.dir === 'TB') {
    // Cards that came out side by side share one height.
    const level = (a: Box, b: Box) => [0, 0.5, 1].some((k) => Math.abs(a.y + a.h * k - b.y - b.h * k) < 1.5)
    const heights = placed.cards.map((c) => Math.max(...placed.cards.filter((o) => level(o, c)).map((o) => o.h)))
    if (heights.some((h, i) => h > cards[i].h + 3)) {
      cards.forEach((c, i) => (c.h = heights[i]))
      placed = await place()
    }
  }
  placed.cost +=
    (plan.dir === spec.direction ? 0 : 40) + (plan.even ? 0 : 50) + (plan.gap < 28 ? 30 : 0) + spec.nodes.reduce((sum, x, i) => sum + raggedness(x, cards[i]), 0)
  return placed
}

// ---- Reading mermaid's SVG ----

interface El {
  tag: string
  attrs: Record<string, string>
  children: El[]
}

/** Mermaid's output is regular XML: tags with quoted attributes, and text we ignore. Anything else is an error. */
export function readXml(svg: string): El {
  const root: El = { tag: '', attrs: {}, children: [] }
  const open = [root]
  const token = /[^<]+|<\/([\w:]+)>|<([\w:]+)((?:\s+[\w:-]+="[^"]*")*)\s*(\/?)>/y
  while (token.lastIndex < svg.length) {
    const from = token.lastIndex
    const m = token.exec(svg)
    if (!m) throw new Error(`cannot read mermaid's SVG at "${svg.slice(from, from + 60)}"`)
    if (m[1]) {
      if (open.pop()!.tag !== m[1]) throw new Error(`mermaid's SVG closes <${m[1]}> out of order`)
    } else if (m[2]) {
      const el: El = { tag: m[2], attrs: Object.fromEntries([...m[3].matchAll(/([\w:-]+)="([^"]*)"/g)].map((a) => [a[1], a[2]])), children: [] }
      open.at(-1)!.children.push(el)
      if (!m[4]) open.push(el)
    }
  }
  if (open.length !== 1 || root.children.length !== 1) throw new Error("mermaid's SVG is not one complete element")
  return root.children[0]
}

/** The corners of a path mermaid drew: straight runs joined by small arcs, whose corner is where the runs would meet. */
export function corners(d: string): Point[] {
  const points: Point[] = []
  const step = /([ML])(-?[\d.]+),(-?[\d.]+)|A[\d.]+,[\d.]+ 0 0,[01] (-?[\d.]+),(-?[\d.]+)/y
  while (step.lastIndex < d.length) {
    const from = step.lastIndex
    const m = step.exec(d)
    if (!m || (from === 0) !== (m[1] === 'M')) throw new Error(`mermaid drew a path this site cannot read: ${d}`)
    if (m[1]) points.push({ x: Number(m[2]), y: Number(m[3]) })
    else {
      const [before, a] = points.slice(-2)
      const b = { x: Number(m[4]), y: Number(m[5]) }
      if (!a) throw new Error(`mermaid drew a path this site cannot read: ${d}`)
      const down = Math.abs(before.x - a.x) < Math.abs(before.y - a.y)
      points.splice(-1, 1, down ? { x: a.x, y: b.y } : { x: b.x, y: a.y }, b)
    }
  }
  // Drop the points that lie on a straight run.
  return points.filter((p, i) => {
    const [a, b] = [points[i - 1], points[i + 1]]
    return !a || !b || !((near(a.x, p.x) && near(p.x, b.x)) || (near(a.y, p.y) && near(p.y, b.y)))
  })
}
const near = (a: number, b: number) => Math.abs(a - b) < 0.1

function readLayout(
  svg: string,
  spec: DiagramSpec,
  ref: Map<string, string>,
  cards: Card[],
  tags: (string[] | undefined)[],
  hidden: [string, string][],
  fail: (message: string) => never,
): Placed {
  const root = readXml(svg)
  const [, , width, height] = (root.attrs.viewBox ?? '').split(' ').map(Number)
  if (root.tag !== 'svg' || !(width > 0 && height > 0)) fail('mermaid gave no size')

  const num = (el: El, key: string): number => {
    const v = Number(el.attrs[key])
    return key in el.attrs && Number.isFinite(v) ? v : fail(`mermaid's <${el.tag}> has no usable ${key}`)
  }
  const box = (el: El, dx = 0, dy = 0): Box => ({ x: num(el, 'x') + dx, y: num(el, 'y') + dy, w: num(el, 'width'), h: num(el, 'height') })
  const only = (el: El, tag: string): El => {
    const found = el.children.filter((c) => c.tag === tag)
    return found.length === 1 ? found[0] : fail(`mermaid drew ${found.length} <${tag}> where one was expected`)
  }

  const groups: Record<string, El[]> = { clusters: [], edgePaths: [], edgeLabels: [], nodes: [] }
  for (const g of root.children) {
    const known = groups[g.attrs.class]
    if (g.tag !== 'g' || !known) fail(`mermaid drew an unknown part <${g.tag} class="${g.attrs.class}">`)
    known.push(...g.children)
  }
  /** Takes the elements of one kind by id, and insists that all of them are asked for. */
  const taker = (kind: string) => {
    const left = new Map(groups[kind].map((el) => [el.attrs['data-id'], el]))
    if (left.size !== groups[kind].length) fail(`mermaid's ${kind} do not have an id each`)
    return {
      take(id: string, what: string): El {
        const el = left.get(id) ?? fail(`mermaid did not draw ${what}`)
        left.delete(id)
        return el
      },
      done: () => left.size && fail(`mermaid drew ${kind} that are not in the diagram: ${[...left.keys()]}`),
    }
  }
  /** Our text must have the room mermaid was asked for. */
  const room = (b: Box, need: { w: number; h: number }, what: string) =>
    b.w + 0.5 >= need.w && b.h + 0.5 >= need.h ? b : fail(`${what} does not fit its box: ${b.w}x${b.h}, not ${need.w}x${need.h}`)

  const nodeEls = taker('nodes')
  const placedCards = spec.nodes.map((x, i) => {
    const el = nodeEls.take(`n${i}`, `the node "${x.id}"`)
    const m = /^translate\((-?[\d.]+),(-?[\d.]+)\)$/.exec(el.attrs.transform ?? '') ?? fail(`the node "${x.id}" has no place`)
    return { ...cards[i], ...room(box(only(el, 'rect'), Number(m[1]), Number(m[2])), cards[i], `the node "${x.id}"`) }
  })
  nodeEls.done()

  const edgeEls = taker('edgePaths')
  const tagEls = taker('edgeLabels')
  const seen = new Map<string, number>()
  /** Mermaid names a link by its ends and a number. Links that share both ends come in the order they were written. */
  const linkId = (from: string, to: string) => {
    const pair = `L_${ref.get(from)}_${ref.get(to)}_`
    const nth = seen.get(pair) ?? 0
    seen.set(pair, nth + 1)
    return groups.edgePaths.map((el) => el.attrs['data-id'] ?? '').filter((id) => id.startsWith(pair))[nth] ?? fail(`mermaid did not draw the link ${from} to ${to}`)
  }
  const zoneOf = (id: string) => groups.clusters.find((el) => el.attrs['data-id'] === ref.get(id)) ?? fail(`mermaid did not draw the zone "${id}"`)
  const links = spec.edges.map((e, i): Link => {
    const id = linkId(e.from, e.to)
    const what = `the link ${e.from} to ${e.to}`
    const el = edgeEls.take(id, what)
    const isArrow = (c: El) => c.attrs.class === 'marker'
    const lines = el.children.filter((c) => !isArrow(c))
    const arrows = el.children.filter(isArrow)
    if (lines.length !== 1 || arrows.length !== (e.both ? 2 : 1)) fail(`mermaid drew ${what} in an unknown way`)
    const points = corners(lines[0].attrs.d ?? '')
    if (points.length < 2) fail(`mermaid drew ${what} without a line`)
    // Mermaid stops a line short of its arrowhead. Ours runs to the tip, the first point of the head.
    const boxes = [e.from, e.to].map((end) => {
      const k = spec.nodes.findIndex((x) => x.id === end)
      return k < 0 ? box(only(zoneOf(end), 'rect')) : placedCards[k]
    })
    for (const a of arrows) {
      const m = /^M(-?[\d.]+),(-?[\d.]+)L/.exec(a.attrs.d ?? '') ?? fail(`mermaid drew the arrow of ${what} in an unknown way`)
      const tip = { x: Number(m[1]), y: Number(m[2]) }
      const far = (p: Point) => Math.hypot(p.x - tip.x, p.y - tip.y)
      const end = far(points[0]) < far(points.at(-1)!) ? 0 : points.length - 1
      if (far(points[end]) > 12) fail(`the arrow of ${what} is not at its end`)
      // Mermaid leaves a gap for its thick borders; ours ends on the border itself.
      const b = boxes[end ? 1 : 0]
      const side = end ? points[end - 1] : points[1]
      if (near(side.x, tip.x)) tip.y = side.y < tip.y ? b.y - 0.5 : b.y + b.h + 0.5
      else tip.x = side.x < tip.x ? b.x - 0.5 : b.x + b.w + 0.5
      points[end] = tip
    }
    const text = tags[i]
    const tag = text && { ...room(box(only(tagEls.take(id, `the label of ${what}`), 'rect')), pillSize(text), `the label of ${what}`), lines: text }
    return { points, tag }
  })
  for (const [above, below] of hidden) edgeEls.take(linkId(above, below), 'a hidden link')
  edgeEls.done()
  tagEls.done()

  let cost = height
  const zoneEls = taker('clusters')
  const zones = spec.zones.map((z, i) => {
    const b = box(only(zoneEls.take(`z${i}`, `the zone "${z.id}"`), 'rect'))
    const title = zoneTitle(z)
    const w = Math.max(...title.map((l) => textWidth(l, ZONE)))
    const row = { x: b.x, y: b.y + 8, w: b.w, h: TITLE_ROW - 14 + (title.length - 1) * TITLE_LINE }
    if (placedCards.some((c, k) => spec.nodes[k].zone === z.id && overlap(c, row))) fail(`the zone "${z.id}" has no row for its title`)
    // Left, unless a link comes in there.
    const clear = [b.x + 16, b.x + b.w - 16 - w].find((x) => !links.some((l) => crosses(l.points, { ...row, x: x - 5, w: w + 10 })))
    if (clear === undefined || w + 32 > b.w) cost += 400
    return { ...b, title, tx: clear ?? b.x + 16 }
  })
  zoneEls.done()
  links.forEach((l, i) => {
    if (!l.tag) return
    if (placedCards.some((c) => overlap(c, l.tag!)) || links.some((o, k) => k !== i && (crosses(o.points, l.tag!) || (o.tag && overlap(o.tag, l.tag!))))) cost += 120
  })
  return { width, height, cards: placedCards, zones, links, cost }
}

const overlap = (a: Box, b: Box) => a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h
/** Whether a line of straight runs passes through a box. */
const crosses = (points: Point[], b: Box) =>
  points.some((p, i) => {
    const q = points[i + 1]
    return q && overlap({ x: Math.min(p.x, q.x), y: Math.min(p.y, q.y), w: Math.abs(p.x - q.x) + 0.01, h: Math.abs(p.y - q.y) + 0.01 }, b)
  })

// ---- Drawing ----

/** 16 by 16, drawn as lines. */
export const ICON_PATHS: Record<Icon, string> = {
  play: 'M5 3.2v9.6L12.8 8z',
  terminal: 'M2.5 4.2 6.3 8l-3.8 3.8M8.5 12h5',
  gear: 'M12.6 8a4.6 4.6 0 1 1-9.2 0a4.6 4.6 0 0 1 9.2 0zM9.5 8a1.5 1.5 0 1 1-3 0a1.5 1.5 0 0 1 3 0zM8 3.2V1.7M8 14.3v-1.5M3.2 8H1.7M14.3 8h-1.5M4.6 4.6 3.5 3.5M12.5 12.5l-1.1-1.1M11.4 4.6l1.1-1.1M3.5 12.5l1.1-1.1',
  phone: 'M5.5 1.8h5a1 1 0 0 1 1 1v10.4a1 1 0 0 1-1 1h-5a1 1 0 0 1-1-1V2.8a1 1 0 0 1 1-1zM7.2 11.8h1.6',
  image: 'M3 2.8h10a1 1 0 0 1 1 1v8.4a1 1 0 0 1-1 1H3a1 1 0 0 1-1-1V3.8a1 1 0 0 1 1-1zM2.4 11.8l3.4-3.6 2.4 2.4 2-2 3.4 3.2M10.6 5.8v.1',
  film: 'M3 2.8h10a1 1 0 0 1 1 1v8.4a1 1 0 0 1-1 1H3a1 1 0 0 1-1-1V3.8a1 1 0 0 1 1-1zM5 2.8v10.4M11 2.8v10.4M2 8h12',
  folder: 'M2 4.3a1 1 0 0 1 1-1h3.2l1.6 1.9H13a1 1 0 0 1 1 1v5.5a1 1 0 0 1-1 1H3a1 1 0 0 1-1-1z',
  file: 'M4.2 1.9h4.9l2.9 2.9v8.3a1 1 0 0 1-1 1H4.2a1 1 0 0 1-1-1V2.9a1 1 0 0 1 1-1zM8.8 2.1v3h3',
  upload: 'M8 10.4V2.4M4.7 5.6 8 2.3l3.3 3.3M2.6 10.4v2.2a1 1 0 0 0 1 1h8.8a1 1 0 0 0 1-1v-2.2',
  cloud: 'M4.6 12.6a3 3 0 0 1-.4-6a4 4 0 0 1 7.7.7a2.7 2.7 0 0 1-.4 5.3z',
  box: 'M8 1.8l5.6 3.1v6.2L8 14.2l-5.6-3.1V4.9zM2.6 5 8 8l5.4-3M8 8v6',
  chip: 'M5 4h6a1 1 0 0 1 1 1v6a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V5a1 1 0 0 1 1-1zM6.3 4V1.8M9.7 4V1.8M6.3 14.2V12M9.7 14.2V12M4 6.3H1.8M4 9.7H1.8M14.2 6.3H12M14.2 9.7H12',
  check: 'M2.8 8.6l3.5 3.5 7-7.6',
  question: 'M5.3 6a2.7 2.7 0 1 1 4 2.4C8.4 8.9 8 9.4 8 10.2M8 13v.1',
  user: 'M10.8 5a2.8 2.8 0 1 1-5.6 0a2.8 2.8 0 0 1 5.6 0zM2.8 13.8a5.2 4.4 0 0 1 10.4 0',
  key: 'M8 10.8a2.9 2.9 0 1 1-5.8 0a2.9 2.9 0 0 1 5.8 0zM7.2 8.7l6-6M10.8 5.1l2.1 2.1',
  lock: 'M4.2 7.2h7.6a1 1 0 0 1 1 1v4.8a1 1 0 0 1-1 1H4.2a1 1 0 0 1-1-1V8.2a1 1 0 0 1 1-1zM5.2 7V4.9a2.8 2.8 0 0 1 5.6 0V7',
  shield: 'M8 1.8l5 1.9v4c0 3-2 5.3-5 6.5c-3-1.2-5-3.5-5-6.5v-4z',
  queue: 'M2.5 4h11M2.5 8h11M2.5 12h6.5',
  clock: 'M14 8a6 6 0 1 1-12 0a6 6 0 0 1 12 0zM8 4.6V8l2.4 1.6',
}
const ROLE_ICON: Record<Role, Icon> = { kinhin: 'terminal', forge: 'cloud', github: 'cloud', gitlab: 'cloud', gitea: 'cloud', forgejo: 'cloud', buildkite: 'cloud', azure: 'cloud', bitbucket: 'cloud', macos: 'chip', linux: 'chip', docker: 'box', host: 'gear', neutral: 'file' }

const r = (n: number) => String(Math.round(n * 100) / 100)
const rect = (cls: string, b: Box, radius: number) =>
  `<rect class="${cls}" x="${r(b.x)}" y="${r(b.y)}" width="${r(b.w)}" height="${r(b.h)}" rx="${r(radius)}"/>`
const textEl = (cls: string, x: number, y: number, size: number, text: string, anchor = 'start') =>
  `<text class="${cls}" x="${r(x)}" y="${r(y)}" font-size="${size}" text-anchor="${anchor}">${escapeXml(text)}</text>`

const HEAD = 7
/** The line through `points`, with corners of up to 14px, stopping inside its arrowheads. */
function line(points: Point[], both: boolean): string {
  const p = points.map((q) => ({ ...q }))
  const last = p.length - 1
  p[last] = towards(p[last], p[last - 1], HEAD - 1)
  if (both) p[0] = towards(p[0], p[1], HEAD - 1)
  let d = `M${r(p[0].x)},${r(p[0].y)}`
  for (let i = 1; i < last; i++) {
    const half = (a: Point, b: Point, end: boolean) => Math.hypot(a.x - b.x, a.y - b.y) / (end ? 1 : 2)
    const radius = Math.min(14, half(p[i - 1], p[i], i === 1), half(p[i], p[i + 1], i === last - 1))
    const [a, b] = [towards(p[i], p[i - 1], radius), towards(p[i], p[i + 1], radius)]
    d += `L${r(a.x)},${r(a.y)}Q${r(p[i].x)},${r(p[i].y)} ${r(b.x)},${r(b.y)}`
  }
  return `${d}L${r(p[last].x)},${r(p[last].y)}`
}
/** The point `by` px from `a` on the way to `b`. */
function towards(a: Point, b: Point, by: number): Point {
  const length = Math.hypot(b.x - a.x, b.y - a.y) || 1
  return { x: a.x + ((b.x - a.x) / length) * by, y: a.y + ((b.y - a.y) / length) * by }
}
function head(tip: Point, from: Point): string {
  const base = towards(tip, from, HEAD)
  const [dx, dy] = [(tip.y - base.y) / 2, (base.x - tip.x) / 2]
  return `<path class="dg-arrow" d="M${r(tip.x)},${r(tip.y)}L${r(base.x + dx)},${r(base.y + dy)}L${r(base.x - dx)},${r(base.y - dy)}Z"/>`
}

function drawCard(x: DiagramNode, p: Box & Card): string {
  const face = { ...p, h: p.h - LIP }
  const my = p.y + face.h / 2
  const radius = x.decision ? face.h / 2 : 10
  const back = x.open ? rect('dg-open', p, radius) : rect('dg-card-lip', { ...face, y: p.y + LIP }, radius) + rect('dg-card', face, radius)
  const tile = { x: p.x + PAD, y: my - TILE / 2, w: TILE, h: TILE }
  const icon = ICON_PATHS[x.icon ?? (x.decision ? 'question' : ROLE_ICON[x.role])]
  const tx = tile.x + TILE + GUTTER
  let y = my - (p.name.length * NAME_LINE + p.sub.length * SUB_LINE) / 2
  const text = [
    ...p.name.map((l) => textEl('dg-label', tx, (y += NAME_LINE) - 4.5, NAME, l)),
    ...p.sub.map((l) => textEl('dg-sub', tx, (y += SUB_LINE) - 4, SUB, l)),
  ].join('')
  return (
    `<g class="dg-r-${x.role}" data-node="${escapeXml(x.id)}">${back}${rect('dg-tile', tile, 7)}` +
    `<path class="dg-icon" transform="translate(${r(tile.x + 6)} ${r(tile.y + 6)})" d="${icon}"/>${text}</g>`
  )
}

function draw(spec: DiagramSpec, placed: Placed, width: number): string {
  const out: string[] = []
  spec.zones.forEach((z, i) => {
    out.push(`<g class="dg-r-${z.role}" data-zone="${escapeXml(z.id)}">${rect(z.open ? 'dg-open' : 'dg-group', placed.zones[i], 14)}</g>`)
  })
  spec.edges.forEach((e, i) => {
    const { points } = placed.links[i]
    const d = line(points, !!e.both)
    out.push(
      `<g data-from="${escapeXml(e.from)}" data-to="${escapeXml(e.to)}"><path class="dg-edge" d="${d}"${e.dashed ? ' stroke-dasharray="3 4"' : ''}/><path class="dg-flow" d="${d}"/>` +
        `${e.both ? head(points[0], points[1]) : ''}${head(points.at(-1)!, points.at(-2)!)}</g>`,
    )
  })
  spec.nodes.forEach((x, i) => out.push(drawCard(x, placed.cards[i])))
  // Titles and link labels go last, so that no line runs through them.
  for (const z of placed.zones) z.title.forEach((l, k) => out.push(textEl('dg-zone-label', z.tx, z.y + 23 + k * TITLE_LINE, ZONE, l)))
  for (const { tag } of placed.links) {
    if (!tag) continue
    const top = tag.y + (tag.h - tag.lines.length * PILL.line) / 2
    const lines = tag.lines.map((l, k) => textEl('dg-edge-label', tag.x + tag.w / 2, top + (k + 1) * PILL.line - 3.5, SUB, l, 'middle'))
    out.push(`<g>${rect('dg-pill', tag, Math.min(tag.h / 2, 12))}${lines.join('')}</g>`)
  }
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${width} ${Math.ceil(placed.height)}"><g transform="translate(${r((width - placed.width) / 2)} 0)">${out.join('')}</g></svg>`
}
