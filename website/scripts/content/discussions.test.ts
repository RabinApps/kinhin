import assert from 'node:assert/strict'
import { test } from 'node:test'
import { parseDiscussions, recentDiscussions } from './discussions.ts'

test('parseDiscussions maps the GraphQL nodes', () => {
  const body = {
    data: {
      repository: {
        discussions: {
          nodes: [
            { title: 'Show and tell', url: 'https://github.com/RabinApps/kinhin/discussions/7', createdAt: '2026-12-01T00:00:00Z', author: { login: 'mira' }, comments: { totalCount: 3 } },
            { title: 'Ghost author', url: 'https://github.com/RabinApps/kinhin/discussions/8', createdAt: '2026-12-02T00:00:00Z', author: null, comments: { totalCount: 0 } },
          ],
        },
      },
    },
  }
  assert.deepEqual(parseDiscussions(body), [
    { title: 'Show and tell', url: 'https://github.com/RabinApps/kinhin/discussions/7', author: 'mira', comments: 3, createdAt: '2026-12-01T00:00:00Z' },
    { title: 'Ghost author', url: 'https://github.com/RabinApps/kinhin/discussions/8', author: null, comments: 0, createdAt: '2026-12-02T00:00:00Z' },
  ])
})

test('parseDiscussions drops nodes that do not link to github.com', () => {
  const body = { data: { repository: { discussions: { nodes: [{ title: 'x', url: 'javascript:alert(1)' }, null] } } } }
  assert.deepEqual(parseDiscussions(body), [])
})

test('parseDiscussions returns null for an error response', () => {
  assert.equal(parseDiscussions({ errors: [{ message: 'Could not resolve to a node' }] }), null)
  assert.equal(parseDiscussions(null), null)
})

test('recentDiscussions makes no call without a token or a category', async () => {
  assert.equal(await recentDiscussions('RabinApps/kinhin', 'DIC_x', 5, ''), null)
  assert.equal(await recentDiscussions('RabinApps/kinhin', '', 5, 'token'), null)
})
