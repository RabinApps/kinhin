import { expect, hydrated, mobileOnly, test } from './support/fixtures'
import { latestPostRoute } from './support/site'

const latestPost = latestPostRoute
const SAMPLE = ['', 'guide/quick-start', 'cli/commands', latestPost, 'guide/architecture', 'how-to-run-github-actions-on-a-self-hosted-mac', 'guide/tasks', 'community', 'community/q-a', 'community/new', 'contact', 'privacy', 'no-such-page']

test.describe('theme', () => {
  test('follows the system colour scheme until you choose', async ({ page }) => {
    const bg = () => page.evaluate(() => getComputedStyle(document.documentElement).getPropertyValue('--bg').trim())
    await page.emulateMedia({ colorScheme: 'dark' })
    await page.goto('/')
    expect(await bg()).toBe('#05060a')
    await page.emulateMedia({ colorScheme: 'light' })
    await page.goto('/')
    expect(await bg()).toBe('#f6f7fb')
  })

  test('the toggle flips and remembers the theme across a reload, before first paint', async ({ page }) => {
    await page.emulateMedia({ colorScheme: 'dark' })
    await page.goto('/')
    await hydrated(page)
    const html = page.locator('html')
    await page.getByRole('button', { name: 'Toggle light and dark theme' }).click()
    await expect(html).toHaveAttribute('data-theme', 'light')
    expect(await page.evaluate(() => localStorage.getItem('kinhin:theme'))).toBe('light')
    await page.reload({ waitUntil: 'domcontentloaded' })
    // The inline script in <head> applies it before the page is hydrated.
    expect(await html.getAttribute('data-theme')).toBe('light')
    await hydrated(page)
    await page.getByRole('button', { name: 'Toggle light and dark theme' }).click()
    await expect(html).toHaveAttribute('data-theme', 'dark')
    expect(await page.evaluate(() => getComputedStyle(document.body).backgroundColor)).toBe('rgb(5, 6, 10)')
  })

  test('both themes keep text readable (body vs background)', async ({ page }) => {
    for (const scheme of ['dark', 'light'] as const) {
      await page.emulateMedia({ colorScheme: scheme })
      await page.goto('/guide/quick-start')
      const [fg, bg] = await page.evaluate(() => [getComputedStyle(document.querySelector('.prose p')!).color, getComputedStyle(document.body).backgroundColor])
      expect(fg, scheme).not.toBe(bg)
    }
  })
})

const BASE_WIDTHS = [390, 768, 1440]
// The breakpoints (900 and 901 for the docs menu, 1000 for the header, 1180 and 1181 for the header links and the table of contents) and the extremes.
const EDGE_WIDTHS = [320, 900, 901, 1000, 1024, 1180, 1181, 1920, 2560]
const EDGE_ROUTES = ['', 'guide/quick-start', 'cli/commands']

test.describe('responsive layout', () => {
  const cases = [...BASE_WIDTHS.flatMap((w) => SAMPLE.map((r) => [w, r] as const)), ...EDGE_WIDTHS.flatMap((w) => EDGE_ROUTES.map((r) => [w, r] as const))]
  for (const [width, route] of cases) {
    test(`no overflow and a one-line header at ${width}px on ${route || 'home'}`, async ({ page }, info) => {
      test.skip(info.project.name === 'mobile' && width !== 390, 'the phone project covers 390px; the desktop project covers the rest')
      await page.setViewportSize({ width, height: 900 })
      await page.goto('/' + route)
      await page.waitForLoadState('networkidle')
      const [scroll, inner] = await page.evaluate(() => [document.documentElement.scrollWidth, window.innerWidth])
      expect(scroll, 'horizontal overflow').toBeLessThanOrEqual(inner)
      const header = (await page.locator('header.site-header').boundingBox())!
      expect(header.height, 'the header stays on one line').toBeLessThanOrEqual(70)
      // Nothing in the header sticks out of the viewport.
      const out = await page.evaluate(() => [...document.querySelectorAll('header.site-header *')].filter((e) => { const r = e.getBoundingClientRect(); return r.width > 0 && r.right > window.innerWidth + 1 }).map((e) => e.className || e.tagName))
      expect(out).toEqual([])
    })
  }

  test('long unbreakable strings wrap instead of widening the page', async ({ page }) => {
    await page.goto('/guide/quick-start')
    await page.evaluate(() => {
      const p = document.createElement('p')
      p.textContent = 'https://example.com/' + 'a-very-long-path-segment-without-any-break/'.repeat(12)
      document.querySelector('.prose')!.prepend(p)
    })
    const [scroll, inner] = await page.evaluate(() => [document.documentElement.scrollWidth, window.innerWidth])
    expect(scroll).toBeLessThanOrEqual(inner)
  })

  test('the print stylesheet keeps the article and drops the chrome', async ({ page }) => {
    await page.goto('/guide/quick-start')
    await page.emulateMedia({ media: 'print' })
    await expect(page.locator('header.site-header')).toBeHidden()
    await expect(page.locator('aside.sidebar').first()).toBeHidden()
    await expect(page.locator('nav.toc')).toBeHidden()
    await expect(page.locator('h1')).toBeVisible()
    await expect(page.locator('.prose')).toBeVisible()
  })

  test('forced colours keep controls outlined', async ({ page }) => {
    await page.emulateMedia({ forcedColors: 'active' })
    await page.goto('/')
    const border = await page.locator('header .chip-btn').first().evaluate((e) => getComputedStyle(e).borderTopWidth)
    expect(border).not.toBe('0px')
  })
})

test('Support is in the header, or in the menu where the header has no room', async ({ page }, info) => {
  test.skip(info.project.name !== 'desktop', 'sets its own widths')
  for (const width of [360, 390, 768, 900, 901, 950, 1000, 1001, 1440]) {
    await page.setViewportSize({ width, height: 800 })
    await page.goto('/')
    await hydrated(page)
    const menu = page.getByRole('button', { name: 'Menu' })
    if (await menu.isVisible()) await menu.click()
    const support = page.locator('.site-header').getByRole('link', { name: /^Support/ })
    await expect(support, `${width}px`).toHaveCount(1)
    await expect(support).toHaveAttribute('href', /\/guide\/support$/)
    expect(await page.evaluate(() => document.documentElement.scrollWidth), `${width}px`).toBeLessThanOrEqual(width)
  }
})

test.describe('phone menu', () => {
  mobileOnly(test)

  test('the hamburger opens the main navigation and closes after a click', async ({ page }) => {
    await page.goto('/')
    await hydrated(page)
    const menu = page.getByRole('button', { name: 'Menu' })
    const nav = page.getByRole('navigation', { name: 'Main' })
    await expect(menu).toHaveAttribute('aria-expanded', 'false')
    await expect(nav).toBeHidden()
    await menu.click()
    await expect(menu).toHaveAttribute('aria-expanded', 'true')
    await expect(nav).toBeVisible()
    await nav.getByRole('link', { name: 'Blog' }).click()
    await expect(page).toHaveURL(/\/blog$/)
    await expect(menu).toHaveAttribute('aria-expanded', 'false')
  })

  test('the hero fits the screen without clipping the headline', async ({ page }) => {
    await page.goto('/')
    const box = (await page.locator('.hero h1').boundingBox())!
    expect(box.x).toBeGreaterThanOrEqual(0)
    expect(box.x + box.width).toBeLessThanOrEqual(page.viewportSize()!.width)
  })
})

test.describe('keyboard', () => {
  test('the skip link is the first stop and jumps to the content', async ({ page }, info) => {
    test.skip(info.project.name === 'mobile', 'keyboard only')
    await page.goto('/guide/quick-start')
    await hydrated(page)
    await page.keyboard.press('Tab')
    const skip = page.getByRole('link', { name: 'Skip to content' })
    await expect(skip).toBeFocused()
    await page.keyboard.press('Enter')
    await expect(page).toHaveURL(/#main$/)
  })

  test('tabbing reaches the brand, the navigation and the search button', async ({ page }, info) => {
    test.skip(info.project.name === 'mobile', 'keyboard only')
    await page.goto('/')
    await hydrated(page)
    const seen: string[] = []
    for (let i = 0; i < 14; i++) {
      await page.keyboard.press('Tab')
      seen.push(await page.evaluate(() => (document.activeElement as HTMLElement | null)?.getAttribute('aria-label') ?? (document.activeElement as HTMLElement | null)?.textContent?.trim().slice(0, 30) ?? ''))
    }
    expect(seen.join('|')).toContain('Search')
    expect(seen.join('|')).toContain('Guide')
    expect(seen.join('|')).toContain('kinhin')
  })
})

test('the 404 page centres its buttons under its text, on a wide screen too', async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 })
  await page.goto('/no-such-page')
  const middle = async (locator: ReturnType<typeof page.locator>) => {
    const box = (await locator.boundingBox())!
    return box.x + box.width / 2
  }
  const buttons = page.locator('.notfound .cta .btn')
  const row = ((await middle(buttons.first())) + (await middle(buttons.last()))) / 2
  // The two buttons differ in width, so the row's middle is only near the text's.
  expect(Math.abs(row - (await middle(page.locator('.notfound h1'))))).toBeLessThan(30)
})
