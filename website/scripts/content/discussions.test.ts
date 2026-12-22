import assert from 'node:assert/strict'
import { test } from 'node:test'
import { buildQuery, imagesToLinks, parseDiscussions, recentDiscussions } from './discussions.ts'

const node = (n: number, extra: object = {}) => ({ number: n, title: `T${n}`, url: `https://github.com/RabinApps/kinhin/discussions/${n}`, createdAt: '2026-12-01T00:00:00Z', updatedAt: '2026-12-02T00:00:00Z', upvoteCount: 2, isAnswered: n === 7, body: `Body ${n}`, author: { login: 'mira' }, comments: { totalCount: n }, ...extra })

test('parseDiscussions maps each aliased category to its threads', () => {
  const body = { data: { repository: { qa: { nodes: [node(7), node(8, { author: null })] }, polls: { nodes: [] } } } }
  assert.deepEqual(parseDiscussions(body, ['qa', 'polls']), {
    qa: [
      { number: 7, title: 'T7', url: 'https://github.com/RabinApps/kinhin/discussions/7', author: 'mira', comments: 7, createdAt: '2026-12-01T00:00:00Z', updatedAt: '2026-12-02T00:00:00Z', upvotes: 2, answered: true, body: 'Body 7' },
      { number: 8, title: 'T8', url: 'https://github.com/RabinApps/kinhin/discussions/8', author: null, comments: 8, createdAt: '2026-12-01T00:00:00Z', updatedAt: '2026-12-02T00:00:00Z', upvotes: 2, answered: false, body: 'Body 8' },
    ],
    polls: [],
  })
})

test('parseDiscussions drops nodes that do not link to github.com or have no number, and categories with no list', () => {
  const body = { data: { repository: { qa: { nodes: [{ number: 1, title: 'x', url: 'javascript:alert(1)' }, node(0), { ...node(2), number: '2' }, null] }, polls: null } } }
  assert.deepEqual(parseDiscussions(body, ['qa', 'polls']), { qa: [] })
})

test('parseDiscussions returns null for an error response', () => {
  assert.equal(parseDiscussions({ errors: [{ message: 'Could not resolve to a node' }] }, ['qa']), null)
  assert.equal(parseDiscussions(null, ['qa']), null)
})

test('buildQuery asks for every category in one request', () => {
  const q = buildQuery(['qa', 'polls'])
  assert.match(q, /\$c0: ID!, \$c1: ID!/)
  assert.match(q, /qa: discussions\(first: \$n, categoryId: \$c0/)
  assert.match(q, /polls: discussions\(first: \$n, categoryId: \$c1/)
  assert.match(q, /number title url createdAt updatedAt upvoteCount isAnswered body/)
})

test('imagesToLinks turns remote images into links, Markdown and HTML alike', () => {
  assert.equal(imagesToLinks('See ![a fleet](https://github.com/user-attachments/assets/1.png) here'), 'See [a fleet](https://github.com/user-attachments/assets/1.png) here')
  assert.equal(imagesToLinks('![](https://x.test/a.png "t")'), '[Image](https://x.test/a.png)')
  assert.equal(imagesToLinks('<img width="300" alt="rack" src="https://github.com/user-attachments/assets/2.png" />'), '[rack](https://github.com/user-attachments/assets/2.png)')
  assert.equal(imagesToLinks('<img src="javascript:alert(1)">'), '')
  assert.equal(imagesToLinks('no images'), 'no images')
})

test('recentDiscussions makes no call without a token or any category ID', async () => {
  assert.equal(await recentDiscussions('RabinApps/kinhin', { qa: { id: 'DIC_x' } }, 3, ''), null)
  assert.equal(await recentDiscussions('RabinApps/kinhin', { qa: { id: '' } }, 3, 'token'), null)
})
