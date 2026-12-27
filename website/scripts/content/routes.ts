import { existsSync, readdirSync } from 'node:fs'
import path from 'node:path'

/**
 * Which markdown files the site publishes, and at which URL. This is the old VitePress `srcExclude` +
 * `rewrites` table: `docs/` is the single source for the guides, `website/` holds the site-only pages.
 *
 *   website/index.md                 → /
 *   website/{guide,cli,blog}/X.md    → /{guide,cli,blog}/X      (blog/index.md → /blog)
 *   website/search/X.md              → /X                       (search-intent pages live at the root)
 *   website/legal/X.md               → /X                       (/privacy, /terms, /code-signing-policy)
 *   docs/why.md                      → /guide/why-kinhin
 *   docs/forges/README.md            → /guide/forges/overview   (docs/forges.md owns /guide/forges)
 *   docs/forges/X.md, docs/X.md      → /guide/forges/X, /guide/X
 */

/** `docs/` pages the site does not publish: links to them go to GitHub instead. */
export const unpublished = new Set(['docs/app.md', 'docs/adding-a-forge.md'])

export interface Source {
  /** Repo-relative path, e.g. `docs/why.md`. */
  src: string
  /** URL path without a leading slash; `''` is the home page. */
  route: string
}

const docRenames: Record<string, string> = {
  'docs/why.md': 'guide/why-kinhin',
  'docs/forges/README.md': 'guide/forges/overview',
}

/** Site-only subfolders that live under `website/guide/` and reuse the parent route as a prefix. */
export const websiteGuideSubfolders = new Set(['architecture-diagrams'])

const websiteGuideSubfolderRoutes: Record<string, string> = {
  'architecture-diagrams': 'guide/architecture-diagrams',
}

export function routeFor(src: string): string | undefined {
  if (src === 'website/index.md') return ''
  if (src.startsWith('website/guide/')) {
    const sub = src.slice('website/guide/'.length)
    const slash = sub.indexOf('/')
    const folder = slash < 0 ? sub : sub.slice(0, slash)
    const page = slash < 0 ? sub : sub.slice(slash + 1)
    const root = websiteGuideSubfolderRoutes[folder]
    if (root) {
      if (page.endsWith('.md')) {
        const name = page.slice(0, -3)
        return name === 'index' ? root : `${root}/${name}`
      }
      return undefined
    }
    // top-level website/guide/X.md
    if (slash < 0 && page.endsWith('.md')) {
      const name = page.slice(0, -3)
      return name === 'index' ? 'guide' : `guide/${name}`
    }
    return undefined
  }
  let m = /^website\/(cli|blog)\/([^/]+)\.md$/.exec(src)
  if (m) return m[2] === 'index' ? m[1] : `${m[1]}/${m[2]}`
  m = /^website\/(?:search|legal)\/([^/]+)\.md$/.exec(src)
  if (m) return m[1]
  if (unpublished.has(src)) return undefined
  if (docRenames[src]) return docRenames[src]
  m = /^docs\/(forges\/|isolation\/)?([^/]+)\.md$/.exec(src)
  if (m) {
    const prefix = m[1] ? m[1].replace(/\/$/, '') + '/' : ''
    return `guide/${prefix}${m[2]}`
  }
  return undefined
}

function mdIn(root: string, dir: string): string[] {
  const abs = path.join(root, dir)
  if (!existsSync(abs)) return []
  return readdirSync(abs, { withFileTypes: true })
    .filter((e) => e.isFile() && e.name.endsWith('.md'))
    .map((e) => `${dir}/${e.name}`)
    .sort()
}

/** Every published source under `root` (the repo root, or a checkout of an old tag). */
export function collect(root: string): Source[] {
  const files = [
    'website/index.md',
    ...['guide', 'cli', 'blog', 'search', 'legal'].flatMap((d) => mdIn(root, `website/${d}`)),
    ...[...websiteGuideSubfolders].flatMap((folder) => mdIn(root, `website/guide/${folder}`)),
    ...mdIn(root, 'docs'),
    ...mdIn(root, 'docs/forges'),
    ...mdIn(root, 'docs/isolation'),
  ].filter((f) => existsSync(path.join(root, f)))
  const byRoute = new Map<string, Source>()
  for (const src of files) {
    const route = routeFor(src)
    if (route === undefined) continue
    const prior = byRoute.get(route)
    // Same URL from two files: the site-only page wins, as it did under VitePress.
    if (prior && prior.src.startsWith('website/') && src.startsWith('docs/')) continue
    byRoute.set(route, { src, route })
  }
  return [...byRoute.values()]
}
