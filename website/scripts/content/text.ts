import { parse as parseYaml } from 'yaml'
import GithubSlugger from 'github-slugger'
import { unified } from 'unified'
import remarkParse from 'remark-parse'
import remarkGfm from 'remark-gfm'
import { visit } from 'unist-util-visit'
import type { Heading, Root } from 'mdast'

const FRONTMATTER = /^---\r?\n([\s\S]*?)\r?\n---\r?\n?/

export interface Frontmatter {
  title?: string
  description?: string
  [key: string]: unknown
}

export function parseFrontmatter(raw: string): { data: Frontmatter; content: string } {
  const m = FRONTMATTER.exec(raw)
  if (!m) return { data: {}, content: raw }
  let data: Frontmatter = {}
  try {
    data = (parseYaml(m[1]) as Frontmatter) ?? {}
  } catch {
    /* a malformed block is treated as no frontmatter, like the old reader */
  }
  return { data, content: raw.slice(m[0].length) }
}

export function firstParagraph(content: string): string {
  const lines: string[] = []
  let seenH1 = !/^#\s/m.test(content)
  for (const line of content.split('\n')) {
    if (/^#\s/.test(line)) {
      seenH1 = true
      continue
    }
    if (!seenH1) continue
    const t = line.trim()
    if (!t) {
      if (lines.length) break
      continue
    }
    if (/^(#|```|~~~|<|\||-\s|\*\s|\d+\.\s|!\[|>|:::)/.test(t)) {
      if (lines.length) break
      continue
    }
    lines.push(t)
  }
  return lines.join(' ').replace(/\[([^\]]+)\]\([^)]*\)/g, '$1').replace(/[`*_]/g, '')
}

const processor = unified().use(remarkParse).use(remarkGfm)

function nodeText(node: unknown): string {
  const n = node as { value?: string; children?: unknown[] }
  if (typeof n.value === 'string') return n.value
  return (n.children ?? []).map(nodeText).join('')
}

export interface Heading2 {
  depth: number
  text: string
  id: string
}

/** Every heading, with the id rehype-slug gives it at render time (both use github-slugger) and the line it ends on (1-based). */
export function headingLines(md: string): { depth: number; text: string; id: string; endLine: number }[] {
  const slugger = new GithubSlugger()
  const found: { depth: number; text: string; id: string; endLine: number }[] = []
  visit(processor.parse(md) as Root, 'heading', (node: Heading) => {
    const text = nodeText(node).trim()
    found.push({ depth: node.depth, text, id: slugger.slug(text), endLine: node.position!.end.line })
  })
  return found
}

/** The page's title (its first h1), and its h2/h3. */
export function extractHeadings(md: string): { h1?: string; headings: Heading2[] } {
  const all = headingLines(md)
  return {
    h1: all.find((h) => h.depth === 1)?.text,
    headings: all.filter((h) => h.depth === 2 || h.depth === 3).map(({ depth, text, id }) => ({ depth, text, id })),
  }
}

/** Plain text of a markdown page, for the search index. */
export function plainText(md: string): string {
  const tree = processor.parse(md) as Root
  const out: string[] = []
  visit(tree, (node) => {
    if (node.type === 'text' || node.type === 'inlineCode') out.push((node as { value: string }).value)
    else if (node.type === 'code') out.push((node as { value: string }).value)
    else if (node.type === 'paragraph' || node.type === 'heading' || node.type === 'listItem') out.push('\n')
  })
  return out.join(' ').replace(/\s+/g, ' ').trim()
}
