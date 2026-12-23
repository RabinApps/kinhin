import {Circle, Line, Node} from '@motion-canvas/2d';
import {C} from './stage';

// The isometric style of the homepage fleet diagram (website/src/app/globals.css, the --dg-* colours on the dark theme):
// slab faces in three tones, a dashed flow line, and job dots that travel along the lanes.
export const ISO = {top: '#141a2b', left: '#0d1220', right: '#0a0e19', edge: '#2c3957', link: '#8b93a7', job: '#3d8bff'} as const;

// One grid unit in design pixels, and the isometric projection: x runs down-right, y down-left, z up.
const UNIT = 120;
const K = Math.cos(Math.PI / 6);
export const iso = (x: number, y: number, z = 0): [number, number] => [(x - y) * K * UNIT, ((x + y) / 2) * UNIT - z * UNIT];

/**
 * A slab (a box with a flat top) at grid position (x, y), w by d units across the floor and h units high. The top face
 * takes `topRef` so a scene can light it up when a job runs on it; the two visible faces are the site's darker tones.
 */
export function slab(o: {x: number; y: number; w?: number; d?: number; h?: number; topRef?: any; faceRef?: any; opacity?: number}) {
  const {x, y, w = 1, d = 1, h = 0.4} = o;
  const top = [iso(x, y, h), iso(x + w, y, h), iso(x + w, y + d, h), iso(x, y + d, h)];
  const left = [iso(x, y + d, h), iso(x + w, y + d, h), iso(x + w, y + d, 0), iso(x, y + d, 0)];
  const right = [iso(x + w, y, h), iso(x + w, y + d, h), iso(x + w, y + d, 0), iso(x + w, y, 0)];
  return (
    <Node opacity={o.opacity ?? 1}>
      <Line points={left} closed fill={ISO.left} stroke={ISO.edge} lineWidth={2} />
      <Line points={right} closed fill={ISO.right} stroke={ISO.edge} lineWidth={2} />
      <Line ref={o.topRef} points={top} closed fill={ISO.top} stroke={ISO.edge} lineWidth={2} />
    </Node>
  );
}

/** A dashed flow line between two screen points, the site's `dg-flow` look. `end` draws it on. */
export function flow(from: [number, number], to: [number, number], ref?: any) {
  const mid: [number, number] = [(from[0] + to[0]) / 2, (from[1] + to[1]) / 2];
  return <Line ref={ref} points={[from, mid, to]} lineWidth={2} stroke={ISO.link} lineDash={[10, 8]} end={0} opacity={0.7} />;
}

/** A job dot: one CI job, in the job colour every scene uses for it. */
export function job(at: [number, number], ref: any) {
  return <Circle ref={ref} size={30} fill={ISO.job} stroke={C.paper} lineWidth={4} x={at[0]} y={at[1]} opacity={0} />;
}
