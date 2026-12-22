import assert from 'node:assert/strict'
import { test } from 'node:test'
import { DEFAULT_SUBJECT, LIMITS, SITEVERIFY, allowedHostname, parseContact, resultForSendFailure, sendToSupDesk, submitContact, verifyTurnstile } from './contact.ts'

const ID = '0f8fad5b-d9cb-469f-a165-70867728950e'
const good = { name: ' Mira ', email: ' Mira@Example.com ', subject: '', message: ' Hello ', token: 'tok', requestId: ID, website: '' }

test('a good message is trimmed, and the email lowercased', () => {
  const p = parseContact(good)
  assert.equal(p.ok, true)
  if (p.ok !== true) return
  assert.deepEqual(p.value, { name: 'Mira', email: 'mira@example.com', subject: '', message: 'Hello', token: 'tok', requestId: ID })
})

test('each field has its limit and its message', () => {
  const over = (n: number) => 'x'.repeat(n + 1)
  const p = parseContact({ ...good, name: over(LIMITS.name), subject: over(LIMITS.subject), message: over(LIMITS.message) })
  assert.equal(p.ok, false)
  if (p.ok !== false) return
  assert.deepEqual(Object.keys(p.fields).sort(), ['message', 'name', 'subject'])
  for (const email of ['', 'mira', 'mira@', '@example.com', 'mira@example', 'mi ra@example.com', `${'a'.repeat(250)}@example.com`]) {
    const e = parseContact({ ...good, email })
    assert.equal(e.ok, false, email)
    if (e.ok === false) assert.match(e.fields.email ?? '', /email address/, email)
  }
  const blank = parseContact({ ...good, message: '   ' })
  assert.equal(blank.ok === false && blank.fields.message, 'Write your message.')
  // Exactly at the limits is fine.
  assert.equal(parseContact({ ...good, name: 'x'.repeat(LIMITS.name), message: 'x'.repeat(LIMITS.message) }).ok, true)
})

test('a filled honeypot is spam; a missing token or request id is refused without field errors', () => {
  assert.deepEqual(parseContact({ ...good, website: 'https://spam.example' }), { ok: 'spam' })
  assert.deepEqual(parseContact({ ...good, token: '' }), { ok: false, fields: {} })
  assert.deepEqual(parseContact({ ...good, requestId: 'not-a-uuid' }), { ok: false, fields: {} })
  assert.equal(parseContact(null).ok, false)
  assert.equal(parseContact({ ...good, email: 42 }).ok, false)
})

/** A fetch that records each call and answers with the next queued response. */
function fakeFetch(...answers: (Response | Error)[]) {
  const calls: { url: string; init?: RequestInit }[] = []
  const fn = async (url: string, init?: RequestInit) => {
    calls.push({ url, init })
    const a = answers.shift()
    if (!a) throw new Error('unexpected fetch')
    if (a instanceof Error) throw a
    return a
  }
  return { fn, calls }
}
const json = (body: unknown, status = 200) => Response.json(body, { status })

test('Turnstile: success for the contact action on one of our hostnames', async () => {
  const f = fakeFetch(json({ success: true, hostname: 'kinhin.dev', action: 'contact' }))
  assert.equal(await verifyTurnstile(f.fn, { secret: 'real-secret', token: 'tok', ip: '203.0.113.9' }), true)
  assert.equal(f.calls[0].url, SITEVERIFY)
  const form = f.calls[0].init?.body as FormData
  assert.equal(form.get('secret'), 'real-secret')
  assert.equal(form.get('response'), 'tok')
  assert.equal(form.get('remoteip'), '203.0.113.9')
})

test('Turnstile: a failed check, another action, another hostname, an error or a network failure are refused', async () => {
  const no = async (...a: (Response | Error)[]) => assert.equal(await verifyTurnstile(fakeFetch(...a).fn, { secret: 's', token: 't' }), false)
  await no(json({ success: false, 'error-codes': ['invalid-input-response'] }))
  await no(json({ success: true, hostname: 'kinhin.dev', action: 'login' }))
  await no(json({ success: true, hostname: 'evil.example', action: 'contact' }))
  await no(json({}, 500))
  await no(new Error('offline'))
})

test("Turnstile: Cloudflare's test secrets skip the hostname check; local development adds localhost", async () => {
  const always = '1x0000000000000000000000000000000AA'
  assert.equal(await verifyTurnstile(fakeFetch(json({ success: true, hostname: 'example.com' })).fn, { secret: always, token: 't' }), true)
  assert.equal(await verifyTurnstile(fakeFetch(json({ success: true, hostname: 'localhost' })).fn, { secret: 's', token: 't' }), false)
  assert.equal(await verifyTurnstile(fakeFetch(json({ success: true, hostname: 'localhost' })).fn, { secret: 's', token: 't', extraHosts: ['localhost'] }), true)
})

test('our hostnames: the site, dev and workers.dev previews', () => {
  for (const h of ['kinhin.dev', 'dev.kinhin.dev', 'pr-12-kinhin-site.acct.workers.dev', 'KINHIN.DEV']) assert.equal(allowedHostname(h), true, h)
  for (const h of ['', 'kinhin.dev.evil.example', 'evilkinhin.dev', 'workers.dev.evil.example']) assert.equal(allowedHostname(h), false, h)
})

test('SupDesk: the thread is made without a body or an email, then the message is added as the reader', async () => {
  const m = { name: 'Mira', email: 'mira@example.com', subject: '', message: 'Hello', token: 't', requestId: ID }
  const f = fakeFetch(json({ data: { id: 'th_1' } }, 201), json({ data: { id: 'msg_1' } }, 201))
  assert.deepEqual(await sendToSupDesk(f.fn, 'sd_live_x', m, 'https://api.test/v1'), { ok: true, threadId: 'th_1' })
  const [create, add] = f.calls
  assert.equal(create.url, 'https://api.test/v1/messages')
  assert.equal((create.init?.headers as Record<string, string>).authorization, 'Bearer sd_live_x')
  assert.equal((create.init?.headers as Record<string, string>)['idempotency-key'], `thread-${ID}`)
  assert.deepEqual(JSON.parse(String(create.init?.body)), { email: 'mira@example.com', name: 'Mira', subject: DEFAULT_SUBJECT, external_id: `kinhin-contact:${ID}`, notify: false })
  assert.equal(add.url, 'https://api.test/v1/messages/th_1/messages')
  assert.equal((add.init?.headers as Record<string, string>)['idempotency-key'], `message-${ID}`)
  assert.deepEqual(JSON.parse(String(add.init?.body)), { body: 'Hello', sender: 'end_user' })
})

test('SupDesk: an error answer keeps its status and code; a network failure or a thread with no id is a 502', async () => {
  const m = { name: '', email: 'mira@example.com', subject: 'Hi', message: 'Hello', token: 't', requestId: ID }
  assert.deepEqual(await sendToSupDesk(fakeFetch(json({ error: { code: 'rate_limited', message: 'slow' } }, 429)).fn, 'k', m), { ok: false, status: 429, code: 'rate_limited' })
  assert.deepEqual(await sendToSupDesk(fakeFetch(json({ data: { id: 'th' } }, 201), json({ error: { code: 'not_found' } }, 404)).fn, 'k', m), { ok: false, status: 404, code: 'not_found' })
  assert.deepEqual(await sendToSupDesk(fakeFetch(new Error('offline')).fn, 'k', m), { ok: false, status: 502, code: 'network' })
  assert.deepEqual(await sendToSupDesk(fakeFetch(json({ data: {} }, 201)).fn, 'k', m), { ok: false, status: 502, code: 'no_thread_id' })
})

test("SupDesk's rate limit becomes ours; anything else is unavailable", () => {
  assert.deepEqual(resultForSendFailure({ ok: false, status: 429, code: 'rate_limited' }), { ok: false, error: 'rate_limited' })
  assert.deepEqual(resultForSendFailure({ ok: false, status: 401, code: 'unauthorized' }), { ok: false, error: 'unavailable' })
})

const env = { SUPDESK_API_KEY: 'sd_live_x', TURNSTILE_SECRET_KEY: 'secret' }
const IP = '203.0.113.9'
const passes = () => json({ success: true, hostname: 'kinhin.dev', action: 'contact' })

test('submitContact: a good message is checked by Turnstile, then sent to SupDesk', async () => {
  const f = fakeFetch(passes(), json({ data: { id: 'th_1' } }, 201), json({ data: {} }, 201))
  assert.deepEqual(await submitContact(good, env, IP, f.fn), { ok: true })
  assert.deepEqual(f.calls.map((c) => c.url), [SITEVERIFY, 'https://api.supdesk.app/v1/messages', 'https://api.supdesk.app/v1/messages/th_1/messages'])
})

test('submitContact: bad fields, spam, missing secrets and the rate limit stop it before any call', async () => {
  const f = fakeFetch()
  const bad = await submitContact({ ...good, email: 'nope' }, env, IP, f.fn)
  assert.equal(bad.ok === false && bad.error, 'invalid')
  assert.deepEqual(bad.ok === false && bad.error === 'invalid' && Object.keys(bad.fields), ['email'])
  assert.deepEqual(await submitContact({ ...good, website: 'x' }, env, IP, f.fn), { ok: true })
  assert.deepEqual(await submitContact(good, {}, IP, f.fn), { ok: false, error: 'unavailable' })
  const limited = { ...env, CONTACT_LIMIT: { limit: async ({ key }: { key: string }) => ({ success: key !== IP }) } }
  assert.deepEqual(await submitContact(good, limited, IP, f.fn), { ok: false, error: 'rate_limited' })
  assert.equal(f.calls.length, 0)
})

test("submitContact: a failed check is `challenge`; SupDesk's failures are rate_limited or unavailable", async () => {
  assert.deepEqual(await submitContact(good, env, IP, fakeFetch(json({ success: false })).fn), { ok: false, error: 'challenge' })
  assert.deepEqual(await submitContact(good, env, IP, fakeFetch(passes(), json({ error: { code: 'rate_limited' } }, 429)).fn), { ok: false, error: 'rate_limited' })
  assert.deepEqual(await submitContact(good, env, IP, fakeFetch(passes(), json({ error: { code: 'unauthorized' } }, 401)).fn), { ok: false, error: 'unavailable' })
})
