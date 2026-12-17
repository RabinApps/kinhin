import assert from 'node:assert/strict'
import { readdirSync, readFileSync } from 'node:fs'
import path from 'node:path'
import test from 'node:test'
import { describe, parseDiagram } from './parse.ts'

const p = (s: string) => parseDiagram(s, 'x.md')

test('reads nodes, zones, links and labels', () => {
  const d = p(`---
config:
  layout: dagre
---
flowchart LR
  a["One<br>two"] -- "says: hi" --> b{"Sure?"}
  subgraph z["The zone"]
    c["C\\nd"]
    subgraph y[Inner]
      e[E]
    end
  end
  a <-- both ways --> c
  b -. maybe .-> z
  b -->|yes| e --> c`)
  assert.equal(d.direction, 'LR')
  assert.deepEqual(d.nodes.map((x) => [x.id, x.lines, x.zone, !!x.decision]), [['a', ['One', 'two'], undefined, false], ['b', ['Sure?'], undefined, true], ['c', ['C', 'd'], 'z', false], ['e', ['E'], 'y', false]])
  assert.deepEqual(d.zones.map((z) => [z.id, z.label, z.parent]), [['z', 'The zone', undefined], ['y', 'Inner', 'z']])
  assert.deepEqual(d.edges, [
    { from: 'a', to: 'b', label: 'says: hi' },
    { from: 'a', to: 'c', label: 'both ways', both: true },
    { from: 'b', to: 'z', label: 'maybe', dashed: true },
    { from: 'b', to: 'e', label: 'yes' },
    { from: 'e', to: 'c' },
  ])
  assert.ok(describe(d).includes('The zone contains: Inner; C, d.'))
  assert.ok(describe(d).includes('One, two ↔ C, d: both ways.'))
})

test('reads the site settings', () => {
  const d = p('flowchart TB\n%% kinhin: view=iso title="Two runners"\n%% a plain comment\na --> b\n%% kinhin: a role=macos shape=room col=1 row=0.5\n%% kinhin: b open=true icon=lock')
  assert.equal(d.view, 'iso')
  assert.equal(d.title, 'Two runners')
  assert.deepEqual(d.nodes[0], { id: 'a', lines: ['a'], role: 'macos', shape: 'room', zone: undefined, col: 1, row: 0.5 })
  assert.equal(d.nodes[1].open, true)
  assert.equal(d.nodes[1].icon, 'lock')
  assert.equal(d.wide, undefined)
})

test('reads where an isometric drawing puts things', () => {
  const d = p('flowchart TB\n%% kinhin: view=iso wide=800\nsubgraph z\na --> b\nc\nend\n%% kinhin: z col=1 prow=2.5\n%% kinhin: a pcol=1.5 prow=0 side=top-left pside=bottom\n%% kinhin: c under=a,b')
  assert.equal(d.wide, 800)
  assert.deepEqual([d.zones[0].col, d.zones[0].prow], [1, 2.5])
  const [a, , c] = d.nodes
  assert.deepEqual([a.pcol, a.prow, a.side, a.pside], [1.5, 0, 'top-left', 'bottom'])
  assert.deepEqual(c.under, ['a', 'b'])
})

test('refuses what it cannot draw, naming the file and line', () => {
  for (const [bad, message] of [
    ['sequenceDiagram\na->>b: x', /x\.md, diagram line 1: only flowcharts/],
    ['flowchart LR\na[\\"x\\"]', /line 2/],
    ['flowchart LR\na["x")', /line 2: the label of "a" must end/],
    ['flowchart LR\na --> b & c', /line 2/],
    ['flowchart LR\na --o b', /line 2: not a link/],
    ['flowchart LR\nsubgraph z\na', /no "end"/],
    ['flowchart LR\na\n%% kinhin: nope role=host', /"nope" is not in the diagram/],
    ['flowchart LR\na\n%% kinhin: a role=purple', /unknown setting role=purple/],
    ['flowchart LR\na\n%% kinhin: a side=middle', /unknown setting side=middle/],
    ['flowchart LR\na\n%% kinhin: a under=b', /unknown setting under=b/],
  ] as const) assert.throws(() => p(bad), message)
})

test('every diagram in docs/ and website/ can be read', () => {
  const root = path.resolve(import.meta.dirname, '../../../..')
  let count = 0
  for (const dir of ['docs', 'website/guide', 'website/blog', 'website/cli', 'website/search'])
    for (const f of readdirSync(path.join(root, dir), { recursive: true, encoding: 'utf8' }).filter((f) => f.endsWith('.md')))
      for (const m of readFileSync(path.join(root, dir, f), 'utf8').matchAll(/^```mermaid\n([\s\S]*?)^```/gm)) {
        const d = parseDiagram(m[1], `${dir}/${f}`)
        assert.ok(d.nodes.length > 1, f)
        // A picture of what stands where may have no links; one that has them must not lose them.
        assert.equal(d.edges.length > 0, /^(?!\s*%%).*(--[->]|==>|\.->)/m.test(m[1]), f)
        count++
      }
  assert.ok(count >= 15, `found ${count}`)
})
