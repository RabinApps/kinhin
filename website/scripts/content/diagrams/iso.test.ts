import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { test } from 'node:test'
import { renderIso, textWidth } from './iso.ts'
import { parseDiagram } from './parse.ts'
import { MIN_TEXT, WIDTHS } from './types.ts'

const repo = new URL('../../../../', import.meta.url)
const read = (path: string) => readFileSync(new URL(path, repo), 'utf8')
const fence = (path: string) => /```mermaid\n([\s\S]*?)```/.exec(read(path))![1]
const draw = (source: string, width: number) => renderIso(parseDiagram(source, 'test'), width)

/** Every isometric drawing on the site, at the widths its page asks for. */
const PICTURES: [name: string, source: string, widths: number[]][] = [
  ['fleet', read('website/diagrams/fleet.mmd'), [WIDTHS.home, WIDTHS.docs, WIDTHS.phone]],
  ['isolation', read('website/diagrams/isolation.mmd'), [WIDTHS.docs, WIDTHS.phone]],
  ['macOS guest', fence('docs/isolation/macOS-VM-runner-hardening.md'), [WIDTHS.docs, WIDTHS.phone]],
  ['Linux guest', fence('docs/isolation/linux-tart-runner-hardening.md'), [WIDTHS.docs, WIDTHS.phone]],
  ['isolation options', fence('docs/isolation/overview.md'), [WIDTHS.docs, WIDTHS.phone]],
]
const unescape = (s: string) => s.replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/&amp;/g, '&')
const texts = (svg: string) =>
  [...svg.matchAll(/<text class="([^"]+)" x="([^"]+)" y="([^"]+)" font-size="([^"]+)" text-anchor="([^"]+)">([^<]*)<\/text>/g)].map(([, cls, x, y, size, anchor, raw]) => {
    const w = textWidth(unescape(raw), +size, cls === 'dg-sub' || cls === 'dg-zone-label')
    return { text: unescape(raw), size: +size, x: +x - (anchor === 'end' ? w : anchor === 'middle' ? w / 2 : 0), w, top: +y - +size * 0.8, bottom: +y + +size * 0.2 }
  })

for (const [name, source, widths] of PICTURES)
  for (const width of widths)
    test(`${name} at ${width}px is whole and readable`, () => {
      const { svg, height } = draw(source, width)
      assert.ok(svg.startsWith(`<svg class="dg-iso" viewBox="0 0 ${width} ${height}"`))
      const rows = texts(svg)
      assert.equal(rows.length, svg.split('<text').length - 1)
      for (const [i, a] of rows.entries()) {
        assert.ok(a.size >= MIN_TEXT, `"${a.text}" is ${a.size}px`)
        assert.ok(a.x >= 0 && a.x + a.w <= width && a.top >= 0 && a.bottom <= height, `"${a.text}" is cut off`)
        for (const b of rows.slice(i + 1)) assert.ok(a.x + a.w <= b.x || b.x + b.w <= a.x || a.bottom <= b.top || b.bottom <= a.top, `"${a.text}" lies on "${b.text}"`)
      }
      // Every corner of every shape, ellipses and arcs aside.
      for (const [, d] of svg.replace(/<g class="dg-jobs[^]*?<\/g><\/g>/, '').matchAll(/ d="([^"A]+)"/g))
        for (const [, x, y] of d.matchAll(/[ML](-?[\d.]+) (-?[\d.]+)/g)) assert.ok(+x >= 0 && +x <= width && +y >= 0 && +y <= height, `a shape reaches ${x},${y}`)
    })

test('a drawing shows every part, every link and every word of its fence', () => {
  for (const [name, source, widths] of PICTURES) {
    const spec = parseDiagram(source, name)
    for (const width of widths) {
      const { svg } = renderIso(spec, width)
      for (const n of [...spec.nodes, ...spec.zones]) assert.ok(svg.includes(`data-node="${n.id}"`), `${name}: ${n.id}`)
      for (const e of spec.edges) assert.ok(svg.includes(`data-from="${e.from}" data-to="${e.to}"`), `${name}: ${e.from} to ${e.to}`)
      const words = texts(svg).map((t) => t.text).join(' ').toLowerCase().replace(/\s/g, '')
      for (const label of [...spec.nodes.flatMap((n) => n.lines), ...spec.zones.map((z) => z.label), ...spec.edges.flatMap((e) => e.label ?? [])]) assert.ok(words.includes(label.toLowerCase().replace(/\s/g, '')), `${name} at ${width}: ${label}`)
    }
  }
})

test('the svg carries no ids, styles or colours, and is the same every time', () => {
  for (const [, source, widths] of PICTURES)
    for (const width of widths) {
      const { svg } = draw(source, width)
      // Only the moving jobs carry styles: their routes and timing.
      assert.doesNotMatch(svg.replace(/(<g class="dg-jobs?\b[^>]*) style="[^"]*"/g, '$1'), / id=|style|filter|fill=|stroke="|role=|aria-|<title|NaN|undefined/)
      assert.equal(draw(source, width).svg, svg)
    }
})

test('what kinhin does not enforce is a dashed outline, never a solid piece', () => {
  for (const [name, source, widths] of PICTURES.slice(2)) {
    const open = parseDiagram(source, name).nodes.filter((n) => n.open)
    assert.ok(open.length, name)
    for (const width of widths)
      for (const n of open) {
        const groups = [...draw(source, width).svg.matchAll(new RegExp(`data-node="${n.id}">(.*?)</g>`, 'g'))].map((m) => m[1]).join('')
        assert.match(groups, /dg-open/)
        assert.doesNotMatch(groups, /dg-(left|right|top)/)
      }
  }
})

const pair = (a: string, b: string, edge = 'a --> b', labels = ['One', 'Two']) => `flowchart LR
  subgraph z["Zone"]
    a["${labels[0]}"]
    b["${labels[1]}"]
  end
  ${edge}
  %% kinhin: view=iso title="Test"
  %% kinhin: a ${a}
  %% kinhin: b ${b}
`

test('moving jobs come from each forge in turn and are shared out evenly', () => {
  const [, source, widths] = PICTURES[0]
  for (const width of widths) {
    const { svg } = draw(source, width)
    const [, lap, far] = /--lap:([\d.]+)s;--far:([\d.]+)px/.exec(svg)!.map(Number)
    const jobs = [...svg.matchAll(/data-job="(\w+) (\w+)" style="offset-path:path\('M([^']+)'\);animation-delay:(-[\d.]+)s"/g)].map(([, from, to, d, delay]) => {
      const pts = d.split('L').map((p) => p.split(' ').map(Number))
      const length = pts.slice(1).reduce((n, p, i) => n + Math.hypot(p[0] - pts[i][0], p[1] - pts[i][1]), 0)
      assert.ok(length < far, `${from} to ${to} does not arrive within a lap`)
      return { from, to, arrives: (((length * lap) / far + Number(delay)) % lap + lap) % lap }
    })
    const count = (key: 'from' | 'to') => [...new Set(jobs.map((j) => j[key]))].map((id) => jobs.filter((j) => j[key] === id).length)
    assert.deepEqual([count('from'), count('to')], [[3, 3, 3, 3], [4, 4, 4]])
    for (const room of ['macos', 'linux', 'docker']) {
      const times = jobs.filter((j) => j.to === room).map((j) => j.arrives).sort((a, b) => a - b)
      for (const [i, t] of times.entries()) assert.ok(Math.abs((i ? t - times[i - 1] : t + lap - times.at(-1)!) - lap / 4) < 0.3, `${room} at ${width}: ${times}`)
    }
  }
  assert.throws(() => draw(source.replace('jobs=kinhin', 'jobs=nobody'), 551), /jobs=nobody is not in the diagram/)
  assert.throws(() => draw(source.replace('jobs=kinhin', 'jobs=docker'), 551), /needs links into it and out of it/)
})

test('labels are escaped', () => {
  const { svg } = draw(pair('col=0 row=0', 'col=2 row=0', 'a --> b', ['R&D <x>', 'Two']), 551)
  assert.ok(svg.includes('R&amp;D &lt;x&gt;'))
  assert.ok(!svg.includes('<x>'))
})

test('a forge mark lies on its own block, and only a known one can be asked for', () => {
  const { svg } = draw(pair('role=forge logo=github col=0 row=0', 'col=2 row=0'), 551)
  assert.equal(svg.match(/class="dg-logo"/g)?.length, 1)
  assert.match(svg, /data-node="a"[^]*?class="dg-logo" transform="matrix\([\d. -]+\)" d="M12 /)
  assert.throws(() => draw(pair('logo=../secret col=0 row=0', 'col=2 row=0'), 551), /unknown setting logo/)
})

test('a fence that cannot be drawn cleanly fails and names the part', () => {
  assert.throws(() => draw(pair('col=0 row=0', 'role=host'), 551), /"b" has no place/)
  assert.throws(() => draw(pair('col=0 row=0', 'col=0.2 row=0'), 551), /"a" and "b" stand in the same place/)
  assert.throws(() => draw(pair('col=0 row=0 side=bottom', 'col=2 row=0 side=bottom'), 551), /label of "[ab]" lies on "[ab]"/)
})

test('a drawing takes well under 50 ms', () => {
  for (const [name, source, widths] of PICTURES)
    for (const width of widths) {
      draw(source, width)
      const start = performance.now()
      draw(source, width)
      const took = performance.now() - start
      // Ten times the target, so that a busy machine does not fail the build and a search creeping back in does.
      assert.ok(took < 500, `${name} at ${width}px took ${Math.round(took)} ms`)
    }
})
