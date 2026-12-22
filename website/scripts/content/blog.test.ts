import assert from 'node:assert/strict'
import { test } from 'node:test'
import { BLOG_LIST_MARKER, blogDay, blogList, byline, longDate, publication, releaseDays, unpublishedNotice } from './blog.ts'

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

test('a release is dated by the day it was published in the blog time zone, and a draft release is not published', () => {
  const days = releaseDays([
    { tag_name: 'v0.0.1-beta-3', draft: false, published_at: '2026-10-25T00:01:25Z' },
    { tag_name: 'v0.0.1-beta-10', draft: true, published_at: null },
  ])
  assert.deepEqual([...days], [['v0.0.1-beta-3', '2026-10-24']])
  assert.equal(blogDay(new Date('2026-12-21T06:59:00Z')), '2026-12-20')
})

test('a dated post goes live on its day', () => {
  const none = new Map<string, string>()
  assert.deepEqual(publication({ date: '2026-12-21' }, '2026-12-20', none), { date: '2026-12-21', waiting: 'scheduled for 2026-12-21' })
  assert.deepEqual(publication({ date: '2026-12-21' }, '2026-12-21', none), { date: '2026-12-21' })
  assert.deepEqual(publication({ date: '2026-12-01', draft: true }, '2026-12-21', none), { date: '2026-12-01', waiting: 'draft: true' })
})

test('a release post waits for its release and takes its date', () => {
  const days = new Map([['v0.0.1-beta-9', '2026-12-04']])
  assert.deepEqual(publication({ release: 'v0.0.1-beta-9' }, '2026-12-20', days), { date: '2026-12-04' })
  assert.deepEqual(publication({ release: 'v0.0.1-beta-10' }, '2026-12-20', days), { waiting: 'waiting for release v0.0.1-beta-10' })
})

test('a post with no usable date is an error', () => {
  for (const data of [{}, { date: '2026-13-01' }, { date: '2026-02-30' }, { release: 'beta-9' }, { date: '2026-12-01', release: 'v0.0.1-beta-9' }]) {
    assert.ok(publication(data, '2026-12-20', new Map()).error, JSON.stringify(data))
  }
})

test('the byline carries the weekday, and says when there is no date yet', () => {
  assert.equal(byline('2026-12-04'), '_Friday, December 4, 2026 · Alex Rabin_')
  assert.equal(byline(undefined), '_Unreleased · Alex Rabin_')
})

test('a preview marks an unpublished post in the list and on its page', () => {
  const list = blogList([{ slug: 'beta-10', title: 'Ten', description: 'Soon.', date: '2026-12-20', unpublished: true }])
  assert.equal(list, '- **Not published yet: [Ten](/blog/beta-10)**\n  Soon.')
  assert.match(unpublishedNotice('waiting for release v0.0.1-beta-10'), /^:::warning\[Not published yet\]\n.*v0\.0\.1-beta-10\.\n:::$/)
})
