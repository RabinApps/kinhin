import { expect, test } from '@playwright/test'
import { platformLabel, platformScope, platforms } from '../platforms.ts'
import { pageOf } from './support/site'

/** Platform badges: which machine kinhin has to run on, for a page and for a section (platforms.ts). */

const sections = Object.entries(platforms).filter(([key]) => key.startsWith('guide/install#'))

test('the page badge sits under the title and says it is about the host', async ({ page }) => {
  await page.goto('/guide/install')
  const badge = page.locator('.article > h1 + .platform')
  await expect(badge.locator('.badge')).toHaveText(platformLabel(platforms['guide/install']))
  await expect(badge).toContainText(platformScope)
})

test('a section badge is beside its heading and leaves the heading and the table of contents alone', async ({ page }) => {
  await page.goto('/guide/install')
  for (const [key, fact] of sections) {
    const h = pageOf('guide/install').headings.find((x) => x.id === key.split('#')[1])!
    const row = page.locator('.platform-row', { has: page.locator(`[id="${h.id}"]`) })
    await expect(row.locator('.badge')).toHaveText(platformLabel(fact))
    await expect(page.locator(`[id="${h.id}"]`)).toHaveText(`${h.text}#`)
  }
  await expect(page.locator('.toc')).not.toContainText('Runs on:')
})

test('a label is centred on its one-line heading, and its note starts below it', async ({ page }) => {
  const boxes = async () =>
    page.locator('.platform-row').evaluateAll((rows) =>
      rows.map((row) => {
        const box = (sel: string) => row.querySelector(sel)?.getBoundingClientRect()
        const heading = row.querySelector('h2, h3')!
        const h = heading.getBoundingClientRect()
        const label = box('.badge')!
        const oneLine = h.height < 1.5 * parseFloat(getComputedStyle(heading).lineHeight)
        return { id: heading.id, oneLine, beside: label.top < h.bottom, off: Math.abs(label.top + label.height / 2 - (h.top + h.height / 2)), label: label.bottom, note: box('.platform-note')?.top }
      }),
    )
  let centred = 0
  let notes = 0
  for (const route of ['guide/install', 'guide/runtimes', 'guide/isolation']) {
    await page.goto(`/${route}`)
    for (const b of await boxes()) {
      // A narrow screen can wrap the label under its heading; then there is nothing to centre on.
      if (b.oneLine && b.beside) {
        centred++
        expect(b.off, `${route}#${b.id}`).toBeLessThanOrEqual(1)
      }
      if (b.note !== undefined) {
        notes++
        expect(b.note, `${route}#${b.id}`).toBeGreaterThanOrEqual(b.label)
      }
    }
  }
  expect(centred).toBeGreaterThan(0)
  expect(notes).toBeGreaterThan(0)
})

test('a page where the host does not matter has no badge', async ({ page }) => {
  await page.goto('/guide/compare')
  await expect(page.locator('.platform')).toHaveCount(0)
})

test('the badges fit a 360px screen', async ({ page }) => {
  await page.setViewportSize({ width: 360, height: 740 })
  for (const route of ['guide/install', 'guide/runtimes']) {
    await page.goto(`/${route}`)
    const over = await page.locator('.platform .badge').evaluateAll((els) => els.filter((e) => e.getBoundingClientRect().right > innerWidth).length)
    expect(over, route).toBe(0)
  }
})

test('the markdown copy says the same', async ({ request }) => {
  const md = await (await request.get('/guide/install.md')).text()
  expect(md).toContain(`${platformLabel(platforms['guide/install'])}. ${platformScope}`)
  expect(md).toContain('## Linux (preview)\n\nRuns on: Linux (preview).')
})
