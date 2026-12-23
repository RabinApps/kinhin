// /privacy and /terms (website/legal/*.md): plain article pages. Kicker "// LEGAL", the title, the date it was last changed,
// then (privacy only) an "In short" note, and sections of short paragraphs. The footer links to both from every page.
function legalFooter(f, W, y, narrow) {
  const ft = frame(f, "Footer", 0, y, W, 110, {}); line(ft, 0, 0, W, 1, BORDER(), "border");
  const x = narrow ? 20 : (W - Math.min(880, W - 80)) / 2;
  logoMark(ft, x - 6, 28, 32); text(ft, "kinhin", x + 30, 32, { size: 17, weight: 700 });
  mono(ft, narrow ? "Support · Contact · Privacy · Terms" : "Support · Used by · Contact · SupDesk · Privacy · Terms", x, 72, { size: 12.5, color: K.dim });
  return ft;
}
function legalSection(f, title, paras, x, y, col, narrow) {
  const h = text(f, title, x, y, { size: narrow ? 22 : 26, weight: 700, ls: -1.5, w: col });
  y += h.height + 14;
  for (const p of paras) {
    if (Array.isArray(p)) {
      // a small two-column table: [key, meaning] rows
      const t = panel(f, "Table", x, y, col, 200, { r: 12 });
      const vx = narrow ? 150 : 220;
      mono(t, "KEY", 20, 14, { size: 11, color: K.dim, weight: 500, ls: 6 });
      mono(t, "WHAT IT HOLDS", vx, 14, { size: 11, color: K.dim, weight: 500, ls: 6 });
      let ry = 40;
      p.forEach(([k, v]) => {
        line(t, 0, ry, col, 1, BORDER(), "sep");
        mono(t, k, 20, ry + 14, { size: 13, color: K.a1 });
        const vt = text(t, v, vx, ry + 12, { size: 14.5, color: K.mut, w: col - vx - 20, lh: 21 });
        ry += Math.max(44, vt.height + 24);
      });
      t.resize(col, ry);
      y += t.height + 18;
      continue;
    }
    const s = text(f, p, x, y, { size: 16.5, color: K.mut, lh: 27, w: col });
    y += s.height + 16;
  }
  return y + 24;
}
const PRIVACY = [
  ["Visiting the site", ["kinhin.dev runs on Cloudflare. Like any web server, it sees each request's IP address, browser, the page asked for and when. Cloudflare keeps request logs for a short time so we can find errors and abuse."]],
  ["What your browser keeps", ["A few settings in local storage, which never leave your device:", [["kinhin:theme", "Light or dark, if you picked one."], ["kinhin:audience", "Which tab you picked where a guide has one per audience."]]]],
  ["The contact form", ["Your email address and message, and your name and a subject if you give them. We use them to reply to you and for nothing else. SupDesk stores the conversation; Cloudflare Turnstile checks that a person is sending."]],
  ["Posting a thread with GitHub", ["kinhin.dev's GitHub App can only read and write Discussions in RabinApps/kinhin. Its 8-hour token is kept only in an encrypted cookie in your browser, never on our servers."]],
];
const TERMS = [
  ["The software", ["kinhin is open source. Your use of the software, its source and its documentation is governed by the Apache License 2.0, not by these terms."]],
  ["The community", ["Threads and replies are GitHub Discussions. GitHub's Terms of Service and kinhin's Code of Conduct apply to them. You keep the rights to what you post, and you are responsible for it."]],
  ["Things not to do", ["Don't use the site to break the law; send spam or malware; get around the human check or rate limits; or probe, overload or attack the site."]],
  ["No warranty", ["The site and everything on it are provided \u201cas is\u201d, without warranties of any kind."]],
];
function legalAt(W, themeName, label, kind) {
  const narrow = W < 600, col = Math.min(760, W - (narrow ? 40 : 80)), x0 = (W - Math.min(880, W - (narrow ? 40 : 80))) / 2;
  const privacy = kind === "privacy";
  const f = pageFrame(`${privacy ? "Privacy" : "Terms"} / ${label} / ${themeName}`, W, 4000, { gridH: 900 });
  nav(f, W, { active: -1 });
  let y = narrow ? 100 : 124;
  mono(f, "// LEGAL", x0, y, { size: 12.5, color: K.a1, weight: 500, ls: 8 });
  const h = text(f, privacy ? "Privacy" : "Terms", x0, y + 28, { size: narrow ? 38 : 52, weight: 700, ls: -3.5, w: col, lh: narrow ? 44 : 58 });
  y += 28 + h.height + 14;
  mono(f, "Last updated December 22, 2026.", x0, y, { size: 13, color: K.dim });
  y += 40;
  const lede = privacy
    ? "This page covers kinhin.dev and the kinhin app. Both are run by Rabin Apps, LLC, which is responsible for the data described here."
    : "These terms cover your use of kinhin.dev, including its community pages and contact form. The site is run by Rabin Apps, LLC.";
  const l = text(f, lede, x0, y, { size: narrow ? 16 : 18, color: K.mut, lh: narrow ? 25 : 28, w: col });
  y += l.height + 32;
  if (privacy) {
    const n = panel(f, "In short", x0, y, col, 100, { r: 12, fill: P(K.a1, 0.08), stroke: P(K.a1, 0.4) });
    mono(n, "IN SHORT", 20, 18, { size: 11.5, color: K.a1, weight: 500, ls: 6 });
    const t = text(n, "No analytics, no ads, no tracking cookies. We get your details only when you send them to us. The app sends nothing to us except a daily check for updates.", 20, 42, { size: 15.5, lh: 24, w: col - 40 });
    n.resize(col, 42 + t.height + 20);
    y += n.height + 44;
  }
  for (const [title, paras] of privacy ? PRIVACY : TERMS) y = legalSection(f, title, paras, x0, y, col, narrow);
  const ft = legalFooter(f, W, y + 40, narrow);
  f.resize(W, ft.y + ft.height);
  return f;
}
const privacyDesktop = (t) => legalAt(1440, t, "Desktop", "privacy");
const privacyMobile = (t) => legalAt(390, t, "Mobile", "privacy");
const termsDesktop = (t) => legalAt(1440, t, "Desktop", "terms");
