import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { test } from 'node:test'

const config = readFileSync(new URL('../../wrangler.jsonc', import.meta.url), 'utf8')

// Pull-request previews upload versions of the production Worker (kinhin-site) with SITE_ENV=preview and REQUIRE_ACCESS=true.
// With keep_vars a production deploy keeps the vars already on the Worker, so it serves kinhin.dev as a preview: noindex, and
// 403 for every page. That happened on 2026-12-23.
test('wrangler.jsonc never keeps dashboard or preview vars on deploy', () => {
  assert.doesNotMatch(config.replace(/\/\/.*$/gm, ''), /"keep_vars"/)
})

test('the production config sets no preview or dev var', () => {
  const top = config.replace(/\/\/.*$/gm, '').split('"env":')[0]
  assert.doesNotMatch(top, /"SITE_ENV"|"REQUIRE_ACCESS"/)
})
