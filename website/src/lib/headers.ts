import { embedsGiscus, isContactPage } from './route.ts'

/**
 * Security headers. Static files get `securityHeaders` from public/_headers (src/lib/headers.test.ts fails if the two drift);
 * pages get them from the Worker (src/middleware.ts) through `headersFor`, whose CSP adds the embeds below.
 */
// Scripts: the theme bootstrap and Next's own payload are inline, hence 'unsafe-inline' (pages are prerendered, so there is no
// per-request nonce); markdown is sanitised at build time. Everything else is same-origin: a page load makes no third-party
// call. Two pages allow one embed each, which loads because opening that page is the reader's choice:
// - Cloudflare Turnstile, the contact form's human check, on /contact only (src/components/ContactForm.tsx): its script and
//   its iframe. The form itself talks only to the site (a server action), so connect-src stays 'self'.
// - giscus (GitHub Discussions comments), on /community, its thread pages and blog posts (src/components/Giscus.tsx): its
//   script, its stylesheet (which sizes and un-borders the iframe) and its iframe.
const directives = (extra: { script?: string; style?: string; frame?: string } = {}) =>
  [
    "default-src 'self'",
    `script-src 'self' 'unsafe-inline'${extra.script ? ' ' + extra.script : ''}`,
    `style-src 'self' 'unsafe-inline'${extra.style ? ' ' + extra.style : ''}`,
    "img-src 'self' data:",
    "media-src 'self'",
    "font-src 'self' data:",
    "connect-src 'self'",
    ...(extra.frame ? [`frame-src ${extra.frame}`] : []),
    "object-src 'none'",
    "base-uri 'self'",
    "form-action 'self'",
    "frame-ancestors 'none'",
  ].join('; ')

const CSP = directives()
export const GISCUS_ORIGIN = 'https://giscus.app'
export const TURNSTILE_ORIGIN = 'https://challenges.cloudflare.com'
/** The policy on every other page: no third-party origin at all. */
export const pageCSP = CSP
/** The policy on pages that embed giscus: its script, stylesheet and iframe. */
export const giscusCSP = directives({ script: GISCUS_ORIGIN, style: GISCUS_ORIGIN, frame: GISCUS_ORIGIN })
/** The policy on /contact: Turnstile's script and iframe. */
export const contactCSP = directives({ script: TURNSTILE_ORIGIN, frame: TURNSTILE_ORIGIN })

export const securityHeaders: Record<string, string> = {
  'content-security-policy': CSP,
  'strict-transport-security': 'max-age=31536000',
  'x-content-type-options': 'nosniff',
  'referrer-policy': 'strict-origin-when-cross-origin',
  'permissions-policy': 'camera=(), microphone=(), geolocation=(), payment=(), usb=()',
  'x-frame-options': 'DENY',
  'cross-origin-opener-policy': 'same-origin',
  'x-permitted-cross-domain-policies': 'none',
}

/** A copy of `res` with every security header it does not set itself (the image optimizer's own policy is stricter). */
export function withSecurityHeaders(res: Response): Response {
  const out = new Response(res.body, res)
  for (const [name, value] of Object.entries(securityHeaders)) if (!out.headers.has(name)) out.headers.set(name, value)
  return out
}

/** The headers for a page: the strict set, with the giscus CSP on the pages that embed it and the Turnstile CSP on /contact. */
export function headersFor(pathname: string): Record<string, string> {
  const csp = embedsGiscus(pathname) ? giscusCSP : isContactPage(pathname) ? contactCSP : pageCSP
  return { ...securityHeaders, 'content-security-policy': csp }
}
