const base = require('@playwright/test')
const { Client } = require('pg')

// The base URL is only known after globalSetup has started the app, so it is a fixture, not a config value.
const test = base.test.extend({
  baseURL: async ({}, use) => use(process.env.BASE_URL),
})
const { expect } = base

test.beforeEach(async () => {
  // Every test starts from an empty table, whatever ran before it.
  const db = new Client({ connectionString: process.env.DATABASE_URL })
  await db.connect()
  await db.query('TRUNCATE notes RESTART IDENTITY')
  await db.end()
})

test('starts empty', async ({ page }) => {
  await page.goto('/')
  await expect(page.getByRole('heading', { name: 'Notes' })).toBeVisible()
  await expect(page.getByRole('listitem')).toHaveCount(0)
})

test('adds a note and shows it', async ({ page }) => {
  await page.goto('/')
  await page.getByLabel('Note').fill('buy milk')
  await page.getByRole('button', { name: 'Add note' }).click()
  await expect(page.getByRole('listitem')).toHaveText(['buy milk'])
})

test('a note is stored in the database, not just the page', async ({ page }) => {
  await page.goto('/')
  await page.getByLabel('Note').fill('persisted')
  await page.getByRole('button', { name: 'Add note' }).click()
  await expect(page.getByRole('listitem')).toHaveCount(1)

  await page.reload() // a fresh page load reads from Postgres again
  await expect(page.getByRole('listitem')).toHaveText(['persisted'])
})

test('rejects an empty note', async ({ request }) => {
  const res = await request.post('/api/notes', { data: { body: '   ' } })
  expect(res.status()).toBe(400)
})
