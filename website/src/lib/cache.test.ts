import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { test } from 'node:test'
import { CACHE, cacheControlFor, withCacheControl } from './cache.ts'

const html = 'text/html; charset=utf-8'

test('pages revalidate on every visit, replacing OpenNext’s one-year s-maxage', () => {
  for (const p of ['/', '/community', '/community/300', '/community/q-a', '/community/new', '/guide/quick-start', '/v0.0.1-beta-9/guide']) {
    assert.deepEqual(cacheControlFor(p, html), { override: CACHE.page }, p)
  }
  const res = withCacheControl(new Response('<p>', { headers: { 'content-type': html, 'cache-control': 's-maxage=31536000, stale-while-revalidate=2592000' } }), '/community/300')
  assert.equal(res.headers.get('cache-control'), CACHE.page)
})

test('the API is never cached, whatever it set', () => {
  for (const p of ['/api/me', '/api/discussions', '/api/auth/callback', '/api']) assert.deepEqual(cacheControlFor(p, 'application/json'), { override: CACHE.none }, p)
  assert.equal(withCacheControl(new Response('{}', { headers: { 'cache-control': 'public, max-age=60' } }), '/api/me').headers.get('cache-control'), 'no-store')
})

test('hashed build files are immutable; other files keep their own header or get an hour', () => {
  assert.deepEqual(cacheControlFor('/_next/static/chunks/app-1a2b.js', 'text/javascript'), { override: CACHE.immutable })
  const md = withCacheControl(new Response('# x', { headers: { 'content-type': 'text/markdown', 'cache-control': 'public, max-age=300, s-maxage=3600' } }), '/guide.md')
  assert.equal(md.headers.get('cache-control'), 'public, max-age=300, s-maxage=3600')
  assert.equal(withCacheControl(new Response('png', { headers: { 'content-type': 'image/png' } }), '/og.png').headers.get('cache-control'), CACHE.file)
  // OpenNext's year-long header on a prerendered route handler is replaced by the route's own.
  const llms = withCacheControl(new Response('x', { headers: { 'content-type': 'text/plain', 'cache-control': 's-maxage=3551, stale-while-revalidate=2592000' } }), '/llms.txt')
  assert.equal(llms.headers.get('cache-control'), CACHE.generated)
  // A redirect sets its own and is not HTML: kept.
  const moved = withCacheControl(new Response(null, { status: 301, headers: { location: '/x', 'cache-control': 'public, max-age=3600' } }), '/old')
  assert.equal(moved.headers.get('cache-control'), 'public, max-age=3600')
})

test('public/_headers gives static files the same rules', () => {
  const file = readFileSync(new URL('../../public/_headers', import.meta.url), 'utf8')
  const block = (path: string) => file.split(/\n(?=\S)/).find((b) => b.startsWith(path + '\n')) ?? ''
  assert.match(block('/*'), new RegExp(`Cache-Control: ${CACHE.file}`))
  assert.match(block('/_next/static/*'), /! Cache-Control\n\s+Cache-Control: public, max-age=31536000, immutable/)
})
