'use server'
import { getCloudflareContext } from '@opennextjs/cloudflare'
import { headers } from 'next/headers'
import { type ContactEnv, type ContactResult, submitContact } from '../../lib/contact'

/**
 * The /contact form's server action. It runs in the Worker and checks Cloudflare Turnstile, the honeypot, the fields and a
 * per-IP rate limit before sending the message to SupDesk (src/lib/contact.ts). Next only runs a server action for a request
 * from the site's own origin. Release snapshots are static exports, which can't hold server actions, so their builds swap
 * this file for actions.snapshot.ts (next.config.ts).
 *
 * Bindings: SUPDESK_API_KEY and TURNSTILE_SECRET_KEY (`wrangler secret put` per Worker) and CONTACT_LIMIT (wrangler.jsonc).
 * See "The contact form" in CONTRIBUTING.md.
 */
export async function sendContact(input: unknown): Promise<ContactResult> {
  let env: ContactEnv
  try {
    env = getCloudflareContext().env as ContactEnv
  } catch {
    // `next dev` outside the Worker: no bindings, so the secrets come from the environment and tokens may come from localhost.
    env = { SUPDESK_API_KEY: process.env.SUPDESK_API_KEY, TURNSTILE_SECRET_KEY: process.env.TURNSTILE_SECRET_KEY, SITE_ENV: 'local' }
  }
  const ip = (await headers()).get('cf-connecting-ip')
  return submitContact(input, env, ip)
}
