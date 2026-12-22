import { expect, test } from '@playwright/test'
import { latestPostRoute, manifest } from './support/site'

const firstThread = Object.values(manifest.community?.threads ?? {}).flat()[0] as { number: number } | undefined

/** Security headers on pages (set by src/middleware.ts) and on static files (public/_headers). */
const expectSecure = (h: Record<string, string>, where: string) => {
  expect(h['strict-transport-security'], where).toMatch(/^max-age=\d{8,}\b/)
  expect(h['x-content-type-options'], where).toBe('nosniff')
  expect(h['referrer-policy'], where).toBe('strict-origin-when-cross-origin')
  expect(h['permissions-policy'], where).toContain('camera=()')
  expect(h['x-frame-options'], where).toBe('DENY')
  expect(h['cross-origin-opener-policy'], where).toBe('same-origin')
  expect(h['x-permitted-cross-domain-policies'], where).toBe('none')
  const csp = h['content-security-policy'] ?? ''
  for (const d of ["default-src 'self'", "object-src 'none'", "frame-ancestors 'none'", "base-uri 'self'"]) expect(csp, `${where}: ${d}`).toContain(d)
  expect(csp, `${where}: images are same-origin only (no third-party tracking pixels)`).toMatch(/img-src 'self' data:(;|$)/)
  expect(csp, `${where}: the page makes no third-party calls`).toMatch(/connect-src 'self'(;|$)/)
  expect(csp, where).not.toContain('github.com')
}

test.describe('security headers', () => {
  for (const path of ['/', '/guide/quick-start', '/cli/commands', '/blog', '/no-such-page']) {
    test(`${path} (a page served by the Worker)`, async ({ request }) => {
      expectSecure((await request.get(path)).headers(), path)
    })
  }

  test('static files carry them too', async ({ request }) => {
    for (const path of ['/og.png', '/logo.png', '/favicon.svg']) expectSecure((await request.get(path)).headers(), path)
  })

  test('security.txt is published with a contact, a policy and an expiry', async ({ request }) => {
    const res = await request.get('/.well-known/security.txt')
    expect(res.status()).toBe(200)
    expect(res.headers()['content-type']).toMatch(/^text\/plain/)
    const body = await res.text()
    expect(body).toMatch(/^Contact: mailto:security@rabinapps\.com$/m)
    expect(body).toMatch(/^Policy: https:\/\/github\.com\/RabinApps\/kinhin\/blob\/main\/SECURITY\.md$/m)
    expect(body).toMatch(/^Canonical: https:\/\/kinhin\.dev\/\.well-known\/security\.txt$/m)
    // Only that it is a valid date: asserting it is still in the future would break CI on the day it lapses.
    expect(Date.parse(/^Expires: (.+)$/m.exec(body)?.[1] ?? ''), 'Expires must be an ISO date').not.toBeNaN()
  })

  test('HSTS is also sent on responses the Worker builds itself (markdown, llms.txt, feed, sitemap)', async ({ request }) => {
    for (const path of ['/guide/quick-start.md', '/llms.txt', '/blog/feed.xml', '/sitemap.xml', '/search-index.json']) {
      expect((await request.get(path)).headers()['strict-transport-security'], path).toMatch(/^max-age=\d{8,}\b/)
    }
    const md = await request.get('/guide/quick-start', { headers: { accept: 'text/markdown' } })
    expect(md.headers()['strict-transport-security'], 'Accept: text/markdown').toMatch(/^max-age=\d{8,}\b/)
  })

  test('responses the middleware skips carry the full set too', async ({ request }) => {
    // Not /cdn-cgi/image/…: a current `wrangler dev` answers that path itself, so the Worker never sees it (the next test checks its 404).
    for (const path of ['/llms.txt', '/search-index.json', '/sitemap.xml', '/guide/quick-start.md', '/no-such-file.png', '/cdn-cgi/_next_cache/x.cache']) {
      expectSecure((await request.get(path)).headers(), path)
    }
  })

  test('Cloudflare platform paths are not served: no image proxy and no cached pages', async ({ request }) => {
    for (const path of ['/cdn-cgi/image/w=1/favicon-32.png', '/cdn-cgi/_next_cache/x/route-cache/APP_PAGE/x.cache']) {
      expect((await request.get(path)).status(), path).toBe(404)
    }
  })

  test('the markdown copies are served with nosniff', async ({ request }) => {
    const res = await request.get('/guide/quick-start.md')
    expect(res.headers()['x-content-type-options']).toBe('nosniff')
  })

  test('the content security policy does not break the site (no violations on the main pages)', async ({ page }) => {
    const violations: string[] = []
    page.on('console', (m) => /content security policy|Refused to/i.test(m.text()) && violations.push(m.text()))
    for (const path of ['/', '/guide/quick-start', '/guide/architecture']) {
      await page.goto(path)
      await page.waitForLoadState('networkidle')
    }
    // Mermaid and the search palette exercise dynamic code paths.
    await page.getByRole('button', { name: 'Search', exact: true }).click()
    await page.waitForTimeout(500)
    expect(violations).toEqual([])
  })
})

test.describe('giscus (GitHub Discussions) and SupDesk', () => {
  // Every page may load SupDesk's script and iframe (the chat, on click; the contact form, on /contact). Only /community, its
  // thread pages and blog posts may also load giscus.app's script, stylesheet and iframe. Nothing else, and no fetches.
  const SUPDESK = 'https://kinhin.supdesk.app'
  const expectOrigins = (h: Record<string, string>, where: string, giscus: boolean) => {
    const csp = h['content-security-policy'] ?? ''
    const others = giscus ? `https://giscus.app ${SUPDESK}` : SUPDESK
    expect(csp, where).toContain(`script-src 'self' 'unsafe-inline' ${others}`)
    expect(csp, where).toContain(`frame-src ${others}`)
    expect(csp, where).toMatch(giscus ? /style-src 'self' 'unsafe-inline' https:\/\/giscus\.app(;|$)/ : /style-src 'self' 'unsafe-inline'(;|$)/)
    expect(csp, `${where}: no third-party fetches`).toMatch(/connect-src 'self'(;|$)/)
    expect(csp, `${where}: images are same-origin only`).toMatch(/img-src 'self' data:(;|$)/)
    expect(csp.replaceAll('https://giscus.app', '').replaceAll(SUPDESK, ''), `${where}: no other origin`).not.toMatch(/https?:/)
  }
  const giscusPages = ['/community', '/community/new', `/${latestPostRoute}`, ...(firstThread ? [`/community/${firstThread.number}`] : [])]
  for (const path of giscusPages) {
    test(`${path} allows giscus.app and SupDesk, nothing else`, async ({ request }) => {
      const h = (await request.get(path)).headers()
      expectOrigins(h, path, true)
      expect(h['x-frame-options'], path).toBe('DENY')
    })
  }
  for (const path of ['/', '/guide/quick-start', '/blog', '/cli/commands', '/contact', '/community/q-a']) {
    test(`${path} allows SupDesk only`, async ({ request }) => {
      expectOrigins((await request.get(path)).headers(), path, false)
    })
  }
})

// The caching table in src/lib/cache.ts, as the Worker and the assets layer actually answer.
test.describe('caching', () => {
  test('pages revalidate on every visit (no year-long s-maxage)', async ({ request }) => {
    for (const path of ['/', '/guide/quick-start', '/community', '/community/q-a', '/community/new', ...(firstThread ? [`/community/${firstThread.number}`] : [])]) {
      expect((await request.get(path)).headers()['cache-control'], path).toBe('public, max-age=0, must-revalidate')
    }
  })
  test('the API is never stored', async ({ request }) => {
    for (const path of ['/api/me', '/api/nope']) expect((await request.get(path)).headers()['cache-control'], path).toBe('no-store')
    const login = await request.get('/api/auth/login', { maxRedirects: 0 })
    expect(login.headers()['cache-control']).toBe('no-store')
  })
  test('hashed build files are immutable, other files cached an hour, the markdown copies as before', async ({ page, request }) => {
    await page.goto('/')
    const js = await page.evaluate(() => (document.querySelector('script[src^="/_next/static/"]') as HTMLScriptElement).getAttribute('src')!)
    expect((await request.get(js)).headers()['cache-control']).toBe('public, max-age=31536000, immutable')
    expect((await request.get('/og.png')).headers()['cache-control']).toBe('public, max-age=3600')
    expect((await request.get('/guide/quick-start.md')).headers()['cache-control']).toBe('public, max-age=300, s-maxage=3600')
  })
})

test.describe('privacy', () => {
  test('a page load makes no request to any other origin', async ({ page, baseURL }) => {
    const foreign: string[] = []
    page.on('request', (r) => {
      const u = new URL(r.url())
      if (!r.url().startsWith(baseURL!) && u.protocol.startsWith('http')) foreign.push(r.url())
    })
    for (const path of ['/', '/guide/quick-start', '/guide/architecture']) {
      await page.goto(path)
      await page.waitForLoadState('networkidle')
    }
    expect(foreign).toEqual([])
  })

  // giscus.app is stubbed: CI has no network, and the test is about when the request is made, not what comes back.
  const stubGiscus = async (page: import('@playwright/test').Page) => {
    const hits: string[] = []
    await page.route('https://giscus.app/**', (r) => {
      hits.push(r.request().url())
      return r.fulfill({ status: 200, contentType: 'text/javascript', body: '' })
    })
    return hits
  }

  test('a blog post makes no request to giscus.app until the reader loads the comments', async ({ page, baseURL }) => {
    const hits = await stubGiscus(page)
    const foreign: string[] = []
    page.on('request', (r) => {
      if (!r.url().startsWith(baseURL!) && r.url().startsWith('http') && !r.url().startsWith('https://giscus.app/')) foreign.push(r.url())
    })
    await page.goto(`/${latestPostRoute}`)
    await page.waitForLoadState('networkidle')
    expect(hits).toEqual([])
    const load = page.getByRole('button', { name: 'Load comments' })
    if (await load.count()) {
      await load.click()
      await expect.poll(() => hits.length).toBeGreaterThan(0)
      expect(hits[0]).toBe('https://giscus.app/client.js')
    } else {
      // giscus is not configured yet (community.config.ts `community.repoId`): the section is a plain link to Discussions.
      await expect(page.locator('.comments a[href^="https://github.com/RabinApps/kinhin/discussions"]')).toBeVisible()
    }
    expect(foreign).toEqual([])
  })

  test('/community requests nothing from other origins except giscus.app', async ({ page, baseURL }) => {
    await stubGiscus(page)
    const foreign: string[] = []
    page.on('request', (r) => {
      if (!r.url().startsWith(baseURL!) && r.url().startsWith('http') && !r.url().startsWith('https://giscus.app/')) foreign.push(r.url())
    })
    await page.goto('/community')
    await page.waitForLoadState('networkidle')
    expect(foreign).toEqual([])
  })

  // kinhin.supdesk.app is stubbed like giscus.app: chat.js's stand-in adds a launcher like the real one, which the Chat button
  // clicks to open the chat.
  const stubSupDesk = async (page: import('@playwright/test').Page) => {
    const hits: string[] = []
    await page.route('https://kinhin.supdesk.app/**', (r) => {
      hits.push(r.request().url())
      const body = r.request().url().endsWith('/chat.js')
        ? `const b=document.createElement('button');b.setAttribute('data-supdesk-chat-widget','launcher');b.textContent='SupDesk chat';b.onclick=()=>b.setAttribute('aria-expanded','true');document.body.appendChild(b)`
        : ''
      return r.fulfill({ status: 200, contentType: 'text/javascript', body })
    })
    return hits
  }

  test('the Chat button loads SupDesk only when clicked, and opens it', async ({ page, baseURL }) => {
    const hits = await stubSupDesk(page)
    const foreign: string[] = []
    page.on('request', (r) => {
      if (!r.url().startsWith(baseURL!) && r.url().startsWith('http') && !r.url().startsWith('https://kinhin.supdesk.app/')) foreign.push(r.url())
    })
    await page.goto('/guide/quick-start')
    await page.waitForLoadState('networkidle')
    expect(hits).toEqual([])
    await page.getByRole('button', { name: 'Chat with kinhin' }).click()
    await expect(page.locator('[data-supdesk-chat-widget="launcher"]')).toHaveAttribute('aria-expanded', 'true')
    expect(hits[0]).toBe('https://kinhin.supdesk.app/chat.js')
    await expect(page.getByRole('button', { name: 'Chat with kinhin' })).toBeHidden()
    expect(foreign).toEqual([])
  })

  test('/contact requests nothing from other origins except SupDesk', async ({ page, baseURL }) => {
    const hits = await stubSupDesk(page)
    const foreign: string[] = []
    page.on('request', (r) => {
      if (!r.url().startsWith(baseURL!) && r.url().startsWith('http') && !r.url().startsWith('https://kinhin.supdesk.app/')) foreign.push(r.url())
    })
    await page.goto('/contact')
    await page.waitForLoadState('networkidle')
    expect(hits).toContain('https://kinhin.supdesk.app/embed.js')
    expect(foreign).toEqual([])
  })
})
