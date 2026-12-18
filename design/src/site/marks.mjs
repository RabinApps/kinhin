// The Mac app's forge marks as absolute M, L, C and Z commands, the only ones OpenPencil's vectorPaths reads.
import { readFileSync } from "node:fs";

const ICONS = new URL("../../../Sources/kinhin-app/Resources/ForgeIcons/", import.meta.url);
const ARGS = { M: 2, L: 2, H: 1, V: 1, C: 6, S: 4, A: 7, Z: 0 };

export const marks = (names) => Object.fromEntries(names.map((n) => [n, absolute(/ d="([^"]+)"/.exec(readFileSync(new URL(`${n}.svg`, ICONS), "utf8"))[1])]));

// The site's line icons (24 x 24, stroke only) in the same form.
const LINE = new URL("../../../website/public/icons/", import.meta.url);
const round = (x, y, w, h, r) => `M${x + r} ${y}h${w - 2 * r}a${r} ${r} 0 0 1 ${r} ${r}v${h - 2 * r}a${r} ${r} 0 0 1 ${-r} ${r}h${2 * r - w}a${r} ${r} 0 0 1 ${-r} ${-r}v${2 * r - h}a${r} ${r} 0 0 1 ${r} ${-r}z`;
const SHAPES = { path: (a) => a("d"), rect: (a) => round(+a("x"), +a("y"), +a("width"), +a("height"), +a("rx")), circle: (a) => round(a("cx") - a("r"), a("cy") - a("r"), 2 * a("r"), 2 * a("r"), +a("r")) };
export const icons = (names) => Object.fromEntries(names.map((n) => [n, [...readFileSync(new URL(`${n}.svg`, LINE), "utf8").matchAll(/<(\w+)([^>]*)>/g)].filter(([, tag]) => tag !== "svg").flatMap(([, tag, attrs]) => {
  if (!SHAPES[tag]) throw new Error(`${n}.svg: <${tag}> is not handled`);
  return absolute(SHAPES[tag]((k) => new RegExp(`\\s${k}="([^"]*)"`).exec(attrs)?.[1] ?? 0));
})]));

/** SVG path data → [command, ...coordinates][]. Arcs become short straight lines. */
export function absolute(d) {
  const out = [];
  let i = 0, x = 0, y = 0, sx = 0, sy = 0, hx = 0, hy = 0, cmd = "";
  const take = (re) => { re.lastIndex = i; const m = re.exec(d); if (m) i = re.lastIndex; return m?.[1]; };
  const number = () => { const n = take(/[\s,]*([-+]?(?:\d+\.?\d*|\.\d+)(?:e[-+]?\d+)?)/iy); if (n === undefined) throw new Error(`bad path at ${i}`); return +n; };
  const flag = () => +take(/[\s,]*([01])/y);
  while (d.slice(i).trim()) {
    cmd = take(/[\s,]*([a-z])/iy) ?? (cmd === "M" ? "L" : cmd === "m" ? "l" : cmd);
    const C = cmd.toUpperCase(), [ox, oy] = cmd === C ? [0, 0] : [x, y];
    if (!(C in ARGS)) throw new Error(`path command ${cmd} is not handled`);
    const a = Array.from({ length: ARGS[C] }, (_, k) => (C === "A" && (k === 3 || k === 4) ? flag() : number()));
    const smooth = C === "S" && "CS".includes(out.at(-1)?.[0]) ? [2 * x - hx, 2 * y - hy] : [x, y];
    if (C === "Z") { out.push(["Z"]); [x, y] = [sx, sy]; continue; }
    if (C === "H") { x = ox + a[0]; out.push(["L", x, y]); continue; }
    if (C === "V") { y = oy + a[0]; out.push(["L", x, y]); continue; }
    const [X, Y] = [ox + a.at(-2), oy + a.at(-1)];
    if (C === "M") { [sx, sy] = [X, Y]; out.push(["M", X, Y]); }
    if (C === "L") out.push(["L", X, Y]);
    if (C === "C") { [hx, hy] = [ox + a[2], oy + a[3]]; out.push(["C", ox + a[0], oy + a[1], hx, hy, X, Y]); }
    if (C === "S") { [hx, hy] = [ox + a[0], oy + a[1]]; out.push(["C", ...smooth, hx, hy, X, Y]); }
    if (C === "A") out.push(...arc(x, y, a, X, Y));
    [x, y] = [X, Y];
  }
  return out;
}

// Endpoint to centre form, from the SVG specification's implementation notes.
function arc(x1, y1, [rx, ry, turn, large, sweep], x2, y2) {
  const p = (turn * Math.PI) / 180, c = Math.cos(p), s = Math.sin(p);
  const u = (c * (x1 - x2) + s * (y1 - y2)) / 2, v = (-s * (x1 - x2) + c * (y1 - y2)) / 2;
  if (!rx || !ry || (!u && !v)) return [["L", x2, y2]];
  const grow = Math.max(1, Math.hypot(u / rx, v / ry)); rx = Math.abs(rx) * grow; ry = Math.abs(ry) * grow;
  const q = (rx * v) ** 2 + (ry * u) ** 2;
  const k = (large === sweep ? -1 : 1) * Math.sqrt(Math.max(0, ((rx * ry) ** 2 - q) / q));
  const cu = (k * rx * v) / ry, cv = (-k * ry * u) / rx;
  const from = Math.atan2((v - cv) / ry, (u - cu) / rx);
  let by = Math.atan2((-v - cv) / ry, (-u - cu) / rx) - from;
  if (sweep && by < 0) by += 2 * Math.PI;
  if (!sweep && by > 0) by -= 2 * Math.PI;
  const n = Math.max(2, Math.ceil(Math.abs(by) / 0.2));
  return Array.from({ length: n }, (_, i) => {
    const t = from + (by * (i + 1)) / n, e = rx * Math.cos(t) + cu, g = ry * Math.sin(t) + cv;
    return ["L", c * e - s * g + (x1 + x2) / 2, s * e + c * g + (y1 + y2) / 2];
  });
}
