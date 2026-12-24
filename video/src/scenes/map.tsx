import {Img, Line, Node, Txt, makeScene2D} from '@motion-canvas/2d';
import {all, createRef, waitFor} from '@motion-canvas/core';
import {props} from '../config';
import {ISO, iso, slab} from '../iso';
import {C, FONT, TYPE, WEIGHT, holdFor, stage} from '../stage';

// Forge logos: single-colour SVGs in src/assets/forges (Simple Icons, CC0), named after their slug.
const logoFiles = import.meta.glob('../assets/forges/*.svg', {eager: true, query: '?url', import: 'default'}) as Record<string, string>;
const logo = (slug: string): string => {
  const url = logoFiles[`../assets/forges/${slug}.svg`];
  if (!url) throw new Error(`no logo "${slug}" in src/assets/forges/`);
  return url;
};

// The homepage fleet in isometric style. The forges stand in a column on the left, kinhin is the hub in the middle, and the
// runtimes of the platform tab on screen stand in a column on the right, flowing from the hub. A column is a line of grid
// points with s = (x + y) / 2 spread evenly around 0 (the middle of the screen): on the left x - y = -5, on the right
// x - y = +5, so each column stands straight up and down the screen.
const colS = (k: number, n: number, step: number) => (k - (n - 1) / 2) * step;
const leftAt = (s: number): [number, number] => [s - 2.5, s + 2.5];
const rightAt = (s: number): [number, number] => [s + 2.5, s - 2.5];
const SHIFT = 50;

export default makeScene2D(function* (view) {
  const root = stage(view);
  const left: string[] = props.left ?? [];
  const logos: string[] = props.logos ?? [];
  const platforms: {tab: string; right: string[]}[] = props.platforms ?? [];
  const tabs = platforms.map(() => createRef<Txt>());
  const panels = platforms.map(() => createRef<Node>());
  const forgeLogos = left.map(() => createRef<Img>());
  const forgeNames = left.map(() => createRef<Txt>());
  const flows = left.map(() => createRef<Line>());
  const panelFlows = platforms.map((p) => p.right.map(() => createRef<Line>()));
  const hub = createRef<Node>();
  const caption = createRef<Txt>();
  const note = createRef<Txt>();

  const hubTop = iso(0, 0, 0.7);
  const forgeTop = (k: number): [number, number] => {
    const [px, py] = leftAt(colS(k, left.length, 0.92));
    return iso(px, py, 0.25);
  };
  const runTop = (g: number, j: number): [number, number] => {
    const [px, py] = rightAt(colS(j, platforms[g].right.length, 1.4));
    return iso(px, py, 0.25);
  };

  root.add(
    <Node y={SHIFT}>
      <Node ref={hub} opacity={0}>
        {slab({x: -0.8, y: -0.8, w: 1.6, d: 1.6, h: 0.7})}
        <Txt text="kinhin" fontFamily={FONT} fontSize={TYPE.label} fontWeight={WEIGHT} fill={C.ink} x={hubTop[0]} y={hubTop[1] - 80} />
      </Node>
      {left.map((name, k) => {
        const [px, py] = leftAt(colS(k, left.length, 0.92));
        const top = forgeTop(k);
        return (
          <Node>
            {slab({x: px - 0.35, y: py - 0.35, w: 0.7, d: 0.7, h: 0.25})}
            {logos[k] ? <Img ref={forgeLogos[k]} src={logo(logos[k])} width={34} height={34} x={top[0]} y={top[1]} opacity={0} /> : null}
            <Txt ref={forgeNames[k]} text={name} fontFamily={FONT} fontSize={TYPE.note} fill={C.ink} x={top[0] - 70} y={top[1]} offsetX={1} opacity={0} />
          </Node>
        );
      })}
      {left.map((_, k) => (
        <Line ref={flows[k]} points={[forgeTop(k), hubTop]} lineWidth={2} stroke={ISO.link} lineDash={[10, 8]} end={0} opacity={0.7} />
      ))}
      {platforms.map((p, g) => (
        <Node ref={panels[g]} opacity={0}>
          {p.right.map((name, j) => {
            const [px, py] = rightAt(colS(j, p.right.length, 1.4));
            const top = runTop(g, j);
            return (
              <Node>
                {slab({x: px - 0.45, y: py - 0.45, w: 0.9, d: 0.9, h: 0.25})}
                <Txt text={name} fontFamily={FONT} fontSize={TYPE.note} fill={C.ink} x={top[0] + 80} y={top[1]} offsetX={-1} />
                <Line ref={panelFlows[g][j]} points={[hubTop, top]} lineWidth={2} stroke={ISO.link} lineDash={[10, 8]} end={0} opacity={0.7} />
              </Node>
            );
          })}
        </Node>
      ))}
    </Node>,
  );

  root.add(
    <>
      {platforms.map((p, i) => (
        <Txt ref={tabs[i]} text={p.tab} fontFamily={FONT} fontSize={TYPE.note} fill={C.muted} x={(i - (platforms.length - 1) / 2) * 520} y={480} opacity={0} />
      ))}
      <Txt ref={caption} text={props.caption ?? ''} fontFamily={FONT} fontSize={TYPE.caption} fontWeight={WEIGHT} fill={C.ink} y={-470} textWrap width={1500} textAlign="center" opacity={0} />
      <Txt ref={note} text={props.note ?? ''} fontFamily={FONT} fontSize={TYPE.note} fill={C.muted} y={-395} textWrap width={1500} textAlign="center" opacity={0} />
    </>,
  );

  yield* all(
    hub().opacity(1, 0.6),
    ...forgeNames.map((t) => t().opacity(1, 0.6)),
    ...forgeLogos.map((t) => t().opacity(1, 0.6)),
    ...flows.map((l) => l().end(1, 0.8)),
  );
  yield* all(...tabs.map((t) => t().opacity(1, 0.6)), caption().opacity(1, 0.6));

  for (let g = 0; g < platforms.length; g++) {
    yield* all(
      ...tabs.map((t, i) => t().fill(i === g ? C.ink : C.muted, 0.5)),
      ...(g > 0 ? [panels[g - 1]().opacity(0, 0.5)] : []),
    );
    yield* panels[g]().opacity(1, 0.6);
    yield* all(...panelFlows[g].map((l) => l().end(1, 0.8)));
    yield* waitFor(1.2);
  }
  yield* note().opacity(1, 0.6);
  yield* holdFor(2.5);
});
