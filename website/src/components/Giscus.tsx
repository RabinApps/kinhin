'use client'
import { useEffect, useRef, useState } from 'react'

/**
 * A GitHub Discussions thread embedded with giscus (https://giscus.app): mapped to this page's pathname by default, or to a
 * discussion by number (`term`) on a thread page. Nothing from giscus.app loads until the reader asks: with `lazy` the embed
 * waits for a click, without it (on /community and thread pages, where opening the page is the choice) it loads on mount.
 * Only those pages and blog posts allow giscus.app in their CSP (src/lib/headers.ts).
 * The theme follows the site's: the header's toggle sets <html data-theme>, and the iframe is told when it changes.
 */
const ORIGIN = 'https://giscus.app'

function theme(): string {
  const t = document.documentElement.dataset.theme
  return t === 'light' || t === 'dark' ? t : 'preferred_color_scheme'
}

export function Giscus({
  repo,
  repoId,
  categoryId,
  category,
  term,
  lazy = false,
  label = 'Load comments',
}: {
  /** From community.config.ts, passed in by the server so the config stays out of the docs pages' JavaScript. */
  repo: string
  repoId: string
  categoryId: string
  category: string
  /** A discussion number: embed that thread (giscus `mapping="number"`) instead of the page's own. */
  term?: number
  lazy?: boolean
  label?: string
}) {
  const [on, setOn] = useState(!lazy)
  const box = useRef<HTMLDivElement>(null)

  useEffect(() => {
    const el = box.current
    if (!on || !el) return
    const s = document.createElement('script')
    s.src = `${ORIGIN}/client.js`
    s.async = true
    s.crossOrigin = 'anonymous'
    const attrs: Record<string, string> = {
      repo,
      'repo-id': repoId,
      category,
      'category-id': categoryId,
      ...(term ? { mapping: 'number', term: String(term) } : { mapping: 'pathname', strict: '1' }),
      'reactions-enabled': '1',
      'emit-metadata': '0',
      'input-position': 'top',
      theme: theme(),
      lang: 'en',
      loading: 'lazy',
    }
    for (const [k, v] of Object.entries(attrs)) s.setAttribute(`data-${k}`, v)
    el.appendChild(s)

    const sync = () => {
      const frame = el.querySelector<HTMLIFrameElement>('iframe.giscus-frame')
      frame?.contentWindow?.postMessage({ giscus: { setConfig: { theme: theme() } } }, ORIGIN)
    }
    const watch = new MutationObserver(sync)
    watch.observe(document.documentElement, { attributes: true, attributeFilter: ['data-theme'] })
    return () => {
      watch.disconnect()
      el.replaceChildren()
    }
  }, [on, repo, repoId, category, categoryId, term])

  return (
    <div className="giscus-wrap">
      {!on && (
        <button type="button" className="btn btn-primary" onClick={() => setOn(true)}>
          {label}
        </button>
      )}
      <div ref={box} className="giscus" />
    </div>
  )
}
