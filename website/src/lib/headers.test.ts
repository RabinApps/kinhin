import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { test } from 'node:test'
import { giscusCSP, headersFor, pageCSP, securityHeaders, withSecurityHeaders } from './headers.ts'

/** The `/*` block of public/_headers as { lowercase name: value }. */
function staticHeaders(): Record<string, string> {
  const out: Record<string, string> = {}
  let inAll = false
  for (const line of readFileSync(new URL('../../public/_headers', import.meta.url), 'utf8').split('\n')) {
    if (line.startsWith('#') || line.trim() === '') continue
    if (!line.startsWith(' ')) {
      inAll = line.trim() === '/*'
      continue
    }
    if (!inAll) continue
    const i = line.indexOf(':')
    out[line.slice(0, i).trim().toLowerCase()] = line.slice(i + 1).trim()
  }
  return out
}

test('public/_headers carries every security header the middleware sends, with the same values', () => {
  const files = staticHeaders()
  for (const [name, value] of Object.entries(securityHeaders)) assert.equal(files[name], value, name)
})

test('a response gets every security header it lacks and keeps its own', async () => {
  const bare = withSecurityHeaders(new Response('not here', { status: 404 }))
  assert.equal(bare.status, 404)
  assert.equal(await bare.text(), 'not here')
  for (const [name, value] of Object.entries(securityHeaders)) assert.equal(bare.headers.get(name), value, name)

  const policy = "script-src 'none'; sandbox;"
  const own = withSecurityHeaders(new Response(null, { headers: { 'content-security-policy': policy } }))
  assert.equal(own.headers.get('content-security-policy'), policy)

  // A redirect's headers are immutable; it is copied, not changed.
  assert.equal(withSecurityHeaders(Response.redirect('https://kinhin.dev/')).headers.get('x-frame-options'), 'DENY')
})

test('giscus is allowed on /community, its thread pages, /community/new and blog posts only', () => {
  for (const p of ['/community', '/community/', '/community/300', '/community/300/', '/community/new', '/blog/beta-6', '/blog/beta-6/']) {
    const csp = headersFor(p)['content-security-policy']
    assert.match(csp, /script-src 'self' 'unsafe-inline' https:\/\/giscus\.app https:\/\/kinhin\.supdesk\.app;/, p)
    assert.match(csp, /style-src 'self' 'unsafe-inline' https:\/\/giscus\.app;/, p)
    assert.match(csp, /frame-src https:\/\/giscus\.app https:\/\/kinhin\.supdesk\.app;/, p)
    assert.match(csp, /connect-src 'self';/, p)
  }
  for (const p of ['/', '/blog', '/blog/', '/guide/quick-start', '/cli/commands', '/communityx', '/community/q-a', '/community/general', '/community/newer', '/community/3/x', '/contact', '/v0.1.0-beta.6/blog/beta-6']) {
    assert.equal(headersFor(p)['content-security-policy'], pageCSP, p)
    assert.doesNotMatch(headersFor(p)['content-security-policy'], /giscus/, p)
  }
})

test('every page allows SupDesk (chat on click, the contact form) and nothing else; static files stay strict', () => {
  assert.match(pageCSP, /script-src 'self' 'unsafe-inline' https:\/\/kinhin\.supdesk\.app;/)
  assert.match(pageCSP, /frame-src https:\/\/kinhin\.supdesk\.app;/)
  assert.match(pageCSP, /style-src 'self' 'unsafe-inline';/)
  assert.match(pageCSP, /connect-src 'self';/)
  assert.doesNotMatch(pageCSP.replaceAll('https://kinhin.supdesk.app', ''), /https?:/)
  assert.doesNotMatch(securityHeaders['content-security-policy'], /supdesk|giscus|frame-src/)
})

test('pages keep every other header', () => {
  const { 'content-security-policy': _, ...strict } = securityHeaders
  for (const p of ['/', '/community', '/contact']) {
    const { 'content-security-policy': __, ...rest } = headersFor(p)
    assert.deepEqual(rest, strict, p)
  }
  assert.equal(giscusCSP.includes("frame-ancestors 'none'"), true)
  assert.equal(pageCSP.includes("frame-ancestors 'none'"), true)
})
