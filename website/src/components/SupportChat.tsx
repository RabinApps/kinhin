/**
 * The Chat button on every page (design: the "Chat button" on the Community, Discussion and Contact frames). SupDesk's
 * chat.js creates its hidden frame as soon as it loads, so it is not on the page at all until the reader clicks: then the
 * script below loads it, waits for SupDesk's own launcher to appear in the same corner, opens the chat through it, and
 * hides this button. If the chat cannot load (blocked, offline, chat turned off), the reader goes to the contact page
 * instead. Not in release snapshots.
 *
 * A server component with a few lines of inline script, like the theme script in <head>: it ships no React code, so the
 * button adds nothing to the JavaScript each page loads up front (scripts/check-bundle.mjs).
 */
export function SupportChat({ supdesk, contactURL }: { supdesk: string; contactURL: string }) {
  const script = `(() => {
  const b = document.getElementById('chat-btn')
  if (!b) return
  b.addEventListener('click', () => {
    if (b.getAttribute('aria-busy') === 'true') return
    b.setAttribute('aria-busy', 'true')
    b.textContent = 'Opening…'
    const fallback = () => window.location.assign(${JSON.stringify(contactURL)})
    const s = document.createElement('script')
    s.src = ${JSON.stringify(`${supdesk}/chat.js`)}
    s.async = true
    s.setAttribute('data-supdesk-chat', '')
    s.setAttribute('data-title', 'Chat with Kinhin')
    const t = document.documentElement.dataset.theme
    if (t === 'light' || t === 'dark') s.setAttribute('data-theme', t)
    s.onerror = fallback
    s.onload = () => {
      const started = Date.now()
      const wait = () => {
        const launcher = document.querySelector('[data-supdesk-chat-widget="launcher"]')
        if (launcher) { launcher.click(); b.hidden = true }
        else if (Date.now() - started > 5000) fallback()
        else setTimeout(wait, 50)
      }
      wait()
    }
    document.body.appendChild(s)
  })
})()`
  return (
    <>
      <button type="button" id="chat-btn" className="chat-btn" aria-label="Chat with kinhin">
        Chat
      </button>
      <script dangerouslySetInnerHTML={{ __html: script }} />
    </>
  )
}
