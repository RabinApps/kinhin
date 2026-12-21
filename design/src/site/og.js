// Open Graph image: 1200 x 630, exported to website/public/og.png (see "Brand assets" in CONTRIBUTING.md).
// The home hero in small: the mark and name, the tagline, and the machine from the fleet drawing (kinhin and one clean
// room per job). Everything that matters stays inside the central 1080 x 560, for platforms that crop.

function og(themeName) {
  const W = 1200, H = 630, x = 88;
  const f = pageFrame(`Open Graph / ${themeName}`, W, H, { gridH: H });
  for (const [d, a] of [[620, 0.05], [480, 0.08], [340, 0.12]]) oval(f, 300 - d / 2, 330 - d / 2, d, d, { stroke: P(K.a1, a), sw: 1, name: "orbit" });

  // left column: the mark and name, the tagline, then what it is and where
  logoMark(f, x - 10, 74, 64); text(f, "kinhin", x + 50, 82, { size: 40, weight: 700, ls: -2, lh: 48 });
  chip(f, "BETA", x + 196, 93, { color: K.a2 });
  text(f, "Your machine", x, 190, { size: 84, weight: 700, ls: -4.5, lh: 88, name: "Tagline a" });
  text(f, "is your CI.", x, 278, { size: 84, weight: 700, ls: -4.5, lh: 88, color: K.a1, name: "Tagline b" });
  text(f, "Every job in its own clean room,\non your own Mac or Linux machine.", x, 394, { size: 26, color: K.mut, lh: 36, w: 560, name: "Lead" });
  mono(f, "kinhin.dev", x, 520, { size: 22, color: K.a1, weight: 500, name: "Address" });

  // right: the machine, as on the home page's fleet drawing
  const s = 1.5, d = iso(f, 872, 182, s), M = 184, c0 = 45, c1 = 139, st = 92, rw = 66, k = c0;
  const rooms = [[c1, c0, "x", "macos"], [c0, c1, "y", "linux"], [c1, c1, "x", "docker"]];
  d.slab("Machine slab", 0, 0, M, M, 14);
  rooms.forEach(([rx, ry]) => d.roomFloor("Room", rx - rw / 2, ry - rw / 2, rw));
  const out = [[[k + 23, k], [c1 - 10, k]], [[st, k], [st, c1]], [[st, c1], [c1 - 10, c1]], [[k, k + 23], [k, c1 - 10]]];
  d.tracks("Jobs", out); d.flow("Jobs", out, R.kinhin[K === THEMES.dark ? 0 : 1]);
  d.tower(k - 23, k - 23, 46, 64);
  rooms.forEach(([rx, ry, door, role]) => d.room(role, rx - rw / 2, ry - rw / 2, rw, role, door));
  // labels: one per part, large enough to read in a link preview
  const label = (wx, wy, wz, dx, dy, s2, align, o = {}) => {
    const [a, b] = d.pt(wx, wy, wz), w = 240, lx = align === "LEFT" ? a + dx : align === "RIGHT" ? a + dx - w : a + dx - w / 2;
    return text(f, s2, lx, b + dy, { size: 20, weight: 500, w, align, lh: 26, ...o });
  };
  label(k - 23, k + 23, 64, -12, -30, "kinhin", "RIGHT", { size: 24, weight: 700, lh: 30 });
  label(M, c0 + 45, -14, 6, 6, "macOS VM", "LEFT");
  label(c0 + 65, M, -14, -6, 6, "Linux container", "RIGHT");
  label(M, M, -14, 0, 12, "Docker", "CENTER");
  return f;
}
