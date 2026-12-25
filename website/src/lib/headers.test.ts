import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { test } from 'node:test'
import { contactCSP, giscusCSP, headersFor, pageCSP, securityHeaders, withSecurityHeaders } from './headers.ts'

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
    assert.match(csp, /script-src 'self' 'unsafe-inline' https:\/\/giscus\.app;/, p)
    assert.match(csp, /style-src 'self' 'unsafe-inline' https:\/\/giscus\.app;/, p)
    assert.match(csp, /frame-src https:\/\/giscus\.app;/, p)
    assert.match(csp, /connect-src 'self';/, p)
  }
  for (const p of ['/', '/blog', '/blog/', '/guide/quick-start', '/cli/commands', '/communityx', '/community/q-a', '/community/general', '/community/newer', '/community/3/x', '/contactx', '/v0.1.0-beta.6/blog/beta-6', '/v0.1.0-beta.6/contact']) {
    assert.equal(headersFor(p)['content-security-policy'], pageCSP, p)
    assert.doesNotMatch(headersFor(p)['content-security-policy'], /giscus/, p)
  }
})

test('/contact allows Turnstile and nothing else', () => {
  for (const p of ['/contact', '/contact/']) assert.equal(headersFor(p)['content-security-policy'], contactCSP, p)
  assert.match(contactCSP, /script-src 'self' 'unsafe-inline' https:\/\/challenges\.cloudflare\.com;/)
  assert.match(contactCSP, /frame-src https:\/\/challenges\.cloudflare\.com;/)
  assert.match(contactCSP, /connect-src 'self';/)
  assert.doesNotMatch(contactCSP.replaceAll('https://challenges.cloudflare.com', ''), /https?:/)
})

test('every other page allows no third-party origin, like static files', () => {
  assert.equal(pageCSP, securityHeaders['content-security-policy'])
  assert.doesNotMatch(pageCSP, /https?:|frame-src/)
  assert.doesNotMatch(giscusCSP, /supdesk|cloudflare/)
})

test('pages keep every other header', () => {
  const { 'content-security-policy': _, ...strict } = securityHeaders
  for (const p of ['/', '/community', '/contact']) {
    const { 'content-security-policy': __, ...rest } = headersFor(p)
    assert.deepEqual(rest, strict, p)
  }
  assert.equal(giscusCSP.includes("frame-ancestors 'none'"), true)
  assert.equal(pageCSP.includes("frame-ancestors 'none'"), true)
  assert.equal(contactCSP.includes("frame-ancestors 'none'"), true)
})
