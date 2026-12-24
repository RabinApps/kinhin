import { type CategoryKey, community } from '../../community.config.ts'

/**
 * Starting a GitHub Discussions thread from kinhin.dev (/community/new). GitHub only lets a signed-in user open a discussion,
 * so the reader signs in with kinhin's GitHub App (Discussions: read and write, on RabinApps/kinhin only) and the thread is
 * posted as them, exactly as if they had used GitHub's form. worker.ts sends every /api/… request here, ahead of OpenNext.
 *
 * No server-side store: the reader's GitHub token lives in an AES-GCM-encrypted, HttpOnly cookie that only this Worker can
 * read, and expires with the token (GitHub App user tokens last 8 hours). The OAuth `state` is a second, short-lived
 * encrypted cookie. Posting requires the session cookie, a same-origin `Origin` and a JSON body (a cross-site form cannot
 * send one without a CORS preflight, which is never granted), and a per-user rate limit.
 *
 * Without GITHUB_APP_CLIENT_ID (a var in wrangler.jsonc), GITHUB_APP_CLIENT_SECRET and SESSION_KEY (Worker secrets) /api/me
 * says `posting: false`, the other endpoints answer 503 `not-configured`, and /community/new links to GitHub's own form
 * instead.
 */
export interface ApiEnv {
  GITHUB_APP_CLIENT_ID?: string
  GITHUB_APP_CLIENT_SECRET?: string
  /** 32 random bytes, base64: the AES-GCM key for the cookies. */
  SESSION_KEY?: string
  /** Workers Rate Limiting binding (wrangler.jsonc `ratelimits`): posts per GitHub user. */
  POST_LIMIT?: { limit(o: { key: string }): Promise<{ success: boolean }> }
}
type Fetch = typeof fetch
type Configured = ApiEnv & { GITHUB_APP_CLIENT_ID: string; GITHUB_APP_CLIENT_SECRET: string; SESSION_KEY: string }

export const SESSION_COOKIE = '__Host-kinhin_gh'
export const STATE_COOKIE = '__Host-kinhin_oauth'
const STATE_TTL = 600
const SESSION_TTL = 8 * 3600
export const TITLE_MAX = 256
export const BODY_MAX = 65536
const GITHUB = 'https://github.com'
const GRAPHQL = 'https://api.github.com/graphql'
const UA = 'kinhin.dev'

/** The categories anyone can post to from the site, by slug. */
export const postable = (): Map<string, { key: CategoryKey; id: string; name: string }> =>
  new Map(
    (Object.keys(community.categories) as CategoryKey[])
      .map((key) => ({ key, c: community.categories[key] as { id: string; slug: string; name: string; postable: boolean } }))
      .filter(({ c }) => c.postable && c.id)
      .map(({ key, c }) => [c.slug, { key, id: c.id, name: c.name }]),
  )

// ---- sealed cookies -------------------------------------------------------------------------------------------------------

const b64url = (b: Uint8Array) => btoa(String.fromCharCode(...b)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '')
const unb64url = (s: string) => Uint8Array.from(atob(s.replace(/-/g, '+').replace(/_/g, '/') + '==='.slice((s.length + 3) % 4)), (c) => c.charCodeAt(0))

async function aesKey(secret: string): Promise<CryptoKey> {
  const raw = Uint8Array.from(atob(secret), (c) => c.charCodeAt(0))
  if (raw.length !== 32) throw new Error('SESSION_KEY must be 32 bytes, base64')
  return crypto.subtle.importKey('raw', raw, 'AES-GCM', false, ['encrypt', 'decrypt'])
}

/** Encrypts `data` with a purpose and an expiry, so a state cookie can never pass as a session and neither outlives its time. */
export async function seal(secret: string, purpose: string, data: Record<string, unknown>, ttl: number, now = Date.now()): Promise<string> {
  const iv = crypto.getRandomValues(new Uint8Array(12))
  const plain = new TextEncoder().encode(JSON.stringify({ ...data, p: purpose, exp: Math.floor(now / 1000) + ttl }))
  const ct = new Uint8Array(await crypto.subtle.encrypt({ name: 'AES-GCM', iv }, await aesKey(secret), plain))
  const out = new Uint8Array(iv.length + ct.length)
  out.set(iv)
  out.set(ct, iv.length)
  return b64url(out)
}

/** The data `seal` encrypted, or null when it was tampered with, is for another purpose, or has expired. */
export async function unseal<T extends Record<string, unknown>>(secret: string, purpose: string, token: string | undefined, now = Date.now()): Promise<T | null> {
  if (!token) return null
  try {
    const raw = unb64url(token)
    const plain = await crypto.subtle.decrypt({ name: 'AES-GCM', iv: raw.slice(0, 12) }, await aesKey(secret), raw.slice(12))
    const data = JSON.parse(new TextDecoder().decode(plain)) as T & { p: string; exp: number }
    return data.p === purpose && data.exp > Math.floor(now / 1000) ? data : null
  } catch {
    return null
  }
}

export function readCookie(req: Request, name: string): string | undefined {
  for (const part of (req.headers.get('cookie') ?? '').split(';')) {
    const i = part.indexOf('=')
    if (i > 0 && part.slice(0, i).trim() === name) return part.slice(i + 1).trim()
  }
  return undefined
}
const cookie = (name: string, value: string, maxAge: number) => `${name}=${value}; Path=/; Secure; HttpOnly; SameSite=Lax; Max-Age=${maxAge}`

// ---- responses ------------------------------------------------------------------------------------------------------------

const json = (status: number, body: unknown, headers: Record<string, string> = {}) =>
  new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store', ...headers } })
const fail = (status: number, error: string, message?: string, headers?: Record<string, string>) => json(status, { error, ...(message ? { message } : {}) }, headers)
function redirect(location: string, cookies: string[] = []): Response {
  const h = new Headers({ location, 'cache-control': 'no-store' })
  for (const c of cookies) h.append('set-cookie', c)
  return new Response(null, { status: 302, headers: h })
}

/** Where to send the reader after signing in: a /community page on this site, nothing else (no open redirect). */
export function safeNext(next: string | null): string {
  return next && /^\/community(\/[a-z0-9-]+)?(\?[A-Za-z0-9=&_-]*)?$/.test(next) ? next : '/community/new'
}

const configured = (env: ApiEnv): env is Configured => !!(env.GITHUB_APP_CLIENT_ID && env.GITHUB_APP_CLIENT_SECRET && env.SESSION_KEY)

/** A same-origin request from a page of this site: browsers set `Origin` on every POST. */
const sameOrigin = (req: Request) => req.headers.get('origin') === new URL(req.url).origin

// ---- GitHub ---------------------------------------------------------------------------------------------------------------

async function graphql<T>(f: Fetch, token: string, query: string, variables: Record<string, unknown> = {}): Promise<{ status: number; data?: T; message?: string }> {
  const res = await f(GRAPHQL, {
    method: 'POST',
    headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json', 'user-agent': UA },
    body: JSON.stringify({ query, variables }),
  })
  if (!res.ok) return { status: res.status }
  const body = (await res.json()) as { data?: T; errors?: { message?: string }[] }
  if (body.errors?.length) return { status: 200, message: String(body.errors[0].message ?? 'GitHub refused the request').slice(0, 300) }
  return { status: 200, data: body.data }
}

// ---- endpoints ------------------------------------------------------------------------------------------------------------

async function login(req: Request, env: Configured): Promise<Response> {
  const url = new URL(req.url)
  const state = b64url(crypto.getRandomValues(new Uint8Array(16)))
  const sealed = await seal(env.SESSION_KEY, 'state', { s: state, next: safeNext(url.searchParams.get('next')) }, STATE_TTL)
  const authorize = new URL(`${GITHUB}/login/oauth/authorize`)
  authorize.searchParams.set('client_id', env.GITHUB_APP_CLIENT_ID)
  authorize.searchParams.set('redirect_uri', `${url.origin}/api/auth/callback`)
  authorize.searchParams.set('state', state)
  return redirect(authorize.toString(), [cookie(STATE_COOKIE, sealed, STATE_TTL)])
}

async function callback(req: Request, env: Configured, f: Fetch): Promise<Response> {
  const url = new URL(req.url)
  const clearState = cookie(STATE_COOKIE, '', 0)
  const failed = () => redirect('/community/new?error=signin', [clearState])
  const st = await unseal<{ s: string; next: string }>(env.SESSION_KEY, 'state', readCookie(req, STATE_COOKIE))
  const code = url.searchParams.get('code')
  if (!st || !code || url.searchParams.get('state') !== st.s) return failed()
  const res = await f(`${GITHUB}/login/oauth/access_token`, {
    method: 'POST',
    headers: { accept: 'application/json', 'content-type': 'application/json', 'user-agent': UA },
    body: JSON.stringify({ client_id: env.GITHUB_APP_CLIENT_ID, client_secret: env.GITHUB_APP_CLIENT_SECRET, code, redirect_uri: `${url.origin}/api/auth/callback` }),
  })
  const tok = res.ok ? ((await res.json()) as { access_token?: string; expires_in?: number }) : {}
  if (!tok.access_token) return failed()
  const me = await graphql<{ viewer: { login: string } }>(f, tok.access_token, 'query { viewer { login } }')
  if (!me.data?.viewer?.login) return failed()
  // A minute short of the token's own life, so the cookie never outlives it.
  const ttl = Math.max(60, Math.min(SESSION_TTL, tok.expires_in ?? SESSION_TTL) - 60)
  const session = await seal(env.SESSION_KEY, 'session', { t: tok.access_token, login: me.data.viewer.login }, ttl)
  return redirect(safeNext(st.next), [clearState, cookie(SESSION_COOKIE, session, ttl)])
}

type Session = { t: string; login: string }
const readSession = (req: Request, env: Configured) => unseal<Session>(env.SESSION_KEY, 'session', readCookie(req, SESSION_COOKIE))
const signedOut = () => fail(401, 'signed-out', 'Sign in with GitHub to post.', { 'set-cookie': cookie(SESSION_COOKIE, '', 0) })

/** Checks a new thread's fields; returns the category and trimmed text, or the reason it is refused. */
export function validateThread(input: unknown): { ok: true; category: { id: string; name: string }; title: string; body: string } | { ok: false; message: string } {
  const o = (input ?? {}) as Record<string, unknown>
  const category = typeof o.category === 'string' ? postable().get(o.category) : undefined
  if (!category) return { ok: false, message: 'Pick a category.' }
  const title = typeof o.title === 'string' ? o.title.trim() : ''
  if (!title) return { ok: false, message: 'Give the thread a title.' }
  if (title.length > TITLE_MAX) return { ok: false, message: `Keep the title under ${TITLE_MAX} characters.` }
  const body = typeof o.body === 'string' ? o.body.trim() : ''
  if (!body) return { ok: false, message: 'Write something in the body.' }
  if (body.length > BODY_MAX) return { ok: false, message: 'The body is too long.' }
  return { ok: true, category, title, body }
}

const CREATE = `mutation($repo: ID!, $cat: ID!, $title: String!, $body: String!) {
  createDiscussion(input: { repositoryId: $repo, categoryId: $cat, title: $title, body: $body }) { discussion { number url } }
}`

async function post(req: Request, env: Configured, f: Fetch): Promise<Response> {
  if (!sameOrigin(req)) return fail(403, 'cross-origin')
  if (!/^application\/json\b/i.test(req.headers.get('content-type') ?? '')) return fail(415, 'json-only')
  const s = await readSession(req, env)
  if (!s) return signedOut()
  let input: unknown
  try {
    const text = await req.text()
    if (text.length > BODY_MAX * 2) return fail(413, 'too-large', 'The body is too long.')
    input = JSON.parse(text)
  } catch {
    return fail(400, 'bad-json')
  }
  const v = validateThread(input)
  if (!v.ok) return fail(400, 'invalid', v.message)
  if (env.POST_LIMIT && !(await env.POST_LIMIT.limit({ key: s.login })).success) return fail(429, 'rate-limited', 'Too many threads at once: wait a minute and try again.')
  const r = await graphql<{ createDiscussion: { discussion: { number: number; url: string } } }>(f, s.t, CREATE, { repo: community.repoId, cat: v.category.id, title: v.title, body: v.body })
  if (r.status === 401) return signedOut()
  if (r.message) return fail(502, 'github', r.message)
  const d = r.data?.createDiscussion?.discussion
  if (!d) return fail(502, 'github', 'GitHub did not create the thread. Try again, or post on GitHub.')
  return json(201, { number: d.number, url: d.url, login: s.login })
}

const ROUTES = ['GET /api/auth/login', 'GET /api/auth/callback', 'POST /api/auth/logout', 'GET /api/me', 'POST /api/discussions']

/** Every /api/… request. `f` is the fetch that reaches GitHub (tests pass a stub). */
export async function handleApi(req: Request, env: ApiEnv, f: Fetch = fetch): Promise<Response> {
  const path = new URL(req.url).pathname.replace(/\/+$/, '')
  const route = `${req.method} ${path}`
  if (!ROUTES.includes(route)) return ROUTES.some((r) => r.endsWith(' ' + path)) ? fail(405, 'method') : fail(404, 'not-found')
  if (!configured(env)) {
    // /api/me is asked on every visit to /community/new: it says posting is off rather than failing (no console error).
    if (route === 'GET /api/me') return json(200, { login: null, posting: false })
    return route === 'GET /api/auth/login' ? redirect('/community/new?error=unavailable') : fail(503, 'not-configured')
  }
  switch (route) {
    case 'GET /api/auth/login':
      return login(req, env)
    case 'GET /api/auth/callback':
      return callback(req, env, f)
    case 'POST /api/auth/logout':
      return sameOrigin(req) ? new Response(null, { status: 204, headers: { 'set-cookie': cookie(SESSION_COOKIE, '', 0), 'cache-control': 'no-store' } }) : fail(403, 'cross-origin')
    case 'GET /api/me': {
      const s = await readSession(req, env)
      // Signed out is an ordinary answer, not an error: browsers log every 4xx in the console.
      return json(200, { login: s?.login ?? null, posting: true })
    }
    default:
      return post(req, env, f)
  }
}
