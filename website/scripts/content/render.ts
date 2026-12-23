import { unified } from 'unified'
import remarkParse from 'remark-parse'
import remarkGfm from 'remark-gfm'
import remarkDirective from 'remark-directive'
import remarkRehype from 'remark-rehype'
import rehypeRaw from 'rehype-raw'
import rehypeSanitize, { defaultSchema, type Options as SanitizeOptions } from 'rehype-sanitize'
import rehypeSlug from 'rehype-slug'
import rehypeShiki from '@shikijs/rehype'
import { visit } from 'unist-util-visit'
import { toString } from 'hast-util-to-string'
import type { Root as HastRoot, Element } from 'hast'
import type { Root as MdRoot } from 'mdast'
import { drawDiagram } from './diagrams/index.ts'

/**
 * Markdown → hast, done at build time and stored as JSON so the Worker never ships unified or shiki:
 * the app only turns the stored tree into React (src/lib/hast.tsx).
 *
 * Directives (written by build.ts from the VitePress syntax):
 *   :::tip[Title] … :::      → <callout kind="tip" title="Title">
 *   :::::audience-tabs + ::::human / ::::agent → <audience-tabs> with <audience-panel which="…">
 *   ::search-next-steps      → <search-next-steps>
 * and ```mermaid fences → <kinhin-diagram>, with the finished SVG (diagrams/).
 */

const CALLOUTS = new Set(['tip', 'warning', 'danger', 'info', 'details'])

function remarkSiteDirectives() {
  return (tree: MdRoot) => {
    visit(tree, (node: any) => {
      if (node.type !== 'containerDirective' && node.type !== 'leafDirective') return
      const data = (node.data ??= {})
      if (node.type === 'leafDirective' && node.name === 'search-next-steps') {
        data.hName = 'search-next-steps'
      } else if (node.type === 'containerDirective' && CALLOUTS.has(node.name)) {
        const first = node.children[0]
        let title = ''
        if (first?.data?.directiveLabel) {
          title = first.children.map((c: any) => c.value ?? '').join('')
          node.children.shift()
        }
        data.hName = 'callout'
        data.hProperties = { kind: node.name, title }
      } else if (node.type === 'containerDirective' && node.name === 'audience-tabs') {
        data.hName = 'audience-tabs'
      } else if (node.type === 'containerDirective' && node.name === 'platform-tabs') {
        data.hName = 'platform-tabs'
      } else if (node.type === 'containerDirective' && node.name === 'platform') {
        // :::platform{which=linux label="Linux" sync=linux} → one drawing in a platform-tabs list
        data.hName = 'platform-panel'
        const a = node.attributes ?? {}
        data.hProperties = { which: a.which, label: a.label, sync: a.sync }
      } else if (node.type === 'containerDirective' && (node.name === 'human' || node.name === 'agent')) {
        data.hName = 'audience-panel'
        data.hProperties = { which: node.name }
      } else {
        // An unknown container from an old tag degrades to a plain block instead of failing the snapshot.
        data.hName = 'div'
      }
    })
  }
}

export interface RenderOptions {
  /** The page, for error messages. */
  where?: string
  /** Told about a diagram that cannot be drawn; the page then shows its source as text. Without it, the error is thrown. */
  onDiagramError?: (message: string) => void
}

/**
 * Draws every ```mermaid fence at build time. This runs after the sanitizer and <kinhin-diagram> is not on its allowlist, so the SVG
 * a page inlines can only come from diagrams/, never from markup in a document.
 */
function rehypeDiagrams() {
  return async (tree: HastRoot, file: { data: unknown }): Promise<void> => {
    const { where = 'a page', onDiagramError } = file.data as RenderOptions
    const found: { source: string; parent: { children: unknown[] }; index: number }[] = []
    visit(tree, 'element', (node: Element, index, parent) => {
      if (node.tagName !== 'pre' || !parent || index === undefined) return
      const code = node.children[0] as Element | undefined
      const cls = (code?.properties?.className as string[] | undefined) ?? []
      if (code?.tagName === 'code' && cls.includes('language-mermaid')) found.push({ source: toString(code), parent, index })
    })
    for (const { source, parent, index } of found) {
      let properties: Record<string, string>
      try {
        properties = { drawn: JSON.stringify(await drawDiagram(source, where)) }
      } catch (e) {
        if (!onDiagramError) throw e
        onDiagramError((e as Error).message)
        properties = { source }
      }
      parent.children[index] = { type: 'element', tagName: 'kinhin-diagram', properties, children: [] }
    }
  }
}

/**
 * Images are same-origin only. The sanitizer's protocol list stops `https://…` but lets a network-path URL (`//host/x.png`, or
 * `/\\host/x.png`, which URL parsers read the same way) through, so each `src` is resolved against a throwaway origin and any
 * that leaves it loses its `src`.
 */
function rehypeSameOriginImages() {
  const base = 'https://kinhin.invalid'
  const sameOrigin = (url: string): boolean => {
    try {
      return new URL(url, base).origin === base
    } catch {
      return false
    }
  }
  return (tree: HastRoot) => {
    visit(tree, 'element', (node: Element) => {
      const props = node.properties
      if (!props) return
      if (node.tagName === 'img' && typeof props.src === 'string' && !sameOrigin(props.src)) delete props.src
      // `<picture><source srcset>` is allowed too, and takes a list: "url 1x, url 2x". One candidate that leaves the site drops the list.
      if (node.tagName === 'img' || node.tagName === 'source') {
        const set = props.srcSet ?? props.srcset
        const text = Array.isArray(set) ? set.join(', ') : typeof set === 'string' ? set : undefined
        if (text !== undefined && !text.split(',').every((c) => sameOrigin(c.trim().split(/\s+/)[0] ?? ''))) {
          delete props.srcSet
          delete props.srcset
        }
      }
    })
  }
}

/** A `#` link on h2/h3 so a section can be linked to. */
function rehypeAnchors() {
  return (tree: HastRoot) => {
    visit(tree, 'element', (node: Element) => {
      if ((node.tagName === 'h2' || node.tagName === 'h3') && node.properties?.id) {
        node.children.push({ type: 'element', tagName: 'a', properties: { className: ['anchor'], href: `#${node.properties.id}`, ariaLabel: 'Link to this section' }, children: [{ type: 'text', value: '#' }] })
      }
    })
  }
}

/** From how many characters in its longest cell a column counts as prose, and as long prose. */
const PROSE_COLUMN = 24
const LONG_PROSE_COLUMN = 70

/**
 * Marks the table columns that hold prose, on their header cell. A browser shrinks a column to its longest word before it lets a
 * table scroll, so on a phone a sentence became a 30-line strip; globals.css gives the marked columns a width worth reading.
 * CSS cannot tell such a column from a "Yes" one, and short ones must stay narrow.
 */
function rehypeTableColumns() {
  return (tree: HastRoot) => {
    visit(tree, 'element', (table: Element) => {
      if (table.tagName !== 'table') return
      const rows: Element[][] = []
      visit(table, 'element', (row: Element) => {
        if (row.tagName === 'tr') rows.push(row.children.filter((c): c is Element => c.type === 'element' && (c.tagName === 'td' || c.tagName === 'th')))
      })
      rows[0]?.forEach((cell, column) => {
        const longest = Math.max(...rows.map((row) => (row[column] ? toString(row[column]).trim().length : 0)))
        if (longest < PROSE_COLUMN) return
        cell.properties = { ...cell.properties, className: [longest < LONG_PROSE_COLUMN ? 'col-prose' : 'col-prose-long'] }
      })
    })
  }
}

/**
 * Markdown may contain raw HTML (docs are written for GitHub), and an old tag's docs are rendered too, so nothing from it is
 * trusted: GitHub's allowlist (no script, iframe, object, form, style, event handlers or javascript: URLs) plus the few
 * custom elements the directives above produce. Raw `id` and `name` attributes keep GitHub's `user-content-` prefix, so a page cannot
 * shadow `window` or `document` properties (DOM clobbering); heading ids added afterwards by rehype-slug are not affected.
 */
export const sanitizeSchema: SanitizeOptions = {
  ...defaultSchema,
  // Images are same-origin only (the CSP's img-src agrees): an absolute http(s) `src` would be a third-party request, i.e. a tracking pixel.
  // (An empty list would mean "no restriction", so a protocol that never occurs stands in for "none": only relative URLs pass.)
  protocols: { ...defaultSchema.protocols, src: ['x-no-remote-images'] },
  tagNames: [...(defaultSchema.tagNames ?? []), 'callout', 'audience-tabs', 'audience-panel', 'platform-tabs', 'platform-panel', 'search-next-steps'],
  attributes: {
    ...defaultSchema.attributes,
    callout: ['kind', 'title'],
    'audience-panel': ['which'],
    'platform-panel': ['which', 'label', 'sync'],
  },
}

// Shiki writes `style="--shiki-light:#…;--shiki-dark:#…"` on every token, which repeats in the HTML and again in the RSC payload.
// Tokens get a short class instead; the few distinct colour pairs become rules in .generated/shiki.css (see shikiCss).
const tokenClasses = new Map<string, string>()
function tokenClass(style: string): string {
  let c = tokenClasses.get(style)
  if (!c) {
    c = `t${tokenClasses.size}`
    tokenClasses.set(style, c)
  }
  return c
}

/** The stylesheet for every token class handed out so far. github-dark's comment grey (#6a737d) is under 4.5:1 on the code background, so it is lifted. */
export function shikiCss(): string {
  return [...tokenClasses].map(([style, c]) => `.shiki .${c}{${style.replace(/--shiki-dark:#6a737d/i, '--shiki-dark:#9aa4b8')}}`).join('\n') + '\n'
}

const processor = unified()
  .use(remarkParse)
  .use(remarkGfm)
  .use(remarkDirective)
  .use(remarkSiteDirectives)
  .use(remarkRehype, { allowDangerousHtml: true })
  .use(rehypeRaw, { passThrough: [] })
  .use(rehypeSanitize, sanitizeSchema)
  .use(rehypeSameOriginImages)
  .use(rehypeDiagrams)
  .use(rehypeTableColumns)
  .use(rehypeSlug)
  .use(rehypeAnchors)
  .use(rehypeShiki, {
    themes: { light: 'github-light', dark: 'github-dark' },
    defaultColor: false,
    fallbackLanguage: 'text',
    lazy: false,
    transformers: [
      {
        name: 'kinhin-token-classes',
        span(node: any) {
          const style = node.properties?.style
          if (typeof style === 'string' && style.startsWith('--shiki-')) {
            node.properties.class = tokenClass(style)
            delete node.properties.style
          }
        },
      },
    ],
  } as never)

export async function toHast(md: string, options: RenderOptions = {}): Promise<HastRoot> {
  const tree = await processor.run(processor.parse(md), { data: { ...options } })
  return tree as HastRoot
}

/** JSON without source positions (they are most of the size and the app never reads them). */
export const hastJSON = (tree: HastRoot): string => JSON.stringify(tree, (k, v) => (k === 'position' ? undefined : v))
