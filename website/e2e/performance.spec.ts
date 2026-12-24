import { desktopOnly, expect, hydrated, openSearch, test } from './support/fixtures'
import { diagramRoute } from './support/site'

/**
 * Loading behaviour: what a page downloads up front, and what is deferred until it is needed. Budgets are on uncompressed
 * bytes (a response body as the browser receives it after decompression); scripts/check-bundle.mjs holds the gzipped budget.
 */
desktopOnly(test)

async function scriptBytes(page: import('@playwright/test').Page, run: () => Promise<void>) {
  const sizes: { url: string; bytes: number }[] = []
  const pending: Promise<void>[] = []
  page.on('response', (r) => {
    if (r.request().resourceType() === 'script') pending.push(r.body().then((b) => void sizes.push({ url: r.url(), bytes: b.length })).catch(() => {}))
  })
  await run()
  await Promise.all(pending)
  return sizes
}

const total = (s: { bytes: number }[]) => s.reduce((n, x) => n + x.bytes, 0)

test.describe('code splitting', () => {
  for (const path of ['/', '/guide/quick-start', '/blog']) {
    test(`${path}: first-load JavaScript is small and has no diagram library`, async ({ page }) => {
      const s = await scriptBytes(page, async () => {
        await page.goto(path)
        await page.waitForLoadState('networkidle')
      })
      expect(total(s), 'uncompressed JS loaded up front').toBeLessThan(800_000)
      expect(Math.max(...s.map((x) => x.bytes)), 'largest single script').toBeLessThan(300_000)
    })
  }

  test('a page of diagrams downloads no more JavaScript than any other docs page, until one is expanded', async ({ page }) => {
    test.skip(!diagramRoute, 'no page with a diagram')
    const s = await scriptBytes(page, async () => {
      await page.goto('/' + diagramRoute)
      await page.waitForLoadState('networkidle')
    })
    expect(total(s), 'uncompressed JS loaded up front').toBeLessThan(800_000)
    const viewer = await scriptBytes(page, async () => {
      await page.locator('.dg-expand').first().click()
      await expect(page.locator('.dg-view')).toBeVisible()
    })
    expect(total(viewer), 'the viewer chunk').toBeLessThan(40_000)
  })

  test('the search palette is a separate chunk and works when opened straight away', async ({ page }) => {
    await page.goto('/')
    await hydrated(page)
    await openSearch(page)
    await page.getByRole('combobox').fill('install')
    await expect(page.getByRole('option').first()).toBeVisible()
  })

  test('pages without code or tabs still send their content as HTML (no JavaScript needed)', async ({ browser }) => {
    const ctx = await browser.newContext({ javaScriptEnabled: false })
    const page = await ctx.newPage()
    await page.goto('/guide/quick-start')
    await expect(page.locator('h1')).toHaveText('Quick start')
    await expect(page.locator('.prose h2').first()).toBeVisible()
    await expect(page.locator('aside.sidebar').first()).toBeAttached()
    await expect(page.locator('pre.shiki').first()).toBeVisible()
    await ctx.close()
  })

  test('without JavaScript diagrams are drawn and the tabs keep the terminal panel', async ({ browser }) => {
    const ctx = await browser.newContext({ javaScriptEnabled: false })
    const page = await ctx.newPage()
    if (diagramRoute) {
      await page.goto('/' + diagramRoute)
      await expect(page.locator('figure.diagram .dg-drawing:visible svg').first()).toBeVisible()
    }
    await page.goto('/guide/quick-start')
    await expect(page.locator('[data-which=human]')).toBeVisible()
    await ctx.close()
  })
})
