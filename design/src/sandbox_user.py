"""Tell the two task sandboxes apart and show the sandbox users' state, in design/kinhin-app.fig, headlessly.

Usage, from design/src (no OpenPencil app; run `python3 headless-fonts.py` once so text renders):
  python3 sandbox_user.py
It patches a scratch copy and replaces kinhin-app.fig only when every step succeeded, so the rest of each page,
including the vector sidebar icons, is untouched. Safe to rerun. Afterwards bind tokens:
  openpencil eval ../kinhin-app.fig -w -q --stdin < bind.js
"""
import json, os, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REAL = os.path.abspath(os.path.join(HERE, "../kinhin-app.fig"))
FIG = os.path.join(tempfile.mkdtemp(), "kinhin-app.fig")
os.environ["KFILE"] = FIG
sys.path.insert(0, HERE)
import lib, isolation
from lib import *

PATCH = r"""
const page=n=>figma.root.children.find(p=>p.name===n);
const texts=[]; const walk=n=>{ if(n.type==="TEXT") texts.push(n); if(n.children) n.children.forEach(walk); };
page("Tasks").children.forEach(walk);
const frameOf=n=>{ while(n.parent.type!=="CANVAS" && n.parent.type!=="PAGE") n=n.parent; return n; };
const inside=(n,re)=>{ while(n){ if(re.test(n.name||"")) return true; n=n.parent; } return false; };
const set=(t,s)=>{ t.textAutoResize="WIDTH_AND_HEIGHT"; t.characters=s; t.resize(Math.ceil(s.length*(t.fontSize*0.62)),t.height); };
for (const t of texts) {
  const frame=frameOf(t).name;
  if (t.characters==="Sandboxed") {
    const yours=inside(t,/sync-assets/);
    set(t, yours ? "Sandbox (you)" : (frame.includes("German") ? "Sandbox-Nutzer" : "Sandbox user"));
    if (yours) { // your own user is not the stronger sandbox: the neutral chip, like "never run"
      const plain=texts.find(x=>x.characters==="never run");
      t.fills=plain.fills; t.parent.fills=plain.parent.fills; }
    const chip=t.parent; chip.resize(t.width+16, chip.height);
  }
  if (t.characters.startsWith("Profile: generic · own HOME")) set(t,"Profile: generic · runs as a separate sandbox user");
}
for (const f of page("Tasks").children) {
  const q=[f]; while(q.length){ const n=q.shift();
    if (n.type==="FRAME" && n.width===90 && n.children.length===1) n.resize(112,n.height);
    if (n.type==="TEXT" && f.name.includes("German") && / Uhr · /.test(n.characters)) { n.textAutoResize="HEIGHT"; n.resize(200,32); }
    if (n.children) q.push(...n.children); }
}
return 1;
"""

FIT = """const sb=w.children.find(c=>c.name==="Sidebar"); sb.resize(sb.width,w.height);
const ft=sb.children.find(c=>c.name==="Sidebar footer"); if(ft) ft.y=sb.height-12-ft.height;"""


def js(code):
    r = subprocess.run(["openpencil", "eval", FIG, "-w", "-c", code], capture_output=True, text=True)
    if r.returncode:
        raise RuntimeError(r.stderr + r.stdout)
    return "\n".join(l for l in r.stdout.splitlines() if not l.startswith("Written to")).strip()


def page_js(name):
    return f'figma.root.children.find(p=>p.name==="{name}")'


def render_into(page, frame, jsx):
    """Render a card as the last child of a window; ids renumber after every write, so read the parent's first."""
    parent = js(f'return {page_js(page)}.children.find(f=>f.name==={json.dumps(frame)}).id').strip('"')
    args = {"jsx": lib.prep(jsx), "parent_id": parent, "x": 0, "y": 0}
    r = subprocess.run(["openpencil", "tool", "call", "render", FIG, "-w", "--args", json.dumps(args)],
                       capture_output=True, text=True)
    if '"id"' not in r.stdout:
        raise RuntimeError((r.stderr + r.stdout)[-400:])


def full_page():
    """The card goes above Host on the existing full page, which grows by its height."""
    name = "Isolation · full page"
    if js(f'return {page_js("Isolation")}.children.find(f=>f.name==="{name}").children.some(c=>c.name.includes("Sandbox users"))') == "true":
        return
    render_into("Isolation", name, isolation.users_card("ready"))
    js(f"""const w={page_js("Isolation")}.children.find(f=>f.name==="{name}");
const card=w.children[w.children.length-1];
const host=w.children.findIndex(c=>c.name.includes("Host (this Mac)"));
w.insertChild(host,card); w.resize(w.width,w.height+card.height+16);
let y=null; for (const c of w.children) {{ if (c.name==="Sidebar") continue; if (y!==null) c.y=y; y=c.y+c.height+16; }}
{FIT} return 1""")


def state_frame(title, state, x, y):
    """A copy of the engine-missing window, so the sidebar icons stay, holding the card in one state."""
    name = f"Isolation · sandbox users · {title}"
    js(f"""const p={page_js("Isolation")}; for (const f of [...p.children]) if (f.name==={json.dumps(name)}) f.remove();
const w=p.children.find(f=>f.name==="Isolation · engine missing").clone(); p.appendChild(w);
w.name={json.dumps(name)}; w.x={x}; w.y={y}; w.children[w.children.length-1].remove(); return 1""")
    render_into("Isolation", name, isolation.users_card(state))
    js(f"""const w={page_js("Isolation")}.children.find(f=>f.name==={json.dumps(name)});
const card=w.children[w.children.length-1]; w.resize(w.width,Math.max(card.y+card.height+24,360)); {FIT} return 1""")


def new_task(state):
    """The Sandboxed choice of the New Task sheet, with what the sheet says about the sandbox user."""
    de = state == "de"
    hint = ("Läuft als eigener Sandbox-Benutzer, nicht als du, und kann deine Prozesse nicht lesen. Kein iOS-Simulator, keine Signatur mit dem Anmeldeschlüsselbund und kein Netzwerk ohne Hosts in config.yaml. Um sie als du auszuführen, setze isolation: shared in config.yaml."
            if de else
            "Runs as a separate sandbox user, not as you, so it can't read your processes. No iOS Simulator or login-Keychain signing, and no network unless config.yaml lists hosts. To run it as you instead, set isolation: shared in config.yaml.")
    if state == "checking": extra = T("Checking the sandbox users…", 12, 400, TX2)
    elif state == "ready": extra = status("The sandbox users are installed.", "ok")
    else: extra = isolation.notice(state)
    return vcol(T("Isolierung" if de else "Isolation", 11, 500, TX2, fill=True),
                seg(["VM", "Docker", "Sandbox" if de else "Sandboxed", "Keine" if de else "None"], "Sandbox" if de else "Sandboxed"),
                T(hint, 12, 400, TX2, fill=True), extra, gap=8)


def sheets():
    lib.page("Sheets")
    lib._remove("Sheets", 'c=>c.name.startsWith("New task · sandboxed")')
    top = 6600
    for i, (title, state) in enumerate([
        ("checking", "checking"), ("ready", "ready"), ("not installed", "missing"),
        ("not installed, tools unreachable", "tools"), ("needs repair", "broken"),
        ("installed, tools unreachable", "unreachable"), ("another user's install", "other"), ("German", "de"),
    ]):
        body = new_task(state)
        footer = hrow(sp(), btn("Abbrechen" if state == "de" else "Cancel"), btn("Aufgabe hinzufügen" if state == "de" else "Add Task", "p"))
        jsx = sheet(f"New task · sandboxed · {title}", "Neue Aufgabe" if state == "de" else "New task", body, w=520, footer=footer)
        lib.render(jsx, (i % 2) * 600, top + (i // 2) * 620, title)


def components():
    lib.page("Components")
    lib._remove("Components", 'c=>c.name==="Task sandbox badges"')
    lib.render(f'<Frame name="Task sandbox badges" flex="col" w={{760}} p={{16}} gap={{12}} rounded={{10}} bg="{SURF}" stroke="{BOR}">'
               + T("Task sandbox badges", 13, 700) + hrow(iso("sandbox-user"), iso("sandbox"), fill=False, gap=8)
               + T("Sandbox user: a separate macOS user (isolation: strict). Sandbox (you): your own user (isolation: shared).", 12, 400, TX2, fill=True)
               + '</Frame>', 0, 2600, "badges")


if __name__ == "__main__":
    shutil.copyfile(REAL, FIG)
    js(PATCH)
    full_page()
    base = int(float(js(f'return Math.max(...{page_js("Isolation")}.children.filter(f=>!f.name.startsWith("Isolation · sandbox users")).map(f=>f.y+f.height))'))) + 100
    for i, (title, state) in enumerate([
        ("checking", "checking"), ("not installed", "missing"), ("not installed, tools unreachable", "tools"),
        ("needs repair", "broken"), ("installed, tools unreachable", "unreachable"), ("German", "de"),
    ]):
        state_frame(title, state, (i % 2) * 1100, base + (i // 2) * 800)
    sheets()
    components()
    shutil.move(FIG, REAL)
    print("done")
