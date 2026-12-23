import type { Page } from '@playwright/test'

/**
 * Stubs Cloudflare Turnstile (CI has no network): api.js becomes a stand-in whose widget passes at once, calling the form's
 * callback with a fake token, the way the real one does after its check. Returns the URLs requested from Turnstile.
 */
export async function stubTurnstile(page: Page): Promise<string[]> {
  const hits: string[] = []
  await page.route('https://challenges.cloudflare.com/**', (r) => {
    hits.push(r.request().url())
    const body = `window.turnstile = {
  render(el, o) { const d = document.createElement('div'); d.className = 'turnstile-stub'; d.textContent = 'Success!'; el.appendChild(d); setTimeout(() => o.callback('test-token'), 0); return 'w1' },
  reset() {}, remove() {},
}`
    return r.fulfill({ status: 200, contentType: 'text/javascript', body })
  })
  return hits
}

/** Answers the contact form's server action (a POST to /contact) with a server error, so no test ever sends a message. */
export async function failContactAction(page: Page): Promise<void> {
  await page.route('**/contact', (r) => (r.request().method() === 'POST' ? r.fulfill({ status: 500, body: '' }) : r.fallback()))
}
