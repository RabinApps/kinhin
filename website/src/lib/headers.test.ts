import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { test } from 'node:test'
import { giscusCSP, headersFor, securityHeaders } from './headers.ts'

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

test('giscus is allowed on /community and blog posts only', () => {
  for (const p of ['/community', '/community/', '/blog/beta-6', '/blog/beta-6/']) {
    const csp = headersFor(p)['content-security-policy']
    assert.match(csp, /script-src 'self' 'unsafe-inline' https:\/\/giscus\.app;/, p)
    assert.match(csp, /style-src 'self' 'unsafe-inline' https:\/\/giscus\.app;/, p)
    assert.match(csp, /frame-src https:\/\/giscus\.app;/, p)
    assert.match(csp, /connect-src 'self';/, p)
  }
  for (const p of ['/', '/blog', '/blog/', '/guide/quick-start', '/cli/commands', '/communityx', '/v0.1.0-beta.6/blog/beta-6']) {
    assert.equal(headersFor(p)['content-security-policy'], securityHeaders['content-security-policy'], p)
    assert.doesNotMatch(headersFor(p)['content-security-policy'], /giscus/, p)
  }
})

test('the giscus pages keep every other header', () => {
  const { 'content-security-policy': _, ...rest } = headersFor('/community')
  const { 'content-security-policy': __, ...strict } = securityHeaders
  assert.deepEqual(rest, strict)
  assert.equal(giscusCSP.includes("frame-ancestors 'none'"), true)
})
