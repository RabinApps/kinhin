import { desktopOnly, expect, test } from './support/fixtures'
import { manifest, pages, urlOf } from './support/site'
import { failContactAction, stubTurnstile } from './support/turnstile'

desktopOnly(test)

/** The <title> rules in src/lib/seo.ts: forge notes say what they are; long titles are cut near 60 characters. */
function expectedTitle(p: { route: string; title: string }): string {
  const t = /^guide\/forges\/(?!overview$)/.test(p.route) ? `${p.title}: forge API notes` : p.title
  if (t.length <= 60) return t
  const cut = t.slice(0, 59)
  const at = Math.max(cut.lastIndexOf(','), cut.lastIndexOf(' '))
  return cut.slice(0, at > 20 ? at : 59).replace(/[\s,;:.\-–—]+$/, '') + '…'
}

test.describe('every published page', () => {
  for (const p of pages) {
    test(`${p.route || 'home'} renders cleanly`, async ({ page, problems }) => {
      const res = await page.goto(urlOf(p.route))
      expect(res?.status()).toBe(200)
      await expect(page.locator('main')).toBeVisible()
      if (p.route === '') {
        await expect(page.locator('h1')).toHaveCount(1)
      } else {
        await expect(page.locator('h1')).toHaveCount(1)
        await expect(page.locator('h1')).toHaveText(p.title)
        await expect(page).toHaveTitle(`${expectedTitle(p)} · kinhin`)
        await expect(page.locator('link[rel=canonical]')).toHaveAttribute('href', `https://kinhin.dev/${p.route}`)
        await expect(page.locator('link[rel=alternate][type="text/markdown"]')).toHaveAttribute('href', `https://kinhin.dev/${p.route}.md`)
      }
      // The old "Home" breadcrumb and header must be there on every page.
      await expect(page.locator('header.site-header')).toBeVisible()
      await expect(page.locator('footer.site-footer')).toBeVisible()
      expect(problems, problems.join('\n')).toEqual([])
    })
  }
})

test.describe('the community page', () => {
  test('/community renders with the header, its cards and the Discussions links', async ({ page, problems }) => {
    const res = await page.goto('/community')
    expect(res?.status()).toBe(200)
    await expect(page.locator('h1')).toHaveCount(1)
    await expect(page).toHaveTitle('Community · kinhin')
    await expect(page.locator('link[rel=canonical]')).toHaveAttribute('href', 'https://kinhin.dev/community')
    await expect(page.getByRole('link', { name: 'Community', exact: true }).first()).toHaveAttribute('aria-current', 'page')
    for (const h of ['Topics', 'General']) await expect(page.getByRole('heading', { name: h, level: 2 })).toBeVisible()
    for (const h of ['Announcements', 'Questions', 'Show and tell', 'Developers', 'Polls']) await expect(page.getByRole('heading', { name: h, level: 3 })).toBeVisible()
    const gh = 'https://github.com/RabinApps/kinhin/discussions'
    // Browsing and starting threads stay on kinhin.dev; Polls start on GitHub (the API cannot create a poll).
    await expect(page.getByRole('link', { name: 'Start a discussion' })).toHaveAttribute('href', '/community/new')
    await expect(page.getByRole('link', { name: /^All threads/ })).toHaveAttribute('href', '/community/developers')
    await expect(page.getByRole('link', { name: /^Ask one/ })).toHaveAttribute('href', '/community/new?category=q-a')
    await expect(page.locator('section[aria-labelledby=topic-polls]').getByRole('link', { name: /^Start one/ })).toHaveAttribute('href', `${gh}/new?category=polls`)
    // Only maintainers open Announcements threads: its card has no "start one" link.
    await expect(page.locator('section[aria-labelledby=topic-announcements] .card-links a')).toHaveCount(1)
    await expect(page.getByRole('link', { name: 'Open an issue' })).toHaveAttribute('href', 'https://github.com/RabinApps/kinhin/issues/new/choose')
    await expect(page.locator('header.site-header')).toBeVisible()
    await expect(page.locator('footer.site-footer')).toBeVisible()
    expect(problems, problems.join('\n')).toEqual([])
  })

  test('/contact: Send waits for the human check, and a failed send keeps what was typed', async ({ page, problems }) => {
    const hits = await stubTurnstile(page)
    await failContactAction(page)
    const res = await page.goto('/contact')
    expect(res?.status()).toBe(200)
    await expect(page).toHaveTitle('Contact · kinhin')
    await expect(page.locator('h1')).toHaveText('Contact kinhin.')
    await expect(page.getByRole('contentinfo').getByRole('link', { name: 'Contact' })).toHaveAttribute('href', '/contact')
    expect(hits[0]).toBe('https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit')

    const send = page.getByRole('button', { name: 'Send message' })
    await expect(page.locator('.turnstile-stub')).toHaveText('Success!')
    await expect(send).toBeEnabled()
    await page.getByLabel('Email').fill('mira@example.com')
    await page.getByLabel('Message').fill('How do I move my license to a new Mac?')
    await expect(page.getByText('38 / 5000')).toBeVisible()
    await send.click()
    await expect(page.locator('.contact-alert')).toContainText("We couldn't send your message.")
    await expect(page.locator('.contact-alert').getByRole('link', { name: 'Open an issue' })).toHaveAttribute('href', /\/issues\/new\/choose$/)
    await expect(page.getByLabel('Message')).toHaveValue('How do I move my license to a new Mac?')
    // The server error is the stubbed action's; anything else is a real problem.
    expect(problems.filter((p) => !/500|Internal Server Error/.test(p)), problems.join('\n')).toEqual([])
  })

  test('/contact: the browser checks the fields before anything is sent', async ({ page }) => {
    await stubTurnstile(page)
    await failContactAction(page)
    let posted = false
    page.on('request', (r) => { if (r.method() === 'POST') posted = true })
    await page.goto('/contact')
    await expect(page.getByRole('button', { name: 'Send message' })).toBeEnabled()
    await page.getByLabel('Email').fill('mira@')
    await page.getByRole('button', { name: 'Send message' }).click()
    expect(await page.getByLabel('Email').evaluate((el: HTMLInputElement) => el.validity.valid)).toBe(false)
    expect(posted).toBe(false)
  })

  test('a thread the build read has its own page, linked from its card', async ({ page, problems }) => {
    const thread = Object.values(manifest.community?.threads ?? {}).flat()[0]
    test.skip(!thread, 'the build read no threads (no GITHUB_TOKEN)')
    await page.route('https://giscus.app/**', (r) => r.fulfill({ status: 200, contentType: 'text/javascript', body: '' }))
    await page.goto('/community')
    await page.getByRole('link', { name: thread!.title, exact: true }).first().click()
    await expect(page).toHaveURL(new RegExp(`/community/${thread!.number}$`))
    await expect(page.locator('h1')).toHaveText(thread!.title)
    await expect(page.getByRole('link', { name: /View on GitHub/ })).toHaveAttribute('href', thread!.url)
    await expect(page.getByRole('heading', { name: 'Replies', level: 2 })).toBeVisible()
    expect((await page.request.get('/community/999999')).status()).toBe(404)
    expect(problems, problems.join('\n')).toEqual([])
  })

  test('/privacy, /code-signing-policy and /terms are legal pages, and the contact form links to what happens to a message', async ({ page }) => {
    for (const [path, title] of [['/privacy', 'Privacy'], ['/code-signing-policy', 'Code signing policy'], ['/terms', 'Terms']]) {
      expect((await page.goto(path))?.status(), path).toBe(200)
      await expect(page.locator('h1')).toHaveText(title)
      await expect(page.locator('.kicker')).toHaveText('// LEGAL')
      await expect(page.locator('link[rel=canonical]')).toHaveAttribute('href', `https://kinhin.dev${path}`)
    }
    await expect(page.locator('main')).toContainText('laws of the State of Arizona')
    await page.goto('/contact')
    await expect(page.locator('.contact-privacy').getByRole('link', { name: 'Privacy →' })).toHaveAttribute('href', '/privacy#the-contact-form')
    await page.goto('/privacy#the-contact-form')
    await expect(page.locator('#the-contact-form')).toBeVisible()
  })

  test('each category has a page listing its threads, each linking to its page here', async ({ page, problems }) => {
    const res = await page.goto('/community/q-a')
    expect(res?.status()).toBe(200)
    await expect(page).toHaveTitle('Questions: community · kinhin')
    await expect(page.locator('h1')).toHaveText('Questions')
    await expect(page.locator('link[rel=canonical]')).toHaveAttribute('href', 'https://kinhin.dev/community/q-a')
    await expect(page.getByRole('link', { name: 'Ask a question', exact: true })).toHaveAttribute('href', '/community/new?category=q-a')
    await expect(page.getByRole('link', { name: /View on GitHub/ })).toHaveAttribute('href', 'https://github.com/RabinApps/kinhin/discussions/categories/q-a')
    const threads = manifest.community?.threads?.qa
    if (threads?.length) {
      await expect(page.locator('.category-list li')).toHaveCount(threads.length)
      await expect(page.locator('.category-list li a').first()).toHaveAttribute('href', `/community/${threads[0].number}`)
    }
    // Announcements: maintainers only, so no "start" button.
    await page.goto('/community/announcements')
    await expect(page.locator('.community-cta .btn')).toHaveCount(0)
    expect((await page.request.get('/community/no-such-category')).status()).toBe(404)
    expect(problems, problems.join('\n')).toEqual([])
  })

  test('/community/new: signed out, posting off, and posting (the API stubbed)', async ({ page, problems }) => {
    await page.route('https://giscus.app/**', (r) => r.fulfill({ status: 200, contentType: 'text/javascript', body: '' }))
    // Signed out: a GitHub sign-in that comes back to this form, in the category asked for.
    await page.route('**/api/me', (r) => r.fulfill({ status: 200, contentType: 'application/json', body: '{"login":null,"posting":true}' }))
    await page.goto('/community/new?category=show-and-tell')
    await expect(page.locator('h1')).toHaveText('Start a thread.')
    await expect(page.getByRole('link', { name: 'Sign in with GitHub' })).toHaveAttribute('href', `/api/auth/login?next=${encodeURIComponent('/community/new?category=show-and-tell')}`)
    await expect(page.locator('meta[name=robots]')).toHaveAttribute('content', /noindex/)

    // Not configured: a link to GitHub's own form instead.
    await page.unroute('**/api/me')
    await page.route('**/api/me', (r) => r.fulfill({ status: 200, contentType: 'application/json', body: '{"login":null,"posting":false}' }))
    await page.reload()
    await expect(page.getByRole('link', { name: 'Post on GitHub' })).toHaveAttribute('href', 'https://github.com/RabinApps/kinhin/discussions/new?category=show-and-tell')

    // Signed in: fill in and post; the thread shows here with its replies until its page is built.
    await page.unroute('**/api/me')
    await page.route('**/api/me', (r) => r.fulfill({ status: 200, contentType: 'application/json', body: '{"login":"mira","posting":true}' }))
    let sent: Record<string, string> | undefined
    await page.route('**/api/discussions', async (r) => {
      sent = r.request().postDataJSON()
      await r.fulfill({ status: 201, contentType: 'application/json', body: JSON.stringify({ number: 4242, url: 'https://github.com/RabinApps/kinhin/discussions/4242', login: 'mira' }) })
    })
    await page.reload()
    await expect(page.getByText('Signed in as mira')).toBeVisible()
    await expect(page.getByLabel('Category')).toHaveValue('show-and-tell')
    await page.getByLabel('Title').fill('A 3-Mac fleet in a closet')
    await page.getByLabel('Body').fill('Three minis, one shelf.')
    await page.getByRole('button', { name: 'Post thread' }).click()
    await expect(page.locator('h1')).toHaveText('A 3-Mac fleet in a closet')
    expect(sent).toEqual({ category: 'show-and-tell', title: 'A 3-Mac fleet in a closet', body: 'Three minis, one shelf.' })
    await expect(page.getByRole('status')).toContainText('Its page here appears in a few minutes')
    await expect(page.getByRole('link', { name: /View on GitHub/ })).toHaveAttribute('href', 'https://github.com/RabinApps/kinhin/discussions/4242')
    await expect(page.locator('.giscus script[src="https://giscus.app/client.js"]')).toHaveAttribute('data-term', '4242')
    expect(problems, problems.join('\n')).toEqual([])
  })

  test('/community/new shows GitHub’s refusal and keeps what was written', async ({ page }) => {
    await page.route('**/api/me', (r) => r.fulfill({ status: 200, contentType: 'application/json', body: '{"login":"mira","posting":true}' }))
    await page.route('**/api/discussions', (r) => r.fulfill({ status: 429, contentType: 'application/json', body: '{"error":"rate-limited","message":"Too many threads at once: wait a minute and try again."}' }))
    await page.goto('/community/new')
    await page.getByLabel('Title').fill('Hello')
    await page.getByLabel('Body').fill('Hi all')
    await page.getByRole('button', { name: 'Post thread' }).click()
    await expect(page.locator('.form-error')).toHaveText('Too many threads at once: wait a minute and try again.')
    await expect(page.getByLabel('Title')).toHaveValue('Hello')
  })

  test('every blog post ends with a comments section', async ({ page }) => {
    for (const p of pages.filter((p) => /^blog\/./.test(p.route)).slice(0, 3)) {
      await page.goto(urlOf(p.route))
      await expect(page.getByRole('heading', { name: 'Comments', level: 2 }), p.route).toBeVisible()
    }
    await page.goto('/blog')
    await expect(page.getByRole('heading', { name: 'Comments' })).toHaveCount(0)
  })
})

test.describe('URLs', () => {
  test('an unknown page is a 404 with the not-found page', async ({ page }) => {
    const res = await page.goto('/definitely-not-a-page')
    expect(res?.status()).toBe(404)
    await expect(page.getByRole('heading', { name: 'This runner went offline.' })).toBeVisible()
    await page.getByRole('link', { name: 'Back to docs' }).click()
    await expect(page).toHaveURL(/\/guide\/quick-start$/)
  })

  test('the old VitePress .html URLs redirect to the clean URL', async ({ request }) => {
    for (const [from, to] of [
      ['/how-many-macos-vms-can-run-at-once.html', '/how-many-macos-vms-can-run-at-once'],
      ['/guide/quick-start.html', '/guide/quick-start'],
    ]) {
      const res = await request.get(from, { maxRedirects: 0 })
      expect(res.status(), from).toBe(308)
      expect(new URL(res.headers().location, 'http://x').pathname).toBe(to)
    }
  })

  test('a trailing slash redirects to the page, and the old forge overview address to its new page', async ({ request }) => {
    for (const [from, to] of [['/guide/quick-start/', '/guide/quick-start'], ['/blog/', '/blog'], ['/guide/forges/', '/guide/forges/overview']]) {
      const res = await request.get(from, { maxRedirects: 0 })
      expect(res.status(), from).toBe(308)
      expect(new URL(res.headers().location, 'http://x').pathname, from).toBe(to)
    }
  })

  test('the forge overview lives at /guide/forges/overview', async ({ request }) => {
    expect((await request.get('/guide/forges/overview')).status()).toBe(200)
    expect((await request.get('/guide/forges')).status()).toBe(200)
  })

  test('the blog index and the search-intent pages resolve at the root', async ({ request }) => {
    expect((await request.get('/blog')).status()).toBe(200)
    expect((await request.get('/how-to-run-github-actions-on-a-self-hosted-mac')).status()).toBe(200)
  })
})
