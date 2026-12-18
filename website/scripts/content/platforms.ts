import type { Element, Root } from 'hast'
import { visit } from 'unist-util-visit'
import { platformLabel, platformScope, type Platform } from '../../platforms.ts'
import { headingLines } from './text.ts'

/** The facts of one page: its own, and those of its sections by heading id. */
export interface PagePlatforms {
  page?: Platform
  sections: Map<string, Platform>
}

export function platformsFor(route: string, facts: Record<string, Platform>): PagePlatforms {
  const sections = new Map<string, Platform>()
  for (const [key, fact] of Object.entries(facts)) {
    if (key.startsWith(`${route}#`)) sections.set(key.slice(route.length + 1), fact)
  }
  return { page: facts[route], sections }
}

/** Keys that name a page or an h2/h3 the site does not have. `headings` holds each route's heading ids. */
export function unknownPlatformKeys(facts: Record<string, Platform>, headings: Map<string, Set<string>>): string[] {
  return Object.keys(facts).flatMap((key) => {
    const hash = key.indexOf('#')
    const route = hash < 0 ? key : key.slice(0, hash)
    const ids = headings.get(route)
    if (!ids) return [`platforms.ts: ${key}: no page /${route}`]
    if (hash >= 0 && !ids.has(key.slice(hash + 1))) return [`platforms.ts: ${key}: no such h2 or h3 on /${route}`]
    return []
  })
}

/**
 * Puts each marked heading in a row with a <kinhin-platform> (src/lib/hast.tsx draws it). The heading element itself is not
 * touched, so its id, anchor, text and the table of contents stay as they were. Runs after the sanitizer.
 */
export function markSections(tree: Root, { sections }: PagePlatforms): void {
  const found: { parent: { children: unknown[] }; heading: Element; fact: Platform }[] = []
  visit(tree, 'element', (node: Element, _index, parent) => {
    if ((node.tagName !== 'h2' && node.tagName !== 'h3') || !parent) return
    const fact = sections.get(String(node.properties.id ?? ''))
    if (fact) found.push({ parent, heading: node, fact })
  })
  for (const { parent, heading, fact } of found) {
    const badge: Element = { type: 'element', tagName: 'kinhin-platform', properties: { on: fact.on, ...(fact.note ? { note: fact.note } : {}) }, children: [] }
    parent.children[parent.children.indexOf(heading)] = {
      type: 'element',
      tagName: 'div',
      properties: { className: ['platform-row', `platform-row-${heading.tagName}`] },
      children: [heading, badge],
    }
  }
}

const sentence = (fact: Platform): string => `${platformLabel(fact)}.${fact.note ? ` ${fact.note}` : ''}`

/** The same facts as plain lines in a page's markdown copy: under the title, and under each marked heading. */
export function markMarkdown(md: string, { page, sections }: PagePlatforms): string {
  if (!page && !sections.size) return md
  const lines = md.split('\n')
  let titled = false
  const inserts: { after: number; text: string }[] = []
  for (const { id, depth, endLine } of headingLines(md)) {
    if (depth === 1 && !titled) {
      titled = true
      if (page) inserts.push({ after: endLine, text: `${platformLabel(page)}. ${platformScope}${page.note ? ` ${page.note}` : ''}` })
    } else if ((depth === 2 || depth === 3) && sections.has(id)) {
      inserts.push({ after: endLine, text: sentence(sections.get(id)!) })
    }
  }
  for (const { after, text } of inserts.reverse()) lines.splice(after, 0, '', text)
  return lines.join('\n')
}
