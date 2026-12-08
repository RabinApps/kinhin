"""Patch only the Fleet page's "Queued work" card, and add its state frames, in design/kinhin-app.fig, headlessly.

Usage, from design/src (no OpenPencil app; run `python3 headless-fonts.py` once so text renders):
  python3 fleet_queue.py            the card and its states (once, on a file with the old card)
  python3 fleet_queue.py reorder    just the drag-to-order frames (safe to rerun)
  python3 fleet_queue.py refresh    redraw the state frames in place after a copy change (safe to rerun)
Every run patches a scratch copy and replaces kinhin-app.fig only when all steps succeed.
Unlike `KFILE=../kinhin-app.fig python3 fleet.py` (which redraws the whole page) this leaves the rest of the page,
including the vector sidebar icons, untouched. Run it on a file where the card is still the old one: the Running windows
are resized by the card's height change, so a second run would grow them twice. Afterwards bind tokens and colours:
  openpencil eval ../kinhin-app.fig -w -q --stdin < bind.js
  openpencil lint ../kinhin-app.fig --fix -o ../kinhin-app.fig
"""
import json, os, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
REAL = os.path.abspath(os.path.join(HERE, "../kinhin-app.fig"))
FIG = REAL  # while a run is in progress this is a scratch copy, so a failure leaves the real file as it was
sys.path.insert(0, HERE)
import lib, fleet

PAGE = 'figma.root.children.find(p=>p.name==="Fleet")'


def win(name):
    return PAGE + ".children.find(f=>f.name===" + json.dumps(name) + ")"


def js(code):
    """Run code against the file, write it back, return what it printed."""
    r = subprocess.run(["openpencil", "eval", FIG, "-w", "-c", code], capture_output=True, text=True)
    if r.returncode:
        raise RuntimeError(r.stderr + r.stdout)
    return "\n".join(l for l in r.stdout.splitlines() if not l.startswith("Written to")).strip()


def js_json(code):
    return json.loads(js(code))


def render_into(name, jsx):
    """Render a card as the last child of the Fleet window called `name`. Ids renumber after every write, so the
    parent's id is read just before the render."""
    parent = js(f"return {win(name)}.id").strip().strip('"')
    args = {"jsx": lib.prep(jsx), "parent_id": parent, "x": 0, "y": 0}
    r = subprocess.run(["openpencil", "tool", "call", "render", FIG, "-w", "--args", json.dumps(args)],
                       capture_output=True, text=True)
    if '"id"' not in r.stdout:
        raise RuntimeError((r.stderr + r.stdout)[-400:])


FIT = """const sb=w.children.find(c=>c.name==="Sidebar"); sb.resize(sb.width,w.height);
const ft=sb.children.find(c=>c.name==="Sidebar footer"); if(ft) ft.y=sb.height-12-ft.height;"""


def replace_card(name, jsx):
    """Swap the last child (the Queued work card) of an existing window; grow the window and sidebar to fit."""
    old_h = float(js(f"""const w={win(name)}; const old=w.children[w.children.length-1];
const h=old.height; old.remove(); return h"""))
    render_into(name, jsx)
    js(f"""const w={win(name)}; const card=w.children[w.children.length-1];
w.resize(w.width,w.height+card.height-{old_h}); {FIT} return 1""")


def add_frame(name, jsx, x=None, y=None):
    """Clone the in-process window, keep its sidebar and header row, and put the card under the header. With no x
    and y, an existing frame of that name keeps its place."""
    if x is None or y is None:
        x, y = js_json(f"""const f={win(name)}; return [f.x, f.y]""")
    hdr_h = float(js(f"""const page={PAGE}; for (const f of [...page.children]) if (f.name==={json.dumps(name)}) f.remove();
const w={win("Fleet · Running (in-process)")}.clone(); page.appendChild(w);
w.name={json.dumps(name)}; w.x={x}; w.y={y};
const keep=[w.children[0],w.children[1]]; for (const c of [...w.children]) if (!keep.includes(c)) c.remove();
return keep[1].height"""))
    render_into(name, jsx)
    js(f"""const w={win(name)}; const card=w.children[w.children.length-1];
w.resize(w.width,Math.max(24+{hdr_h}+16+card.height+24,480)); {FIT} return 1""")


def run_reorder():
    # Only the drag-to-order frames: add_frame replaces a frame of the same name, so this is safe to rerun.
    y = int(float(js(f"""return Math.max(...{PAGE}.children.map(f=>f.y+f.height))"""))) + 100
    add_frame("Fleet · Queued jobs (reorder pins)", fleet.queued(state="pinned-order"), 0, y)
    add_frame("Fleet · Queued jobs (reorder pins, dragging)", fleet.queued(state="dragging"), 1100, y)
    print("done")
def run_all():
    replace_card("Fleet · Running (in-process)", fleet.queued(daemon=False, state="list"))
    replace_card("Fleet · Running (daemon)", fleet.queued(daemon=True, state="list"))
    # The Running windows grew: push every frame that sat below them down so nothing overlaps, then add the state
    # frames under everything.
    tallest, first_below = js_json(f"""const p={PAGE};
const t=Math.max(...["Fleet · Running (in-process)","Fleet · Running (daemon)"].map(n=>p.children.find(f=>f.name===n).height));
const below=p.children.filter(f=>f.y>=1600); return [t, below.length?Math.min(...below.map(f=>f.y)):1650]""")
    dy = max(0, int(tallest) + 150 - int(first_below))
    js(f"""for (const f of {PAGE}.children) if (f.y>={int(first_below)}) f.y+={dy}; return 1""")
    y = int(float(js(f"""return Math.max(...{PAGE}.children.map(f=>f.y+f.height))"""))) + 100
    add_frame("Fleet · Queued jobs (long list)", fleet.queued(state="long"), 1100, y)
    add_frame("Fleet · Queued jobs (empty)", fleet.queued(state="empty"), 0, y)
    add_frame("Fleet · Queued jobs (stale poll)", fleet.queued(state="stale"), 1100, y + 800)
    add_frame("Fleet · Queued jobs (German)", fleet.queued(state="de"), 0, y + 600)
    add_frame("Fleet · Queued jobs (run next)", fleet.queued(state="pinned"), 0, y + 1250)
    add_frame("Fleet · Queued jobs (run next, error)", fleet.queued(state="pin-error"), 1100, y + 1500)
    print("done")


def run_refresh():
    """Redraw the frames whose copy changed, each where it already is."""
    for name, state in (
        ("Fleet · Queued jobs (run next)", "pinned"), ("Fleet · Queued jobs (run next, error)", "pin-error"),
        ("Fleet · Queued jobs (reorder pins)", "pinned-order"),
        ("Fleet · Queued jobs (reorder pins, dragging)", "dragging"),
    ):
        add_frame(name, fleet.queued(state=state))
    print("done")


if __name__ == "__main__":
    # Work on a scratch copy and replace the real file only when every step succeeded.
    import shutil, tempfile
    scratch = os.path.join(tempfile.mkdtemp(), "kinhin-app.fig")
    shutil.copyfile(REAL, scratch)
    FIG = scratch
    {"reorder": run_reorder, "refresh": run_refresh}.get(sys.argv[1] if len(sys.argv) > 1 else "", run_all)()
    os.replace(scratch, REAL)
