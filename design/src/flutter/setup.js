// Setup, step 2, once the tools are there: the images to build and Docker's architecture, as in the Swift app's MacToolsView. One
// builder for both widths, from the narrow helpers.
function setupImages(w = 720) {
  const { win, th } = plainWin(w, 4000, "macOS"), keep = [NW, CW, IW, FW]; NW = w; CW = FW = w - NP * 2; IW = CW - NP * 2;
  const pick = (k, y, label, v) => { const b = 60, room = IW - b - 8; field(k, label, v, NP, y, room, { select: true }); button(k, "Pin…", NP + room + 8, y + (label ? 21 : 1), { w: b }); return y + (label ? 64 : 44); };
  const line = (k, y, s, kind) => nNote(k, y, s, kind);
  try {
    const b = frame(win, "Content", 0, th, w, 3900, {}); let y = 16;
    text(b, "Get this Mac ready", NP, y, { size: 22, weight: 600 }); y += 40;
    y = nCard(b, y, "macOS jobs (optional)", "Run macOS workflows in disposable virtual machines powered by tart. Skip this if you only need Linux jobs.", (k, by) => {
      by = nRow(k, by, "tart", { sub: "installed ✓ · 2.28.0" });
      by = nRow(k, by, "Base image", { sub: "macos-tahoe-base is ready ✓", btns: ["Rebuild image…"] });
      by = pick(k, by, null, "macOS 26 Tahoe — base");
      by = nLabel(k, by + 4, "More images"); by = line(k, by - 2, "Extra prepared images, such as one on an Xcode base or a Linux base. Each has its own base and is rebuilt separately. A Linux-named image strips the fleet's `macos` label automatically.");
      by = nRow(k, by, "xcode", { sub: "ready ✓", btns: ["Rebuild…", "Remove"] });
      by = nField(k, by, "Run jobs with labels", "xcode"); by = pick(k, by, "Base image", "macOS 26 Tahoe — Xcode"); by = nSteps(k, by, [["VMs kept ready", 1]]);
      by = nField(k, by + 6, null, "New image name", { ph: true }); by = pick(k, by, null, "macOS 26 Tahoe — Xcode"); return flow(k, NP, by, IW, [["Add image"]]);
    });
    y = nCard(b, y, "Linux jobs (optional)", "Pick where Linux jobs run.", (k, by) => {
      const box = (s, sub, on, btn, tag) => { by = nCheck(k, NP, by, IW, s, on) - 4; by = para(k, sub, NP + 28, by, IW - 28) + 6; if (btn) by = flow(k, NP + 28, by, IW - 28, [[btn]]) + 10; };
      box("Tart (Linux VM)", "installed ✓", false);
      box("Apple container", "installed ✓ · service running", true, "Build image…"); by = nField(k, by, "Base image", "Ubuntu 24.04 (runner image)", { select: true });
      box("Docker", "not installed", true, "Install…"); by = line(k, by, "Failed — brew exited with code 1\nYou can also run this in Terminal: brew install --cask docker-desktop", "err");
      by = nField(k, by, "Base image", "Ubuntu 24.04 (runner image)", { select: true }); by = nField(k, by, "Architecture", "amd64 (emulated)", { select: true });
      by = line(k, by, "linux/amd64 runs under emulation on Apple Silicon (Rosetta if enabled in Docker Desktop, otherwise QEMU). Expect slower jobs (QEMU can be several times slower), and some software fails under emulation: JITs, certain Go/Java/.NET builds, and anything using unsupported CPU instructions. Prefer linux/arm64 unless a job needs x86_64."); return line(k, by, "Rebuild the Docker image after changing architecture.") - 8;
    });
    b.resize(w, y + 4); win.resize(w, th + y + 4); return win;
  } finally { [NW, CW, IW, FW] = keep; }
}
