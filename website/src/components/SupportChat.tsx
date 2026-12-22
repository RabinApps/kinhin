'use client'
import { useState } from 'react'
import { community } from '../../site.config.ts'

/**
 * The Chat button on every page (design: the "Chat button" on the Community, Discussion and Contact frames). SupDesk's
 * chat.js creates its hidden frame as soon as it loads, so it is not on the page at all until the reader clicks: then this
 * loads it, waits for SupDesk's own launcher to appear in the same corner, opens the chat through it, and steps aside. If
 * the chat cannot load (blocked, offline, chat turned off), the reader goes to /contact instead. Not in release snapshots.
 */
const LAUNCHER = '[data-supdesk-chat-widget="launcher"]'

function theme(): string | undefined {
  const t = document.documentElement.dataset.theme
  return t === 'light' || t === 'dark' ? t : undefined
}

export function SupportChat() {
  const [state, setState] = useState<'idle' | 'loading' | 'open'>('idle')

  function start() {
    if (state !== 'idle') return
    setState('loading')
    const fallback = () => window.location.assign(community.supportURL || '/contact')
    const s = document.createElement('script')
    s.src = `${community.supdesk}/chat.js`
    s.async = true
    s.setAttribute('data-supdesk-chat', '')
    s.setAttribute('data-title', 'Chat with Kinhin')
    const t = theme()
    if (t) s.setAttribute('data-theme', t)
    s.onerror = fallback
    s.onload = () => {
      const started = Date.now()
      const wait = () => {
        const launcher = document.querySelector<HTMLButtonElement>(LAUNCHER)
        if (launcher) {
          launcher.click()
          setState('open')
        } else if (Date.now() - started > 5000) fallback()
        else setTimeout(wait, 50)
      }
      wait()
    }
    document.body.appendChild(s)
  }

  if (state === 'open') return null
  return (
    <button type="button" className="chat-btn" onClick={start} aria-busy={state === 'loading'} aria-label="Chat with kinhin">
      {state === 'loading' ? 'Opening…' : 'Chat'}
    </button>
  )
}
