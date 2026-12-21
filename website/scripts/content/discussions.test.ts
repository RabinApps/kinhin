import assert from 'node:assert/strict'
import { test } from 'node:test'
import { buildQuery, parseDiscussions, recentDiscussions } from './discussions.ts'

const node = (n: number, extra: object = {}) => ({ title: `T${n}`, url: `https://github.com/RabinApps/kinhin/discussions/${n}`, createdAt: '2026-12-01T00:00:00Z', author: { login: 'mira' }, comments: { totalCount: n }, ...extra })

test('parseDiscussions maps each aliased category to its threads', () => {
  const body = { data: { repository: { qa: { nodes: [node(7), node(8, { author: null })] }, polls: { nodes: [] } } } }
  assert.deepEqual(parseDiscussions(body, ['qa', 'polls']), {
    qa: [
      { title: 'T7', url: 'https://github.com/RabinApps/kinhin/discussions/7', author: 'mira', comments: 7, createdAt: '2026-12-01T00:00:00Z' },
      { title: 'T8', url: 'https://github.com/RabinApps/kinhin/discussions/8', author: null, comments: 8, createdAt: '2026-12-01T00:00:00Z' },
    ],
    polls: [],
  })
})

test('parseDiscussions drops nodes that do not link to github.com, and categories with no list', () => {
  const body = { data: { repository: { qa: { nodes: [{ title: 'x', url: 'javascript:alert(1)' }, null] }, polls: null } } }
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
})

test('recentDiscussions makes no call without a token or any category ID', async () => {
  assert.equal(await recentDiscussions('RabinApps/kinhin', { qa: { id: 'DIC_x' } }, 3, ''), null)
  assert.equal(await recentDiscussions('RabinApps/kinhin', { qa: { id: '' } }, 3, 'token'), null)
})
