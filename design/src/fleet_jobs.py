"""Patch only the Fleet page's "Current jobs" card in design/kinhin-app.fig, headlessly: each row gets a "View job" button
(it opens the VM's pipeline); every row is a busy VM, so every row has one. Also adds the
German state frame.

Usage, from design/src (run `python3 headless-fonts.py` once so text renders):
  python3 fleet_jobs.py
Idempotent: the card is replaced in place at its position and the German frame is redrawn where it was. The button
makes each row 6 units taller (a 22-unit row, not 16), so the Running windows' content grows by about 24; both have
more than that free below the card (84 and 180 units), so their heights are unchanged. Patches a scratch copy and replaces kinhin-app.fig only when every step succeeds. Afterwards:
  openpencil eval ../kinhin-app.fig -w -q --stdin < bind.js
  openpencil lint ../kinhin-app.fig --fix -o ../kinhin-app.fig
"""
import json, os, shutil, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import lib, fleet, fleet_queue as fq

REAL = os.path.abspath(os.path.join(HERE, "../kinhin-app.fig"))


def replace_jobs(name, jsx):
    win = fq.win(name)
    idx = int(fq.js(f"""const w={win}; return w.children.findIndex(c=>c.name==="Stack: Current jobs"||c.name==="Stack: Aktuelle Jobs")"""))
    if idx < 0:
        raise RuntimeError(f"{name}: no Current jobs card")
    fq.js(f"""const w={win}; w.children[{idx}].remove(); return 1""")
    fq.render_into(name, jsx)  # lands as the last child; put it back where the old card was
    fq.js(f"""const w={win}; const c=w.children[w.children.length-1]; w.insertChild({idx}, c); return 1""")


def run():
    replace_jobs("Fleet · Running (in-process)", fleet.jobs())
    replace_jobs("Fleet · Running (daemon)", fleet.jobs())
    # Without the German frame itself, or a rerun would move it down by its own height each time.
    y = (
        int(
            float(
                fq.js(
                    f"""return Math.max(...{fq.PAGE}.children.filter(f=>f.name!=="Fleet · Current jobs (German)").map(f=>f.y+f.height))"""
                )
            )
        )
        + 100
    )
    fq.add_frame("Fleet · Current jobs (German)", fleet.jobs(de=True), 0, y)
    print("done")


if __name__ == "__main__":
    scratch = os.path.join(tempfile.mkdtemp(), "kinhin-app.fig")
    shutil.copyfile(REAL, scratch)
    fq.FIG = scratch
    run()
    os.replace(scratch, REAL)
