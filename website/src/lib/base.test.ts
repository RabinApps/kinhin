import assert from 'node:assert/strict'
import { test } from 'node:test'
import { isSitePath, withBase } from './base.ts'

test('a link browsers resolve to another site is not a site path', () => {
  for (const href of ['//evil.example', '/\\evil.example', '/\t/evil.example', '/\n/evil.example', '/\r/evil.example']) {
    assert.notEqual(new URL(href, 'https://kinhin.dev').host, 'kinhin.dev', `${JSON.stringify(href)} should leave the site`)
    assert.equal(isSitePath(href), false, JSON.stringify(href))
    assert.equal(withBase(href), href)
  }
})

test('ordinary paths are site paths, other links are not', () => {
  for (const href of ['/', '/guide/quick-start', '/guide/security#known-limits']) assert.equal(isSitePath(href), true, href)
  for (const href of ['', '#top', 'guide', 'https://kinhin.dev/', 'mailto:a@b.c']) assert.equal(isSitePath(href), false, href)
})
