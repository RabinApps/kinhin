"""The Isolation page's Accounts card (each account's `isolation:`), in design/kinhin-app.fig, headlessly.

Usage, from design/src (no OpenPencil app; run `python3 headless-fonts.py` once so text renders):
  python3 account_isolation.py
Like sandbox_user.py it patches a scratch copy and replaces kinhin-app.fig only when every step succeeded. Safe to
rerun. Afterwards bind tokens:
  openpencil eval ../kinhin-app.fig -w -q --stdin < bind.js
"""
import json, shutil
import sandbox_user as su
import isolation

FULL = "Isolation · full page"
PAGE = su.page_js("Isolation")
FIT = su.FIT


def full_page():
    """The card goes under CI jobs, and the CI jobs hint learns that an account can loosen its own level."""
    su.js(f"""const w={PAGE}.children.find(f=>f.name==="{FULL}");
const q=[w]; while(q.length){{ const n=q.shift();
  if (n.type==="TEXT" && n.characters.includes("only the top-level isolation: can loosen it"))
    n.characters=n.characters.replace("only the top-level isolation:","only its own or the top-level isolation:");
  if (n.children) q.push(...n.children); }} return 1""")
    if su.js(f'return {PAGE}.children.find(f=>f.name==="{FULL}").children.some(c=>c.name.includes("Accounts"))') == "true":
        return
    su.render_into("Isolation", FULL, isolation.accounts_card())
    su.js(f"""const w={PAGE}.children.find(f=>f.name==="{FULL}");
const card=w.children[w.children.length-1];
const jobs=w.children.findIndex(c=>c.name.includes("CI jobs"));
w.insertChild(jobs+1,card); w.resize(w.width,w.height+card.height+16);
for (const f of {PAGE}.children) if (f!==w && f.y>w.y+100) f.y+=card.height+16;
let y=null; for (const c of w.children) {{ if (c.name==="Sidebar") continue; if (y!==null) c.y=y; y=c.y+c.height+16; }}
{FIT} return 1""")


def state_frame(title, state, x, y):
    name = f"Isolation · accounts · {title}"
    su.js(f"""const p={PAGE}; for (const f of [...p.children]) if (f.name==={json.dumps(name)}) f.remove();
const w=p.children.find(f=>f.name==="Isolation · engine missing").clone(); p.appendChild(w);
w.name={json.dumps(name)}; w.x={x}; w.y={y}; w.children[w.children.length-1].remove(); return 1""")
    su.render_into("Isolation", name, isolation.accounts_card(state))
    su.js(f"""const w={PAGE}.children.find(f=>f.name==={json.dumps(name)});
const card=w.children[w.children.length-1]; w.resize(w.width,Math.max(card.y+card.height+24,360)); {FIT} return 1""")


if __name__ == "__main__":
    shutil.copyfile(su.REAL, su.FIG)
    full_page()
    base = int(float(su.js(f'return Math.max(...{PAGE}.children.filter(f=>!f.name.startsWith("Isolation · accounts")).map(f=>f.y+f.height))'))) + 100
    state_frame("save failed", "failed", 0, base)
    state_frame("German", "de", 1100, base)
    shutil.move(su.FIG, su.REAL)
    print("done")
