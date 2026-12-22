"""What `runners_per_vm` ("Jobs per VM") does under strict isolation, in design/kinhin-app.fig, headlessly.

Usage, from design/src (no OpenPencil app; run `python3 headless-fonts.py` once so text renders):
  python3 runners_per_vm.py
Like sandbox_user.py it patches a scratch copy and replaces kinhin-app.fig only when every step succeeded. It removes the
old "Runners per strict VM" card and frames from the Isolation page, and draws the Fleet capacity card's message on the
Runtimes page: sharing, held at 1 by an account, held at 1 without a macOS VM, German and Arabic at 1000pt, and sharing
and held at 650pt. At 1 job per VM there is no message, as on the full page. Safe to rerun. Afterwards bind tokens:
  openpencil eval ../kinhin-app.fig -w -q --stdin < bind.js
"""
import json, shutil
import sandbox_user as su
import lib
from lib import *

ISO, RUN = su.page_js("Isolation"), su.page_js("Runtimes")
FULL = "Isolation · full page"
PREFIX = "Runtimes · jobs per VM · "

EN = dict(
    title="Fleet capacity", sub="Applies to every runtime. Changes stage until you press Apply.",
    most="Most VMs at once", least="Fewest kept ready", jobs="Jobs per VM", poll="Look for jobs every (s)",
    sharing="Jobs share each strict macOS VM as separate guest users without sudo, with no VM boundary between them. Linux VMs and containers take one job each.",
    held="Held at 1: ado (Azure DevOps) and team (Bitbucket) can't share a strict VM, so every VM and container takes one job.",
    nomac="Held at 1: strict shares only macOS VMs. Linux VMs and containers take one job each.",
)
DE = dict(
    title="Flottenkapazität", sub="Gilt für jede Laufzeit. Änderungen gelten erst nach „Anwenden“.",
    most="Max. VMs gleichzeitig", least="Mindestens bereit", jobs="Jobs pro VM", poll="Jobs suchen alle (s)",
    sharing="Jobs teilen sich jede strict-macOS-VM als getrennte Gastbenutzer ohne sudo; zwischen ihnen gibt es keine VM-Grenze. Linux-VMs und Container übernehmen je einen Job.",
)
AR = dict(
    title="سعة الأسطول", sub="تنطبق على كل بيئات التشغيل. لا تسري التغييرات حتى تضغط على «تطبيق».",
    most="أقصى عدد من VM معًا", least="الحد الأدنى الجاهز", jobs="المهام لكل VM", poll="البحث عن مهام كل (ث)",
    sharing="تتشارك المهام كل VM من macOS في وضع strict كمستخدمين ضيوف منفصلين بدون sudo، ولا توجد حدود VM بينها. تنفّذ كل VM من Linux وكل حاوية مهمة واحدة.",
)


def card_jsx(s, message, compact=False, rtl=False):
    steps = [stepper(s["most"], 6), stepper(s["least"], 1), stepper(s["jobs"], 2), stepper(s["poll"], 15)]
    right = (lambda t: t.replace("<Text ", '<Text textAlign="right" ', 1)) if rtl else (lambda t: t)
    note = right(T(message, 11, 400, WARNT, fill=True))
    if compact:
        row = vcol(hrow(*steps[:2], gap=24), hrow(*steps[2:], gap=24), gap=12)
    elif rtl:
        row = hrow(sp(), *reversed(steps), gap=28)
    else:
        row = hrow(*steps, gap=28)
    head = vcol(right(T(s["title"], 13, 600, fill=True)), right(T(s["sub"], 11, 400, TX2, fill=True)), gap=2)
    return (f'<Frame flex="col" w="fill" p={{16}} gap={{12}} rounded={{10}} bg="{SURF}" stroke="{BOR}">'
            f'{head}{row}{note}</Frame>')


def isolation_page():
    """Takes the card out of the full page, moves what was below it up, and drops its state frames."""
    su.js(f"""const p={ISO};
for (const f of [...p.children]) if (f.name.startsWith("Isolation · strict runners")) f.remove();
const w=p.children.find(f=>f.name==={json.dumps(FULL)});
const card=w.children.find(c=>c.name.includes("Runners per strict VM"));
if (card) {{ card.remove(); let y=null;
  for (const c of w.children) {{ if (c.name==="Sidebar") continue; if (y!==null) c.y=y; y=c.y+c.height+16; }}
  w.resize(w.width,y-16+24); {su.FIT} }}
const walk=n=>{{ if (n.type==="TEXT") for (const [from,to] of [
    ["One runner per VM under strict","One runner per VM by default"],
    ["each runner VM or container serves one job","each runner serves one job"]])
    if (n.characters.includes(from)) n.characters=n.characters.replace(from,to);
  if (n.children) n.children.forEach(walk); }};
p.children.forEach(walk); return 1""")


def state_frame(title, jsx, x, y, width=1000):
    """A copy of the unreadable-config window, so the sidebar icons stay, holding the card in one state."""
    name = PREFIX + title
    su.js(f"""const p={RUN}; for (const f of [...p.children]) if (f.name==={json.dumps(name)}) f.remove();
const w=p.children.find(f=>f.name==="Runtimes · config unreadable").clone(); p.appendChild(w);
w.name={json.dumps(name)}; w.x={x}; w.y={y};
for (const c of [...w.children]) if (c.name!=="Sidebar" && c.name!=="Row: Runtimes") c.remove(); return 1""")
    su.render_into("Runtimes", name, jsx)
    narrow = "" if width == 1000 else f"""
const bar=w.children.find(c=>c.name==="Sidebar"); bar.resize(52,bar.height);
const hide=n=>{{ if (n.type==="TEXT") n.visible=false; if (n.children) n.children.forEach(hide); }}; hide(bar);
w.paddingLeft=52+24; head.x=52+24; card.x=52+24; card.resize({width}-52-48,card.height); head.resize({width}-52-48,head.height); w.resize({width},w.height);"""
    su.js(f"""const w={RUN}.children.find(f=>f.name==={json.dumps(name)});
const card=w.children[w.children.length-1], head=w.children.find(c=>c.name==="Row: Runtimes");
const sub=head.findAll(n=>n.type==="TEXT" && n.characters==="Config problem")[0];
if (sub) {{ sub.textAutoResize="WIDTH_AND_HEIGHT"; sub.characters="Where jobs run, how many, and how they're routed."; }}
card.x=head.x; card.y=head.y+head.height+16; card.resize(head.width,card.height);{narrow}
return 1""")
    su.js(f"""const w={RUN}.children.find(f=>f.name==={json.dumps(name)}); const card=w.children[w.children.length-1];
w.resize(w.width,Math.max(card.y+card.height+24,360)); {su.FIT} return 1""")


if __name__ == "__main__":
    shutil.copyfile(su.REAL, su.FIG)
    isolation_page()
    top = 2100
    state_frame("sharing", card_jsx(EN, EN["sharing"]), 1100, top)
    state_frame("held by an account", card_jsx(EN, EN["held"]), 1100, top + 460)
    state_frame("no macOS VM", card_jsx(EN, EN["nomac"]), 1100, top + 920)
    state_frame("German", card_jsx(DE, DE["sharing"]), 2200, top)
    state_frame("Arabic", card_jsx(AR, AR["sharing"], rtl=True), 2200, top + 460)
    state_frame("sharing · Compact 650", card_jsx(EN, EN["sharing"], compact=True), 2200, top + 920, 650)
    state_frame("held · Compact 650", card_jsx(EN, EN["held"], compact=True), 2950, top + 920, 650)
    shutil.move(su.FIG, su.REAL)
    print("done")
