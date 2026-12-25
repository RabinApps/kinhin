"""The Isolation banner's new wording and info button, the popover it opens, and Inspect HTTPS in the New Task sheet,
in design/kinhin-app.fig, headlessly.

Usage, from design/src (no OpenPencil app; run `python3 headless-fonts.py` once so text renders):
  python3 sandbox_limits.py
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
import lib
from lib import *

BANNER = ("Tested live against hostile jobs. A task sandboxed as your own user can read the variables of your other "
          "programs, and the xcode profile also reaches launchd and your temp folder.")
BANNER_OFF = ("Tested live against hostile jobs. Tasks sandboxed as your own user are off, so a sandboxed task runs as a "
              "separate user and reads only what every user of this Mac can.")
BANNER_OFF_DE = ("Live gegen feindliche Jobs getestet. Aufgaben in der Sandbox als dein eigener Benutzer sind aus; eine "
                 "Aufgabe in der Sandbox läuft daher als eigener Benutzer und liest nur, was jeder Benutzer dieses Mac lesen kann.")
# (card title, switch label, its detail, hint) per language; SandboxOwnUserCard holds the same text.
OWN_USER = {
    "en": ("Sandbox as your own user", "Allow tasks sandboxed as you", "isolation: shared with runtime: sandboxed",
           "Off until an administrator turns it on, because such a task can read the variables of your other programs. "
           "Changing it asks for an administrator’s name and password. While it is off these tasks are refused, and "
           "isolation: strict runs them as a sandbox user."),
    "de": ("Sandbox als dein eigener Benutzer", "Aufgaben in der Sandbox als du erlauben",
           "isolation: shared mit runtime: sandboxed",
           "Aus, bis ein Administrator es einschaltet, weil eine solche Aufgabe die Variablen deiner anderen Programme "
           "lesen kann. Zum Ändern werden Name und Passwort eines Administrators verlangt. Solange es aus ist, werden "
           "diese Aufgaben abgelehnt, und isolation: strict führt sie als Sandbox-Benutzer aus."),
}
OLD_BANNERS = ["Tested live against hostile jobs. Some sandbox attacks succeed; the known limits are listed."]

# (heading, body) per language; the Swift popover (SandboxReachPopover) holds the same text.
REACH = {
    "en": ("What a sandboxed task can still reach", [
        ("As your own user (isolation: shared)",
         "The variables and arguments of your other programs, and files outside your home folder such as /Applications, /opt and /usr/local."),
        ("With the xcode profile, as your own user",
         "Also your temp folder and launchd: it can read the variables set in launchd and start, disable or remove loaded jobs. kinhin puts back what it can."),
        ("As a sandbox user (isolation: strict)",
         "Only what every user of this Mac can read. The hostile tests found nothing more."),
        ("Network",
         "Only the hosts in network:. An allowed host can be asked for other sites it serves, unless the task sets inspect_tls: true."),
        ("Closed", "Shared memory is refused, and a git hook a task plants stays in its run."),
    ], "Read the Isolation guide"),
    "de": ("Was eine Aufgabe in der Sandbox noch erreicht", [
        ("Als dein eigener Benutzer (isolation: shared)",
         "Die Variablen und Argumente deiner anderen Programme sowie Dateien außerhalb deines Benutzerordners, etwa /Applications, /opt und /usr/local."),
        ("Mit dem Profil xcode, als dein eigener Benutzer",
         "Zusätzlich deinen temporären Ordner und launchd: Sie kann die in launchd gesetzten Variablen lesen und geladene Jobs starten, deaktivieren oder entfernen. kinhin stellt wieder her, was es kann."),
        ("Als Sandbox-Benutzer (isolation: strict)",
         "Nur, was jeder Benutzer dieses Mac lesen kann. Die Angriffstests haben nichts Weiteres gefunden."),
        ("Netzwerk",
         "Nur die Hosts in network:. Ein erlaubter Host kann nach anderen Websites gefragt werden, die er ausliefert, außer die Aufgabe setzt inspect_tls: true."),
        ("Geschlossen",
         "Gemeinsamer Speicher wird abgelehnt, und ein von einer Aufgabe platzierter Git-Hook bleibt in ihrem Lauf."),
    ], "Den Leitfaden zur Isolation lesen"),
    "ar": ("ما الذي يمكن أن تصل إليه مهمة معزولة", [
        ("بصفتك المستخدم نفسه (isolation: shared)",
         "متغيرات برامجك الأخرى ووسائطها، والملفات خارج مجلدك الرئيسي مثل ‎/Applications و ‎/opt و ‎/usr/local."),
        ("مع ملف التعريف xcode، بصفتك المستخدم نفسه",
         "وكذلك مجلدك المؤقت و launchd: يمكنها قراءة المتغيرات المضبوطة في launchd وتشغيل المهام المحمّلة أو تعطيلها أو إزالتها. يعيد kinhin ما يستطيع إعادته."),
        ("بصفة مستخدم معزول (isolation: strict)",
         "فقط ما يستطيع أي مستخدم لهذا الـ Mac قراءته. لم تجد اختبارات الهجوم شيئًا آخر."),
        ("الشبكة",
         "فقط المضيفات المذكورة في network:. يمكن أن يُطلب من مضيف مسموح به مواقع أخرى يقدّمها، إلا إذا ضبطت المهمة inspect_tls: true."),
        ("مغلق", "الذاكرة المشتركة مرفوضة، وخطاف git الذي تزرعه مهمة يبقى داخل تشغيلها."),
    ], "اقرأ دليل العزل"),
}

INSPECT = {
    "en": ("Inspect HTTPS",
           "The sandbox decrypts HTTPS to these hosts and refuses a request meant for another site. Programs that pin certificates stop working.",
           "Inspect HTTPS needs a network host."),
    "de": ("HTTPS prüfen",
           "Die Sandbox entschlüsselt HTTPS zu diesen Hosts und lehnt Anfragen ab, die für eine andere Website bestimmt sind. Programme, die Zertifikate fest vorgeben, funktionieren dann nicht mehr.",
           "HTTPS prüfen braucht einen Netzwerk-Host."),
}


def js(code):
    r = subprocess.run(["openpencil", "eval", FIG, "-w", "-c", code], capture_output=True, text=True)
    if r.returncode:
        raise RuntimeError(r.stderr + r.stdout)
    return "\n".join(l for l in r.stdout.splitlines() if not l.startswith("Written to")).strip()


def page_js(name):
    return f'figma.root.children.find(p=>p.name==="{name}")'


def info_button():
    """The banner's trailing control: `info.circle` in the app."""
    return (f'<Frame name="Info button" flex="row" w={{24}} h={{24}} items="center" justify="center" rounded={{12}}>'
            f'<Frame name="info.circle" flex="row" w={{16}} h={{16}} items="center" justify="center" rounded={{8}} '
            f'stroke="{ACC}">{T("i", 12, 600, ACC)}</Frame></Frame>')


def render_into(parent_js, jsx):
    """Render `jsx` as the last child of the node `parent_js` finds; ids renumber after every write."""
    parent = js(f"return {parent_js}.id").strip('"')
    args = {"jsx": lib.prep(jsx), "parent_id": parent, "x": 0, "y": 0}
    r = subprocess.run(["openpencil", "tool", "call", "render", FIG, "-w", "--args", json.dumps(args)],
                       capture_output=True, text=True)
    if '"id"' not in r.stdout:
        raise RuntimeError((r.stderr + r.stdout)[-400:])


FULL = 'figma.root.children.find(p=>p.name==="Isolation").children.find(f=>f.name==="Isolation · full page")'
FIT = """const last=w.children.filter(c=>c.name!=="Sidebar").reduce((m,c)=>Math.max(m,c.y+c.height),0);
w.resize(w.width,Math.max(last+24,360));
const sb=w.children.find(c=>c.name==="Sidebar"); sb.resize(sb.width,w.height);
const ft=sb.children.find(c=>c.name==="Sidebar footer"); if(ft) ft.y=sb.height-12-ft.height;"""


def hostile_banner(allowed):
    """Own-user sandboxes off (the default) is the neutral banner; on is the warning."""
    return lib.banner("warn" if allowed else "info", BANNER if allowed else BANNER_OFF, info_button())


def own_user_card(allowed, lang="en"):
    title, label, sub, hint = OWN_USER[lang]
    return card(title, "", row(label, toggle(allowed), sub) + T(hint, 12, 400, TX2, fill=True))


def full_page():
    """The page as it opens: own-user sandboxes off, the neutral banner, and the card with the switch."""
    js(f"""const w={FULL};
const known={json.dumps(OLD_BANNERS + [BANNER, BANNER_OFF])};
const has=(n,f)=>f(n)||(n.children||[]).some(c=>has(c,f));
for (const c of [...w.children]) {{
  if (c.name==="Sidebar") continue;
  if (has(c,n=>n.type==="TEXT" && known.includes(n.characters)) && c.height<120) {{ c.name="Banner: old"; }}
  if (has(c,n=>n.type==="TEXT" && n.characters==={json.dumps(OWN_USER["en"][0])})) c.remove();
}}
return 1""")
    render_into(FULL, hostile_banner(False))
    js(f"""const w={FULL}; const b=w.children[w.children.length-1]; b.name="Banner: hostile tests";
const old=w.children.find(c=>c.name==="Banner: old"); const at=w.children.indexOf(old);
w.insertChild(at,b); old.remove(); return 1""")
    render_into(FULL, own_user_card(False))
    js(f"""const w={FULL}; const card=w.children[w.children.length-1];
const users=w.children.findIndex(c=>c.name.includes("Sandbox users"));
w.insertChild(users,card); {FIT} return 1""")


def state_frames():
    """Own-user sandboxes allowed: the warning banner and the switch on. Copies of the engine-missing window."""
    page = 'figma.root.children.find(p=>p.name==="Isolation")'
    for i, (title, lang, allowed) in enumerate([("allowed", "en", True), ("off, German", "de", False)]):
        name = f"Isolation · own-user sandbox · {title}"
        js(f"""const p={page}; for (const f of [...p.children]) if (f.name==={json.dumps(name)}) f.remove();
const w=p.children.find(f=>f.name==="Isolation · engine missing").clone(); p.appendChild(w);
w.name={json.dumps(name)}; w.x={2400 + i * 1100}; w.y=0; w.children[w.children.length-1].remove(); return 1""")
        frame = f'{page}.children.find(f=>f.name==={json.dumps(name)})'
        text = (BANNER if allowed else BANNER_OFF) if lang == "en" else BANNER_OFF_DE
        render_into(frame, lib.banner("warn" if allowed else "info", text, info_button()))
        render_into(frame, own_user_card(allowed, lang))
        js(f"const w={frame}; {FIT} return 1")


def popover(lang, rtl=False):
    title, sections, link = REACH[lang]
    lib._RTL["on"] = rtl
    body = "".join(vcol(T(h, 12, 600, fill=True), T(b, 12, 400, TX2, fill=True), gap=2) for h, b in sections)
    jsx = (f'<Frame name="Isolation · reach popover · {lang}" flex="col" w={{360}} p={{16}} gap={{12}} rounded={{12}} '
           f'bg="{SURF}" stroke="{BOR}">{T(title, 13, 700, fill=True)}{body}{hrow(T(link, 12, 500, ACC), fill=True)}</Frame>')
    lib._RTL["on"] = False
    return jsx


def popovers():
    lib.page("Isolation")
    lib._remove("Isolation", 'c=>c.name.startsWith("Isolation · reach popover")')
    for i, (lang, rtl) in enumerate([("en", False), ("de", False), ("ar", True)]):
        lib.render(popover(lang, rtl), 1100 + i * 400, 460, f"popover {lang}")
    # The renderer ignores a text's `align`, so the right-to-left popover is aligned here.
    js("""const w=n=>{ if (n.type==="TEXT") n.textAlignHorizontal="RIGHT"; (n.children||[]).forEach(w); };
w(figma.root.children.find(p=>p.name==="Isolation").children.find(f=>f.name==="Isolation · reach popover · ar")); return 1""")


def new_task(lang, state):
    """The Sandboxed choice with its profile, hosts and Inspect HTTPS. `state`: on, off, or none (no host yet)."""
    de = lang == "de"
    label, hint, needs = INSPECT[lang]
    hosts = "" if state == "none" else "api.github.com, registry.npmjs.org"
    field = (f'<Frame flex="row" w="fill" px={{8}} py={{5}} rounded={{6}} bg="{SURF}" stroke="{BOR}">'
             f'{T(hosts or ("Netzwerk-Hosts" if de else "Network hosts"), 13, 400, TX if hosts else TX2, fill=True)}</Frame>')
    box = (f'<Frame flex="row" w={{16}} h={{16}} items="center" justify="center" rounded={{4}} '
           f'bg="{ACCT if state == "on" else SURF}" stroke="{ACCT if state == "on" else BOR}" '
           f'opacity={{{0.4 if state == "none" else 1}}}>{lib.CHECK if state == "on" else ""}</Frame>')
    check = hrow(box, T(label, 13, 400, TX2 if state == "none" else TX), fill=False, gap=8)
    return vcol(
        T("Isolierung" if de else "Isolation", 11, 500, TX2, fill=True),
        seg(["VM", "Docker", "Sandbox" if de else "Sandboxed", "Keine" if de else "None"], "Sandbox" if de else "Sandboxed"),
        hrow(vcol(T("Profil" if de else "Profile", 11, 500, TX2), seg(["Generic", "Node", "Xcode"], "Generic"), gap=4, fill=False),
             vcol(T("Netzwerk-Hosts (optional)" if de else "Network hosts (optional)", 11, 500, TX2, fill=True), field, gap=4),
             gap=12, items="start"),
        check,
        T(needs if state == "none" else hint, 11, 400, TX2, fill=True),
        gap=8)


def sheets():
    lib.page("Sheets")
    lib._remove("Sheets", 'c=>c.name.startsWith("New task · sandboxed · Inspect HTTPS")')
    top = int(float(js(f'return Math.max(...{page_js("Sheets")}.children.map(f=>f.y+f.height))'))) + 100
    for i, (title, lang, state) in enumerate([
        ("on", "en", "on"), ("off", "en", "off"), ("no host", "en", "none"), ("German", "de", "on"),
    ]):
        de = lang == "de"
        footer = hrow(sp(), btn("Abbrechen" if de else "Cancel"), btn("Aufgabe hinzufügen" if de else "Add Task", "p"))
        jsx = sheet(f"New task · sandboxed · Inspect HTTPS · {title}", "Neue Aufgabe" if de else "New task",
                    new_task(lang, state), w=520, footer=footer)
        lib.render(jsx, (i % 2) * 600, top + (i // 2) * 360, title)


if __name__ == "__main__":
    shutil.copyfile(REAL, FIG)
    full_page()
    state_frames()
    popovers()
    sheets()
    shutil.move(FIG, REAL)
    print("done")
