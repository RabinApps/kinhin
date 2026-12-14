"""The Isolation page's "Runners per strict VM" card (`strict_runners_per_vm`), in design/kinhin-app.fig, headlessly.

Usage, from design/src (no OpenPencil app; run `python3 headless-fonts.py` once so text renders):
  python3 strict_runners.py
Like account_isolation.py it patches a scratch copy and replaces kinhin-app.fig only when every step succeeded. The
card goes under CI jobs on the 1000pt and the 650pt full pages, and four states are drawn at 1000pt (off, on, held at 1
by accounts that cannot share a VM, German) plus two at 650pt (off, held). Safe to rerun. Afterwards bind tokens:
  openpencil eval ../kinhin-app.fig -w -q --stdin < bind.js
"""
import json, shutil
import sandbox_user as su
import lib
from lib import *

PAGE = su.page_js("Isolation")
FIT = su.FIT
FULL = "Isolation · full page"
COMPACT = FULL + " · Compact 650"
CARD = "Runners per strict VM"

EN = dict(
    title=CARD, sub="strict_runners_per_vm in config.yaml. Off by default.", label="Runners per strict VM",
    hint="1 to 8. At 1, every job has a VM to itself.",
    risk="Above 1, runners share one Tart VM as separate guest users. There is no VM boundary between those jobs, only a Unix user. Apple containers stay at 1.",
    on="Runners share each strict Tart VM. Those jobs share the guest's network, disk, memory and kernel.",
    held="Held at 1: ado (Azure DevOps) and team (Bitbucket) can't share a VM, and one such account holds every strict VM to one runner.",
    off="Off", onchip="On", heldchip="Held at 1",
)
DE = dict(
    title="Runner pro strict-VM", sub="strict_runners_per_vm in config.yaml. Standardmäßig aus.", label="Runner pro strict-VM",
    hint="1 bis 8. Bei 1 hat jeder Job eine eigene VM.",
    risk="Über 1 teilen sich Runner eine Tart-VM als getrennte Gastbenutzer. Zwischen diesen Jobs gibt es keine VM-Grenze, nur einen Unix-Benutzer. Apple-Container bleiben bei 1.",
    on="Runner teilen sich jede strict-Tart-VM. Diese Jobs teilen Netzwerk, Datenträger, Speicher und Kernel des Gasts.",
    held="Auf 1 gehalten: ado (Azure DevOps) und team (Bitbucket) können keine VM teilen, und ein solches Konto hält jede strict-VM bei einem Runner.",
    off="Aus", onchip="An", heldchip="Auf 1 gehalten",
)


def card_jsx(state, compact=False):
    s = DE if state == "de" else EN
    value = 1 if state == "off" else 3
    chipx = {"off": chip(s["off"], TX2), "on": chip(s["onchip"], WARN), "held": chip(s["heldchip"], WARN),
             "de": chip(s["onchip"], WARN)}[state]
    msg = {"off": "", "on": s["on"], "held": s["held"], "de": s["on"]}[state]
    ctl = stepper(s["label"], value, s["hint"])
    top = vcol(ctl, chipx, gap=8) if compact else hrow(ctl, sp(), chipx, items="start")
    body = top + T(s["risk"], 12, 400, TX2, fill=True) + (status(msg, "warn") if msg else "")
    title = hrow(vcol(T(s["title"], 13, 600), T(s["sub"], 11, 400, TX2, fill=True), gap=2), gap=8)
    return (f'<Frame flex="col" w="fill" p={{16}} gap={{12}} rounded={{10}} bg="{SURF}" stroke="{BOR}">'
            f'{title}{body}</Frame>')


def restack(frame):
    return f"""let y=null; for (const c of w.children) {{ if (c.name==="Sidebar"||c.name==="Sidebar (icon rail)") continue; if (y!==null) c.y=y; y=c.y+c.height+16; }}"""


def insert(frame, compact):
    """The card goes right under CI jobs; the page grows by its height and what sits below it moves down."""
    has = su.js(f'return {PAGE}.children.find(f=>f.name==={json.dumps(frame)}).children.some(c=>c.name.includes({json.dumps(CARD)}))')
    if has == "true":
        su.js(f'{PAGE}.children.find(f=>f.name==={json.dumps(frame)}).children.find(c=>c.name.includes({json.dumps(CARD)})).remove(); return 1')
    su.render_into("Isolation", frame, card_jsx("off", compact))
    su.js(f"""const w={PAGE}.children.find(f=>f.name==={json.dumps(frame)});
const card=w.children[w.children.length-1];
const jobs=w.children.findIndex(c=>c.name.includes("CI jobs"));
w.insertChild(jobs+1,card); w.resize(w.width,w.height+card.height+16);
{restack(frame)}
for (const f of {PAGE}.children) if (f!==w && f.x===w.x && f.y>w.y+100) f.y+=card.height+16;
const sb=w.children.find(c=>c.name==="Sidebar"); if(sb){{ sb.resize(sb.width,w.height);
const ft=sb.children.find(c=>c.name==="Sidebar footer"); if(ft) ft.y=sb.height-12-ft.height; }}
else {{ const rl=w.children.find(c=>c.name==="Sidebar (icon rail)"); if(rl) rl.resize(rl.width,w.height); }}
return 1""")


def state_frame(title, state, x, y, compact=False):
    name = f"Isolation · strict runners · {title}"
    su.js(f"""const p={PAGE}; for (const f of [...p.children]) if (f.name==={json.dumps(name)}) f.remove();
const w=p.children.find(f=>f.name==={json.dumps(COMPACT if compact else "Isolation · engine missing")}).clone(); p.appendChild(w);
w.name={json.dumps(name)}; w.x={x}; w.y={y};
for (const c of [...w.children]) if (c.name!=="Sidebar" && c.name!=="Sidebar (icon rail)") c.remove(); return 1""")
    su.render_into("Isolation", name, card_jsx(state, compact))
    su.js(f"""const w={PAGE}.children.find(f=>f.name==={json.dumps(name)});
const card=w.children[w.children.length-1]; card.y={'24' if not compact else '24'};
w.resize(w.width,Math.max(card.y+card.height+24,360));
const sb=w.children.find(c=>c.name==="Sidebar"); if(sb){{ {FIT} }} else {{ const rl=w.children.find(c=>c.name==="Sidebar (icon rail)"); rl.resize(rl.width,w.height); }}
return 1""")


if __name__ == "__main__":
    shutil.copyfile(su.REAL, su.FIG)
    insert(FULL, False)
    insert(COMPACT, True)
    base = int(float(su.js(f'return Math.max(...{PAGE}.children.filter(f=>f.x<3000&&!f.name.startsWith("Isolation · strict runners")).map(f=>f.y+f.height))'))) + 100
    state_frame("off", "off", 0, base)
    state_frame("on", "on", 1100, base)
    state_frame("held at 1", "held", 0, base + 460)
    state_frame("German", "de", 1100, base + 460)
    state_frame("off · Compact 650", "off", 3600, 2300, True)
    state_frame("held at 1 · Compact 650", "held", 3600, 2300 + 460, True)
    shutil.move(su.FIG, su.REAL)
    print("done")
