import type { Page } from '@playwright/test'
import { expect, hydrated, test } from './support/fixtures'
import { diagramRoute, pageOf } from './support/site'

test.describe('audience tabs (guide/quick-start)', () => {
  const tabs = (page: import('@playwright/test').Page) => page.locator('.tabs')

  test('both panels are in the HTML and the terminal one shows first', async ({ page }) => {
    await page.goto('/guide/quick-start')
    await expect(tabs(page).getByRole('tabpanel', { includeHidden: true })).toHaveCount(2)
    await expect(tabs(page).getByRole('tab', { name: 'From the terminal' })).toHaveAttribute('aria-selected', 'true')
    await expect(tabs(page).locator('[data-which=human]')).toBeVisible()
    await expect(tabs(page).locator('[data-which=agent]')).toBeHidden()
  })

  test('switching tabs swaps the panels and remembers the choice', async ({ page }) => {
    await page.goto('/guide/quick-start')
    await hydrated(page)
    await tabs(page).getByRole('tab', { name: 'With an AI agent' }).click()
    await expect(tabs(page).locator('[data-which=agent]')).toBeVisible()
    await expect(tabs(page).locator('[data-which=human]')).toBeHidden()
    expect(await page.evaluate(() => localStorage.getItem('kinhin:audience'))).toBe('agent')
    await page.reload()
    await expect(tabs(page).getByRole('tab', { name: 'With an AI agent' })).toHaveAttribute('aria-selected', 'true')
    await tabs(page).getByRole('tab', { name: 'From the terminal' }).click()
    await expect(tabs(page).locator('[data-which=human]')).toBeVisible()
  })

  test('arrow keys, Home and End move between the tabs (ARIA tabs pattern)', async ({ page }) => {
    await page.goto('/guide/quick-start')
    await hydrated(page)
    const human = tabs(page).getByRole('tab', { name: 'From the terminal' })
    const agent = tabs(page).getByRole('tab', { name: 'With an AI agent' })
    await expect(human).toHaveAttribute('tabindex', '0')
    await expect(agent).toHaveAttribute('tabindex', '-1')
    await human.focus()
    await page.keyboard.press('ArrowRight')
    await expect(agent).toBeFocused()
    await expect(agent).toHaveAttribute('aria-selected', 'true')
    await expect(tabs(page).locator('[data-which=agent]')).toBeVisible()
    await page.keyboard.press('Home')
    await expect(human).toBeFocused()
    await page.keyboard.press('End')
    await expect(agent).toBeFocused()
  })

  test('#with-an-ai-agent opens the agent tab', async ({ page }) => {
    await page.addInitScript(() => localStorage.removeItem('kinhin:audience'))
    await page.goto('/guide/quick-start#with-an-ai-agent')
    await expect(tabs(page).getByRole('tab', { name: 'With an AI agent' })).toHaveAttribute('aria-selected', 'true')
    await expect(tabs(page).locator('[data-which=agent]')).toBeVisible()
  })

  test('callouts inside a panel keep their title and style', async ({ page }) => {
    await page.goto('/guide/quick-start')
    await expect(page.locator('aside.callout-warning .callout-title').first()).toHaveText('Beta')
    await expect(tabs(page).locator('aside.callout-tip .callout-title').first()).toBeAttached()
  })
})

test.describe('content rendering', () => {
  test('tables scroll inside a wrapper instead of widening the page', async ({ page }) => {
    await page.goto('/guide/quick-start')
    const wrap = page.locator('.table-wrap').first()
    await expect(wrap.locator('table')).toBeVisible()
    expect(await wrap.evaluate((e) => getComputedStyle(e).overflowX)).toBe('auto')
  })

  test('a prose column stays readable on a phone, and the table scrolls instead of the page', async ({ page }) => {
    await page.setViewportSize({ width: 390, height: 844 })
    await page.goto('/guide/architecture')
    const wrap = page.locator('.table-wrap').filter({ has: page.locator('.col-prose-long') }).first()
    const width = (await wrap.locator('.col-prose-long').first().boundingBox())!.width
    expect(width).toBeGreaterThanOrEqual(239)
    const [inner, shown] = await wrap.evaluate((e) => [e.scrollWidth, e.clientWidth])
    expect(inner, 'the table scrolls').toBeGreaterThan(shown)
    expect(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth), 'the page does not').toBe(true)
  })

  test('relative images from docs/ load', async ({ page }) => {
    await page.goto('/guide/video-gallery')
    const imgs = page.locator('.prose img')
    const n = await imgs.count()
    expect(n).toBeGreaterThan(0)
    for (let i = 0; i < n; i++) {
      await imgs.nth(i).scrollIntoViewIfNeeded()
      await expect.poll(() => imgs.nth(i).evaluate((e: HTMLImageElement) => e.complete && e.naturalWidth), `image ${i}`).toBeGreaterThan(0)
    }
  })

  test('internal links in rendered docs are client-side links to real pages', async ({ page, request }) => {
    await page.goto('/guide/quick-start')
    const href = await page.locator('.prose a[href^="/guide/"]').first().getAttribute('href')
    expect(href).toBeTruthy()
    expect((await request.get(href!)).status()).toBe(200)
  })

  test('external links are plain links', async ({ page }) => {
    await page.goto('/guide/quick-start')
    const ext = page.locator('.prose a[href^="https://"]').first()
    await expect(ext).toHaveAttribute('rel', /noopener/)
  })

  test('inline code and headings render', async ({ page }) => {
    await page.goto('/guide/quick-start')
    await expect(page.locator('.prose h2').first()).toBeVisible()
    await expect(page.locator('.prose code').first()).toBeVisible()
    await expect(page.locator('.prose h2').nth(0)).toHaveAttribute('id', /.+/)
  })
})

test.describe('diagrams', () => {
  test.skip(!diagramRoute, 'no page with a diagram')

  const openViewer = async (page: Page) => {
    await page.goto('/' + diagramRoute)
    await hydrated(page)
    const expand = page.locator('figure.diagram').first().getByRole('button', { name: /^Expand/ })
    await expand.click()
    const view = page.getByRole('dialog', { name: /^Diagram, enlarged/ })
    await expect(view).toBeVisible()
    const stage = view.locator('.dg-view-stage')
    return { expand, view, stage, transform: () => stage.evaluate((e) => (e as HTMLElement).style.transform) }
  }

  test('each figure shows one titled drawing, and its facts as text', async ({ page }) => {
    await page.goto('/' + diagramRoute)
    const figures = page.locator('figure.diagram')
    expect(await figures.count()).toBeGreaterThan(1)
    for (const f of await figures.all()) {
      await expect(f.locator('.dg-drawing:visible')).toHaveCount(1)
      expect(await f.locator('.dg-drawing:visible').getAttribute('aria-label')).toBeTruthy()
      expect(await f.locator('.dg-text li').count()).toBeGreaterThan(0)
    }
  })

  for (const width of [360, 768, 1440]) {
    test(`text is at least 11px and nothing overflows at ${width}px`, async ({ page }) => {
      await page.setViewportSize({ width, height: 900 })
      for (const url of ['/', '/' + diagramRoute]) {
        await page.goto(url)
        const smallest = await page.evaluate(() =>
          Math.min(
            ...[...document.querySelectorAll<SVGTextElement>('.dg-drawing text')]
              .filter((t) => t.getClientRects().length)
              .map((t) => parseFloat(getComputedStyle(t).fontSize) * (t.getScreenCTM()?.a ?? 1)),
          ),
        )
        expect(smallest, url).toBeGreaterThanOrEqual(11)
        expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth), url).toBeLessThanOrEqual(0)
      }
    })
  }

  test('the colours follow the theme', async ({ page }) => {
    await page.emulateMedia({ colorScheme: 'dark' })
    await page.goto('/')
    await hydrated(page)
    const fill = () => page.locator('.dg-drawing:visible .dg-r-kinhin .dg-top').first().evaluate((e) => getComputedStyle(e).fill)
    const before = await fill()
    await page.getByRole('button', { name: 'Toggle light and dark theme' }).click()
    await expect.poll(fill).not.toBe(before)
  })

  test('in forced colours and in print every part is still drawn', async ({ page }) => {
    await page.goto('/')
    const top = page.locator('.dg-drawing:visible .dg-top').first()
    await page.emulateMedia({ forcedColors: 'active' })
    expect(await top.evaluate((e) => getComputedStyle(e).stroke)).not.toBe('none')
    await page.emulateMedia({ forcedColors: 'none', media: 'print' })
    await expect(page.locator('.dg-drawing:visible')).toHaveCount(await page.locator('figure.diagram:visible').count())
    await expect(page.locator('.dg-expand').first()).toBeHidden()
  })

  test('expand opens a viewer that zooms, pans and closes with Escape', async ({ page }) => {
    const { view, stage, transform } = await openViewer(page)
    expect(await transform()).toContain('scale(1)')
    await view.hover()
    await page.mouse.wheel(0, -300)
    await expect.poll(transform).not.toContain('scale(1)')
    const box = (await stage.boundingBox())!
    const before = await transform()
    await page.mouse.move(box.x + box.width / 2, box.y + box.height / 2)
    await page.mouse.down()
    await page.mouse.move(box.x + box.width / 2 + 80, box.y + box.height / 2 + 40, { steps: 4 })
    await page.mouse.up()
    await expect.poll(transform).not.toBe(before)
    await page.keyboard.press('Escape')
    await expect(view).toBeHidden()
  })

  test('the viewer has zoom buttons and keyboard shortcuts, and returns focus on close', async ({ page }) => {
    const { expand, view, transform } = await openViewer(page)
    await expect(page.getByRole('button', { name: 'Close' })).toBeFocused()
    await view.getByRole('button', { name: 'Zoom in' }).click()
    await expect.poll(transform).toContain('scale(1.2)')
    await page.keyboard.press('-')
    await expect.poll(transform).toContain('scale(1)')
    await page.keyboard.press('+')
    await page.keyboard.press('+')
    await expect.poll(transform).not.toContain('scale(1)')
    await view.getByRole('button', { name: 'Reset zoom' }).click()
    await expect.poll(transform).toContain('scale(1)')
    await page.keyboard.press('Tab')
    await expect(page.getByRole('button', { name: 'Close' })).toBeFocused()
    await page.keyboard.press('Escape')
    await expect(view).toBeHidden()
    await expect(expand).toBeFocused()
  })

  test('the Close button also dismisses the viewer', async ({ page }) => {
    const { view } = await openViewer(page)
    await page.getByRole('button', { name: 'Close' }).click()
    await expect(view).toHaveCount(0)
  })

  test('the architecture page keeps its title', async ({ page }) => {
    await page.goto('/' + diagramRoute)
    await expect(page.locator('h1')).toHaveText(pageOf(diagramRoute!).title)
  })
})
