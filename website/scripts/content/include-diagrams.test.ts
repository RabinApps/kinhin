import assert from 'node:assert/strict'
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import path from 'node:path'
import { after, test } from 'node:test'
import { fileURLToPath } from 'node:url'
import { includeDiagrams } from './include-diagrams.ts'
import { toHast } from './render.ts'

const root = mkdtempSync(path.join(tmpdir(), 'kinhin-diagrams-'))
after(() => rmSync(root, { recursive: true, force: true }))
const dir = path.join(root, 'diagrams')
mkdirSync(dir)
writeFileSync(path.join(dir, 'two-vms.mmd'), 'flowchart LR\n  a --> b\n')
writeFileSync(path.join(root, 'secret.mmd'), 'secret')

const include = (body: string): { md: string; errors: string[] } => {
  const errors: string[] = []
  return { md: includeDiagrams(body, 'website/guide/x.md', dir, errors), errors }
}

test('the comment becomes a mermaid fence with the text of the file', () => {
  const { md, errors } = include('before\n\n<!-- diagram: two-vms -->\n\nafter')
  assert.equal(md, 'before\n\n```mermaid\nflowchart LR\n  a --> b\n```\n\nafter')
  assert.deepEqual(errors, [])
})

test('an example in a code block and any other comment stay as written', () => {
  const body = '```md\n<!-- diagram: two-vms -->\n```\n\n<!-- a note -->\n\nWrite `<!-- diagram: name -->`.'
  assert.deepEqual(include(body), { md: body, errors: [] })
})

test('an unknown name is an error that names the page', () => {
  const { errors } = include('<!-- diagram: three-vms -->')
  assert.equal(errors.length, 1)
  assert.match(errors[0]!, /^website\/guide\/x\.md: no diagram named "three-vms"/)
})

test('a name can never be a path, and a malformed line is an error rather than a missing diagram', () => {
  for (const line of ['<!-- diagram: ../secret -->', `<!-- diagram: ${root}/secret -->`, '<!-- diagram: Two-vms -->', '<!-- diagram: two-vms.mmd -->', '<!-- diagram: -->', '<!-- diagram: two-vms --> text', '  <!-- diagram: two-vms -->']) {
    const { md, errors } = include(line)
    assert.equal(md, line)
    assert.equal(errors.length, 1, line)
    assert.match(errors[0]!, /^website\/guide\/x\.md: write a diagram as/)
  }
})

test("the site's own diagrams draw at the docs widths, and the fleet keeps its moving jobs", async () => {
  const errors: string[] = []
  const body = includeDiagrams('<!-- diagram: fleet -->\n\n<!-- diagram: isolation -->\n', 'a page', fileURLToPath(new URL('../../diagrams', import.meta.url)), errors)
  // Without onDiagramError, toHast throws when a drawing fails (labels that overlap, for one).
  const drawn = (await toHast(body)).children.flatMap((n: any) => (n.tagName === 'kinhin-diagram' ? [JSON.parse(n.properties.drawn)] : []))
  assert.deepEqual(errors, [])
  assert.deepEqual(drawn.map((d) => d.drawings.map((x: { width: number }) => x.width)), [[551, 293], [551, 293]])
  // Diagram.tsx shows Pause when a drawing has this class.
  assert.deepEqual(drawn.map((d) => d.drawings.every((x: { svg: string }) => x.svg.includes('dg-jobs'))), [true, false])
  // The fleet shows every forge with its mark, and none as experimental (docs/forges.md).
  const fleet = drawn[0]
  for (const { svg } of fleet.drawings) {
    assert.equal(svg.match(/class="dg-logo"/g)?.length, 7)
    assert.doesNotMatch(svg, />EXPERIMENTAL</)
  }
  // The forge names are in the legend under the drawing: the blocks themselves carry no labels.
  assert.deepEqual(fleet.legend, { heading: 'Supports', items: ['GitHub', 'GitLab', 'Gitea', 'Forgejo', 'Azure Pipelines', 'Buildkite', 'Bitbucket'] })
})
