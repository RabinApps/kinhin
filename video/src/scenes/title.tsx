import {Circle, Txt, makeScene2D} from '@motion-canvas/2d';
import {all, createRef} from '@motion-canvas/core';
import {narrow, props} from '../config';
import {C, FONT, TYPE, WEIGHT, beats, fitText, holdFor, narrowBox, stage} from '../stage';

// A mark (the ring draws itself), a title and a subtitle. Each is one line, shrunk to fit its box: 1600 design pixels wide,
// or 1000 in a narrow frame (the title scene is 1100 design pixels wide there, see SCENE_TYPES in shared/resolve.mjs).
export default makeScene2D(function* (view) {
  const root = stage(view);
  const ring = createRef<Circle>();
  const title = createRef<Txt>();
  const sub = createRef<Txt>();
  const mark = props.mark ?? 'ring';
  const boxW = narrow ? narrowBox('title') : 1600;

  root.add(
    <>
      {mark === 'ring' ? <Circle ref={ring} size={260} lineWidth={14} stroke={C.ink} startAngle={-90} endAngle={-90} y={-60} /> : null}
      <Txt ref={title} text={props.title} fontFamily={FONT} fontSize={fitText(props.title ?? '', TYPE.display, boxW)} fontWeight={WEIGHT} fill={C.ink} textWrap width={boxW} textAlign="center" y={mark === 'ring' ? 170 : 0} opacity={0} />
      <Txt ref={sub} text={props.subtitle ?? ''} fontFamily={FONT} fontSize={fitText(props.subtitle ?? '', TYPE.label, boxW)} fill={C.muted} textWrap width={boxW} textAlign="center" y={mark === 'ring' ? 260 : 90} opacity={0} />
    </>,
  );

  // On the beat: the ring draws for a second, the title arrives on the next beat and the subtitle on the one after.
  if (mark === 'ring') yield* ring().endAngle(270, beats(2));
  yield* all(title().opacity(1, beats(1)), title().y(title().y() - 10, beats(1)));
  yield* sub().opacity(1, beats(1));
  yield* holdFor(mark === 'ring' ? beats(4) : beats(2));
});
