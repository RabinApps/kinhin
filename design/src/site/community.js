// The community page (/community) and a blog post's comments section. Desktop 1440, tablet 768 and mobile 390.
// Both sit in the plain shell: one 880px column, centred. Ideas and private support are in SupDesk (two link cards); developer
// threads are GitHub Discussions (a card listing recent threads read at build time), then the embedded General thread.
const DEVS = [["Help wanted: Forgejo runner labels on 11.x", "4"], ["Show and tell: a 3-Mac fleet in a closet", "11"], ["How we cache DerivedData across VMs", "5"]];

function threadRow(c, [t, votes, n], x, y, w) {
  const tt = text(c, t, x, y, { size: 15, weight: 500, w, lh: 21 });
  const meta = votes ? `${votes}  ·  ${n} replies` : `${n} replies`;
  mono(c, meta, x, y + tt.height + 6, { size: 12, color: K.dim });
  return tt.height + 36;
}
// A category card: title, what it is for, recent threads, and the link out. rows are [title, votes?, replies].
function categoryCard(f, name, x, y, w, o) {
  const c = panel(f, name, x, y, w, 400, { r: 16 });
  mono(c, o.kicker, 24, 24, { size: 12, color: K.a1, weight: 500, ls: 8 });
  text(c, o.title, 24, 50, { size: 24, weight: 700, ls: -2, w: w - 48 });
  text(c, o.sub, 24, 86, { size: 14.5, color: K.mut, lh: 22, w: w - 48 });
  line(c, 24, 136, w - 48, 1, BORDER(), "sep");
  let ry = 152;
  for (const r of o.rows) { ry += threadRow(c, o.votes ? r : [r[0], null, r[1]], 24, ry, w - 48); }
  mono(c, o.link, 24, ry + 4, { size: 13, color: K.a1, weight: 500 });
  c.resize(w, ry + 44);
  return c;
}
// A card that only links out (SupDesk): kicker, title, one line, link.
function linkCard(f, name, x, y, w, o) {
  const c = panel(f, name, x, y, w, 200, { r: 16 });
  mono(c, o.kicker, 24, 24, { size: 12, color: K.a1, weight: 500, ls: 8 });
  text(c, o.title, 24, 50, { size: 24, weight: 700, ls: -2, w: w - 48 });
  const t = text(c, o.sub, 24, 86, { size: 14.5, color: K.mut, lh: 22, w: w - 48 });
  mono(c, o.link, 24, 86 + t.height + 20, { size: 13, color: K.a1, weight: 500 });
  c.resize(w, 86 + t.height + 60);
  return c;
}
// The giscus thread as it renders once loaded: sign-in box on top, then comments. Drawn as a stand-in, not a copy of its UI.
function thread(f, x, y, w, o = {}) {
  const c = panel(f, "Giscus thread", x, y, w, o.h || 300, { r: 12 });
  mono(c, o.count || "4 COMMENTS  ·  12 REACTIONS", 20, 20, { size: 12, color: K.dim, weight: 500, ls: 4 });
  const box = frame(c, "Comment box", 20, 52, w - 40, 96, { r: 10, fill: P(K.bg2), stroke: BORDER() });
  text(box, "Write a comment", 16, 14, { size: 14.5, color: K.dim });
  const b = frame(box, "Sign in", w - 40 - 166, 50, 150, 34, { r: 8, fill: ACC() });
  text(b, "Sign in with GitHub", 0, 8, { size: 13.5, weight: 500, color: "#04060B", w: 150, align: "CENTER" });
  [["mira", "Works on a 2020 mini too. Two Linux runners, one macOS."], ["tobias", "Would love a guide for GitLab group runners."]].forEach(([who, s], i) => {
    const yy = 172 + i * 62; oval(c, 20, yy, 28, 28, { fill: P(K.a1, 0.25), name: "avatar" });
    mono(c, who, 60, yy + 2, { size: 12.5, color: K.tx, weight: 500 }); text(c, s, 60, yy + 22, { size: 14, color: K.mut, w: w - 100 });
  });
  return c;
}
function communityAt(W, themeName, label) {
  const narrow = W < 600, col = Math.min(880, W - (narrow ? 40 : 80)), x0 = (W - col) / 2;
  const f = pageFrame(`Community / ${label} / ${themeName}`, W, narrow ? 1960 : W < 1000 ? 1640 : 1240, { gridH: 900 });
  nav(f, W, { active: 3 });
  let y = narrow ? 100 : 124;
  mono(f, "// COMMUNITY", x0, y, { size: 12.5, color: K.a1, weight: 500, ls: 8 });
  const h = text(f, "Talk to the people running kinhin.", x0, y + 28, { size: narrow ? 38 : 52, weight: 700, ls: -3.5, w: col, lh: narrow ? 44 : 58 });
  y += 28 + h.height + 16;
  const s = text(f, "Ideas, help, and the fleets people built. Threads are GitHub Discussions: sign in with GitHub to post.", x0, y, { size: narrow ? 16 : 18, color: K.mut, lh: narrow ? 25 : 28, w: col });
  y += s.height + 36;
  const two = !narrow, cw = two ? (col - 20) / 2 : col;
  const a = linkCard(f, "Ideas", x0, y, cw, { kicker: "IDEAS", title: "Suggest a feature", sub: "Post an idea or vote on others, and follow it on the roadmap.", link: "Open the feedback board  →" });
  const b = linkCard(f, "Support", two ? x0 + cw + 20 : x0, two ? y : y + a.height + 20, cw, { kicker: "SUPPORT", title: "Get help", sub: "A private question about your fleet or your account. We reply by email.", link: "Contact support  →" });
  y = (two ? y + Math.max(a.height, b.height) : b.y + b.height) + 20;
  const d = categoryCard(f, "Developers", x0, y, col, { kicker: "DEVELOPERS  ·  GITHUB DISCUSSIONS", title: "Developers", sub: "Help wanted, and show and tell.", rows: DEVS, link: "All threads on GitHub  →" });
  y = d.y + d.height + 56;
  text(f, "General", x0, y, { size: 28, weight: 700, ls: -2 });
  text(f, "Say hello, or ask anything that doesn't fit above.", x0, y + 40, { size: 15.5, color: K.mut, w: col });
  thread(f, x0, y + 84, col, { h: 310 });
  f.resize(W, y + 84 + 310 + 96);
  return f;
}
const communityDesktop = (t) => communityAt(1440, t, "Desktop");
const communityTablet = (t) => communityAt(768, t, "Tablet");
const communityMobile = (t) => communityAt(390, t, "Mobile");

// The end of a blog post: last paragraph, then the comments section, before and after "Load comments".
function postEndAt(W, themeName, label) {
  const narrow = W < 600, col = Math.min(880, W - (narrow ? 40 : 80)), x0 = (W - col) / 2;
  const f = pageFrame(`Blog comments / ${label} / ${themeName}`, W, narrow ? 920 : 880, { gridH: 900 });
  nav(f, W, { active: 1 });
  let y = 110;
  const p = text(f, "Beta 6 is on the releases page and in the auto-updater. Tell us what broke, and what you'd like next.", x0, y, { size: 17, color: K.tx, lh: 28, w: col });
  y += p.height + 56;
  line(f, x0, y, col, 1, BORDER(), "sep"); y += 40;
  text(f, "Comments", x0, y, { size: 28, weight: 700, ls: -2 });
  const sub = text(f, "Comments are GitHub Discussions, loaded from giscus.app only when you ask.", x0, y + 42, { size: 15.5, color: K.mut, w: col, lh: 24 });
  y += 42 + sub.height + 20;
  button(f, "Load comments", x0, y, { primary: true, w: narrow ? col : 170, h: 48 });
  mono(f, "Join the discussion  →", narrow ? x0 : x0 + 190, narrow ? y + 66 : y + 15, { size: 13, color: K.a1, weight: 500 });
  y += narrow ? 110 : 96;
  mono(f, "AFTER LOADING", x0, y, { size: 11.5, color: K.dim, weight: 500, ls: 8 });
  thread(f, x0, y + 28, col, { h: 310, count: "2 COMMENTS  ·  5 REACTIONS" });
  return f;
}
const postEndDesktop = (t) => postEndAt(1440, t, "Desktop");
const postEndTablet = (t) => postEndAt(768, t, "Tablet");
const postEndMobile = (t) => postEndAt(390, t, "Mobile");
