/**
 * The shapes of the isometric view (iso.ts): boxes on a floor, projected to SVG paths.
 *
 * The projection and the box and slab faces are adapted from isoplan (https://github.com/kayossouza/isoplan), under this licence:
 *
 * MIT License
 *
 * Copyright (c) 2026 Kayo Souza
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in all
 * copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 * SOFTWARE.
 */
import { readFileSync } from 'node:fs'
import type { DiagramEdge, DiagramNode, DiagramZone, Logo, Role, Shape } from './types.ts'

export type Pt = [x: number, y: number]
/** A box on the floor, in world units: x runs down to the right on screen, y down to the left, z up. */
export interface Box {
  x: number
  y: number
  w: number
  d: number
  h: number
  /** A floor without its empty left and right corners: the lowest and highest x - y it reaches. Those ends are upright on screen. */
  cut?: [left: number, right: number]
}
export interface Piece extends Box {
  node: DiagramNode
  zone?: Floor
  /** The sides of a room its links come from, each with how far along the wall its doorway is. */
  doors: Map<Dir, number>
}
export interface Floor extends Box {
  zone: DiagramZone
  parent?: Floor
}
export interface Link {
  edge: DiagramEdge
  role: Role
  from: Box
  to: Box
  /** Centre to centre, then cut to what is drawn. */
  path: Pt[]
  /** Short tracks from the nodes of a zone to the link that leaves it. */
  stubs: Pt[][]
}
export type Dir = '+x' | '-x' | '+y' | '-y'

/** One `col` or `row`. */
export const CELL = 100
export const COS = Math.cos(Math.PI / 6)
export const PAD = 16
export const SLAB = 16
export const TRACK = 6
export const BRIDGE = 13
const HEAD = 13
const WALL = 6
const DOOR = 12
export const SIZE: Record<Shape, [w: number, h: number]> = { block: [48, 30], room: [96, 40], tower: [70, 110], stack: [52, 42], disk: [54, 28], gate: [66, 58], tile: [58, 7] }

export const f = (n: number) => String(Math.round(n * 10) / 10 + 0)
const outline = (pts: Pt[]) => 'M' + pts.map((p) => `${f(p[0])} ${f(p[1])}`).join('L') + 'Z'
export const face = (cls: string, ...polys: Pt[][]) => `<path class="${cls}" d="${polys.map(outline).join('')}"/>`
export const centre = (b: Box): Pt => [b.x + b.w / 2, b.y + b.d / 2]
export const grow = (b: Box, by: number): Box => ({ x: b.x - by, y: b.y - by, w: b.w + 2 * by, d: b.d + 2 * by, h: b.h })
export const meet = (a: Box, b: Box) => a.x < b.x + b.w - 0.01 && b.x < a.x + a.w - 0.01 && a.y < b.y + b.d - 0.01 && b.y < a.y + a.d - 0.01
export const around = (list: Box[]): Box => {
  const [x, y] = [Math.min(...list.map((b) => b.x)), Math.min(...list.map((b) => b.y))]
  return { x, y, w: Math.max(...list.map((b) => b.x + b.w)) - x, d: Math.max(...list.map((b) => b.y + b.d)) - y, h: 0 }
}
export const segments = (path: Pt[]): [Pt, Pt][] => path.slice(1).map((b, i) => [path[i], b])
/** The floor a straight piece of track covers. */
export const strip = ([a, b]: [Pt, Pt], half: number): Box => ({ x: Math.min(a[0], b[0]) - half, y: Math.min(a[1], b[1]) - half, w: Math.abs(a[0] - b[0]) + 2 * half, d: Math.abs(a[1] - b[1]) + 2 * half, h: 0 })
export const heading = (a: Pt, b: Pt): Dir => (Math.abs(b[0] - a[0]) > Math.abs(b[1] - a[1]) ? (b[0] > a[0] ? '+x' : '-x') : b[1] > a[1] ? '+y' : '-y')
export const STEP: Record<Dir, Pt> = { '+x': [1, 0], '-x': [-1, 0], '+y': [0, 1], '-y': [0, -1] }
const BACK: Record<Dir, Dir> = { '+x': '-x', '-x': '+x', '+y': '-y', '-y': '+y' }

/** The point of a box's edge straight ahead of `p`. */
export const edgeOf = (b: Box, p: Pt, d: Dir): Pt => (d === '+x' ? [b.x + b.w, p[1]] : d === '-x' ? [b.x, p[1]] : d === '+y' ? [p[0], b.y + b.d] : [p[0], b.y])

export function fail(message: string): never {
  throw new Error(`iso: ${message}`)
}

export class Pen {
  readonly s: number
  ox = 0
  oy = 0
  constructor(s: number) {
    this.s = s
  }
  pt = (x: number, y: number, z = 0): Pt => [this.ox + (x - y) * COS * this.s, this.oy + ((x + y) / 2 - z) * this.s]
  flat(b: Box, z = 0): Pt[] {
    const [x, y, X, Y] = [b.x, b.y, b.x + b.w, b.y + b.d]
    const [l, r] = b.cut ?? [x - Y, X - y]
    const right: Pt[] = r < X - y ? [this.pt(y + r, y, z), this.pt(X, X - r, z)] : [this.pt(X, y, z)]
    const left: Pt[] = l > x - Y ? [this.pt(Y + l, Y, z), this.pt(x, x - l, z)] : [this.pt(x, Y, z)]
    return [this.pt(x, y, z), ...right, this.pt(X, Y, z), ...left]
  }
  box(x: number, y: number, z: number, w: number, d: number, h: number): string {
    const { pt } = this
    const [X, Y, Z] = [x + w, y + d, z + h]
    return face('dg-left', [pt(x, Y, z), pt(X, Y, z), pt(X, Y, Z), pt(x, Y, Z)]) + face('dg-right', [pt(X, y, z), pt(X, Y, z), pt(X, Y, Z), pt(X, y, Z)]) + face('dg-top', this.flat({ x, y, w, d, h }, Z))
  }
  slab(b: Box, thick: number): string {
    const [X, Y] = [b.x + b.w, b.y + b.d]
    const [x, y] = b.cut ? [Math.max(b.x, Y + b.cut[0]), Math.max(b.y, X - b.cut[1])] : [b.x, b.y]
    const side = (cls: string, p: Pt, q: Pt) => face(cls, [this.pt(...p), this.pt(...q), this.pt(...q, -thick), this.pt(...p, -thick)])
    return side('dg-floor-side', [x, Y], [X, Y]) + side('dg-floor-side dg-floor-end', [X, y], [X, Y]) + face('dg-floor', this.flat(b))
  }
  /** The six corners of a box on screen. */
  hull(b: Box): Pt[] {
    if (!b.h) return this.flat(b)
    const [x, y, X, Y] = [b.x, b.y, b.x + b.w, b.y + b.d]
    return [this.pt(x, y, b.h), this.pt(X, y, b.h), this.pt(X, y), this.pt(X, Y), this.pt(x, Y), this.pt(x, Y, b.h)]
  }
}

/** Tall back walls, low front walls, a doorway for each link, and the job inside. */
export function room(pen: Pen, p: Piece): string {
  const { x, y, w, h } = p
  const [low, job] = [w * 0.14, w * 0.3]
  const wall = (dir: Dir, from: number, to: number) => {
    const high = dir[0] === '-' ? h : low
    const door = p.doors.get(dir)
    // A doorway near a corner takes the stump of wall beside it too.
    const runs = (door === undefined ? [[from, to]] : [[from, door - DOOR], [door + DOOR, to]]).filter(([a, b]) => b - a > 20)
    const off = dir[0] === '-' ? 0 : w - WALL
    return runs.map(([a, b]) => (dir[1] === 'y' ? pen.box(x + a, y + off, 0, b - a, WALL, high) : pen.box(x + off, y + a, 0, WALL, b - a, high))).join('')
  }
  return wall('-y', 0, w) + wall('-x', WALL, w) + pen.box(x + (w - job) / 2, y + (w - job) / 2, 0, job, job, job) + wall('+x', WALL, w) + wall('+y', WALL, w - WALL)
}

function disk(pen: Pen, p: Piece, z: number, h: number): string {
  const [rx, ry] = [(p.w / 2) * pen.s * COS * Math.SQRT2, (p.w / 2) * pen.s * Math.SQRT1_2]
  const [x, low] = pen.pt(...centre(p), z)
  const top = low - h * pen.s
  const arc = (tx: number, ty: number, sweep: number) => `A${f(rx)} ${f(ry)} 0 0 ${sweep} ${f(tx)} ${f(ty)}`
  const half = (cls: string, side: 1 | -1) => `<path class="${cls}" d="M${f(x + side * rx)} ${f(top)}V${f(low)}${arc(x, low + ry, side > 0 ? 1 : 0)}V${f(top)}Z"/>`
  return half('dg-left', -1) + half('dg-right', 1) + `<path class="dg-top" d="M${f(x - rx)} ${f(top)}${arc(x + rx, top, 0)}${arc(x - rx, top, 0)}Z"/>`
}

const marks = new Map<Logo, string>()
/** A forge's mark lying on top of its block: upright to the reader and only flattened, so it keeps its shape. */
function logo(pen: Pen, p: Piece, name: Logo): string {
  let d = marks.get(name)
  if (!d) {
    const file = new URL(`../../../../Sources/kinhin-app/Resources/ForgeIcons/${name}.svg`, import.meta.url)
    d = /viewBox="0 0 24 24"[^]* d="([^"]+)"/.exec(readFileSync(file, 'utf8'))?.[1] ?? fail(`${name}.svg is not a single 24 by 24 path`)
    marks.set(name, d)
  }
  const [cx, cy] = pen.pt(...centre(p), p.h)
  const kx = (p.w * 0.92 * COS * pen.s) / 24
  const ky = kx / (2 * COS)
  const n = (v: number) => String(Math.round(v * 1000) / 1000)
  return `<path class="dg-logo" transform="matrix(${n(kx)} 0 0 ${n(ky)} ${f(cx - 12 * kx)} ${f(cy - 12 * ky)})" d="${d}"/>`
}

export function draw(pen: Pen, p: Piece): string {
  const { x, y, w, d, h } = p
  if (p.node.open) return face('dg-open', pen.flat(p))
  switch (p.node.shape) {
    case 'room':
      return room(pen, p)
    case 'tower': {
      const [cx, cy] = pen.pt(...centre(p), h)
      const r = w * 0.27 * pen.s * Math.SQRT2
      return pen.box(x, y, 0, w, d, h) + `<ellipse class="dg-ring" cx="${f(cx)}" cy="${f(cy)}" rx="${f(r * COS)}" ry="${f(r / 2)}" stroke-width="${f(Math.max(2, w * 0.06 * pen.s))}"/>`
    }
    case 'stack':
      return [0, 15, 30].map((z) => pen.box(x, y, z, w, d, 12)).join('')
    case 'disk':
      return disk(pen, p, 0, 12) + disk(pen, p, 16, 12)
    case 'gate': {
      const [post, beam] = [14, 13]
      const ends = (from: number, size: number) => (size < 2 * post ? [from] : [from, from + size - post])
      const legs = ends(x, w).flatMap((lx) => ends(y, d).map((ly) => pen.box(lx, ly, 0, Math.min(w, post), Math.min(d, post), h - beam))).join('')
      return legs + pen.box(x, y, h - beam, w, d, beam)
    }
    default:
      return pen.box(x, y, 0, w, d, h) + (p.node.logo ? logo(pen, p, p.node.logo) : '')
  }
}

/** Back to front: of two parts that do not overlap, the one that ends before the other starts is behind it. */
export function backToFront<T extends Box>(list: T[]): T[] {
  const left = [...list].sort((a, b) => a.x + a.y - b.x - b.y)
  const before = (a: Box, b: Box) => a.x + a.w <= b.x + 0.01 || a.y + a.d <= b.y + 0.01
  const out: T[] = []
  while (left.length) {
    const n = left.findIndex((a) => left.every((b) => a === b || !before(b, a) || before(a, b)))
    out.push(...left.splice(Math.max(0, n), 1))
  }
  return out
}

/** An arrowhead flat on the floor, where the end of the link can be seen past the piece it reaches. */
export function arrow(pen: Pen, p: Box, path: Pt[]): string {
  const [from, end] = path.slice(-2)
  const d = heading(from, end)
  const [ux, uy] = STEP[d]
  const shape = 'node' in p ? (p as Piece).node.shape : 'tile'
  const edge = edgeOf(p, end, BACK[d])
  // Walls and posts leave the doorway free; anything else hides the floor just behind it.
  const hidden = d[0] === '-' ? 2 : shape === 'room' ? -25 : shape === 'gate' ? 1 : Math.min(p.h, d === '+x' ? p.y + p.d - end[1] : p.x + p.w - end[0]) + 3
  const [x, y] = [edge[0] - ux * hidden, edge[1] - uy * hidden]
  const at = (back: number, side: number) => pen.pt(x - ux * back - uy * side, y - uy * back + ux * side)
  return face('dg-arrow', [at(0, 0), at(HEAD, 7), at(HEAD, -7)])
}
