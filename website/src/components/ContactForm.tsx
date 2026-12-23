'use client'
import Link from 'next/link'
import { useCallback, useEffect, useRef, useState } from 'react'
import { type ContactResult, LIMITS } from '../lib/contact'

/**
 * The /contact form (design: the "Contact" frames, and "Contact / States", in design/kinhin-site.fig). It sends through
 * `send`, the server action sendContact (src/app/contact/actions.ts), which checks Turnstile and passes the message to
 * SupDesk (src/lib/contact.ts). The page hands the action in as a prop rather than this file importing it: imported here,
 * the bundler splits React's server-reference code out of the shared chunk, and every page loads one more file.
 *
 * Cloudflare Turnstile is the bot check. Its script loads on this page only (the CSP allows it on /contact alone), and Send
 * stays disabled until the widget has a token. Tokens are single-use, so the widget is reset after every failed send.
 * The request id goes with the message so a retried send lands on the same SupDesk thread. It changes when the reader edits a
 * field, since SupDesk refuses a reused id with different content.
 */
interface Turnstile {
  render(el: HTMLElement, o: Record<string, unknown>): string
  reset(id?: string): void
  remove(id?: string): void
}
declare global {
  interface Window {
    turnstile?: Turnstile
  }
}
const TURNSTILE_SRC = 'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit'

/** Loads Turnstile's script once (it may already be on the page after a client-side navigation). */
function loadTurnstile(): Promise<Turnstile> {
  if (window.turnstile) return Promise.resolve(window.turnstile)
  return new Promise((resolve, reject) => {
    let s = document.querySelector<HTMLScriptElement>(`script[src="${TURNSTILE_SRC}"]`)
    if (!s) {
      s = document.createElement('script')
      s.src = TURNSTILE_SRC
      s.async = true
      document.head.appendChild(s)
    }
    s.addEventListener('load', () => (window.turnstile ? resolve(window.turnstile) : reject(new Error('turnstile'))))
    s.addEventListener('error', () => reject(new Error('turnstile')))
  })
}

type Field = 'name' | 'email' | 'subject' | 'message'
type Status = { kind: 'idle' } | { kind: 'sending' } | { kind: 'sent'; email: string } | { kind: 'error'; text: string }
const MESSAGES: Record<string, string> = {
  rate_limited: "That's a lot of messages in a short time. Try again in a minute.",
  challenge: "We couldn't confirm you're human. Complete the check again, then send.",
  unavailable: "We couldn't send your message. Nothing was lost: try again in a minute, or open an issue if it keeps failing.",
}

export function ContactForm({ send, siteKey, issuesURL }: { send?: (input: unknown) => Promise<ContactResult>; siteKey: string; issuesURL: string }) {
  const [values, setValues] = useState<Record<Field, string>>({ name: '', email: '', subject: '', message: '' })
  const [errors, setErrors] = useState<Partial<Record<Field, string>>>({})
  const [status, setStatus] = useState<Status>({ kind: 'idle' })
  const [token, setToken] = useState('')
  const [checkFailed, setCheckFailed] = useState(false)
  const box = useRef<HTMLDivElement>(null)
  const widget = useRef<string | null>(null)
  const requestId = useRef('')
  const honeypot = useRef<HTMLInputElement>(null)

  const renderWidget = useCallback(() => {
    const el = box.current
    if (!el || !siteKey) return
    let gone = false
    loadTurnstile().then(
      (t) => {
        if (gone || widget.current) return
        const theme = document.documentElement.dataset.theme
        widget.current = t.render(el, {
          sitekey: siteKey,
          action: 'contact',
          theme: theme === 'light' || theme === 'dark' ? theme : 'auto',
          callback: (tok: string) => { setToken(tok); setCheckFailed(false) },
          'expired-callback': () => setToken(''),
          'error-callback': () => { setToken(''); setCheckFailed(true) },
        })
      },
      () => setCheckFailed(true),
    )
    return () => {
      gone = true
      if (widget.current) window.turnstile?.remove(widget.current)
      widget.current = null
    }
  }, [siteKey])
  // The widget lives in the form; "Send another message" brings the form (and so the widget) back.
  const sent = status.kind === 'sent'
  useEffect(() => (sent ? undefined : renderWidget()), [renderWidget, sent])

  const set = (f: Field) => (e: React.ChangeEvent<HTMLInputElement | HTMLTextAreaElement>) => {
    setValues((v) => ({ ...v, [f]: e.target.value }))
    if (errors[f]) setErrors((x) => ({ ...x, [f]: undefined }))
    requestId.current = ''
  }

  const resetCheck = () => {
    setToken('')
    if (widget.current) window.turnstile?.reset(widget.current)
  }

  async function submit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault()
    if (status.kind === 'sending' || !token) return
    if (!requestId.current) requestId.current = crypto.randomUUID()
    setStatus({ kind: 'sending' })
    setErrors({})
    let result: ContactResult
    try {
      // No action in a release snapshot (actions.snapshot.ts): it can't send.
      result = send ? await send({ ...values, token, requestId: requestId.current, website: honeypot.current?.value ?? '' }) : { ok: false, error: 'unavailable' }
    } catch {
      result = { ok: false, error: 'unavailable' }
    }
    if (result.ok) {
      setStatus({ kind: 'sent', email: values.email.trim() })
      setValues({ name: '', email: '', subject: '', message: '' })
      requestId.current = ''
      setToken('') // the form unmounts, and the effect's cleanup removes the widget
      return
    }
    resetCheck()
    if (result.error === 'invalid' && Object.keys(result.fields).length) {
      setErrors(result.fields)
      setStatus({ kind: 'idle' })
      document.getElementById(`contact-${Object.keys(result.fields)[0]}`)?.focus()
      return
    }
    setStatus({ kind: 'error', text: MESSAGES[result.error] ?? MESSAGES.unavailable })
  }

  if (status.kind === 'sent') {
    return (
      <div className="contact-form contact-sent" role="status">
        <p className="kicker">SENT</p>
        <h2>Thanks, we have your message.</h2>
        <p className="muted">
          We&apos;ll reply to {status.email}. If you don&apos;t see it, check your spam folder.
        </p>
        <button type="button" className="arrow-link contact-again" onClick={() => setStatus({ kind: 'idle' })}>
          Send another message →
        </button>
      </div>
    )
  }

  const sending = status.kind === 'sending'
  const field = (f: Field, label: string, o: { type?: string; optional?: boolean; area?: boolean; autoComplete?: string }) => {
    const id = `contact-${f}`
    const err = errors[f]
    const props = {
      id,
      name: f,
      value: values[f],
      onChange: set(f),
      maxLength: LIMITS[f],
      required: !o.optional,
      autoComplete: o.autoComplete,
      'aria-invalid': err ? true : undefined,
      'aria-describedby': err ? `${id}-error` : undefined,
    }
    return (
      <div className={`contact-field contact-field-${f}`}>
        <div className="contact-label">
          <label htmlFor={id}>{label}</label>
          {o.optional && <span className="contact-hint">Optional</span>}
          {o.area && <span className="contact-hint" aria-hidden="true">{values[f].length} / {LIMITS[f]}</span>}
        </div>
        {o.area ? <textarea {...props} rows={7} /> : <input {...props} type={o.type ?? 'text'} />}
        {err && <p className="contact-error" id={`${id}-error`}>{err}</p>}
      </div>
    )
  }

  return (
    <form className="contact-form" onSubmit={submit} aria-busy={sending || undefined}>
      <div className="contact-row">
        {field('name', 'Name', { optional: true, autoComplete: 'name' })}
        {field('email', 'Email', { type: 'email', autoComplete: 'email' })}
      </div>
      {field('subject', 'Subject', { optional: true })}
      {field('message', 'Message', { area: true })}
      {/* People never see this field; bots that fill every input do. */}
      <div className="contact-trap" aria-hidden="true">
        <label htmlFor="contact-website">Website</label>
        <input ref={honeypot} id="contact-website" name="website" type="text" tabIndex={-1} autoComplete="off" />
      </div>
      <div ref={box} className="contact-check" />
      {checkFailed && <p className="contact-error">The human check didn&apos;t load. Turn off anything that blocks challenges.cloudflare.com, then reload the page.</p>}
      {status.kind === 'error' && (
        <p className="contact-alert" role="alert">
          {status.text}{' '}
          {status.text === MESSAGES.unavailable && <a href={issuesURL}>Open an issue</a>}
        </p>
      )}
      <button type="submit" className={`btn${token ? ' btn-primary' : ''} contact-send`} disabled={!token || sending}>
        {sending ? 'Sending…' : 'Send message'}
      </button>
      <p className="contact-privacy">
        We use what you send only to reply to you. <Link href="/privacy#the-contact-form">Privacy →</Link>
      </p>
    </form>
  )
}
