import {Rect, Txt, makeScene2D} from '@motion-canvas/2d';
import {all, createRef, waitFor} from '@motion-canvas/core';
import {props} from '../config';
import {ISO} from '../iso';
import {C, FONT, TYPE, WEIGHT, holdFor, stage} from '../stage';

// The Fleet screen, drawn in the site's dark colours rather than recorded: a title, the queue summary, and one card per
// runner group, each with its jobs. Rows fade in one after another, and the busy pills pulse.
const PANEL_W = 1380;
const PANEL_H = 800;
const ROW_W = 1260;
const ROW_H = 150;
const ROW_Y = (i: number) => -170 + i * (ROW_H + 26);

export default makeScene2D(function* (view) {
  const root = stage(view);
  const rows: {name: string; sub: string; pill: string}[] = props.rows ?? [];
  const panel = createRef<Rect>();
  const caption = createRef<Txt>();
  // One ref per row, created up front: each row's card and pill are read back by index when they animate.
  const cards = rows.map(() => createRef<Rect>());
  const pills = rows.map(() => createRef<Rect>());

  root.add(
    <>
      <Rect ref={panel} width={PANEL_W} height={PANEL_H} radius={36} fill={C.card} stroke={C.line} lineWidth={2} y={-20} opacity={0} scale={0.96}>
        <Txt text="Fleet" fontFamily={FONT} fontSize={TYPE.headline} fontWeight={WEIGHT} fill={C.ink} x={-PANEL_W / 2 + 60} y={-PANEL_H / 2 + 70} offsetX={-1} />
        <Rect width={170} height={46} radius={23} fill={ISO.job} x={-PANEL_W / 2 + 340} y={-PANEL_H / 2 + 70} />
        <Txt text={props.status ?? 'Running'} fontFamily={FONT} fontSize={TYPE.note} fontWeight={WEIGHT} fill={C.paper} x={-PANEL_W / 2 + 340} y={-PANEL_H / 2 + 70} />
        <Txt text={props.queue ?? ''} fontFamily={FONT} fontSize={TYPE.note} fill={C.muted} x={-PANEL_W / 2 + 60} y={-PANEL_H / 2 + 130} offsetX={-1} />
        {rows.map((row, i) => (
          <Rect ref={cards[i]} width={ROW_W} height={ROW_H} radius={22} fill={C.track} x={0} y={ROW_Y(i)} opacity={0} offsetX={0}>
            <Txt text={row.name} fontFamily={FONT} fontSize={TYPE.label} fontWeight={WEIGHT} fill={C.ink} x={-ROW_W / 2 + 40} y={-30} offsetX={-1} />
            <Txt text={row.sub} fontFamily={FONT} fontSize={TYPE.note} fill={C.muted} x={-ROW_W / 2 + 40} y={36} offsetX={-1} />
            <Rect ref={pills[i]} width={240} height={52} radius={26} fill={ISO.top} stroke={ISO.job} lineWidth={3} x={ROW_W / 2 - 40} offsetX={1} y={0}>
              <Txt text={row.pill} fontFamily={FONT} fontSize={TYPE.note} fill={C.ink} />
            </Rect>
          </Rect>
        ))}
      </Rect>
      <Txt ref={caption} text={props.caption ?? ''} fontFamily={FONT} fontSize={TYPE.caption} fontWeight={WEIGHT} fill={C.ink} y={PANEL_H / 2 + 60} textWrap width={1500} textAlign="center" opacity={0} />
    </>,
  );

  yield* all(panel().opacity(1, 0.6), panel().scale(1, 0.6));
  for (let i = 0; i < rows.length; i++) {
    yield* cards[i]().opacity(1, 0.4);
  }
  yield* caption().opacity(1, 0.6);
  for (let i = 0; i < rows.length; i++) {
    yield* pills[i]().stroke(C.ink, 0.3);
    yield* pills[i]().stroke(ISO.job, 0.3);
  }
  yield* waitFor(0.2);
  yield* holdFor(1.4);
});
