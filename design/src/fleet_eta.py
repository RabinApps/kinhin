"""Patch the Fleet page's running frames with the "Queue ETA" card, and add its state frames, in design/kinhin-app.fig.

Usage, from design/src (no OpenPencil app; run `python3 headless-fonts.py` once so text renders):
  python3 fleet_eta.py
The card goes right under the Fleet status block card (after "Queue 3 · ...") on the 1000pt running windows, and four
1000pt state frames plus a German frame are drawn below everything else: off, store empty, building samples, ready.
Safe to rerun: the ETA card and the state frames are replaced in place and the windows refit to their content.
Every run patches a scratch copy and replaces kinhin-app.fig only when all steps succeed. Afterwards bind tokens:
  openpencil eval ../kinhin-app.fig -w -q --stdin < bind.js
  openpencil lint ../kinhin-app.fig --fix -o ../kinhin-app.fig
"""
import json, os, shutil, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import lib, fleet, fleet_queue as fq
from lib import *

REAL = os.path.abspath(os.path.join(HERE, "../kinhin-app.fig"))
CARD = "Queue ETA"
CARD_NODE = "Stack: Queue ETA"

EN = dict(
    title=CARD,
    off_sub="Off",
    off_body="Set eta.enabled: true in config.yaml to record finished-job timings.",
    empty_sub="Store empty",
    empty_body="No finished jobs recorded yet. Timings appear as jobs finish.",
    building_sub="Building samples",
    building_headline="12 of 20 finished jobs recorded",
    building_hint="The estimate appears once 20 finished jobs are recorded.",
    ready_sub="From 24 finished jobs · last 30 days",
    ready_headline="≈ 1m 18s to clear 5 queued jobs",
    ready_hint="Mean 1m 18s · median 1m 12s · 8 job slots",
)

DE = dict(
    title="Warteschlange · ETA",
    ready_sub="Aus 24 abgeschlossenen Jobs · letzte 30 Tage",
    ready_headline="≈ 1m 18s zum Leeren von 5 wartenden Jobs",
    ready_hint="Mittelwert 1m 18s · Median 1m 12s · 8 Job-Slots",
)


def eta_card(state, de=False):
    """The Fleet tab's ETA card in one of its states: off, empty, building or ready."""
    s = DE if de else EN
    if state == "off":
        return card(s["title"], s["off_sub"], T(s["off_body"], 13, 400, TX2, fill=True))
    if state == "empty":
        return card(s["title"], s["empty_sub"], T(s["empty_body"], 13, 400, TX2, fill=True))
    if state == "building":
        body = vcol(T(s["building_headline"], 13, 500, fill=True), status(s["building_hint"]), gap=3)
        return card(s["title"], s["building_sub"], body)
    body = vcol(T(s["ready_headline"], 13, 500, fill=True), status(s["ready_hint"]), gap=3)
    return card(s["title"], s["ready_sub"], body)


def insert_card(frame, jsx):
    """Insert the ETA card after the status block in `frame` and refit its height, sidebar and footer."""
    win = fq.win(frame)
    fq.js(f"""const w={win};
for (const name of [{json.dumps(CARD_NODE)}, "Stack: Queue-clear ETA"]) {{
  const old=w.children.find(c=>c.name===name); if (old) old.remove();
}}
return 1""")
    fq.render_into(frame, jsx)
    fq.js(f"""const w={win};
const card=w.children[w.children.length-1];
const status=w.children.find(c=>c.name.startsWith("Stack: Queue 3"));
if (!status) throw new Error("no status card in {frame}");
w.insertChild(w.children.indexOf(status)+1, card);
let y=24; for (const c of w.children) {{ if (c.name==="Sidebar") continue; c.y=y; y+=c.height+16; }}
const h=Math.max(y-16+24,480); w.resize(w.width,h);
const sb=w.children.find(c=>c.name==="Sidebar");
if (sb) {{ sb.resize(sb.width,h); const ft=sb.children.find(c=>c.name==="Sidebar footer"); if(ft) ft.y=h-12-ft.height; }}
return 1""")


def state_frame(title, state, x, y, de=False):
    fq.add_frame(f"Fleet · ETA {title}", eta_card(state, de=de), x, y)


def run():
    insert_card("Fleet · Running (in-process)", eta_card("ready"))
    insert_card("Fleet · Running (daemon)", eta_card("ready"))
    base = int(float(fq.js(f"""return Math.max(...{fq.PAGE}.children.filter(f=>!f.name.startsWith("Fleet · ETA ") && f.name!=="Fleet · Current jobs (German)").map(f=>f.y+f.height))"""))) + 100
    state_frame("ready", "ready", 0, base)
    state_frame("empty", "empty", 1100, base)
    state_frame("building", "building", 0, base + 580)
    state_frame("off", "off", 1100, base + 580)
    state_frame("(German)", "ready", 0, base + 1160, de=True)
    print("done")


if __name__ == "__main__":
    scratch = os.path.join(tempfile.mkdtemp(), "kinhin-app.fig")
    shutil.copyfile(REAL, scratch)
    fq.FIG = scratch
    run()
    os.replace(scratch, REAL)
