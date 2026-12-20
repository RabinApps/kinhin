/**
 * The contract between a ```mermaid fence and the site's one diagram component.
 *
 * A fence is the only source of a diagram: GitHub and `<page>.md` show it as it is, and the build turns it into static SVG
 * (nothing diagram-related runs in the reader's browser). Mermaid ignores `%%` comments, so the extra facts the site needs
 * live in them:
 *
 *   %% kinhin: view=iso title="Two runners in one macOS VM"
 *   %% kinhin: r1 role=macos shape=room col=1 row=0 side=top
 *
 * An isometric drawing is placed by hand. `col` runs down to the right on screen and `row` down to the left; a node's are its
 * centre inside its zone, a zone's are where its own grid starts, and decimals are fine. `pcol`, `prow` and `pside` replace them
 * on a phone. `jobs=kinhin` on the whole diagram sends small blocks along the links into that node, and shares them out evenly over the links out of it.
 */

/** What a part of the system is. Each has its own colour tokens (--dg-<role>-top/-left/-right/-line in globals.css). */
/** A forge with its own brand colour: `github`, `gitlab`, `gitea`, `forgejo`, `buildkite`, `azure` and `bitbucket` are forges too, drawn in the mark's colour. */
export const BRAND_ROLES = ['github', 'gitlab', 'gitea', 'forgejo', 'buildkite', 'azure', 'bitbucket'] as const
export const ROLES = ['forge', ...BRAND_ROLES, 'kinhin', 'macos', 'linux', 'docker', 'host', 'neutral'] as const
export type Role = (typeof ROLES)[number]

/** How an isometric node is drawn, so that colour is never the only thing that tells two roles apart. */
export const SHAPES = ['block', 'room', 'tower', 'stack', 'disk', 'gate', 'tile'] as const
export type Shape = (typeof SHAPES)[number]

/** The glyph on a flat card's coloured tile (flat.ts draws them). Without `icon=`, a card gets its role's default. */
export const ICONS = ['play', 'terminal', 'gear', 'phone', 'image', 'film', 'folder', 'file', 'upload', 'cloud', 'box', 'chip', 'check', 'question', 'user', 'key', 'lock', 'shield', 'queue', 'clock'] as const
export type Icon = (typeof ICONS)[number]

/** The marks that can lie on top of an isometric block (iso-draw.ts reads them from the Mac app's ForgeIcons). */
export const LOGOS = ['github', 'gitlab', 'gitea', 'forgejo', 'buildkite', 'azuredevops', 'bitbucket'] as const
export type Logo = (typeof LOGOS)[number]

/**
 * Where an isometric label goes: above, below or level with the piece, or past the edge of its floor in one of the four
 * directions the floor runs.
 */
export const SIDES = ['top', 'bottom', 'left', 'right', 'top-left', 'top-right', 'bottom-left', 'bottom-right'] as const
export type Side = (typeof SIDES)[number]

/** Placement for the isometric view; the `p` ones are for a phone and fall back to the others. */
export interface Placement {
  col?: number
  row?: number
  pcol?: number
  prow?: number
  side?: Side
  pside?: Side
}

export interface DiagramNode extends Placement {
  id: string
  /** Label lines, plain text (`<br>` and `\n` are already split). */
  lines: string[]
  role: Role
  shape: Shape
  /** Id of the innermost subgraph holding the node. */
  zone?: string
  /** Isometric view: this tile is the floor area under these nodes, so it needs no place of its own. */
  under?: string[]
  /** Mermaid `{…}`: a question. */
  decision?: boolean
  /** Something kinhin does NOT enforce. Drawn flat and dashed, never as a wall. */
  open?: boolean
  icon?: Icon
  /** Isometric view: whose mark lies on top of the block. The label still says the name. */
  logo?: Logo
}
export interface DiagramZone extends Placement {
  id: string
  label: string
  parent?: string
  role: Role
  open?: boolean
}
/** `from` and `to` name a node or a zone. */
export interface DiagramEdge {
  from: string
  to: string
  label?: string
  both?: boolean
  dashed?: boolean
}
export interface DiagramSpec {
  view: 'iso' | 'flat'
  title: string
  /** A list under the drawing, from `%% kinhin: legend="Heading: one; two"`. */
  legend?: { heading: string; items: string[] }
  direction: 'LR' | 'TB'
  nodes: DiagramNode[]
  zones: DiagramZone[]
  edges: DiagramEdge[]
  /** Isometric view: the node that small moving jobs pass through, from each link into it to each link out of it in turn. */
  jobs?: string
  /** The fence as written. */
  source: string
}

/**
 * A finished drawing. `svg` is one `<svg viewBox="0 0 width height">` with no ids, no <style>, no inline colours and no
 * script: colours come from classes (below), so one drawing serves both themes, print and forced colours. One viewBox unit
 * is one CSS pixel at the width it was drawn for.
 *
 * Classes: `dg-r-<role>` on a group sets the colours its children use: `dg-top`, `dg-left`, `dg-right` (solid faces),
 * `dg-floor` / `dg-floor-side` (a zone's slab), `dg-open` (dashed outline, no fill), `dg-edge` (a link), `dg-flow` (its
 * moving dashes, drawn over dg-edge), `dg-arrow`, and in the isometric view (`dg-iso` on the svg) `dg-track` (the band a link
 * runs in), `dg-floor-end` (a slab's right side), `dg-room` (the floor of a room) `dg-ring` (kinhin's mark) and `dg-logo` (a forge's), `dg-jobs` and `dg-job` (iso-jobs.ts); `dg-label`, `dg-sub` (second line), `dg-zone-label`, `dg-edge-label`.
 * Every node group also carries `data-node="<id>"`, every link group `data-from` and `data-to`.
 */
export interface Drawing {
  svg: string
  width: number
  height: number
}

/** Inner widths the drawings are made for: the docs column (the homepage's panels too) and a 375px phone. */
export const WIDTHS = { docs: 551, phone: 293 } as const
/** No text in a drawing may be smaller than this at the width it is made for. */
export const MIN_TEXT = 12

export type Render = (spec: DiagramSpec, width: number) => Drawing | Promise<Drawing>

export const escapeXml = (s: string): string =>
  s.replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]!)
