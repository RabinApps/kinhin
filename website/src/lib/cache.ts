/**
 * Cache-Control for everything the site serves, in one place (the "Caching" table in the community follow-up PR).
 *
 * - Pages (HTML): `max-age=0, must-revalidate`. A browser asks again on every visit and gets a cheap 304 while the page is
 *   unchanged. Every page is rebuilt on each deploy, and discussion events deploy (community-rebuild.yml), so a thread or
 *   category must never be held past one. This replaces OpenNext's default for prerendered pages,
 *   `s-maxage=31536000, stale-while-revalidate=2592000`, which would let a shared cache keep a page for a year.
 * - `/_next/static/…`: content-hashed names, so a year and `immutable`.
 * - `/api/…`: per reader and carries a GitHub token: `no-store`.
 * - Generated files (the `.md` copies, llms.txt, the feed, the search index, the sitemap): five minutes in browsers, an hour
 *   at the edge, as their routes say (OpenNext's year-long default is replaced). Other files (images, video): an hour. public/_headers says the same for the files the assets
 *   layer serves without running the Worker.
 */
export const CACHE = {
  page: 'public, max-age=0, must-revalidate',
  immutable: 'public, max-age=31536000, immutable',
  file: 'public, max-age=3600',
  /** Files the app generates (markdown copies, llms.txt, the feed, the search index, the sitemap). */
  generated: 'public, max-age=300, s-maxage=3600',
  none: 'no-store',
} as const

const isHTML = (contentType: string | null) => !!contentType && /^text\/html\b/i.test(contentType)

/** The Cache-Control a response should leave with: `override` replaces whatever it has, `fallback` fills one it lacks. */
export function cacheControlFor(pathname: string, contentType: string | null, current: string | null = null): { override?: string; fallback?: string } {
  if (/^\/api(\/|$)/.test(pathname)) return { override: CACHE.none }
  if (/^\/_next\/static\//.test(pathname)) return { override: CACHE.immutable }
  if (isHTML(contentType)) return { override: CACHE.page }
  // OpenNext serves prerendered route handlers with `s-maxage=<seconds left of a year>, stale-while-revalidate=2592000`,
  // dropping the route's own header: put the generated files' back.
  if (current && /stale-while-revalidate=2592000/.test(current)) return { override: CACHE.generated }
  return { fallback: CACHE.file }
}

/** `res` with its Cache-Control set by `cacheControlFor`. Redirects and refusals that set their own keep it (not HTML). */
export function withCacheControl(res: Response, pathname: string): Response {
  const rule = cacheControlFor(pathname, res.headers.get('content-type'), res.headers.get('cache-control'))
  const value = rule.override ?? (res.headers.has('cache-control') ? undefined : rule.fallback)
  if (!value || res.headers.get('cache-control') === value) return res
  const out = new Response(res.body, res)
  out.headers.set('cache-control', value)
  return out
}
