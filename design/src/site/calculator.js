// CI cost calculator page (/calculator): desktop 1440 in dark and light, tablet 768 and mobile 390.
// Default state: 10,000 CI minutes, Linux, Mac mini, $45/month saved. build.mjs appends the call.
function ccMeasure(parent, s, o) {
  const t = text(parent, s, 0, 0, o); const w = t.width; t.remove(); return w;
}
function ccSlider(parent, x, y, w) {
  mono(parent, "CI MINUTES PER MONTH", x, y + 4, { size: 12, color: K.mut, weight: 500, ls: 8 });
  mono(parent, "10,000", x, y, { size: 16, color: K.tx, weight: 500, w, align: "RIGHT" });
  const ty = y + 41, frac = 0.371, thumb = x + 6 + (w - 12) * frac;
  rect(parent, x, ty - 2, w, 4, { r: 2, fill: P(K.tx, 0.2), name: "Range track" });
  rect(parent, x, ty - 2, thumb - x, 4, { r: 2, fill: P(K.a1), name: "Range fill" });
  oval(parent, thumb - 6, ty - 6, 12, 12, { fill: P(K.a1), name: "Range thumb" });
  [["1k", 0, "LEFT"], ["10k", frac, "CENTER"], ["100k", 0.741, "CENTER"], ["500k", 1, "RIGHT"]].forEach(([s, at, align]) => {
    if (align === "RIGHT") mono(parent, s, x, y + 63, { size: 11.5, color: K.dim, w, align: "RIGHT" });
    else if (align === "LEFT") mono(parent, s, x, y + 63, { size: 11.5, color: K.dim });
    else { const t = mono(parent, s, 0, y + 63, { size: 11.5, color: K.dim }); t.x = x + w * at - t.width / 2; }
  });
}
function ccOs(parent, x, y, w, mobile, themeName) {
  mono(parent, "YOUR JOBS RUN ON", x, y, { size: 12, color: K.mut, weight: 500, ls: 8 });
  const segY = y + 26, segH = mobile ? 46 : 45, padX = mobile ? 10 : 12, gap = 4;
  const seg = frame(parent, "Segments", x, segY, w, segH, { r: 10, fill: P(K.bg2), stroke: BORDER() });
  const opts = [["Linux", true], ["Windows", false], ["macOS", false]];
  const minW = opts.map(([s]) => padX * 2 + 13 + 6 + ccMeasure(parent, s, { size: 14 }));
  const innerW = w - 8, grow = mobile ? (innerW - (minW.reduce((a, b) => a + b, 0) + gap * 2)) / 3 : 0;
  let lx = 4;
  opts.forEach(([s, on], i) => {
    const lh = segH - 8, lw = minW[i] + grow;
    const lbl = frame(seg, "Option " + s, lx, 4, lw, lh, { r: 8, fill: on ? P(K.a1, themeName === "light" ? 0.08 : 0.1) : undefined });
    if (on) {
      oval(lbl, padX, (lh - 13) / 2, 13, 13, { fill: P(K.a1), name: "Radio checked" });
      oval(lbl, padX + 4, (lh - 13) / 2 + 4, 5, 5, { fill: P(K.bg2), name: "Radio dot" });
    } else {
      oval(lbl, padX + 0.75, (lh - 13) / 2 + 0.75, 11.5, 11.5, { stroke: P(K.mut, 0.75), sw: 1.5, name: "Radio" });
    }
    text(lbl, s, padX + 19, (lh - 22.4) / 2, { size: 14, color: on ? K.atx : K.mut, lh: 22.4 });
    lx += lw + gap;
  });
}
function ccDisclosure(f, label, x, y, w) {
  const d = panel(f, label, x, y, w, 56, { r: 12 });
  const v = figma.createVector(); v.name = "Disclosure triangle"; v.vectorPaths = [{ windingRule: "NONZERO", data: "M 0 0 L 7 4.5 L 0 9 Z" }];
  v.fills = [P(K.tx)]; v.strokes = []; d.appendChild(v); v.x = 19; v.y = 23.5;
  text(d, label, 38, 14, { size: 16, weight: 500, color: K.tx, lh: 25.6 });
  return d;
}
function ccFooter(f, W, y, mode) {
  const small = mode !== "desktop", h = small ? 200 : 209, px = small ? 20 : 40, top = small ? 29 : 37;
  const ft = frame(f, "Footer", 0, y, W, h, {});
  line(ft, 0, 0, W, 1, BORDER(), "border");
  logoMark(ft, px, top + 1, 28); text(ft, "kinhin", px + 38, top, { size: 19, weight: 700, ls: -2, lh: 30.4 });
  const p1 = top + 44.4;
  text(ft, "Released under the Apache License 2.0.", px, p1, { size: 14, color: K.mut, lh: 22.4 });
  rich(ft, "[Support kinhin] · [Who uses kinhin] · [SupDesk]", px, p1 + 28.4, { size: 14, color: K.mut, lh: 22.4, w: W - 2 * px });
  rich(ft, "Copyright © 2026 Rabin Apps, LLC · [llms.txt]", px, p1 + 56.8, { size: 14, color: K.mut, lh: 22.4, w: W - 2 * px });
  return h;
}
function calculator(themeName, mode) {
  const mobile = mode === "mobile", tablet = mode === "tablet";
  const W = mobile ? 390 : tablet ? 768 : 1440;
  const x = mobile || tablet ? 24 : 304, cw = mobile ? 342 : tablet ? 720 : 832;
  const h1Size = mobile ? 34 : tablet ? 38.4 : 52, h1Lh = mobile ? 37.4 : tablet ? 42.24 : 57.2;
  const introY = mobile ? 219 : tablet ? 186 : 201;
  const padX = mobile ? 16 : 24, padY = mobile ? 18 : 24, sliderH = 81, osSegH = mobile ? 46 : 45, osH = 26 + osSegH;
  const controlsY = mobile ? 299 : tablet ? 241 : 256, controlsH = mobile ? 211 : 131;
  const heroY = mobile ? 530 : tablet ? 391 : 406, heroH = mobile ? 302 : tablet ? 329 : 335;
  const heroPadX = mobile ? 18 : 24;
  const assumeY = mobile ? 853 : tablet ? 740 : 761;
  const customY = mobile ? 940 : tablet ? 805 : 826, fineY = mobile ? 1016 : tablet ? 880 : 902;
  const howY = mobile ? 1203 : tablet ? 984 : 985;
  const footerY = mobile ? 1451 : 1232, footerH = mobile || tablet ? 200 : 209, H = footerY + footerH;
  const f = pageFrame(`Calculator / ${mobile ? "Mobile" : tablet ? "Tablet" : "Desktop"} / ${themeName}`, W, H, { gridH: H });
  nav(f, W, { active: 3 });
  text(f, "What would your CI cost?", x, 124, { size: h1Size, weight: 700, ls: -6, lh: h1Lh, w: cw, name: "Title" });
  text(f, "Hosted CI bills by the minute. Enter yours and compare with your own machines.", x, introY, { size: 17, color: K.mut, lh: 26.35, w: Math.min(640, cw) });

  const c = panel(f, "Controls", x, controlsY, cw, controlsH, { r: 16 });
  const innerW = cw - 2 * (padX + 1), cx = padX + 1, cy = padY + 1;
  const optTextW = ["Linux", "Windows", "macOS"].reduce((a, s) => a + ccMeasure(f, s, { size: 14 }), 0);
  const osW = mobile ? innerW : 145 + optTextW, sliderW = mobile ? innerW : innerW - 32 - osW;
  ccSlider(c, cx, cy, sliderW);
  if (mobile) ccOs(c, cx, cy + sliderH + 20, innerW, true, themeName);
  else ccOs(c, cx + sliderW + 32, cy + sliderH - osH, osW, false, themeName);

  const hero = frame(f, "Result", x, heroY, cw, heroH, { r: 16, fill: P(K.surf), stroke: BORDER() });
  const hw = cw - 2 * heroPadX;
  const off = mobile ? { label: 23, value: 46, unit: 65, line: 92, rows: [136, 188, 241], tracks: [164, 217, 269] }
    : tablet ? { label: 29, value: 52, unit: 83, line: 112, rows: [156, 209, 261], tracks: [185, 237, 290] }
      : { label: 29, value: 52, unit: 88, line: 119, rows: [163, 215, 268], tracks: [191, 244, 296] };
  mono(hero, "YOU SAVE", heroPadX, off.label, { size: 11.5, color: K.dim, weight: 500, ls: 25 });
  const v = text(hero, "$5", heroPadX, off.value, { size: mobile ? 40 : tablet ? 53.76 : 60, weight: 700, lh: mobile ? 42 : tablet ? 56.45 : 63, ls: -5, color: K.atx });
  mono(hero, "/month", heroPadX + v.width + 8, off.unit, { size: 16, color: K.mut });
  text(hero, "$60 a year, 6.3% off your CI bill.", heroPadX, off.line, { size: 15, color: K.mut, lh: 24 });
  [["GitHub-hosted Linux", "$120/mo", 1, K.dim], ["Blacksmith Linux", "$80/mo", 0.667, K.mut], ["1 Mac mini of your own", "$75/mo", 0.625, K.a1]].forEach(([name, value, share, fill], i) => {
    const ry = off.rows[i];
    text(hero, name, heroPadX, ry, { size: 14, color: K.tx, lh: 22.4 });
    mono(hero, value, heroPadX, ry + 2, { size: 13.5, color: K.mut, weight: 500, w: hw, align: "RIGHT" });
    const track = frame(hero, "Track " + i, heroPadX, off.tracks[i], hw, 10, { r: 99, fill: P(K.panel, K.pa), stroke: BORDER() });
    rect(track, 1, 1, (hw - 2) * share, 8, { r: 99, fill: P(fill), name: "Bar" });
  });

  text(f, "Assumes 5-minute jobs, short queues, and Mac minis at $75/month financed with 3 runners each. Change any of it under Customise.", x, assumeY, { size: 14.5, color: K.mut, lh: 22.475, w: cw });
  ccDisclosure(f, "Customise", x, customY, cw);
  rich(f, "GitHub list prices from [Actions runner pricing], checked December 15, 2026, and Blacksmith list prices from [Blacksmith pricing], checked December 21, 2026. Both are before included usage, such as Blacksmith's 3,000 free minutes a month. Machines only, not power or your time. Nothing you enter leaves this page. Prices can change. Check the source links before you rely on the number.", x, fineY, { size: 13.5, color: K.mut, lh: 20.925, w: cw });
  ccDisclosure(f, "How we calculate this", x, howY, cw);
  ccFooter(f, W, footerY, mode);
  f.resize(W, H);
  return f;
}
const desktop = (themeName) => calculator(themeName, "desktop");
const tablet = (themeName) => calculator(themeName, "tablet");
const mobile = (themeName) => calculator(themeName, "mobile");
