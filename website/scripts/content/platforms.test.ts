import assert from 'node:assert/strict'
import test from 'node:test'
import type { Element } from 'hast'
import { visit } from 'unist-util-visit'
import { platformLabel, platforms, type Platform } from '../../platforms.ts'
import { markMarkdown, markSections, platformsFor, unknownPlatformKeys } from './platforms.ts'
import { toHast } from './render.ts'
import { extractHeadings } from './text.ts'

const facts: Record<string, Platform> = {
  'guide/a': { on: 'both' },
  'guide/a#mac-part': { on: 'mac' },
  'guide/a#linux-preview': { on: 'linux', note: 'CLI only.' },
  'guide/ab#mac-part': { on: 'mac' },
}
const body = '## Linux (preview)\n\nText.\n\n### Mac part\n\n```md\n## Mac part\n```\n\n## Mac part\n\nAgain.\n'

test('labels say the platform in words', () => {
  assert.equal(platformLabel({ on: 'mac' }), 'Runs on: macOS')
  assert.equal(platformLabel({ on: 'linux' }), 'Runs on: Linux (preview)')
  assert.equal(platformLabel({ on: 'both' }), 'Runs on: macOS and Linux (preview)')
})

test('a page gets its own facts, not those of a route that starts the same', () => {
  const a = platformsFor('guide/a', facts)
  assert.equal(a.page?.on, 'both')
  assert.deepEqual([...a.sections.keys()], ['mac-part', 'linux-preview'])
  assert.deepEqual(platformsFor('guide/none', facts), { page: undefined, sections: new Map() })
})

test('a key for a missing page or heading is reported', () => {
  const known = new Map([['guide/a', new Set(['mac-part'])]])
  assert.deepEqual(unknownPlatformKeys(facts, known), [
    'platforms.ts: guide/a#linux-preview: no such h2 or h3 on /guide/a',
    'platforms.ts: guide/ab#mac-part: no page /guide/ab',
  ])
})

test('a marked heading keeps its element, and the badge sits beside it', async () => {
  const headings = (tree: unknown): string[] => {
    const out: string[] = []
    visit(tree as never, 'element', (n: Element) => {
      if (/^h[23]$/.test(n.tagName)) out.push(JSON.stringify(n))
    })
    return out
  }
  const tree = await toHast(body)
  const before = headings(tree)
  markSections(tree, platformsFor('guide/a', facts))
  assert.deepEqual(headings(tree), before)
  const rows = tree.children.filter((n): n is Element => n.type === 'element' && n.tagName === 'div')
  assert.deepEqual(rows.map((r) => r.children.map((c) => (c as Element).tagName)), [['h2', 'kinhin-platform'], ['h3', 'kinhin-platform']])
  assert.deepEqual((rows[0].children[1] as Element).properties, { on: 'linux', note: 'CLI only.' })
})

test('the markdown copy says the same under the title and the headings, and not in code', () => {
  const md = markMarkdown(`# A\n\n${body}`, platformsFor('guide/a', facts))
  assert.ok(md.startsWith('# A\n\nRuns on: macOS and Linux (preview). This is the machine kinhin runs on, not your jobs.\n\n## Linux'))
  assert.ok(md.includes('## Linux (preview)\n\nRuns on: Linux (preview). CLI only.\n\nText.'))
  assert.ok(md.includes('### Mac part\n\nRuns on: macOS.\n\n```md\n## Mac part\n```'))
  assert.equal(md.match(/Runs on: macOS\./g)?.length, 1, 'the second "Mac part" is another heading (mac-part-1)')
  assert.deepEqual(extractHeadings(md), extractHeadings(`# A\n\n${body}`))
})

test('a page without facts is left alone', async () => {
  const none = platformsFor('guide/none', facts)
  assert.equal(markMarkdown(body, none), body)
  const tree = await toHast(body)
  const before = JSON.stringify(tree)
  markSections(tree, none)
  assert.equal(JSON.stringify(tree), before)
})

test('notes are short plain sentences', () => {
  for (const [key, { note }] of Object.entries(platforms)) {
    if (note === undefined) continue
    assert.ok(note.length <= 120 && note.endsWith('.'), `${key}: ${note}`)
    assert.ok(!/[`*[\]<>]/.test(note), `${key}: no markup, it is shown as plain text`)
  }
})
