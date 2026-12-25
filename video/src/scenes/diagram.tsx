import {Circle, Img, Line, Node, Rect, Txt, makeScene2D} from '@motion-canvas/2d';
import {all, createRef, waitFor} from '@motion-canvas/core';
import {props} from '../config';
import {ISO} from '../iso';
import {C, FONT, TYPE, WEIGHT, fitText, holdFor, stage} from '../stage';

// A data-driven architecture diagram in the website's flat style (guide/architecture-diagrams.md). The scene takes
// groups (thin outline boxes), nodes (cards) and edges (thin lines, no arrowheads) in design pixels, centred on the
// frame. Groups fade in, nodes appear one after another, then each edge draws on while a job dot travels along it,
// in order. The dot is the only direction cue, so the lines stay quiet.
type Input = {id: string; label: string; sub?: string; x: number; y: number; w?: number; h?: number; kind?: 'forge' | 'kinhin' | 'host' | 'task'; logo?: string};

// Brand-coloured logos (Simple Icons, CC0) in src/assets/forges/brand, named after their slug. A card with a `logo` shows it
// above the label.
const logoFiles = import.meta.glob('../assets/forges/brand/*.svg', {eager: true, query: '?url', import: 'default'}) as Record<string, string>;
const logoUrl = (slug: string): string => {
  const url = logoFiles[`../assets/forges/brand/${slug}.svg`];
  if (!url) throw new Error(`no logo "${slug}" in src/assets/forges/brand/`);
  return url;
};
const LOGO = 44;
const LOGO_GAP = 8;
type Group = {label: string; x: number; y: number; w: number; h: number};
type Edge = {from: string; to: string; label?: string};

const DEFAULT_W = 300;
const DEFAULT_H = 130;
const PAD = 12;
const STROKE: Record<string, string> = {forge: C.muted, kinhin: ISO.job, host: C.line, task: C.accent};
const LINE_H = 1.2;

// Fits a card's label and sub line inside its fixed size: the largest sizes that stack without leaving the card.
// The card never grows, so text can never run into a neighbour.
function lay(n: Input) {
  const w = n.w ?? DEFAULT_W;
  const h = n.h ?? DEFAULT_H;
  const tw = w - 44;
  const lines = (text: string, size: number) => Math.min(2, Math.max(1, Math.ceil((text.length * size * 0.6) / tw)));
  let s1 = 34;
  let s2 = n.sub ? 24 : 0;
  let l1 = lines(n.label, s1);
  let l2 = n.sub ? lines(n.sub, s2) : 0;
  const extra = n.logo ? LOGO + LOGO_GAP : 0;
  const block = () => l1 * s1 * LINE_H + (n.sub ? 8 + l2 * s2 * LINE_H : 0);
  while (extra + block() > h - 24 && s1 > 24) {
    s1 -= 2;
    s2 = n.sub ? Math.max(18, s2 - 1) : 0;
    l1 = lines(n.label, s1);
    l2 = n.sub ? lines(n.sub, s2) : 0;
  }
  const top = -(extra + block()) / 2;
  const labelTop = top + extra;
  return {
    ...n,
    w,
    h,
    s1,
    s2,
    logoY: top + LOGO / 2,
    labelY: labelTop + (l1 * s1 * LINE_H) / 2,
    subY: labelTop + l1 * s1 * LINE_H + 8 + (l2 * s2 * LINE_H) / 2,
  };
}

type Laid = ReturnType<typeof lay>;

// Where the segment from a (centre) to b leaves a's card and enters b's card, with a small gap either side.
function ends(a: Laid, b: Laid): [[number, number], [number, number]] {
  const dx = b.x - a.x;
  const dy = b.y - a.y;
  const len = Math.hypot(dx, dy) || 1;
  const ux = dx / len;
  const uy = dy / len;
  const t = (n: Laid) => Math.min(
    Math.abs(dx) > 0 ? n.w / 2 / Math.abs(dx) : Infinity,
    Math.abs(dy) > 0 ? n.h / 2 / Math.abs(dy) : Infinity,
  );
  const ta = t(a);
  const tb = t(b);
  return [
    [a.x + dx * ta + ux * PAD, a.y + dy * ta + uy * PAD],
    [b.x - dx * tb - ux * PAD, b.y - dy * tb - uy * PAD],
  ];
}

export default makeScene2D(function* (view) {
  const root = stage(view);
  const groups: Group[] = props.groups ?? [];
  const boxes: Laid[] = (props.nodes ?? []).map(lay);
  const edges: Edge[] = props.edges ?? [];
  const byId = Object.fromEntries(boxes.map((b) => [b.id, b]));

  const title = createRef<Txt>();
  const caption = createRef<Txt>();
  const groupRefs = groups.map(() => createRef<Node>());
  const boxRefs = boxes.map(() => createRef<Node>());
  const lineRefs = edges.map(() => createRef<Line>());
  const labelRefs = edges.map(() => createRef<Txt>());
  const dotRefs = edges.map(() => createRef<Circle>());

  const segments = edges.map((e) => ends(byId[e.from], byId[e.to]));
  const midpoint = (s: [[number, number], [number, number]]): [number, number] => [(s[0][0] + s[1][0]) / 2, (s[0][1] + s[1][1]) / 2 - 40];

  root.add(
    <>
      {groups.map((g, i) => (
        <Node ref={groupRefs[i]} x={g.x} y={g.y} opacity={0}>
          <Rect width={g.w} height={g.h} radius={32} stroke={C.line} lineWidth={2} opacity={0.6} />
          <Txt text={g.label} fontFamily={FONT} fontSize={TYPE.note} fontWeight={WEIGHT} fill={C.muted} offsetX={-1} x={-g.w / 2 + 30} y={-g.h / 2 + 34} />
        </Node>
      ))}
      {edges.map((_, i) => (
        <Line ref={lineRefs[i]} points={segments[i]} stroke={ISO.link} lineWidth={2} end={0} opacity={0.4} />
      ))}
      {boxes.map((b, i) => (
        <Node ref={boxRefs[i]} x={b.x} y={b.y} opacity={0}>
          <Rect width={b.w} height={b.h} radius={24} fill={C.card} stroke={STROKE[b.kind ?? 'host']} lineWidth={3} />
          {b.logo ? <Img src={logoUrl(b.logo)} width={LOGO} height={LOGO} y={b.logoY} /> : null}
          <Txt text={b.label} fontFamily={FONT} fontWeight={WEIGHT} fill={C.ink} fontSize={b.s1} textWrap width={b.w - 44} textAlign="center" lineHeight={b.s1 * LINE_H} y={b.labelY} />
          {b.sub ? (
            <Txt text={b.sub} fontFamily={FONT} fill={C.muted} fontSize={b.s2} textWrap width={b.w - 44} textAlign="center" lineHeight={b.s2 * LINE_H} y={b.subY} />
          ) : null}
        </Node>
      ))}
      {edges.map((e, i) =>
        e.label ? (
          <Txt ref={labelRefs[i]} text={e.label} fontFamily={FONT} fontSize={fitText(e.label, 26, 120, 2)} fill={C.muted} textWrap width={120} textAlign="center" x={midpoint(segments[i])[0]} y={midpoint(segments[i])[1]} opacity={0} />
        ) : null,
      )}
      {edges.map((_, i) => (
        <Circle ref={dotRefs[i]} size={22} fill={ISO.job} stroke={C.paper} lineWidth={3} x={segments[i][0][0]} y={segments[i][0][1]} opacity={0} />
      ))}
      <Txt ref={title} text={props.title ?? ''} fontFamily={FONT} fontSize={fitText(props.title ?? '', TYPE.headline, 1700)} fontWeight={WEIGHT} fill={C.ink} textWrap width={1700} textAlign="center" y={-440} opacity={0} />
      <Txt ref={caption} text={props.caption ?? ''} fontFamily={FONT} fontSize={fitText(props.caption ?? '', TYPE.caption, 1600, 2)} fill={C.muted} textWrap width={1600} textAlign="center" y={440} opacity={0} />
    </>,
  );

  yield* title().opacity(1, 0.4);
  yield* all(...groupRefs.map((g) => g().opacity(1, 0.5)));
  for (const r of boxRefs) {
    yield* r().opacity(1, 0.12);
  }

  for (let i = 0; i < edges.length; i++) {
    yield* all(
      lineRefs[i]().end(1, 0.3),
      edges[i].label ? labelRefs[i]().opacity(1, 0.3) : waitFor(0.3),
      dotRefs[i]().opacity(1, 0.06),
      dotRefs[i]().position(segments[i][1], 0.32),
    );
    yield* dotRefs[i]().opacity(0, 0.06);
  }

  yield* caption().opacity(1, 0.4);
  yield* holdFor(0.4 + 0.5 + 0.12 * boxes.length + 0.4 * edges.length + 0.4);
});
