import { ICONS, LOGOS, ROLES, SHAPES, SIDES, type DiagramEdge, type DiagramNode, type DiagramSpec, type DiagramZone, type Icon, type Logo, type Role, type Shape, type Side } from './types.ts'

/**
 * A ```mermaid fence → DiagramSpec. It reads the part of mermaid's flowchart syntax kinhin's docs use and throws, with the file and
 * line, on anything else: a diagram that is half understood would be drawn wrong, and some of these describe security boundaries.
 *
 * Understood: `flowchart|graph LR|RL|TB|TD|BT`, `subgraph id["label"]` … `end`, nodes `id`, `id["…"]`, `id("…")`, `id{"…"}`, links
 * `-->`, `---`, `-.->`, `==>`, `<-->` with `-- text -->` or `-->|text|` labels, chains, comments, frontmatter, and the site's own
 * `%% kinhin:` lines (see types.ts).
 */
export function parseDiagram(source: string, where: string): DiagramSpec {
  const nodes = new Map<string, DiagramNode>()
  const zones = new Map<string, DiagramZone>()
  const edges: DiagramEdge[] = []
  const directives: { line: number; id: string; attrs: Record<string, string> }[] = []
  const stack: string[] = []
  let direction: DiagramSpec['direction'] | undefined
  let view: DiagramSpec['view'] = 'flat'
  let title = ''
  let wide: number | undefined
  let jobs: string | undefined

  const lines = source.split('\n')
  let n = 0
  const fail = (message: string): never => {
    throw new Error(`${where}, diagram line ${n}: ${message}`)
  }

  const touch = (id: string): DiagramNode => {
    let node = nodes.get(id)
    if (!node) {
      node = { id, lines: [id], role: 'neutral', shape: 'block' }
      nodes.set(id, node)
    }
    node.zone ??= stack.at(-1)
    return node
  }

  /** Reads `id` with an optional label at `at`; returns the id and where it stopped. */
  const readNode = (line: string, at: number): [string, number] => {
    const m = /^[A-Za-z_][\w]*/.exec(line.slice(at))
    if (!m) return fail(`expected a node at "${line.slice(at)}"`)
    const id = m[0]
    let i = at + id.length
    const open = line[i]
    const close = { '[': ']', '(': ')', '{': '}' }[open]
    if (!close) {
      if (!zones.has(id)) touch(id)
      return [id, i]
    }
    let label: string
    if (line[i + 1] === '"') {
      const end = line.indexOf('"', i + 2)
      if (end < 0 || line[end + 1] !== close) return fail(`the label of "${id}" must end with "${'"' + close}"`)
      label = line.slice(i + 2, end)
      i = end + 2
    } else {
      const end = line.indexOf(close, i)
      label = line.slice(i + 1, end)
      if (end < 0 || /[[\](){}"]/.test(label)) return fail(`quote the label of "${id}"`)
      i = end + 1
    }
    const node = touch(id)
    node.lines = splitLabel(label)
    if (open === '{') node.decision = true
    return [id, i]
  }

  const readLink = (line: string, at: number): [Omit<DiagramEdge, 'from' | 'to'>, number] => {
    const rest = line.slice(at)
    const m =
      /^(<)?(--|==|-\.)\s+("[^"]*"|[^"|]*?)\s+(--+>|---+|==+>|\.->)\s*/.exec(rest) ?? // -- text -->
      /^(<)?(--+>|---+|-\.+->|==+>)(?:\|("[^"]*"|[^|]*)\|)?\s*/.exec(rest) // -->|text|
    if (!m) return fail(`not a link this site can draw: "${rest}"`)
    const label = (m[3] ?? '').replace(/^"|"$/g, '').trim()
    return [{ ...(label && { label }), ...(m[1] && { both: true }), ...(m[2].includes('.') && { dashed: true }) }, at + m[0].length]
  }

  let frontmatter = false
  for (const raw of lines) {
    n++
    const line = raw.trim()
    if (line === '---' && (frontmatter || !direction)) {
      frontmatter = !frontmatter
      continue
    }
    if (frontmatter || !line) continue
    if (line.startsWith('%%')) {
      const d = /^%%\s*kinhin:\s*(.*)$/.exec(line)
      if (!d) continue
      const { id, attrs } = readAttrs(d[1], fail)
      if (id) directives.push({ line: n, id, attrs })
      else
        for (const [k, v] of Object.entries(attrs)) {
          if (k === 'title') title = v
          else if (k === 'view' && (v === 'iso' || v === 'flat')) view = v
          else if (k === 'wide' && /^\d+$/.test(v)) wide = Number(v)
          else if (k === 'jobs' && /^[A-Za-z_]\w*$/.test(v)) jobs = v
          else fail(`unknown setting ${k}=${v}`)
        }
      continue
    }
    if (!direction) {
      const h = /^(?:flowchart|graph)\s+(LR|RL|TB|TD|BT)\s*;?$/.exec(line)
      if (!h) fail(`only flowcharts can be drawn, not "${line}"`)
      direction = /LR|RL/.test(h![1]) ? 'LR' : 'TB'
      continue
    }
    if (line === 'end') {
      if (!stack.pop()) fail('"end" without a subgraph')
      continue
    }
    if (/^direction\s+(LR|RL|TB|TD|BT)$/.test(line)) continue
    const sub = /^subgraph\s+([A-Za-z_]\w*)\s*(?:\[\s*(?:"([^"]*)"|([^\]"]*))\s*\])?$/.exec(line)
    if (sub) {
      const id = sub[1]
      const mentioned = nodes.get(id)
      if (mentioned) nodes.delete(id) // a link named the zone before it was declared
      zones.set(id, { id, label: splitLabel(sub[2] ?? sub[3] ?? id).join(' '), role: 'neutral', ...(stack.length && { parent: stack.at(-1) }) })
      stack.push(id)
      continue
    }
    if (line.startsWith('subgraph')) fail(`cannot read "${line}"`)
    let [from, i] = readNode(line, 0)
    while (i < line.length && line.slice(i).trim() !== ';') {
      while (line[i] === ' ') i++
      const [link, afterLink] = readLink(line, i)
      const [to, afterNode] = readNode(line, afterLink)
      edges.push({ from, to, ...link })
      from = to
      i = afterNode
    }
  }
  if (stack.length) fail(`subgraph "${stack.at(-1)}" has no "end"`)
  if (!direction) fail('the diagram is empty')

  for (const { line, id, attrs } of directives) {
    n = line
    const target = nodes.get(id) ?? zones.get(id) ?? fail(`"${id}" is not in the diagram`)
    for (const [k, v] of Object.entries(attrs)) {
      if (k === 'role' && (ROLES as readonly string[]).includes(v)) target.role = v as Role
      else if (k === 'shape' && nodes.has(id) && (SHAPES as readonly string[]).includes(v)) (target as DiagramNode).shape = v as Shape
      else if (k === 'icon' && nodes.has(id) && (ICONS as readonly string[]).includes(v)) (target as DiagramNode).icon = v as Icon
      else if (k === 'logo' && nodes.has(id) && (LOGOS as readonly string[]).includes(v)) (target as DiagramNode).logo = v as Logo
      else if ((k === 'col' || k === 'row' || k === 'pcol' || k === 'prow') && /^\d+(\.\d+)?$/.test(v)) target[k] = Number(v)
      else if ((k === 'side' || k === 'pside') && (SIDES as readonly string[]).includes(v)) target[k] = v as Side
      else if (k === 'under' && nodes.has(id) && v.split(',').every((u) => u !== id && nodes.has(u))) (target as DiagramNode).under = v.split(',')
      else if (k === 'open' && v === 'true') target.open = true
      else fail(`unknown setting ${k}=${v} on "${id}"`)
    }
  }
  if (jobs && !nodes.has(jobs)) fail(`jobs=${jobs} is not in the diagram`)
  return { view, title, direction: direction!, nodes: [...nodes.values()], zones: [...zones.values()], edges, ...(wide && { wide }), ...(jobs && { jobs }), source }
}

const ENTITIES: Record<string, string> = { amp: '&', lt: '<', gt: '>', quot: '"' }
/** Mermaid breaks a label at `<br>` and at a literal `\n`. */
const splitLabel = (label: string): string[] =>
  label
    .split(/<br\s*\/?>|\\n/)
    .map((s) => s.replace(/&(amp|lt|gt|quot);/g, (_m, e: string) => ENTITIES[e]).trim())
    .filter(Boolean)

function readAttrs(text: string, fail: (m: string) => never): { id?: string; attrs: Record<string, string> } {
  const attrs: Record<string, string> = {}
  const head = /^([A-Za-z_]\w*)(?=\s|$)/.exec(text)
  let rest = head ? text.slice(head[0].length) : text
  while (rest.trim()) {
    const m = /^\s*([a-z]+)=(?:"([^"]*)"|(\S+))/.exec(rest)
    if (!m) return fail(`cannot read "${rest.trim()}"`)
    attrs[m[1]] = m[2] ?? m[3]
    rest = rest.slice(m[0].length)
  }
  return { id: head?.[1], attrs }
}

/** The diagram as sentences: what each zone holds, then every link. */
export function describe(spec: DiagramSpec): string[] {
  const name = new Map([...spec.zones.map((z) => [z.id, z.label] as const), ...spec.nodes.map((x) => [x.id, x.lines.join(', ')] as const)])
  const inside = spec.zones.flatMap((z) => {
    const parts = [...spec.zones.filter((c) => c.parent === z.id), ...spec.nodes.filter((x) => x.zone === z.id)].map((p) => name.get(p.id))
    return parts.length ? [`${z.label} contains: ${parts.join('; ')}.`] : []
  })
  const links = spec.edges.map((e) => `${name.get(e.from)} ${e.both ? '↔' : '→'} ${name.get(e.to)}${e.label ? `: ${e.label}` : ''}.`)
  return [...inside, ...links]
}
