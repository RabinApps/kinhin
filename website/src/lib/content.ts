import fs from 'node:fs'
import path from 'node:path'
import type { Root } from 'hast'
import type { Platform } from '../../platforms.ts'
import { sidebar, flattenSidebar, type SidebarItem } from '../../site.config.ts'

/** Server-only reads of website/.generated (written by scripts/content/build.ts before `next build`). */
const dir = path.join(process.cwd(), '.generated')

export interface PageMeta {
  route: string
  src: string
  title: string
  description: string
  headings: { depth: number; text: string; id: string }[]
  platform?: Platform
  date?: string
}
/** One tab of the install terminal. Each line starts with its prompt ("$ ", "> "), "# " for a comment or "✓ " for the result. */
export interface Setup {
  name: string
  /** The tabs under the terminal's: each way to install. Each swaps line `at` of `lines` for its `line`; the one named by `open` (the first by default) is open to begin with and `lines` shows it. */
  methods?: { name: string; line: string }[]
  open?: string
  /** The line of `lines` a method replaces. Defaults to 0. */
  at?: number
  lines: string[]
  /** What the commands leave out, right under the terminal. */
  note?: { text: string; link: string; linkText: string }
}
export interface HomeData {
  /** How to get started on each system. A release snapshot from before the tabs gets one, made from its install commands. */
  setups: Setup[]
  /** A line under the install commands. Only in older releases' index.md. */
  installNote?: { text: string; link: string; linkText: string }
  /** The line above the fleet diagram. */
  fleetNote?: { text: string; link: string; linkText: string }
  /** The link under the isolation diagram. Missing from older releases' index.md too. */
  isolationNote?: { link: string; linkText: string }
  hero: { name?: string; text: string; tagline: string; actions: { theme: string; text: string; link: string }[] }
  features: { icon?: { src: string }; title: string; details: string; link: string; linkText: string }[]
  questions: { group: string; links: { text: string; href: string }[] }[]
}
export interface Manifest {
  version: string
  snapshot: boolean
  versions: string[]
  /** GitHub stars when the build could read them, otherwise null. */
  stars: number | null
  pages: PageMeta[]
  home: HomeData
  /** GitHub Discussions threads per category, newest first, read at build time; null without GITHUB_TOKEN or on error. */
  community: { threads: Record<string, DiscussionSummary[]> | null }
}
export interface DiscussionSummary {
  number: number
  title: string
  url: string
  author: string | null
  comments: number
  createdAt: string
  updatedAt: string
  upvotes: number
  answered: boolean
}
/** A thread page's data: its summary, category key, a one-line description and the rendered opening post. */
export interface DiscussionMeta extends DiscussionSummary {
  category: string
  description: string
}

let cached: Manifest | undefined
export function getManifest(): Manifest {
  return (cached ??= JSON.parse(fs.readFileSync(path.join(dir, 'manifest.json'), 'utf8')) as Manifest)
}

const fileName = (route: string) => (route === '' ? 'index' : route.replace(/\//g, '__'))

export function getPage(route: string): { meta: PageMeta; tree: Root } | undefined {
  const meta = getManifest().pages.find((p) => p.route === route)
  if (!meta) return undefined
  const tree = JSON.parse(fs.readFileSync(path.join(dir, 'pages', fileName(route) + '.json'), 'utf8')) as Root
  return { meta, tree }
}

/** Every thread with a page (/community/<number>), from the manifest. */
export function discussionNumbers(): number[] {
  return Object.values(getManifest().community?.threads ?? {}).flatMap((list) => list.map((t) => t.number))
}
export function getDiscussion(n: number): { meta: DiscussionMeta; tree: Root } | undefined {
  const file = path.join(dir, 'discussions', `${n}.json`)
  return fs.existsSync(file) ? (JSON.parse(fs.readFileSync(file, 'utf8')) as { meta: DiscussionMeta; tree: Root }) : undefined
}

export function getMarkdown(route: string): string | undefined {
  const file = path.join(dir, 'md', (route === '' ? 'index' : route) + '.md')
  return fs.existsSync(file) ? fs.readFileSync(file, 'utf8') : undefined
}

export const readGenerated = (name: string): string => fs.readFileSync(path.join(dir, name), 'utf8')

/**
 * Links in site.config's sidebar that have a page in this build. A release snapshot is built from an old tag, so it lacks
 * every page added since; the navigation must not offer them (they 404 under the snapshot's base path).
 */
export function sidebarLinksInBuild(): string[] {
  const routes = new Set(getManifest().pages.map((p) => '/' + p.route))
  return flattenSidebar()
    .map((l) => l.link)
    .filter((link) => routes.has(link))
}

/** Title of the sidebar group holding `link`, and the neighbours in reading order. */
export function sidebarContext(route: string): { group?: string; prev?: { text: string; link: string }; next?: { text: string; link: string } } {
  const link = '/' + route
  const routes = new Set(sidebarLinksInBuild())
  const flat = flattenSidebar().filter((l) => routes.has(l.link))
  const i = flat.findIndex((l) => l.link === link)
  const group = sidebar.find((g) => contains(g, link))?.text
  return { group, prev: i > 0 ? flat[i - 1] : undefined, next: i >= 0 && i < flat.length - 1 ? flat[i + 1] : undefined }
}
const contains = (item: SidebarItem, link: string): boolean => item.link === link || (item.items ?? []).some((c) => contains(c, link))
