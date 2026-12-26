import { desktopOnly, expect, hydrated, test } from './support/fixtures'
import { hasPublic, manifest, stage } from './support/site'

const { hero, features, setups, fleetNote, isolationNote, questions } = manifest.home

test.describe('home page', () => {
  test('the hero comes from website/index.md', async ({ page }) => {
    await page.goto('/')
    const h1 = page.locator('h1')
    await expect(h1).toContainText(hero.text.replace(/\s+/g, ' ').split('. ')[0])
    const last = hero.text.split(/(?<=[.,])\s+/).pop()!
    await expect(h1.locator('.accent')).toHaveText(last)
    await expect(page.locator('.hero .lead')).toHaveText(hero.tagline.replaceAll('**', ''))
  })

  test('the call-to-action buttons go where index.md says', async ({ page }) => {
    await page.goto('/')
    for (const a of hero.actions) {
      await expect(page.locator('.hero .cta').getByRole('link', { name: a.text, exact: true })).toHaveAttribute('href', a.link)
    }
    await page.locator('.hero .cta').getByRole('link', { name: hero.actions[0].text }).click()
    await expect(page).toHaveURL(new RegExp(`${hero.actions[0].link}$`))
    await expect(page.locator('h1')).toBeVisible()
  })

  test('the terminal has a tab for macOS, Linux and WSL, and opens on macOS', async ({ page }) => {
    await page.goto('/')
    const term = page.locator('.hero .terminal')
    const systems = term.getByRole('tablist', { name: 'Your system' })
    await expect(systems.getByRole('tab')).toHaveText(['macOS', 'Linux', 'WSL'])
    await expect(systems.getByRole('tab', { name: 'macOS' })).toHaveAttribute('aria-selected', 'true')
    await expect(term.getByRole('tabpanel', { name: 'macOS', exact: true })).toBeVisible()
    await expect(page.locator('.install-note:visible')).toHaveCount(1)
  })

  for (const setup of setups) {
    test(`the ${setup.name} tab shows its commands, and its note links to the guide`, async ({ page }) => {
      await page.goto('/')
      await hydrated(page)
      const term = page.locator('.hero .terminal')
      await term.getByRole('tab', { name: setup.name }).click()
      const panel = term.getByRole('tabpanel', { name: setup.name, exact: true })
      await expect(panel).toBeVisible()
      expect((await panel.locator('pre:visible').textContent())!.trim().split('\n')).toEqual(setup.lines)
      const note = page.locator('.install-note:visible')
      await expect(note).toContainText(setup.note!.text.replaceAll('**', ''))
      await note.getByRole('link').click()
      await expect(page).toHaveURL(new RegExp(`${setup.note!.link}$`))
      const hash = setup.note!.link.split('#')[1]
      if (hash) await expect(page.locator(`[id="${hash}"]`)).toBeInViewport()
    })
  }

  test('each system opens on its own install method, and a pick follows to the next system with that method', async ({ page }) => {
    await page.goto('/')
    await hydrated(page)
    const term = page.locator('.hero .terminal')
    const shown = () => term.locator('[role=tabpanel][id^="panel-setup-"]:visible pre:visible')
    const system = (name: string) => term.getByRole('tablist', { name: 'Your system' }).getByRole('tab', { name })
    const how = (name: string) => term.getByRole('tablist', { name: 'How to install' }).getByRole('tab', { name, exact: true })
    // Each system opens on its own method: Homebrew on macOS, npx on Linux and WSL.
    for (const [name, first] of [['macOS', 'Homebrew'], ['Linux', 'npx'], ['WSL', 'npx']]) {
      await system(name).click()
      await expect(how(first)).toHaveAttribute('aria-selected', 'true')
    }
    for (const setup of setups.filter((s: any) => s.methods)) {
      await system(setup.name).click()
      await expect(term.getByRole('tablist', { name: 'How to install' }).getByRole('tab')).toHaveText(setup.methods.map((m: any) => m.name))
      for (const m of setup.methods) {
        await how(m.name).click()
        expect((await shown().textContent())!.trim().split('\n')).toEqual(setup.lines.map((l: string, i: number) => (i === (setup.at ?? 0) ? m.line : l)))
      }
    }
    // A pick on one system follows to the next that has the same method.
    await system('macOS').click()
    await how('Script').click()
    await system('Linux').click()
    await expect(how('Script')).toHaveAttribute('aria-selected', 'true')
  })

  test('arrow keys, Home and End move between the terminal tabs and wrap around', async ({ page }) => {
    await page.goto('/')
    await hydrated(page)
    const tab = (name: string) => page.locator('.hero .terminal').getByRole('tab', { name })
    await tab('macOS').focus()
    for (const [key, name] of [['ArrowRight', 'Linux'], ['ArrowRight', 'WSL'], ['ArrowRight', 'macOS'], ['ArrowLeft', 'WSL'], ['Home', 'macOS'], ['End', 'WSL']]) {
      await page.keyboard.press(key)
      await expect(tab(name)).toBeFocused()
      await expect(tab(name)).toHaveAttribute('aria-selected', 'true')
    }
  })

  test('the macOS VM limit line links to its page', async ({ page }) => {
    await page.goto('/')
    const line = page.locator('main figcaption small:visible', { hasText: fleetNote!.text })
    await expect(line).toBeVisible()
    await line.getByRole('link').click()
    await expect(page).toHaveURL(new RegExp(`${fleetNote!.link}$`))
  })

  test('the platform tabs each show their own fleet and follow the install tabs', async ({ page }) => {
    await page.goto('/')
    await hydrated(page)
    const tabs = page.locator('.platform-tabs')
    const fleet = page.locator('.diagram-home:visible')
    for (const name of ['Linux', 'WSL', 'macOS']) {
      await page.locator('.hero .terminal').getByRole('tab', { name }).click()
      await expect(tabs.getByRole('tab', { name })).toHaveAttribute('aria-selected', 'true')
      await expect(tabs.getByRole('tabpanel', { name })).toBeVisible()
      await expect(fleet).toHaveCount(1)
    }
    for (const tab of await tabs.getByRole('tab').all()) await expect(page.locator(`[id="${await tab.getAttribute('aria-controls')}"]`)).toHaveCount(1)
  })

  test('every feature card draws its own icon', async ({ page, request }) => {
    await page.goto('/')
    const masks = await page.locator('.feature .icon i').evaluateAll((els) => els.map((e) => getComputedStyle(e).maskImage))
    expect(masks).toHaveLength(features.length)
    expect(new Set(masks).size).toBe(features.length)
    for (const f of features) expect((await request.get(f.icon.src)).status()).toBe(200)
  })

  test('the launch video appears only when the file is there', async ({ page }) => {
    await page.goto('/')
    const section = page.locator('section[aria-labelledby=video-h]')
    if (!hasPublic('launch.mp4')) {
      await expect(section).toHaveCount(0)
      return
    }
    await expect(section).toBeVisible()
    const video = section.locator('video')
    await expect(video).toHaveAttribute('poster', '/launch-poster.png')
    await expect(video).toHaveAttribute('loop', '')
    await expect(video.locator('source[type="video/webm"]')).toHaveAttribute('src', '/launch.webm')
    await expect(video.locator('source[type="video/mp4"]')).toHaveAttribute('src', '/launch.mp4')
    await expect.poll(() => video.evaluate((v: HTMLVideoElement) => ({ err: v.error?.code ?? 0, net: v.networkState })), { timeout: 15_000 }).toMatchObject({ err: 0 })
  })

  test('the "Sponsored by" panel is right under the video and shows SupDesk with the logo for the theme', async ({ page }) => {
    await page.goto('/')
    const row = page.locator('.sponsored-by')
    await expect(row.getByRole('heading', { name: 'Sponsored by' })).toBeVisible()
    const link = row.getByRole('link', { name: 'SupDesk', exact: true })
    await expect(link).toHaveAttribute('href', 'https://supdesk.app')
    const before = (await row.boundingBox())!
    for (const theme of ['light', 'dark']) {
      await page.evaluate((t) => document.documentElement.setAttribute('data-theme', t), theme)
      const logo = link.getByRole('img', { name: 'SupDesk' })
      await logo.scrollIntoViewIfNeeded()
      await expect(logo).toHaveCount(1)
      await expect(logo).toHaveAttribute('src', `/sponsors/supdesk-on-${theme}.png`)
      await expect.poll(() => logo.evaluate((i: HTMLImageElement) => i.complete && i.naturalWidth > 0)).toBe(true)
    }
    const bottom = (l: import('@playwright/test').Locator) => l.boundingBox().then((b) => b!.y + b!.height)
    expect((await link.boundingBox())!.y).toBeGreaterThanOrEqual(await bottom(row.getByRole('heading')))
    // The logo's size is set before it loads, so the panel keeps its height.
    expect((await row.boundingBox())!.height).toBe(before.height)
    await link.focus()
    await expect(link).toBeFocused()
    if (hasPublic('launch.mp4')) {
      const video = (await page.locator('.video-frame').boundingBox())!
      const bar = (await page.locator('.sponsored-by-panel').boundingBox())!
      expect(Math.round(bar.y - video.y - video.height)).toBe(24)
      expect([bar.x, bar.width]).toEqual([video.x, video.width])
    }
  })

  test('"Become a sponsor" opens the steps for sponsors', async ({ page }) => {
    await page.goto('/')
    await page.locator('.sponsored-by').getByRole('link', { name: 'Become a sponsor' }).click()
    await expect(page).toHaveURL(/\/guide\/support#become-a-sponsor$/)
    await expect(page.locator('#become-a-sponsor')).toBeInViewport()
  })

  test('the fleet sits beside the headline or, on a phone, under it; the install commands are under the buttons', async ({ page }) => {
    await page.goto('/')
    const box = async (selector: string) => (await page.locator(selector).first().boundingBox())!
    const [text, fleet, isolation, terminal] = [await box('.hero-text'), await box('.diagram-home'), await box('.section .diagram'), await box('.hero .terminal')]
    if (hasPublic('launch.mp4')) {
      const video = await box('.video-frame')
      expect(video.y).toBeGreaterThanOrEqual(fleet.y + fleet.height)
      expect(isolation.y).toBeGreaterThanOrEqual(video.y + video.height)
    } else expect(isolation.y).toBeGreaterThanOrEqual(fleet.y + fleet.height)
    if (page.viewportSize()!.width >= 1180) {
      expect(fleet.x).toBeGreaterThanOrEqual(text.x + text.width)
      expect(fleet.y).toBeLessThan(text.y + text.height)
      const [pill, kicker] = [await box('.pill'), await box('.hero .kicker')]
      expect(Math.abs(pill.y + pill.height / 2 - (kicker.y + kicker.height / 2))).toBeLessThanOrEqual(1)
    } else expect(fleet.y).toBeGreaterThanOrEqual(text.y + text.height)
    const buttons = await box('.hero .cta')
    expect(terminal.y).toBeGreaterThanOrEqual(buttons.y + buttons.height)
  })

  test('the isolation diagram shows who shares a kernel and links to sandboxed tasks', async ({ page }) => {
    await page.goto('/')
    const drawing = page.locator('.section .dg-drawing:visible')
    await expect(drawing.locator('text', { hasText: /own kernel/i })).toHaveCount(2)
    await expect(drawing.locator('text', { hasText: /shared linux kernel/i })).toHaveCount(1)
    await expect(drawing.locator('text', { hasText: 'Docker job' })).toHaveCount(2)
    await page.locator('.section figcaption').getByRole('link', { name: isolationNote.linkText }).click()
    await expect(page).toHaveURL(new RegExp(`${isolationNote.link}$`))
    await expect(page.locator(`[id="${isolationNote.link.split('#')[1]}"]`)).toBeVisible()
  })

  test('jobs move along the tracks while the fleet is on screen, and Pause stops them', async ({ page }) => {
    await page.goto('/')
    await hydrated(page)
    const fleet = page.locator('.diagram-home:visible')
    const job = fleet.locator('.dg-drawing:visible .dg-job').first()
    const spot = () => job.evaluate((e) => getComputedStyle(e).offsetDistance)
    await fleet.scrollIntoViewIfNeeded()
    const before = await spot()
    await expect.poll(spot).not.toBe(before)
    await fleet.getByRole('button', { name: 'Pause the moving jobs' }).click()
    const play = fleet.getByRole('button', { name: 'Play the moving jobs' })
    await expect(play).toBeVisible()
    // A pause takes effect on the next frame: a position read before that is one frame old.
    await job.evaluate((e) => Promise.all(e.getAnimations().map((a) => a.ready)).then(() => undefined))
    const held = await spot()
    await page.waitForTimeout(300)
    expect(await spot()).toBe(held)
    await play.click()
    await expect.poll(spot).not.toBe(held)
  })

  test('the fleet diagram and the agents section are present', async ({ page }) => {
    await page.goto('/')
    for (const label of ['kinhin', 'macOS VM', 'Linux container', 'Docker']) await expect(page.locator('.diagram-home .dg-drawing:visible text', { hasText: label }).first()).toBeVisible()
    await expect(page.locator('.diagram-home:visible .dg-legend li')).toHaveText(['GitHub', 'GitLab', 'Gitea', 'Forgejo', 'Azure Pipelines', 'Buildkite', 'Bitbucket'])
    await expect(page.locator('section.agents')).toContainText('Every page is also markdown.')
    await expect(page.locator('section.agents').getByRole('link', { name: 'llms.txt' })).toHaveAttribute('href', '/llms.txt')
  })

  test('every feature card links to a real page', async ({ page, request }) => {
    await page.goto('/')
    for (const f of features) {
      const card = page.locator('a.feature', { hasText: f.title })
      await expect(card).toBeVisible()
      await expect(card).toHaveAttribute('href', f.link)
      await expect(card).toContainText(f.details)
      expect((await request.get(f.link)).status(), f.link).toBe(200)
    }
  })

  test('the common questions list every search-intent page', async ({ page, request }) => {
    await page.goto('/')
    expect(questions.length).toBeGreaterThan(0)
    for (const q of questions) {
      await expect(page.locator('.faq h3', { hasText: q.group })).toBeVisible()
      for (const l of q.links) {
        await expect(page.locator('.faq').getByRole('link', { name: l.text, exact: true })).toHaveAttribute('href', l.href)
        expect((await request.get(l.href)).status(), l.href).toBe(200)
      }
    }
  })

  test('the header and footer links work', async ({ page }) => {
    await page.goto('/')
    await expect(page.locator('footer')).toContainText('Apache License 2.0')
    for (const [name, href] of [['Support kinhin', '/guide/support'], ['Who uses kinhin', '/guide/used-by'], ['Privacy', '/privacy'], ['Terms', '/terms'], ['Code signing policy', '/code-signing-policy'], ['llms.txt', '/llms.txt']]) {
      await expect(page.locator('footer').getByRole('link', { name })).toHaveAttribute('href', href)
    }
    await expect(page.locator('footer').getByRole('link', { name: 'SupDesk' })).toHaveAttribute('href', 'https://supdesk.app/en')
    // On a phone the link lives in the menu.
    if (page.viewportSize()!.width <= 900) await page.getByRole('button', { name: 'Menu' }).click()
    await expect(page.getByRole('link', { name: 'Download' })).toHaveAttribute('href', '/guide/install')
    // The badge follows the version: BETA for a prerelease, nothing once a stable release ships.
    if (stage) await expect(page.locator('header .brand .badge')).toHaveText(stage)
    else await expect(page.locator('.brand .badge')).toHaveCount(0)
    // The section links sit next to the logo, and there is no CLI entry.
    const links = page.getByRole('navigation', { name: 'Main' }).getByRole('link')
    // The six links sit in the header from 1181px; below that they are in the menu.
    if (page.viewportSize()!.width > 1180) {
      await expect(links).toHaveText(['Guide', 'Blog', 'Docs', 'Calculator', 'Community', 'Contact'])
      const brand = (await page.locator('header .brand').boundingBox())!
      const guide = (await links.first().boundingBox())!
      expect(guide.x).toBeGreaterThan(brand.x + brand.width)
      expect(guide.x).toBeLessThan(brand.x + brand.width + 120)
    }
  })

  test('the star chip shows the count read at build time, or a plain GitHub label', async ({ page }, info) => {
    test.skip(info.project.name === 'mobile', 'the star chip is not in the phone header')
    await page.goto('/')
    const chip = page.getByRole('link', { name: /stars on GitHub/ })
    const { stars } = manifest
    await expect(chip).toContainText(stars === null ? 'GitHub' : stars >= 1000 ? `${(stars / 1000).toFixed(1)}k` : String(stars))
    await expect(chip).toHaveAttribute('href', 'https://github.com/RabinApps/kinhin')
  })
})
