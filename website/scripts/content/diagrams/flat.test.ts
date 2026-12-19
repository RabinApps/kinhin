import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { test } from 'node:test'
import { corners, ICON_PATHS, readXml, renderFlat, textWidth, wrap } from './flat.ts'
import { parseDiagram } from './parse.ts'
import { ICONS, MIN_TEXT, WIDTHS, type DiagramSpec } from './types.ts'

const repo = new URL('../../../../', import.meta.url)
const flatFences = [
  'docs/architecture.md',
  'docs/architecture-screenshots.md',
  'docs/architecture-videos.md',
  'docs/isolation/sandbox-setup-architecture.md',
  'website/guide/architecture-diagrams/routing-depth.md',
].flatMap((file) =>
  [...readFileSync(new URL(file, repo), 'utf8').matchAll(/^```mermaid\n([\s\S]*?)^```$/gm)].map((m) => parseDiagram(m[1], file)).filter((s) => s.view === 'flat'),
)
const both = [WIDTHS.docs, WIDTHS.phone]

const unescape = (s: string) => s.replace(/&(amp|lt|gt|quot|#39);/g, (_, e: string) => ({ amp: '&', lt: '<', gt: '>', quot: '"', '#39': "'" })[e]!)
const values = (svg: string, attr: string) => [...svg.matchAll(new RegExp(` ${attr}="([^"]*)"`, 'g'))].map((m) => unescape(m[1]))
/** Text elements in order, with what a check needs of each. */
const texts = (svg: string) =>
  [...svg.matchAll(/<text class="([^"]*)" x="([^"]*)" y="[^"]*" font-size="([^"]*)" text-anchor="([^"]*)">([^<]*)<\/text>/g)].map((m) => ({ cls: m[1], x: Number(m[2]), size: Number(m[3]), anchor: m[4], text: unescape(m[5]) }))
const squash = (s: string) => s.replace(/\s+/g, '')

/** Every node, zone, link and label of the spec is in the drawing, once. */
function assertComplete(spec: DiagramSpec, svg: string) {
  assert.deepEqual(values(svg, 'data-node'), spec.nodes.map((x) => x.id))
  assert.deepEqual(values(svg, 'data-zone'), spec.zones.map((z) => z.id))
  assert.deepEqual(values(svg, 'data-from'), spec.edges.map((e) => e.from))
  assert.deepEqual(values(svg, 'data-to'), spec.edges.map((e) => e.to))
  const drawn = (kind: string) => squash(texts(svg).filter((t) => kind === 'node' ? /dg-(label|sub)\b/.test(t.cls) : t.cls === kind).map((t) => t.text).join(''))
  assert.equal(drawn('node'), squash(spec.nodes.flatMap((x) => x.lines).join('')))
  assert.equal(drawn('dg-zone-label'), squash(spec.zones.map((z) => z.label).join('')))
  assert.equal(drawn('dg-edge-label'), squash(spec.edges.map((e) => e.label ?? '').join('')))
  assert.equal(svg.match(/class="dg-arrow"/g)?.length ?? 0, spec.edges.reduce((n, e) => n + (e.both ? 2 : 1), 0))
}

test('there are flat diagrams to check', () => assert.ok(flatFences.length >= 11))

for (const spec of flatFences)
  for (const width of both)
    test(`${spec.title} at ${width}px: fits, readable, complete`, async () => {
      const d = await renderFlat(spec, width)
      assert.equal(d.width, width)
      assert.match(d.svg, new RegExp(`^<svg [^>]*viewBox="0 0 ${width} ${d.height}"`))
      assert.equal(/scale\(/.test(d.svg), false, 'never scaled')
      const all = texts(d.svg)
      assert.equal(all.length, d.svg.match(/<text/g)!.length, 'every text has a size')
      const shift = Number(/translate\((\S+) 0\)/.exec(d.svg)![1])
      assert.ok(shift >= 0)
      for (const t of all) {
        assert.ok(t.size >= MIN_TEXT)
        const w = textWidth(t.text, t.size)
        const left = shift + t.x - (t.anchor === 'middle' ? w / 2 : 0)
        assert.ok(left >= 0 && left + w <= width, `"${t.text}" is inside the drawing`)
      }
      for (const [, card] of d.svg.matchAll(/<g class="dg-r-\w+" data-node="[^"]*">(.*?)<\/g>/g)) {
        const [, x, w] = /x="([^"]*)" y="[^"]*" width="([^"]*)"/.exec(card)!.map(Number)
        for (const t of texts(card)) assert.ok(t.x > x && t.x + textWidth(t.text, t.size) <= x + w - 8, `"${t.text}" is inside its card`)
      }
      assertComplete(spec, d.svg)
    })

test('the same fence always gives the same drawing', async () => {
  assert.equal((await renderFlat(flatFences[0], 551)).svg, (await renderFlat(flatFences[0], 551)).svg)
})

const node = (id: string, lines: string[], more = {}) => ({ id, lines, role: 'neutral' as const, shape: 'block' as const, ...more })
const spec = (more: Partial<DiagramSpec>): DiagramSpec => ({ view: 'flat', title: 'Test', direction: 'TB', nodes: [], zones: [], edges: [], source: '', ...more })

test('labels cannot become markup or mermaid syntax', async () => {
  const bad = ['"]; click a href "javascript:alert(1)"', '<script>alert(1)</script>', '<img src=x onerror=alert(1)>', '`**x**`', '#quot; & %% end']
  const s = spec({
    nodes: [node('end', bad, { zone: 'x"y' }), node('a" onload="alert(1)', ['b'], { decision: true })],
    zones: [{ id: 'x"y', label: '</text><script>1</script>', role: 'host' }],
    edges: [{ from: 'end', to: 'a" onload="alert(1)', label: '<a href="x">|</a>' }],
  })
  const { svg } = await renderFlat(s, 551)
  assertComplete(s, svg)
  const tags = new Set<string>()
  const attrs = new Set<string>()
  const walk = (el: ReturnType<typeof readXml>) => {
    tags.add(el.tag)
    for (const k of Object.keys(el.attrs)) attrs.add(k)
    el.children.forEach(walk)
  }
  walk(readXml(svg))
  assert.deepEqual([...tags].filter((t) => !['svg', 'g', 'rect', 'path', 'text'].includes(t)), [])
  const allowed = 'xmlns viewBox transform class data-node data-zone data-from data-to x y width height rx d font-size text-anchor stroke-dasharray'.split(' ')
  assert.deepEqual([...attrs].filter((a) => !allowed.includes(a)), [], 'no id, style, colour, link or handler')
})

test('both ends, dashes, questions, open parts and repeated links are all drawn', async () => {
  const s = spec({
    nodes: [node('a', ['A']), node('b', ['B?'], { decision: true }), node('c', ['C'], { zone: 'z', open: true })],
    zones: [{ id: 'z', label: 'Zone', role: 'docker', open: true }],
    edges: [{ from: 'a', to: 'b', both: true }, { from: 'a', to: 'b', label: 'again', dashed: true }, { from: 'b', to: 'z' }, { from: 'c', to: 'a' }],
  })
  for (const width of both) {
    const { svg } = await renderFlat(s, width)
    assertComplete(s, svg)
    assert.equal(svg.match(/class="dg-open"/g)!.length, 2)
    assert.equal(svg.match(/class="dg-card-lip"/g)!.length, 2, 'an open part has no lip')
    assert.equal(svg.match(/stroke-dasharray/g)!.length, 1)
    assert.ok(svg.includes(ICON_PATHS.question))
  }
})

test('what cannot be drawn is an error that names the diagram', async () => {
  await assert.rejects(renderFlat(spec({ nodes: [node('a', ['x'.repeat(80)])] }), 293), /diagram "Test": does not fit 293px/)
  await assert.rejects(renderFlat(spec({ nodes: [node('a', ['A'])], edges: [{ from: 'a', to: 'ghost' }] }), 551), /"ghost"/)
  await assert.rejects(renderFlat(spec({}), 551), /nothing to draw/)
  assert.throws(() => readXml('<svg><g a=1></g></svg>'), /cannot read mermaid's SVG/)
  assert.throws(() => readXml('<svg><g></svg></g>'), /out of order/)
})

test('every icon is drawn', () => assert.deepEqual(Object.keys(ICON_PATHS).sort(), [...ICONS].sort()))

test('mermaid paths are read back to their corners', () => {
  assert.deepEqual(corners('M10,0L10,15A5,5 0 0,0 15,20L40,20'), [{ x: 10, y: 0 }, { x: 10, y: 20 }, { x: 40, y: 20 }])
  assert.deepEqual(corners('M10,0L10,5L10,20'), [{ x: 10, y: 0 }, { x: 10, y: 20 }])
  assert.throws(() => corners('M10,0C1,1 2,2 3,3'), /cannot read/)
})

test('long words break only after a separator', () => {
  assert.deepEqual(wrap('FRAME_SCREENSHOTS = 1?', 13, 92), ['FRAME_', 'SCREENSHOTS', '= 1?'])
  assert.deepEqual(wrap('incomprehensibilities', 13, 40), ['incomprehensibilities'])
})
