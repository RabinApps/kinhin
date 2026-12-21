import { embedsGiscus } from './route.ts'

/**
 * Security headers for every page the Worker serves (src/middleware.ts). Static files get the same set from public/_headers;
 * src/lib/headers.test.ts fails if the two drift.
 */
// Scripts: the theme bootstrap and Next's own payload are inline, hence 'unsafe-inline' (pages are prerendered, so there is no
// per-request nonce); markdown is sanitised at build time. Everything else is same-origin: the page makes no third-party calls.
// The one exception is giscus (GitHub Discussions comments): /community and blog posts may load its script, its stylesheet
// (which sizes and un-borders the iframe) and its iframe from giscus.app, and only after the reader asks for them (src/components/Giscus.tsx). Every other page keeps the strict policy.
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
/** The policy on pages that embed giscus: its script, stylesheet and iframe, nothing else. */
export const giscusCSP = directives({ script: GISCUS_ORIGIN, style: GISCUS_ORIGIN, frame: GISCUS_ORIGIN })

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

/** The headers for a page: the strict set, with the giscus CSP on the pages that embed it. */
export function headersFor(pathname: string): Record<string, string> {
  return embedsGiscus(pathname) ? { ...securityHeaders, 'content-security-policy': giscusCSP } : securityHeaders
}
