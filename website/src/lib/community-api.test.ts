import assert from 'node:assert/strict'
import { test } from 'node:test'
import { community } from '../../community.config.ts'
import { type ApiEnv, SESSION_COOKIE, STATE_COOKIE, handleApi, postable, safeNext, seal, unseal, validateThread } from './community-api.ts'

const KEY = btoa(String.fromCharCode(...new Uint8Array(32).map((_, i) => i + 1)))
const env: ApiEnv = { GITHUB_APP_CLIENT_ID: 'Iv1.test', GITHUB_APP_CLIENT_SECRET: 'shh', SESSION_KEY: KEY }
const ORIGIN = 'https://kinhin.dev'
const req = (path: string, init: RequestInit & { cookie?: string } = {}) => {
  const headers = new Headers(init.headers)
  if (init.cookie) headers.set('cookie', init.cookie)
  return new Request(ORIGIN + path, { ...init, headers })
}
/** The `name=value` of a Set-Cookie the response sets. */
const setCookie = (res: Response, name: string) => res.headers.getSetCookie().find((c) => c.startsWith(name + '='))
const sessionCookie = async (login = 'mira', token = 'ghu_token', ttl = 3600) => `${SESSION_COOKIE}=${await seal(KEY, 'session', { t: token, login }, ttl)}`
const noFetch = (async () => {
  throw new Error('no network in tests')
}) as typeof fetch

test('sealed cookies round-trip, and refuse tampering, another purpose and expiry', async () => {
  const s = await seal(KEY, 'session', { t: 'x', login: 'mira' }, 60)
  assert.deepEqual((await unseal(KEY, 'session', s))?.login, 'mira')
  assert.equal(await unseal(KEY, 'state', s), null)
  const flipped = s.slice(0, -2) + (s.at(-2) === 'A' ? 'B' : 'A') + s.at(-1)
  assert.equal(await unseal(KEY, 'session', flipped), null)
  assert.equal(await unseal(KEY, 'session', s, Date.now() + 61_000), null)
  const other = btoa(String.fromCharCode(...new Uint8Array(32).fill(9)))
  assert.equal(await unseal(other, 'session', s), null)
  assert.equal(await unseal(KEY, 'session', undefined), null)
  assert.equal(await unseal(KEY, 'session', 'not base64 at all!'), null)
})

test('only /community pages are a place to return to after signing in', () => {
  assert.equal(safeNext('/community/new?category=q-a'), '/community/new?category=q-a')
  assert.equal(safeNext('/community/300'), '/community/300')
  for (const bad of [null, '', 'https://evil.example/', '//evil.example', '/community/../admin', '/guide', '/community/new?x=<script>', '/\\evil.example']) {
    assert.equal(safeNext(bad), '/community/new', String(bad))
  }
})

test('postable categories: not Announcements (maintainers) nor Polls (GitHub’s own form)', () => {
  assert.deepEqual([...postable().keys()].sort(), ['developers', 'general', 'q-a', 'show-and-tell'])
})

test('a new thread needs a postable category, a title and a body, within limits', () => {
  assert.equal(validateThread({ category: 'q-a', title: '  Hi  ', body: ' text ' }).ok, true)
  const v = validateThread({ category: 'q-a', title: '  Hi  ', body: ' text ' })
  assert.ok(v.ok && v.title === 'Hi' && v.body === 'text' && v.category.id === community.categories.qa.id)
  for (const bad of [null, {}, { category: 'announcements', title: 't', body: 'b' }, { category: 'polls', title: 't', body: 'b' }, { category: 'q-a', title: ' ', body: 'b' }, { category: 'q-a', title: 'x'.repeat(257), body: 'b' }, { category: 'q-a', title: 't', body: '' }, { category: 'q-a', title: 't', body: 'x'.repeat(65537) }, { category: 'q-a', title: 1, body: 'b' }]) {
    assert.equal(validateThread(bad).ok, false, JSON.stringify(bad)?.slice(0, 80))
  }
})

test('without the GitHub App secrets, the API says so and sign-in goes back to the form', async () => {
  const me = await handleApi(req('/api/me'), {})
  assert.equal(me.status, 200)
  assert.deepEqual(await me.json(), { login: null, posting: false })
  assert.equal((await handleApi(req('/api/discussions', { method: 'POST' }), {})).status, 503)
  const login = await handleApi(req('/api/auth/login'), {})
  assert.equal(login.status, 302)
  assert.equal(login.headers.get('location'), '/community/new?error=unavailable')
})

test('unknown paths are 404 and wrong methods 405, every answer no-store', async () => {
  const a = await handleApi(req('/api/nope'), env)
  assert.equal(a.status, 404)
  const b = await handleApi(req('/api/discussions'), env)
  assert.equal(b.status, 405)
  assert.equal(b.headers.get('cache-control'), 'no-store')
})

test('sign-in: login sets a state cookie and sends the reader to GitHub; the callback checks it and sets the session', async () => {
  const login = await handleApi(req('/api/auth/login?next=/community/new?category=q-a'), env)
  assert.equal(login.status, 302)
  const to = new URL(login.headers.get('location')!)
  assert.equal(to.origin + to.pathname, 'https://github.com/login/oauth/authorize')
  assert.equal(to.searchParams.get('client_id'), 'Iv1.test')
  assert.equal(to.searchParams.get('redirect_uri'), `${ORIGIN}/api/auth/callback`)
  const state = to.searchParams.get('state')!
  const stateCookie = setCookie(login, STATE_COOKIE)!
  assert.match(stateCookie, /; Path=\/; Secure; HttpOnly; SameSite=Lax; Max-Age=600$/)

  const calls: string[] = []
  const github = (async (url: string, init?: RequestInit) => {
    calls.push(url)
    if (url.endsWith('/access_token')) {
      const body = JSON.parse(String(init?.body))
      assert.equal(body.client_secret, 'shh')
      assert.equal(body.code, 'abc')
      return Response.json({ access_token: 'ghu_new', expires_in: 28800 })
    }
    assert.equal(new Headers(init?.headers).get('authorization'), 'Bearer ghu_new')
    return Response.json({ data: { viewer: { login: 'mira' } } })
  }) as typeof fetch
  const cookie = stateCookie.split(';')[0]

  // A state that does not match the cookie's is refused before GitHub is called.
  const forged = await handleApi(req(`/api/auth/callback?code=abc&state=other`, { cookie }), env, github)
  assert.equal(forged.headers.get('location'), '/community/new?error=signin')
  assert.equal(calls.length, 0)

  const ok = await handleApi(req(`/api/auth/callback?code=abc&state=${state}`, { cookie }), env, github)
  assert.equal(ok.status, 302)
  assert.equal(ok.headers.get('location'), '/community/new?category=q-a')
  const session = setCookie(ok, SESSION_COOKIE)!
  assert.match(session, /Max-Age=28740$/)
  assert.match(setCookie(ok, STATE_COOKIE)!, /Max-Age=0$/)
  const me = await handleApi(req('/api/me', { cookie: session.split(';')[0] }), env)
  assert.deepEqual(await me.json(), { login: 'mira', posting: true })
  assert.deepEqual(await (await handleApi(req('/api/me'), env)).json(), { login: null, posting: true })
})

test('posting needs a same-origin JSON request and a session', async () => {
  const cookie = await sessionCookie()
  const body = JSON.stringify({ category: 'q-a', title: 'Hi', body: 'text' })
  const json = { 'content-type': 'application/json' }
  assert.equal((await handleApi(req('/api/discussions', { method: 'POST', body, cookie, headers: { ...json, origin: 'https://evil.example' } }), env, noFetch)).status, 403)
  assert.equal((await handleApi(req('/api/discussions', { method: 'POST', body, cookie, headers: json }), env, noFetch)).status, 403)
  assert.equal((await handleApi(req('/api/discussions', { method: 'POST', body, cookie, headers: { origin: ORIGIN, 'content-type': 'text/plain' } }), env, noFetch)).status, 415)
  const out = await handleApi(req('/api/discussions', { method: 'POST', body, headers: { ...json, origin: ORIGIN } }), env, noFetch)
  assert.equal(out.status, 401)
  const bad = await handleApi(req('/api/discussions', { method: 'POST', body: JSON.stringify({ category: 'announcements', title: 'x', body: 'y' }), cookie, headers: { ...json, origin: ORIGIN } }), env, noFetch)
  assert.equal(bad.status, 400)
  assert.equal((await bad.json()).message, 'Pick a category.')
})

test('posting creates the discussion as the reader, within the rate limit', async () => {
  const cookie = await sessionCookie('mira', 'ghu_mira')
  let sent: { query: string; variables: Record<string, string> } | undefined
  const github = (async (_url: string, init?: RequestInit) => {
    assert.equal(new Headers(init?.headers).get('authorization'), 'Bearer ghu_mira')
    sent = JSON.parse(String(init?.body))
    return Response.json({ data: { createDiscussion: { discussion: { number: 321, url: 'https://github.com/RabinApps/kinhin/discussions/321' } } } })
  }) as typeof fetch
  const headers = { 'content-type': 'application/json', origin: ORIGIN }
  const body = JSON.stringify({ category: 'show-and-tell', title: ' My fleet ', body: 'Three Macs.' })
  const res = await handleApi(req('/api/discussions', { method: 'POST', body, cookie, headers }), env, github)
  assert.equal(res.status, 201)
  assert.deepEqual(await res.json(), { number: 321, url: 'https://github.com/RabinApps/kinhin/discussions/321', login: 'mira' })
  assert.match(sent!.query, /createDiscussion/)
  assert.deepEqual(sent!.variables, { repo: community.repoId, cat: community.categories.showAndTell.id, title: 'My fleet', body: 'Three Macs.' })

  const keys: string[] = []
  const limited = await handleApi(req('/api/discussions', { method: 'POST', body, cookie, headers }), { ...env, POST_LIMIT: { limit: async ({ key }) => (keys.push(key), { success: false }) } }, github)
  assert.equal(limited.status, 429)
  assert.deepEqual(keys, ['mira'])
})

test('GitHub refusing the token signs the reader out; its errors come back readable', async () => {
  const cookie = await sessionCookie()
  const headers = { 'content-type': 'application/json', origin: ORIGIN }
  const body = JSON.stringify({ category: 'general', title: 't', body: 'b' })
  const expired = await handleApi(req('/api/discussions', { method: 'POST', body, cookie, headers }), env, (async () => new Response('', { status: 401 })) as typeof fetch)
  assert.equal(expired.status, 401)
  assert.match(setCookie(expired, SESSION_COOKIE)!, /Max-Age=0$/)
  const refused = await handleApi(req('/api/discussions', { method: 'POST', body, cookie, headers }), env, (async () => Response.json({ errors: [{ message: 'Resource not accessible by integration' }] })) as typeof fetch)
  assert.equal(refused.status, 502)
  assert.equal((await refused.json()).message, 'Resource not accessible by integration')
})

test('signing out clears the session, from this site only', async () => {
  const out = await handleApi(req('/api/auth/logout', { method: 'POST', headers: { origin: ORIGIN } }), env)
  assert.equal(out.status, 204)
  assert.match(setCookie(out, SESSION_COOKIE)!, /Max-Age=0$/)
  assert.equal((await handleApi(req('/api/auth/logout', { method: 'POST', headers: { origin: 'https://evil.example' } }), env)).status, 403)
})
