// The community page (/community) and a blog post's comments section. Desktop 1440, tablet 768 and mobile 390.
// Both sit in the plain shell: one 880px column, centred. The community page has a card per GitHub Discussions category
// (recent threads read at build time), the help-desk link cards (ideas on SupDesk, private support on /contact), and the embedded General thread.
const TOPICS = {
  announcements: { kicker: "ANNOUNCEMENTS", title: "Announcements", sub: "Releases and news from the team. Comment on any post.", rows: [["kinhin beta 6: strict isolation on Linux", "18"], ["What's next: forges, fleets and the Mac app", "9"]], links: ["All announcements  \u2192"] },
  qa: { kicker: "Q&A", title: "Questions", sub: "How do I\u2026? On macOS, Linux or WSL: ask, and mark the answer that worked.", rows: [["Runner stuck in \"waiting\" after a macOS update", "6"], ["Can one Mac serve two forges at once?", "3"], ["Sizing a VM for Xcode 17 builds", "8"]], links: ["All questions  \u2192", "Ask one  \u2192"] },
  showAndTell: { kicker: "SHOW AND TELL", title: "Show and tell", sub: "Fleets, setups and workflows people run on kinhin.", rows: [["A 3-Mac fleet in a closet", "11"], ["Self-hosted CI for a game studio, 40 jobs a day", "7"]], links: ["All posts  \u2192", "Share yours  \u2192"] },
  developers: { kicker: "DEVELOPERS", title: "Developers", sub: "Building on kinhin or contributing: forges, the CLI, help wanted.", rows: [["Help wanted: Forgejo runner labels on 11.x", "4"], ["How we cache DerivedData across VMs", "5"]], links: ["All threads  \u2192", "Start one  \u2192"] },
  polls: { kicker: "POLLS", title: "Polls", sub: "Quick votes on what to build next.", rows: [["Which forge should come next?", "23"]], links: ["All polls  \u2192", "Start one  \u2192"] },
};

function threadRow(c, [t, n], x, y, w) {
  const tt = text(c, t, x, y, { size: 15, weight: 500, w, lh: 21 });
  mono(c, `${n} replies`, x, y + tt.height + 6, { size: 12, color: K.dim });
  return tt.height + 36;
}
// A category card: kicker, title, what it is for, recent threads, then its links (all threads, start one).
function categoryCard(f, name, x, y, w, o) {
  const c = panel(f, name, x, y, w, 400, { r: 16 });
  mono(c, o.kicker, 24, 24, { size: 12, color: K.a1, weight: 500, ls: 8 });
  text(c, o.title, 24, 50, { size: 24, weight: 700, ls: -2, w: w - 48 });
  const sub = text(c, o.sub, 24, 86, { size: 14.5, color: K.mut, lh: 22, w: w - 48 });
  let ry = 86 + sub.height + 18;
  line(c, 24, ry, w - 48, 1, BORDER(), "sep");
  ry += 16;
  for (const r of o.rows) ry += threadRow(c, r, 24, ry, w - 48);
  o.links.forEach((l, i) => mono(c, l, 24 + i * 170, ry + 4, { size: 13, color: K.a1, weight: 500 }));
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
  mono(c, o.count || "4 COMMENTS  \u00b7  12 REACTIONS", 20, 20, { size: 12, color: K.dim, weight: 500, ls: 4 });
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
function heading(f, s, sub, x, y, w) {
  text(f, s, x, y, { size: 28, weight: 700, ls: -2 });
  const t = text(f, sub, x, y + 40, { size: 15.5, color: K.mut, w, lh: 24 });
  return 40 + t.height + 24;
}
function communityAt(W, themeName, label) {
  const narrow = W < 600, col = Math.min(880, W - (narrow ? 40 : 80)), x0 = (W - col) / 2;
  const f = pageFrame(`Community / ${label} / ${themeName}`, W, 4000, { gridH: 900 });
  nav(f, W, { active: 4 });
  let y = narrow ? 100 : 124;
  mono(f, "// COMMUNITY", x0, y, { size: 12.5, color: K.a1, weight: 500, ls: 8 });
  const h = text(f, "Talk to the people running kinhin.", x0, y + 28, { size: narrow ? 38 : 52, weight: 700, ls: -3.5, w: col, lh: narrow ? 44 : 58 });
  y += 28 + h.height + 16;
  const s = text(f, "Questions, ideas, and the fleets people built. Threads are GitHub Discussions: sign in with GitHub to post or vote.", x0, y, { size: narrow ? 16 : 18, color: K.mut, lh: narrow ? 25 : 28, w: col });
  y += s.height + 28;
  button(f, "Start a discussion", x0, y, { primary: true, w: narrow ? col : 200, h: 48 });
  button(f, "Browse on GitHub", narrow ? x0 : x0 + 216, narrow ? y + 60 : y, { w: narrow ? col : 190, h: 48 });
  y += (narrow ? 108 : 48) + 64;

  y += heading(f, "Topics", "The newest threads in each category on GitHub Discussions. Found a bug? Open an issue.", x0, y, col);
  const an = categoryCard(f, "Announcements", x0, y, col, TOPICS.announcements);
  y += an.height + 20;
  const two = !narrow, cw = two ? (col - 20) / 2 : col;
  const keys = ["qa", "showAndTell", "developers", "polls"];
  for (let i = 0; i < keys.length; i += two ? 2 : 1) {
    const a = categoryCard(f, TOPICS[keys[i]].title, x0, y, cw, TOPICS[keys[i]]);
    let rowH = a.height;
    if (two) { const b = categoryCard(f, TOPICS[keys[i + 1]].title, x0 + cw + 20, y, cw, TOPICS[keys[i + 1]]); rowH = Math.max(rowH, b.height); }
    y += rowH + 20;
  }
  y += 44;

  y += heading(f, "Ideas and private help", "Feature requests and private questions live on our help desk, not on GitHub.", x0, y, col);
  const a = linkCard(f, "Ideas", x0, y, cw, { kicker: "IDEAS", title: "Suggest a feature", sub: "Post an idea or vote on others, and follow it on the roadmap.", link: "Open the feedback board  \u2192" });
  const b = linkCard(f, "Support", two ? x0 + cw + 20 : x0, two ? y : y + a.height + 20, cw, { kicker: "SUPPORT", title: "Get help", sub: "A private question about your fleet or your account. We reply by email.", link: "Contact support  \u2192" });
  y = (two ? y + Math.max(a.height, b.height) : b.y + b.height) + 64;

  y += heading(f, "General", "Say hello, or ask anything that doesn't fit above.", x0, y, col);
  thread(f, x0, y, col, { h: 310 });
  f.resize(W, y + 310 + 96);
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

// A thread page (/community/<number>): the discussion's opening post read from GitHub at build time, then its replies in
// giscus (mapped by discussion number).
function discussionAt(W, themeName, label) {
  const narrow = W < 600, col = Math.min(880, W - (narrow ? 40 : 80)), x0 = (W - col) / 2;
  const f = pageFrame(`Discussion / ${label} / ${themeName}`, W, 3000, { gridH: 900 });
  nav(f, W, { active: 4 });
  let y = narrow ? 100 : 124;
  mono(f, "COMMUNITY  /  Q&A", x0, y, { size: 12.5, color: K.a1, weight: 500, ls: 8 });
  const h = text(f, "Can one Mac serve two forges at once?", x0, y + 28, { size: narrow ? 32 : 44, weight: 700, ls: -3, w: col, lh: narrow ? 38 : 50 });
  y += 28 + h.height + 18;
  const badge = frame(f, "Answered", x0, y - 3, 92, 24, { r: 12, fill: P(K.a1, 0.15), stroke: P(K.a1, 0.5) });
  mono(badge, "ANSWERED", 0, 5, { size: 11, color: K.a1, weight: 500, w: 92, align: "CENTER" });
  mono(f, "mira  \u00b7  Dec 21, 2026  \u00b7  3 replies", x0 + 106, y, { size: 12.5, color: K.dim });
  y += 44;
  line(f, x0, y, col, 1, BORDER(), "sep"); y += 32;
  const paras = [
    "I run Gitea at home and GitHub for work. Can one kinhin install take jobs from both, or do I need two Macs?",
    "Right now I have a single M4 mini with 32 GB. Most jobs are Linux containers; a few iOS builds need a macOS VM.",
  ];
  for (const t of paras) { const p = text(f, t, x0, y, { size: 17, lh: 28, w: col }); y += p.height + 20; }
  mono(f, "View on GitHub  \u2192", x0, y + 4, { size: 13, color: K.a1, weight: 500 });
  y += 72;
  line(f, x0, y, col, 1, BORDER(), "sep"); y += 40;
  text(f, "Replies", x0, y, { size: 28, weight: 700, ls: -2 });
  const sub = text(f, "Replies are GitHub Discussions comments: sign in with GitHub to reply or react.", x0, y + 42, { size: 15.5, color: K.mut, w: col, lh: 24 });
  y += 42 + sub.height + 24;
  thread(f, x0, y, col, { h: 310, count: "3 COMMENTS  \u00b7  6 REACTIONS" });
  f.resize(W, y + 310 + 96);
  return f;
}
const discussionDesktop = (t) => discussionAt(1440, t, "Desktop");
const discussionTablet = (t) => discussionAt(768, t, "Tablet");
const discussionMobile = (t) => discussionAt(390, t, "Mobile");

// /contact: our own form. It posts to the site's Worker (/api/contact), which checks Cloudflare Turnstile and sends the
// message to SupDesk's API. Name and subject are optional; the Turnstile widget (300 x 65, Cloudflare's own UI, drawn as a
// stand-in) sits above Send, which stays disabled until the check passes.
const CONTACT_LEDE = "A private question about your fleet or your account. We reply by email. A question others could use is better asked in Q&A.";
function contactField(c, label, x, fy, w, fh, o = {}) {
  text(c, label, x, fy, { size: 14, weight: 500 });
  if (o.hint) mono(c, o.hint, x + w - o.hint.length * 7.4, fy + 2, { size: 12, color: K.dim });
  const box = frame(c, label + " field", x, fy + 26, w, fh, { r: 8, fill: P(K.bg), stroke: o.error ? ACC() : BORDER() });
  if (o.value) text(box, o.value, 14, 11, { size: 15, color: K.tx, w: w - 28, lh: 22 });
  else if (o.placeholder) text(box, o.placeholder, 14, 11, { size: 15, color: K.dim, w: w - 28 });
  let ny = fy + 26 + fh;
  if (o.error) { const e = text(c, o.error, x, ny + 8, { size: 13.5, color: K.err, w }); ny += 8 + e.height; }
  return ny + 20;
}
function turnstileSlot(c, x, y, o = {}) {
  const t = frame(c, "Turnstile widget", x, y, 300, 65, { r: 4, fill: P(K.panel, K.pa * 2), stroke: BORDER() });
  const box = frame(t, "Check", 16, 20, 24, 24, { r: 4, fill: o.passed ? ACC() : P(K.bg), stroke: BORDER() });
  if (o.passed) text(box, "\u2713", 0, 2, { size: 15, weight: 700, color: "#04060B", w: 24, align: "CENTER" });
  text(t, o.passed ? "Success!" : "Verify you are human", 52, 22, { size: 14, color: K.tx });
  mono(t, "CLOUDFLARE", 200, 25, { size: 12, color: K.mut, weight: 500 });
  return t;
}
// The form in one state: idle (empty), filled (check passed, ready), sending, fieldError, sendError.
function contactForm(f, x, y, col, narrow, state = "idle") {
  const c = panel(f, `Contact form / ${state}`, x, y, col, 700, { r: 12 });
  const fw = col - 48, filled = state !== "idle";
  const v = (s) => (filled ? s : undefined);
  let fy = 24;
  if (narrow) {
    fy = contactField(c, "Name", 24, fy, fw, 44, { hint: "OPTIONAL", value: v("Mira Okafor") });
    fy = contactField(c, "Email", 24, fy, fw, 44, { value: state === "fieldError" ? "mira@" : v("mira@example.com"), error: state === "fieldError" ? "Enter an email address we can reply to." : undefined });
  } else {
    const hw = (fw - 16) / 2;
    contactField(c, "Name", 24, fy, hw, 44, { hint: "OPTIONAL", value: v("Mira Okafor") });
    fy = contactField(c, "Email", 24 + hw + 16, fy, hw, 44, { value: state === "fieldError" ? "mira@" : v("mira@example.com"), error: state === "fieldError" ? "Enter an email address we can reply to." : undefined });
  }
  fy = contactField(c, "Subject", 24, fy, fw, 44, { hint: "OPTIONAL", value: v("Moving my license to a new Mac") });
  fy = contactField(c, "Message", 24, fy, fw, 168, { hint: filled ? "142 / 5000" : "0 / 5000", value: v("I replaced my mini with a Studio. How do I move the license over, and do I need to deregister the old machine first?") });
  // The honeypot field is in the code but hidden from people and screen readers: it is not drawn.
  turnstileSlot(c, 24, fy, { passed: filled });
  fy += 65 + 24;
  if (state === "sendError") {
    const n = frame(c, "Send error", 24, fy, fw, 10, { r: 8, fill: P(K.a1, 0.1), stroke: P(K.a1, 0.4) });
    const t = text(n, "We couldn't send your message. Nothing was lost: try again in a minute, or open an issue if it keeps failing.", 16, 12, { size: 14, color: K.tx, w: fw - 32, lh: 21 });
    n.resize(fw, t.height + 24);
    fy += t.height + 24 + 20;
  }
  const label = state === "sending" ? "Sending\u2026" : "Send message";
  // Disabled until the check passes: drawn as the secondary button, not a faded primary one (it keeps its contrast).
  button(c, label, 24, fy, { primary: state !== "idle", w: narrow ? fw : 170, h: 44 });
  fy += 44 + 16;
  // What happens to what they send, at the point they send it: the privacy page's contact form section.
  const pn = text(c, "We use what you send only to reply to you. Privacy \u2192", 24, fy, { size: 13.5, color: K.dim, w: fw, lh: 20 });
  fy += pn.height;
  c.resize(col, fy + 28);
  return c;
}
function contactSent(f, x, y, col) {
  const c = panel(f, "Contact form / sent", x, y, col, 200, { r: 12 });
  mono(c, "SENT", 24, 24, { size: 12, color: K.a1, weight: 500, ls: 8 });
  text(c, "Thanks, we have your message.", 24, 50, { size: 24, weight: 700, ls: -2, w: col - 48 });
  const t = text(c, "We'll reply to mira@example.com. If you don't see it, check your spam folder.", 24, 88, { size: 15, color: K.mut, lh: 23, w: col - 48 });
  mono(c, "Send another message  \u2192", 24, 88 + t.height + 20, { size: 13, color: K.a1, weight: 500 });
  c.resize(col, 88 + t.height + 60);
  return c;
}
function contactHead(f, W, narrow, x0, col) {
  nav(f, W, { active: 5 });
  let y = narrow ? 100 : 124;
  mono(f, "// CONTACT", x0, y, { size: 12.5, color: K.a1, weight: 500, ls: 8 });
  const h = text(f, "Contact kinhin.", x0, y + 28, { size: narrow ? 38 : 52, weight: 700, ls: -3.5, w: col, lh: narrow ? 44 : 58 });
  y += 28 + h.height + 16;
  const s = text(f, CONTACT_LEDE, x0, y, { size: narrow ? 16 : 18, color: K.mut, lh: narrow ? 25 : 28, w: col });
  return y + s.height + 36;
}
function contactAt(W, themeName, label) {
  const narrow = W < 600, col = Math.min(640, W - (narrow ? 40 : 80)), x0 = (W - Math.min(880, W - (narrow ? 40 : 80))) / 2;
  const f = pageFrame(`Contact / ${label} / ${themeName}`, W, 1600, { gridH: 900 });
  const y = contactHead(f, W, narrow, x0, col);
  const c = contactForm(f, x0, y, col, narrow, "idle");
  f.resize(W, y + c.height + 96);
  return f;
}
// Every state of the form side by side (desktop column width): ready, sending, a field error, a send error, sent, and a
// field error at phone width. Idle (empty, Send dimmed until the check passes) is the page frames above.
function contactStates(themeName) {
  const W = 1440, col = 640, gap = 40;
  const f = pageFrame(`Contact / States / ${themeName}`, W * 2, 2000, { gridH: 900 });
  const states = [["Ready: the check passed, Send is enabled", "filled"], ["Sending", "sending"], ["Field error, from the browser or the server", "fieldError"], ["Send error: the form keeps what was typed", "sendError"]];
  let maxH = 0;
  states.forEach(([cap, st], i) => {
    const x = 80 + i * (col + gap);
    mono(f, cap.toUpperCase(), x, 60, { size: 12, color: K.dim, weight: 500, ls: 6, w: col });
    maxH = Math.max(maxH, contactForm(f, x, 96, col, false, st).height);
  });
  const sy = 96 + maxH + 80;
  mono(f, "SENT: REPLACES THE FORM, ANNOUNCED TO SCREEN READERS", 80, sy, { size: 12, color: K.dim, weight: 500, ls: 6 });
  contactSent(f, 80, sy + 36, col);
  mono(f, "A FIELD ERROR ON A PHONE", 80 + col + gap, sy, { size: 12, color: K.dim, weight: 500, ls: 6 });
  const ph = contactForm(f, 80 + col + gap, sy + 36, 350, true, "fieldError");
  f.resize(80 + 4 * col + 3 * gap + 80, sy + 36 + ph.height + 80);
  return f;
}
const contactDesktop = (t) => contactAt(1440, t, "Desktop");
const contactTablet = (t) => contactAt(768, t, "Tablet");
const contactMobile = (t) => contactAt(390, t, "Mobile");

// A category page (/community/<category>): every thread the build read in that category, newest first, as rows. Each row
// opens the thread's page on the site; "New thread" opens /community/new with the category picked.
const CATEGORY_ROWS = [
  ["Runner stuck in \"waiting\" after a macOS update", "mira", "Dec 21, 2026", "6", true],
  ["Can one Mac serve two forges at once?", "tobias", "Dec 19, 2026", "3", true],
  ["Sizing a VM for Xcode 17 builds", "ana", "Dec 16, 2026", "8", false],
  ["kinhin on WSL 2: runner starts, jobs never arrive", "lee", "Dec 12, 2026", "2", false],
  ["Ubuntu 24.04 host: which packages does the Linux CLI need?", "sam", "Dec 9, 2026", "4", true],
  ["Moving a fleet to a new Mac without re-registering", "jo", "Dec 3, 2026", "5", false],
];
function categoryAt(W, themeName, label) {
  const narrow = W < 600, col = Math.min(880, W - (narrow ? 40 : 80)), x0 = (W - col) / 2;
  const f = pageFrame(`Category / ${label} / ${themeName}`, W, 3000, { gridH: 900 });
  nav(f, W, { active: 4 });
  let y = narrow ? 100 : 124;
  mono(f, "COMMUNITY  /  Q&A", x0, y, { size: 12.5, color: K.a1, weight: 500, ls: 8 });
  const h = text(f, "Questions", x0, y + 28, { size: narrow ? 38 : 52, weight: 700, ls: -3.5, w: col, lh: narrow ? 44 : 58 });
  y += 28 + h.height + 16;
  const s = text(f, "How do I\u2026? On macOS, Linux or WSL: ask, and mark the answer that worked.", x0, y, { size: narrow ? 16 : 18, color: K.mut, lh: narrow ? 25 : 28, w: col });
  y += s.height + 28;
  button(f, "Ask a question", x0, y, { primary: true, w: narrow ? col : 180, h: 48 });
  mono(f, "View on GitHub  \u2192", narrow ? x0 : x0 + 200, narrow ? y + 66 : y + 15, { size: 13, color: K.a1, weight: 500 });
  y += (narrow ? 110 : 48) + 48;
  mono(f, "6 THREADS", x0, y, { size: 11.5, color: K.dim, weight: 500, ls: 8 });
  y += 28;
  const list = panel(f, "Threads", x0, y, col, 100, { r: 16 });
  let ry = 0;
  CATEGORY_ROWS.forEach(([t, who, when, n, answered], i) => {
    if (i > 0) line(list, 0, ry, col, 1, BORDER(), "sep");
    const row = frame(list, "Thread row", 0, ry, col, 80, {});
    const tt = text(row, t, 24, 18, { size: 16, weight: 500, w: col - (narrow ? 48 : 180), lh: 23 });
    const meta = `${who}  \u00b7  ${when}  \u00b7  ${n} replies`;
    let my = 18 + tt.height + 8;
    if (answered && narrow) { const b = frame(row, "Answered", 24, my - 2, 86, 22, { r: 11, fill: P(K.a1, 0.15), stroke: P(K.a1, 0.5) }); mono(b, "ANSWERED", 0, 4, { size: 10.5, color: K.a1, weight: 500, w: 86, align: "CENTER" }); my += 30; }
    mono(row, meta, 24, my, { size: 12.5, color: K.dim });
    if (answered && !narrow) { const b = frame(row, "Answered", col - 24 - 92, 18, 92, 24, { r: 12, fill: P(K.a1, 0.15), stroke: P(K.a1, 0.5) }); mono(b, "ANSWERED", 0, 5, { size: 11, color: K.a1, weight: 500, w: 92, align: "CENTER" }); }
    const rh = my + 18 + 20; row.resize(col, rh); ry += rh;
  });
  list.resize(col, ry);
  y += ry + 32;
  mono(f, "\u2190  All topics", x0, y, { size: 13, color: K.a1, weight: 500 });
  f.resize(W, y + 120);
  return f;
}
const categoryDesktop = (t) => categoryAt(1440, t, "Desktop");
const categoryMobile = (t) => categoryAt(390, t, "Mobile");

// /community/new: start a thread on kinhin.dev. It posts to GitHub Discussions as the reader, so they sign in with GitHub
// first (kinhin's GitHub App). Three states: signed out, the form, and posted (the thread shown here with its replies until
// the rebuild gives it its own page).
function field(c, label, x, y, w, h, value, o = {}) {
  text(c, label, x, y, { size: 14, weight: 500 });
  const b = frame(c, label + " field", x, y + 26, w, h, { r: 8, fill: P(K.bg2), stroke: o.focus ? P(K.a1, 0.8) : BORDER() });
  if (o.select) { const r = line(b, w - 30, h / 2 - 1, 9, 1.6, P(K.dim), "chevron"); r.rotation = -40; const l = line(b, w - 24, h / 2 + 4, 9, 1.6, P(K.dim), "chevron"); l.rotation = 40; }
  text(b, value, 14, o.multiline ? 12 : (h - 20) / 2, { size: 15, color: o.placeholder ? K.dim : K.tx, w: w - 48, lh: 23 });
  return y + 26 + h + 22;
}
function newThreadAt(W, themeName, label, state) {
  const narrow = W < 600, col = Math.min(880, W - (narrow ? 40 : 80)), x0 = (W - col) / 2;
  const f = pageFrame(`New thread / ${label} / ${state} / ${themeName}`, W, 3000, { gridH: 900 });
  nav(f, W, { active: 4 });
  let y = narrow ? 100 : 124;
  mono(f, state === "posted" ? "COMMUNITY  /  Q&A" : "// COMMUNITY", x0, y, { size: 12.5, color: K.a1, weight: 500, ls: 8 });
  if (state === "posted") {
    const h = text(f, "Sizing a VM for Xcode 17 builds", x0, y + 28, { size: narrow ? 32 : 44, weight: 700, ls: -3, w: col, lh: narrow ? 38 : 50 });
    y += 28 + h.height + 18;
    mono(f, "you (mira)  \u00b7  just now", x0, y, { size: 12.5, color: K.dim });
    y += 36;
    const note = panel(f, "Posted note", x0, y, col, 80, { r: 12, fill: P(K.a1, 0.08), stroke: P(K.a1, 0.4) });
    const nt = text(note, "Posted. Its page here appears in a few minutes; replies already work below.", 20, 16, { size: 15, w: col - 40, lh: 23 });
    mono(note, "View on GitHub  \u2192", 20, 16 + nt.height + 10, { size: 13, color: K.a1, weight: 500 });
    note.resize(col, 16 + nt.height + 10 + 18 + 16);
    y += note.height + 32;
    const p = text(f, "Builds of our app take 14 minutes on a 4-core VM. Is 6 cores and 16 GB worth it on an M4 Pro, or does the disk matter more?", x0, y, { size: 17, lh: 28, w: col });
    y += p.height + 40;
    line(f, x0, y, col, 1, BORDER(), "sep"); y += 40;
    text(f, "Replies", x0, y, { size: 28, weight: 700, ls: -2 });
    y += 66;
    thread(f, x0, y, col, { h: 168, count: "0 COMMENTS" });
    f.resize(W, y + 168 + 96);
    return f;
  }
  const h = text(f, "Start a thread.", x0, y + 28, { size: narrow ? 38 : 52, weight: 700, ls: -3.5, w: col, lh: narrow ? 44 : 58 });
  y += 28 + h.height + 16;
  const s = text(f, "It goes on GitHub Discussions under your GitHub account, and gets its own page here. Found a bug? Open an issue instead.", x0, y, { size: narrow ? 16 : 18, color: K.mut, lh: narrow ? 25 : 28, w: col });
  y += s.height + 36;
  if (state === "signed out") {
    const c = panel(f, "Sign in", x0, y, col, 170, { r: 16 });
    const t = text(c, "Sign in with GitHub to post. kinhin.dev only asks to post discussions for you, and keeps no copy of your account.", 24, 24, { size: 15.5, color: K.mut, w: col - 48, lh: 24 });
    button(c, "Sign in with GitHub", 24, 24 + t.height + 20, { primary: true, w: narrow ? col - 48 : 210, h: 48 });
    mono(c, "Or post on GitHub  \u2192", narrow ? 24 : 254, narrow ? 24 + t.height + 86 : 24 + t.height + 35, { size: 13, color: K.a1, weight: 500 });
    c.resize(col, 24 + t.height + 20 + 48 + (narrow ? 70 : 28));
    f.resize(W, y + c.height + 120);
    return f;
  }
  const c = panel(f, "New thread form", x0, y, col, 600, { r: 16 });
  mono(c, "Signed in as mira", 24, 30, { size: 12.5, color: K.mut, weight: 500 });
  mono(c, "Sign out", col - 24 - 64, 30, { size: 12.5, color: K.a1, weight: 500 });
  const fw = col - 48;
  let fy = field(c, "Category", 24, 76, narrow ? fw : 280, 44, "Q&A", { select: true });
  fy = field(c, "Title", 24, fy, fw, 44, "Sizing a VM for Xcode 17 builds", { focus: true });
  fy = field(c, "Body", 24, fy, fw, 200, "Host: macOS 15.2, Mac mini M4 Pro\n\nBuilds of our app take 14 minutes on a 4-core VM\u2026", { multiline: true });
  const hint = mono(c, "Markdown works. Say which host you run: macOS and Mac model, a Linux distribution, or WSL.", 24, fy - 12, { size: 12, color: K.dim, w: fw, lh: 18 });
  fy += hint.height + 6;
  button(c, "Post thread", 24, fy, { primary: true, w: narrow ? fw : 150, h: 48 });
  c.resize(col, fy + 48 + 24);
  f.resize(W, y + c.height + 120);
  return f;
}
const newThreadDesktop = (t, s) => newThreadAt(1440, t, "Desktop", s);
const newThreadMobile = (t, s) => newThreadAt(390, t, "Mobile", s);
