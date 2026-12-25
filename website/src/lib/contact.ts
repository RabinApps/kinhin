/**
 * The contact form's server side: `submitContact`, which the /contact page's server action calls, and the pieces it is made of.
 *
 * A message goes: browser → the server action (in the site's Worker) → Cloudflare Turnstile's siteverify → SupDesk's REST API. SupDesk's API
 * is server-to-server only (a secret key, no CORS) and does no spam checking of its own, so everything a public form needs
 * happens here: field limits, a honeypot, the Turnstile check and a per-IP rate limit.
 *
 * SupDesk takes the message in two calls. `POST /v1/messages` with a body would post that body as if the team wrote it (and
 * email it to the reader), so the thread is created without one, then the reader's text is added as an `end_user` message,
 * which is what notifies the team. Both calls are idempotent on the form's request id: a retry finds the same thread.
 */

/** The limits SupDesk's own contact form uses (PORTAL_FIELD_LIMITS in SupDesk). The form sets the same `maxLength`s. */
export const LIMITS = { name: 100, email: 254, subject: 200, message: 5000 } as const
export const DEFAULT_SUBJECT = 'Contact from kinhin.dev'
export const SUPDESK_API = 'https://api.supdesk.app/v1'
export const SITEVERIFY = 'https://challenges.cloudflare.com/turnstile/v0/siteverify'

export interface ContactMessage {
  name: string
  email: string
  subject: string
  message: string
  /** The Turnstile token from the widget. */
  token: string
  /** A UUID the form makes once, so a retried send lands on the same SupDesk thread. */
  requestId: string
}
export type FieldErrors = Partial<Record<'name' | 'email' | 'subject' | 'message', string>>
export type Parsed = { ok: true; value: ContactMessage } | { ok: false; fields: FieldErrors } | { ok: 'spam' }

const str = (v: unknown) => (typeof v === 'string' ? v.trim() : '')
// Deliberately loose: one @, something on each side, a dot in the domain, no spaces. SupDesk checks again.
const EMAIL = /^[^\s@]+@[^\s@.]+(\.[^\s@.]+)+$/
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

/** Checks a request body. A filled honeypot (`website`, hidden from people) is spam: the route answers as if it was sent. */
export function parseContact(body: unknown): Parsed {
  const b = (body && typeof body === 'object' ? body : {}) as Record<string, unknown>
  if (str(b.website)) return { ok: 'spam' }
  const v = { name: str(b.name), email: str(b.email).toLowerCase(), subject: str(b.subject), message: str(b.message), token: str(b.token), requestId: str(b.requestId) }
  const fields: FieldErrors = {}
  if (v.name.length > LIMITS.name) fields.name = `Keep your name under ${LIMITS.name} characters.`
  if (!v.email) fields.email = 'Enter an email address we can reply to.'
  else if (v.email.length > LIMITS.email || !EMAIL.test(v.email)) fields.email = 'Enter an email address we can reply to.'
  if (v.subject.length > LIMITS.subject) fields.subject = `Keep the subject under ${LIMITS.subject} characters.`
  if (!v.message) fields.message = 'Write your message.'
  else if (v.message.length > LIMITS.message) fields.message = `Keep your message under ${LIMITS.message} characters.`
  if (Object.keys(fields).length) return { ok: false, fields }
  // The token and request id come from the page's own script, not from the reader: missing ones are not a field error.
  if (!v.token || v.token.length > 2048 || !UUID.test(v.requestId)) return { ok: false, fields: {} }
  return { ok: true, value: v }
}

type Fetch = (input: string, init?: RequestInit) => Promise<Response>

/** Hostnames a Turnstile token may come from: the site, dev, and the pull-request previews on workers.dev. */
export function allowedHostname(hostname: string, extra: readonly string[] = []): boolean {
  const h = hostname.toLowerCase()
  return h === 'kinhin.dev' || h === 'dev.kinhin.dev' || h.endsWith('.workers.dev') || extra.includes(h)
}

/**
 * Asks Turnstile whether `token` is good. It must pass, be for the `contact` action, and come from one of our hostnames
 * (`extraHosts` adds localhost in development). Cloudflare's test secrets answer `example.com`, so with one of those the
 * hostname is not checked. Tokens are single-use: the form gets a new one before each send.
 */
export async function verifyTurnstile(
  fetchFn: Fetch,
  o: { secret: string; token: string; ip?: string | null; extraHosts?: readonly string[] },
): Promise<boolean> {
  const form = new FormData()
  form.set('secret', o.secret)
  form.set('response', o.token)
  if (o.ip) form.set('remoteip', o.ip)
  let r: Response
  try {
    r = await fetchFn(SITEVERIFY, { method: 'POST', body: form })
  } catch {
    return false
  }
  if (!r.ok) return false
  const out = (await r.json().catch(() => ({}))) as { success?: boolean; hostname?: string; action?: string }
  if (out.success !== true) return false
  if (out.action && out.action !== 'contact') return false
  const testing = /^[123]x0+AA$/.test(o.secret)
  return testing || allowedHostname(out.hostname ?? '', o.extraHosts)
}

/** What went wrong talking to SupDesk, for the route to answer with and to log (never the reader's text or address). */
export type SendResult = { ok: true; threadId: string } | { ok: false; status: number; code: string }

async function supdeskError(r: Response): Promise<SendResult> {
  const body = (await r.json().catch(() => ({}))) as { error?: { code?: string } }
  return { ok: false, status: r.status, code: body.error?.code ?? 'unknown' }
}

/** Creates the SupDesk thread (no body, no email to the reader) and adds the reader's message to it. */
export async function sendToSupDesk(fetchFn: Fetch, apiKey: string, m: ContactMessage, base = SUPDESK_API): Promise<SendResult> {
  const headers = { authorization: `Bearer ${apiKey}`, 'content-type': 'application/json' }
  const thread = {
    email: m.email,
    ...(m.name ? { name: m.name } : {}),
    subject: m.subject || DEFAULT_SUBJECT,
    external_id: `kinhin-contact:${m.requestId}`,
    notify: false,
  }
  try {
    const t = await fetchFn(`${base}/messages`, { method: 'POST', headers: { ...headers, 'idempotency-key': `thread-${m.requestId}` }, body: JSON.stringify(thread) })
    if (!t.ok) return supdeskError(t)
    const id = ((await t.json().catch(() => ({}))) as { data?: { id?: string } }).data?.id
    if (!id) return { ok: false, status: 502, code: 'no_thread_id' }
    const msg = await fetchFn(`${base}/messages/${encodeURIComponent(id)}/messages`, {
      method: 'POST',
      headers: { ...headers, 'idempotency-key': `message-${m.requestId}` },
      body: JSON.stringify({ body: m.message, sender: 'end_user' }),
    })
    if (!msg.ok) return supdeskError(msg)
    return { ok: true, threadId: id }
  } catch {
    return { ok: false, status: 502, code: 'network' }
  }
}

/** What the form gets back. `fields` holds a message per bad field (empty when the page's own data was wrong). */
export type ContactResult =
  | { ok: true }
  | { ok: false; error: 'invalid'; fields: FieldErrors }
  | { ok: false; error: 'challenge' | 'rate_limited' | 'unavailable' }

/** Maps a failed SupDesk call to the reader's answer: their limit becomes "try again in a minute", anything else "unavailable". */
export const resultForSendFailure = (r: Extract<SendResult, { ok: false }>): ContactResult =>
  r.status === 429 ? { ok: false, error: 'rate_limited' } : { ok: false, error: 'unavailable' }

interface RateLimiter {
  limit(o: { key: string }): Promise<{ success: boolean }>
}
/** The Worker bindings `submitContact` reads (wrangler.jsonc, and `wrangler secret put` for the two secrets). */
export interface ContactEnv {
  /** An integration key with the `write` scope for kinhin's SupDesk project. */
  SUPDESK_API_KEY?: string
  /** The secret of the Turnstile widget whose site key is in community.config.ts. */
  TURNSTILE_SECRET_KEY?: string
  /** A rate-limit binding: a few sends a minute per IP address. */
  CONTACT_LIMIT?: RateLimiter
  /** `local` lets tokens solved on localhost through (`wrangler dev`, .dev.vars.example). */
  SITE_ENV?: string
}

/**
 * Checks a message and sends it: honeypot and fields, the rate limit, Turnstile, then SupDesk. The server action
 * (src/app/contact/actions.ts) calls it with the Worker's bindings and the reader's IP. Missing secrets answer `unavailable`,
 * and the form says it could not send.
 */
export async function submitContact(input: unknown, env: ContactEnv, ip: string | null, fetchFn: Fetch = fetch): Promise<ContactResult> {
  const parsed = parseContact(input)
  // A bot filled the hidden field: answer as if it worked, send nothing.
  if (parsed.ok === 'spam') return { ok: true }
  if (!parsed.ok) return { ok: false, error: 'invalid', fields: parsed.fields }
  const m = parsed.value

  if (!env.SUPDESK_API_KEY || !env.TURNSTILE_SECRET_KEY) {
    console.error('contact: SUPDESK_API_KEY or TURNSTILE_SECRET_KEY is not set')
    return { ok: false, error: 'unavailable' }
  }
  if (env.CONTACT_LIMIT && !(await env.CONTACT_LIMIT.limit({ key: ip ?? 'unknown' })).success) return { ok: false, error: 'rate_limited' }

  const extraHosts = env.SITE_ENV === 'local' ? ['localhost', '127.0.0.1'] : []
  if (!(await verifyTurnstile(fetchFn, { secret: env.TURNSTILE_SECRET_KEY, token: m.token, ip, extraHosts }))) return { ok: false, error: 'challenge' }

  const sent = await sendToSupDesk(fetchFn, env.SUPDESK_API_KEY, m)
  if (!sent.ok) {
    console.error(`contact: SupDesk answered ${sent.status} ${sent.code}`)
    return resultForSendFailure(sent)
  }
  return { ok: true }
}
