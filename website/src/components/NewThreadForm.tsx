'use client'
import Link from 'next/link'
import { type FormEvent, useEffect, useState } from 'react'
import { Giscus } from './Giscus'

/**
 * The form on /community/new (design: "New thread" frames: signed out, form, posted). It talks only to this site's /api
 * (src/lib/community-api.ts), which holds the reader's GitHub token in an encrypted HttpOnly cookie: this code never sees it.
 * Posting off (no GitHub App configured) or the API unreachable: it links to GitHub's own form instead.
 */
export interface PostableCategory {
  slug: string
  name: string
  id: string
  githubURL: string
}
type Posted = { number: number; url: string; login: string; title: string; body: string; category: PostableCategory }
type State = { at: 'loading' } | { at: 'unavailable' } | { at: 'signed-out'; message?: string } | { at: 'form'; login: string } | { at: 'posted'; posted: Posted }

const HOST_HINT = 'Say which host you run: macOS and Mac model, a Linux distribution, or WSL and its Windows version.'

export function NewThreadForm({ categories, repo, repoId, issuesURL, githubURL }: { categories: PostableCategory[]; repo: string; repoId: string; issuesURL: string; githubURL: string }) {
  const [state, setState] = useState<State>({ at: 'loading' })
  const [slug, setSlug] = useState(categories[0]?.slug ?? '')
  const [title, setTitle] = useState('')
  const [body, setBody] = useState('')
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  const category = categories.find((c) => c.slug === slug) ?? categories[0]

  useEffect(() => {
    const q = new URLSearchParams(window.location.search)
    const want = q.get('category')
    if (want && categories.some((c) => c.slug === want)) setSlug(want)
    const err = q.get('error')
    fetch('/api/me', { credentials: 'same-origin' })
      .then(async (r) => {
        // Always read the body: an unread one leaves the request open.
        const me = (await r.json().catch(() => ({}))) as { login?: string | null; posting?: boolean }
        if (r.status !== 200 || !me.posting) setState({ at: 'unavailable' })
        else if (me.login) setState({ at: 'form', login: me.login })
        else setState({ at: 'signed-out', message: err === 'signin' ? 'Signing in did not finish. Try again.' : undefined })
      })
      .catch(() => setState({ at: 'unavailable' }))
  }, [categories])

  const next = `/community/new?category=${encodeURIComponent(slug)}`
  const signIn = `/api/auth/login?next=${encodeURIComponent(next)}`

  async function submit(e: FormEvent) {
    e.preventDefault()
    setError('')
    setBusy(true)
    try {
      const r = await fetch('/api/discussions', { method: 'POST', credentials: 'same-origin', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ category: slug, title, body }) })
      const out = (await r.json().catch(() => ({}))) as { number?: number; url?: string; login?: string; message?: string }
      if (r.status === 201 && out.number && out.url) {
        setState({ at: 'posted', posted: { number: out.number, url: out.url, login: out.login ?? '', title: title.trim(), body: body.trim(), category } })
        window.scrollTo({ top: 0 })
      } else if (r.status === 401) setState({ at: 'signed-out', message: 'Your GitHub sign-in expired. Sign in again; what you wrote is kept on this page.' })
      else setError(out.message ?? 'Something went wrong. Try again, or post on GitHub.')
    } catch {
      setError('Could not reach kinhin.dev. Check your connection and try again.')
    } finally {
      setBusy(false)
    }
  }

  async function signOut() {
    await fetch('/api/auth/logout', { method: 'POST', credentials: 'same-origin' })
      .then((r) => r.arrayBuffer())
      .catch(() => {})
    setState({ at: 'signed-out' })
  }

  if (state.at === 'posted') {
    const p = state.posted
    return (
      <article className="article discussion new-thread">
        <nav className="kicker" aria-label="Breadcrumb">
          <Link href="/community">COMMUNITY</Link>
          {' / '}
          <Link href={`/community/${p.category.slug}`}>{p.category.name.toUpperCase()}</Link>
        </nav>
        <h1>{p.title}</h1>
        <p className="discussion-meta">
          <small>{p.login ? `you (${p.login}) · just now` : 'just now'}</small>
        </p>
        <div className="posted-note" role="status">
          <p>Posted. Its page here appears in a few minutes; replies already work below.</p>
          <a className="arrow-link" href={p.url}>
            View on GitHub →
          </a>
        </div>
        <div className="prose posted-body">{p.body}</div>
        <section className="comments" aria-labelledby="replies">
          <h2 id="replies">Replies</h2>
          {repoId && p.category.id ? <Giscus repo={repo} repoId={repoId} category={p.category.name} categoryId={p.category.id} term={p.number} /> : null}
        </section>
      </article>
    )
  }

  return (
    <article className="article community new-thread">
      <p className="kicker">{'// COMMUNITY'}</p>
      <h1>Start a thread.</h1>
      <p className="lede muted">
        It goes on GitHub Discussions under your GitHub account, and gets its own page here. Found a bug? <a href={issuesURL}>Open an issue</a> instead.
      </p>
      {state.at === 'loading' ? (
        <div className="community-card new-thread-card" aria-busy="true">
          <p className="muted">Checking whether you are signed in…</p>
        </div>
      ) : state.at === 'unavailable' ? (
        <div className="community-card new-thread-card">
          <p className="muted">Posting from kinhin.dev is not open yet. Start your thread on GitHub; it shows up here after.</p>
          <a className="btn btn-primary" href={category?.githubURL ?? githubURL}>
            Post on GitHub
          </a>
        </div>
      ) : state.at === 'signed-out' ? (
        <div className="community-card new-thread-card">
          {state.message && (
            <p className="form-error" role="alert">
              {state.message}
            </p>
          )}
          <p className="muted">Sign in with GitHub to post. kinhin.dev only asks to post discussions for you, and keeps no copy of your account.</p>
          <p className="new-thread-actions">
            <a className="btn btn-primary" href={signIn}>
              Sign in with GitHub
            </a>
            <a className="arrow-link" href={category?.githubURL ?? githubURL}>
              Or post on GitHub →
            </a>
          </p>
        </div>
      ) : (
        <form className="community-card new-thread-card" onSubmit={submit}>
          <p className="new-thread-who">
            <span>Signed in as {state.login}</span>
            <button type="button" className="link-btn" onClick={signOut}>
              Sign out
            </button>
          </p>
          <label className="field">
            <span>Category</span>
            <select value={slug} onChange={(e) => setSlug(e.target.value)} className="field-narrow">
              {categories.map((c) => (
                <option key={c.slug} value={c.slug}>
                  {c.name}
                </option>
              ))}
            </select>
          </label>
          <label className="field">
            <span>Title</span>
            <input value={title} onChange={(e) => setTitle(e.target.value)} required maxLength={256} autoComplete="off" />
          </label>
          <label className="field">
            <span>Body</span>
            <textarea value={body} onChange={(e) => setBody(e.target.value)} required rows={9} placeholder={slug === 'q-a' ? 'Host: macOS 15 on a Mac mini M4 (or Ubuntu 24.04, or WSL 2 on Windows 11)\n\nWhat you did, what happened, and what you expected.' : ''} aria-describedby="body-hint" />
            <small id="body-hint">Markdown works. {HOST_HINT}</small>
          </label>
          {error && (
            <p className="form-error" role="alert">
              {error}
            </p>
          )}
          <button className="btn btn-primary" type="submit" disabled={busy} aria-busy={busy}>
            {busy ? 'Posting…' : 'Post thread'}
          </button>
        </form>
      )}
    </article>
  )
}
