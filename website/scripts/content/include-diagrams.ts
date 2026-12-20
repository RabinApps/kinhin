import { existsSync, readFileSync } from 'node:fs'
import path from 'node:path'
import { outsideFences } from './fences.ts'

const NAME = /^[a-z0-9-]+$/

/**
 * Replaces a line `<!-- diagram: fleet -->` with a ```mermaid fence holding `<dir>/fleet.mmd`, so a page can show a diagram that
 * lives in its own file. It runs on the page as read, before anything else looks at it: the renderer, the search index and the
 * `.md` copy all get an ordinary fence. A name is never a path, and one that names no file is reported with the page it is on.
 */
export function includeDiagrams(body: string, page: string, dir: string, errors: string[]): string {
  return outsideFences(body, (chunk) =>
    chunk.replace(/^[ \t]*<!--[ \t]*diagram:.*$/gm, (line) => {
      const name = /^<!-- diagram: (\S+) -->\s*$/.exec(line)?.[1]
      const file = name && NAME.test(name) ? path.join(dir, `${name}.mmd`) : undefined
      if (!file) errors.push(`${page}: write a diagram as  <!-- diagram: name -->  alone on its line, the name in lowercase letters, digits and hyphens: ${line.trim()}`)
      else if (!existsSync(file)) errors.push(`${page}: no diagram named "${name}" in website/diagrams/`)
      else return `\`\`\`mermaid\n${readFileSync(file, 'utf8').trimEnd()}\n\`\`\``
      return line
    }),
  )
}
