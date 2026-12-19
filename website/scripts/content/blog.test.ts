import assert from 'node:assert/strict'
import { test } from 'node:test'
import { BLOG_LIST_MARKER, blogList, longDate } from './blog.ts'

test('a date reads as a long English date with no time zone shift', () => {
  assert.equal(longDate('2026-12-18'), 'December 18, 2026')
  assert.equal(longDate('2026-10-11'), 'October 11, 2026')
})

test('posts list newest first, each with its own title and description', () => {
  const list = blogList([
    { slug: 'beta-2', title: 'Beta 2 title', description: 'Two.', date: '2026-10-16' },
    { slug: 'beta-10', title: 'Beta 10 title', description: 'Ten.', date: '2026-12-18' },
    { slug: 'beta-9', title: 'Beta 9 title', description: 'Nine.', date: '2026-12-04' },
  ])
  assert.equal(
    list,
    [
      '- **December 18, 2026: [Beta 10 title](/blog/beta-10)**\n  Ten.',
      '- **December 4, 2026: [Beta 9 title](/blog/beta-9)**\n  Nine.',
      '- **October 16, 2026: [Beta 2 title](/blog/beta-2)**\n  Two.',
    ].join('\n\n'),
  )
})

test('posts on the same day order by slug, so the list is stable', () => {
  const list = blogList([
    { slug: 'b', title: 'B', description: 'b.', date: '2026-12-01' },
    { slug: 'a', title: 'A', description: 'a.', date: '2026-12-01' },
  ])
  assert.ok(list.indexOf('/blog/a)') < list.indexOf('/blog/b)'))
})

test('the marker is the one the blog index carries', () => {
  assert.equal(BLOG_LIST_MARKER, '<!-- blog-posts -->')
})
