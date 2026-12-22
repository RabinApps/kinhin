import {Circle, Line, Node, Txt, makeScene2D} from '@motion-canvas/2d';
import {all, createRef, easeInOutCubic, waitFor} from '@motion-canvas/core';
import {props} from '../config';
import {job, slab, ISO} from '../iso';
import {C, FONT, TYPE, WEIGHT, beats, holdFor, stage} from '../stage';

// The opening story, in the homepage's isometric fleet style: jobs wait in line for one runner, then the same frame gives
// every job a fresh slab of its own. One scene, not two, so the viewer never sees the same idea twice
// (docs/making-a-video.md, "Review the scenes"). Props: caption, sub, runner, jobLabel, count (jobs in the line), turn,
// items (one fresh slab each), freshCaption, freshSub, deleted.
export default makeScene2D(function* (view) {
  yield* story(stage(view));
});

// One scene, two halves on the beat: the queue on one runner, then the same frame with a fresh slab per job, all running at
// once. `turn` is the second the scene turns from the first half to the second (a whole number, so it lands on the beat).
function* story(root: Node) {
  const qCount: number = props.count ?? 5;
  const items: string[] = props.items ?? ['acme/api', 'acme/web', 'lab/infra'];
  const turn: number = props.turn ?? 4;
  const span = (i: number) => i - (items.length - 1) / 2;
  // The line and its runner share one row: the jobs wait to the left of the runner and hop onto it from the head of the line.
  const RUNNER_X = 220;
  const TOP_Y = -60; // the middle of a slab's top face (half a unit up)
  const queueX = (i: number) => -360 + i * 80;
  const runnerTop: [number, number] = [RUNNER_X, TOP_Y];

  const caption = createRef<Txt>();
  const sub = createRef<Txt>();
  const queueRoot = createRef<Node>();
  const freshRoot = createRef<Node>();
  const runnerTopRef = createRef<Line>();
  const qDots = Array.from({length: qCount}, () => createRef<Circle>());
  const fGroups = items.map(() => createRef<Node>());
  const fTops = items.map(() => createRef<Line>());
  const fDots = items.map(() => createRef<Circle>());
  const fLabels = items.map(() => createRef<Txt>());

  root.add(
    <>
      <Txt ref={caption} text={props.caption ?? ''} fontFamily={FONT} fontSize={TYPE.caption} fontWeight={WEIGHT} fill={C.ink} y={-420} textWrap width={1600} textAlign="center" opacity={0} />
      <Txt ref={sub} text={props.sub ?? ''} fontFamily={FONT} fontSize={TYPE.label} fill={C.muted} y={-335} textWrap width={1600} textAlign="center" opacity={0} />
      <Node ref={queueRoot} x={120} y={110} scale={1.25} opacity={0}>
        <Node x={RUNNER_X}>{slab({x: -0.6, y: -0.6, w: 1.2, d: 1.2, h: 0.5, topRef: runnerTopRef})}</Node>
        <Txt text={props.runner ?? '1 runner'} fontFamily={FONT} fontSize={TYPE.label / 1.25} fill={C.ink} x={RUNNER_X} y={-190} />
        {Array.from({length: qCount}, (_, i) => job([queueX(i), TOP_Y], qDots[i]))}
        <Txt text={props.jobLabel ?? 'CI jobs'} fontFamily={FONT} fontSize={TYPE.label / 1.25} fill={C.ink} x={queueX(0) - 50} y={TOP_Y} offsetX={1} />
      </Node>
      <Node ref={freshRoot} y={110} scale={1.25} opacity={0}>
        {items.map((name, i) => (
          <Node ref={fGroups[i]} x={span(i) * 440}>
            {slab({x: -0.6, y: -0.6, w: 1.2, d: 1.2, h: 0.5, topRef: fTops[i]})}
            <Txt ref={fLabels[i]} text={name} fontFamily={FONT} fontSize={TYPE.label / 1.25} fill={C.muted} y={200} />
          </Node>
        ))}
        {items.map((_, i) => job([span(i) * 440, -220], fDots[i]))}
      </Node>
    </>,
  );
  for (const d of qDots) d().opacity(1);

  // First half: the line. The runner takes the job at the head of it (the one nearest), one job a second, and the rest wait.
  yield* all(caption().opacity(1, beats(1)), sub().opacity(1, beats(1)), queueRoot().opacity(1, beats(1)));
  const taken = Math.min(qCount, Math.max(0, turn - 1));
  for (let n = 0; n < taken; n++) {
    const i = qCount - 1 - n;
    yield* qDots[i]().position(runnerTop, beats(1), easeInOutCubic);
    runnerTopRef().fill(ISO.job);
    yield* waitFor(beats(1) - 0.1);
    yield* all(qDots[i]().opacity(0, 0.1), runnerTopRef().fill(ISO.top, 0.1));
  }
  // The last half second before the turn fades the line out, so the second half starts on the beat.
  yield* waitFor(Math.max(0, turn - beats(1) - beats(1) - taken));
  yield* all(queueRoot().opacity(0, beats(1)), caption().opacity(0, beats(1)), sub().opacity(0, beats(1)));

  // Second half: a fresh slab per job, all at once. Each runs its job, and is deleted when the job is done.
  caption().text(props.freshCaption ?? 'A fresh VM for every job.');
  sub().text(props.freshSub ?? 'Deleted when the job is done.');
  yield* all(freshRoot().opacity(1, beats(1)), caption().opacity(1, beats(1)), sub().opacity(1, beats(1)));
  for (const d of fDots) d().opacity(1);
  yield* all(...fDots.map((d, i) => d().position([span(i) * 440, TOP_Y], beats(1), easeInOutCubic)));
  for (const t of fTops) t().fill(ISO.job);
  yield* waitFor(beats(3));
  for (const l of fLabels) l().text(props.deleted ?? 'deleted');
  yield* all(...fDots.map((d) => d().opacity(0, beats(1))), ...fTops.map((t) => t().fill(ISO.top, beats(1))), ...fGroups.map((g) => g().opacity(0.3, beats(1))));
  yield* holdFor(turn + beats(6));
}
