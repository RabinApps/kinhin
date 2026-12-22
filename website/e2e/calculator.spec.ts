import { expect, hydrated, test } from './support/fixtures'

test.describe('CI cost calculator (/calculator)', () => {
  test('default view shows 10,000 minutes, Linux and the saving', async ({ page }) => {
    await page.goto('/calculator')
    await expect(page.getByRole('heading', { name: 'What would your CI cost?' })).toBeVisible()
    const calc = page.locator('form.cc')
    await expect(calc.locator('.cc-slider-head output')).toHaveText('10,000')
    await expect(calc.getByRole('slider', { name: 'CI minutes per month' })).toHaveAttribute('aria-valuetext', '10,000 minutes')
    await expect(calc.getByRole('radio', { name: 'Linux' })).toBeChecked()

    const hero = calc.locator('.cc-hero')
    await expect(hero.locator('.cc-hero-label')).toHaveText('You save')
    await expect(hero.locator('.cc-hero-value output')).toHaveText('$5')
    await expect(hero.locator('.cc-hero-line')).toHaveText('$60 a year, 6.3% off your CI bill.')
    const rows = hero.locator('.cc-bar-row')
    await expect(rows.nth(0).locator('.cc-bar-name')).toHaveText('GitHub-hosted Linux')
    await expect(rows.nth(0).locator('.cc-bar-value')).toHaveText('$120/mo')
    await expect(rows.nth(1).locator('.cc-bar-name')).toHaveText('Blacksmith Linux')
    await expect(rows.nth(1).locator('.cc-bar-value')).toHaveText('$80/mo')
    await expect(rows.nth(2).locator('.cc-bar-name')).toHaveText('1 Mac mini of your own')
    await expect(rows.nth(2).locator('.cc-bar-value')).toHaveText('$75/mo')
    await expect(calc.locator('.cc-assume')).toHaveText(
      'Assumes 5-minute jobs, short queues, and Mac minis at $75/month financed with 3 runners each. Change any of it under Customise.',
    )
    await expect(calc.locator('details.cc-custom')).toHaveJSProperty('open', false)
    await expect(page.locator('details.cc-how')).toHaveJSProperty('open', false)
  })

  test('the OS toggle changes the runner, hosted bill and saving', async ({ page }) => {
    await page.goto('/calculator')
    await hydrated(page)
    const calc = page.locator('form.cc')
    const hero = calc.locator('.cc-hero')
    const rows = hero.locator('.cc-bar-row')

    await calc.getByRole('radio', { name: 'Windows' }).check()
    await expect(rows.nth(0).locator('.cc-bar-name')).toHaveText('GitHub-hosted Windows')
    await expect(rows.nth(0).locator('.cc-bar-value')).toHaveText('$220/mo')
    await expect(rows.nth(1).locator('.cc-bar-name')).toHaveText('Blacksmith Windows')
    await expect(rows.nth(1).locator('.cc-bar-value')).toHaveText('$160/mo')
    await expect(hero.locator('.cc-hero-label')).toHaveText('You save')
    await expect(hero.locator('.cc-hero-value output')).toHaveText('$85')
    await expect(hero.locator('.cc-hero-line')).toHaveText('$1,020 a year, 53% off your CI bill.')

    await calc.getByRole('radio', { name: 'macOS' }).check()
    await expect(rows.nth(0).locator('.cc-bar-name')).toHaveText('GitHub-hosted macOS')
    await expect(rows.nth(0).locator('.cc-bar-value')).toHaveText('$620/mo')
    await expect(rows.nth(1).locator('.cc-bar-name')).toHaveText('Blacksmith macOS')
    await expect(rows.nth(1).locator('.cc-bar-value')).toHaveText('$800/mo')
    await expect(hero.locator('.cc-hero-value output')).toHaveText('$545')
    await expect(hero.locator('.cc-hero-line')).toHaveText('$6,540 a year, 88% off your CI bill.')
  })

  test('Customise has the four groups, defaults, stats line and linked minute fields', async ({ page }) => {
    await page.goto('/calculator')
    await hydrated(page)
    const calc = page.locator('form.cc')
    const details = calc.locator('details.cc-custom')
    await details.locator('summary').click()
    await expect(details).toHaveJSProperty('open', true)

    await expect(calc.getByRole('group', { name: 'Hosted CI', exact: true })).toBeVisible()
    await expect(calc.getByRole('group', { name: 'Jobs', exact: true })).toBeVisible()
    await expect(calc.getByRole('group', { name: 'Queue', exact: true })).toBeVisible()
    await expect(calc.getByRole('group', { name: 'Machines', exact: true })).toBeVisible()

    await expect(calc.getByLabel('Exact minutes per month')).toHaveValue('10,000')
    await expect(calc.getByLabel('Runner size')).toHaveValue('linux-4')
    await expect(calc.getByLabel('Runner size').locator('option')).toHaveCount(10)
    await expect(calc.getByLabel('Average job (min)')).toHaveValue('5')
    await expect(calc.getByLabel('Busy hours a day')).toHaveValue('10')
    await expect(calc.getByLabel('Busy days a month')).toHaveValue('22')
    await expect(calc.getByLabel('% of jobs in busy hours')).toHaveValue('80')
    await expect(calc.getByLabel('Busiest hour ÷ average')).toHaveValue('1.5')
    await expect(calc.getByLabel('% of jobs that wait, max')).toHaveValue('10')
    await expect(calc.getByLabel('Mean wait, max (min)')).toHaveValue('1')
    await expect(calc.locator('.cc-stats')).toHaveText('3 runners: 7.2% of jobs wait, 10 s on average, runners 30% busy at the peak.')

    // The runner select updates the OS toggle.
    await calc.getByLabel('Runner size').selectOption('macos-12')
    await expect(calc.getByRole('radio', { name: 'macOS' })).toBeChecked()
    await expect(calc.locator('.cc-bar-row').nth(0).locator('.cc-bar-name')).toHaveText('GitHub-hosted macOS')
    await expect(calc.locator('.cc-bar-row').nth(1).locator('.cc-bar-name')).toHaveText('Blacksmith macOS')
    await expect(calc.locator('.cc-bar-row').nth(1).locator('.cc-bar-value')).toHaveText('$1,600/mo')

    // Exact minutes and the slider follow each other.
    await calc.getByLabel('Exact minutes per month').fill('22000')
    await expect(calc.getByRole('slider')).toHaveValue('497')
    await expect(calc.locator('.cc-slider-head output')).toHaveText('22,000')
    await calc.getByRole('slider').press('End')
    await expect(calc.getByLabel('Exact minutes per month')).toHaveValue('500,000')
    await expect(calc.locator('.cc-slider-head output')).toHaveText('500,000')
  })

  test('machine choice resets its price and runners and updates the result', async ({ page }) => {
    await page.goto('/calculator')
    await hydrated(page)
    const calc = page.locator('form.cc')
    await calc.locator('details.cc-custom summary').click()
    const machine = calc.locator('select').nth(1)
    await expect(machine).toHaveValue('macmini')

    await machine.selectOption('linux')
    await expect(calc.getByLabel('$ per machine a month')).toHaveValue('60')
    await expect(calc.getByLabel('Runners per machine')).toHaveValue('3')
    await expect(calc.locator('.cc-assume')).toHaveText(
      'Assumes 5-minute jobs, short queues, and Linux computers at $60/month financed with 3 runners each. Change any of it under Customise.',
    )
    const hero = calc.locator('.cc-hero')
    const rows = hero.locator('.cc-bar-row')
    await expect(hero.locator('.cc-hero-label')).toHaveText('You save')
    await expect(hero.locator('.cc-hero-value output')).toHaveText('$20')
    await expect(hero.locator('.cc-hero-line')).toHaveText('$240 a year, 25% off your CI bill.')
    await expect(hero).not.toHaveClass(/cc-neutral/)
    await expect(rows.nth(0).locator('.cc-bar-name')).toHaveText('GitHub-hosted Linux')
    await expect(rows.nth(0).locator('.cc-bar-value')).toHaveText('$120/mo')
    await expect(rows.nth(1).locator('.cc-bar-name')).toHaveText('Blacksmith Linux')
    await expect(rows.nth(1).locator('.cc-bar-value')).toHaveText('$80/mo')
    await expect(rows.nth(2).locator('.cc-bar-name')).toHaveText('1 Linux computer of your own')
    await expect(rows.nth(2).locator('.cc-bar-value')).toHaveText('$60/mo')

    await machine.selectOption('macmini')
    await expect(calc.getByLabel('$ per machine a month')).toHaveValue('75')
    await expect(calc.getByLabel('Runners per machine')).toHaveValue('3')
    await expect(rows.nth(2).locator('.cc-bar-name')).toHaveText('1 Mac mini of your own')
    await expect(hero.locator('.cc-hero-label')).toHaveText('You save')
    await expect(hero).not.toHaveClass(/cc-neutral/)

    // A higher monthly price turns the result into the neutral "Hosted is cheaper by" state.
    await calc.getByLabel('$ per machine a month').fill('160')
    await expect(hero.locator('.cc-hero-label')).toHaveText('Hosted is cheaper by')
    await expect(hero.locator('.cc-hero-value output')).toHaveText('$80')
    await expect(hero.locator('.cc-hero-line')).toHaveText('at these inputs.')
    await expect(hero).toHaveClass(/cc-neutral/)
  })

  test('invalid inputs show the check message and never zero runners at 100% saving', async ({ page }) => {
    await page.goto('/calculator')
    await hydrated(page)
    const calc = page.locator('form.cc')
    await calc.locator('details.cc-custom summary').click()
    const hero = calc.locator('.cc-hero')
    const rows = hero.locator('.cc-bar-row')
    const message = 'Check Customise: job length, busy days and hours, and both queue targets must be above 0.'

    await calc.getByLabel('Average job (min)').fill('0')
    await expect(hero.locator('.cc-hero-line')).toHaveText(message)
    await expect(rows.nth(2).locator('.cc-bar-value')).toHaveText('–')
    await expect(calc.locator('.cc-stats')).toHaveText('')
    await expect(hero).not.toContainText('0 runners')
    await expect(hero).not.toContainText('100%')

    await calc.getByLabel('Average job (min)').fill('5')
    await expect(rows.nth(2).locator('.cc-bar-value')).toHaveText('$75/mo')
    await calc.getByLabel('Mean wait, max (min)').fill('0')
    await expect(hero.locator('.cc-hero-line')).toHaveText(message)
    await expect(rows.nth(2).locator('.cc-bar-value')).toHaveText('–')
  })
})
