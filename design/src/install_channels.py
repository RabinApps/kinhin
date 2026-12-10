"""Patch design/kinhin-app.fig, headlessly, with the install-channel UI: Settings' Command line tool card, the daemon
version notice, the update that waits for running jobs, and the menu item that goes with it.

Usage, from design/src (no OpenPencil app; run `python3 headless-fonts.py` once so text renders):
  python3 install_channels.py          the full-page additions (once) and every state frame
  python3 install_channels.py states   only redraw the state frames (safe to rerun)
Every run patches a scratch copy and replaces kinhin-app.fig only when all steps succeed. Unlike
`KFILE=../kinhin-app.fig python3 settings.py` this keeps the rest of each page, including the vector sidebar icons.
Afterwards bind tokens and colours:
  openpencil eval ../kinhin-app.fig -w -q --stdin < bind.js
  openpencil lint ../kinhin-app.fig --fix -o ../kinhin-app.fig
"""
import json, os, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REAL = os.path.abspath(os.path.join(HERE, "../kinhin-app.fig"))
FIG = REAL  # while a run is in progress this is a scratch copy, so a failure leaves the real file as it was
sys.path.insert(0, HERE)
from lib import *


def js(code):
    r = subprocess.run(["openpencil", "eval", FIG, "-w", "-c", code], capture_output=True, text=True)
    if r.returncode:
        raise RuntimeError(r.stderr + r.stdout)
    return "\n".join(l for l in r.stdout.splitlines() if not l.startswith("Written to")).strip().strip('"')


def page_js(name):
    return f'figma.root.children.find(p=>p.name==={json.dumps(name)})'


def draw(page_name, jsx, parent=None, x=0, y=0):
    """Render `jsx` into a page, or into the node whose id the `parent` script returns. Ids renumber after every
    write, so both are read just before the render."""
    pid = js(f"return {parent or page_js(page_name)}.id")
    args = {"jsx": prep(jsx), "parent_id": pid, "x": x, "y": y}
    r = subprocess.run(["openpencil", "tool", "call", "render", FIG, "-w", "--args", json.dumps(args)],
                       capture_output=True, text=True)
    if '"id"' not in r.stdout:
        raise RuntimeError((r.stderr + r.stdout)[-400:])


def insert_before(frame, before, jsx):
    """Render `jsx` into the page frame `frame`, then move it in front of its child named `before`."""
    window = f'{page_js("Settings")}.children.find(f=>f.name==={json.dumps(frame)})'
    draw("Settings", jsx, parent=window)
    js(f"""const w={window}; const added=w.children[w.children.length-1];
const at=w.children.findIndex(c=>c.name==={json.dumps(before)}); if(at<0) throw new Error("no "+{json.dumps(before)});
w.insertChild(at, added);
// A headless edit does not rerun auto layout: restack the column under the page title.
let y=24; for (const c of w.children) if (c.name!=="Sidebar") {{ c.x=224; c.y=y; y+=c.height+16; }} return 1""")


# ---- copy and components -------------------------------------------------

def cli_card(title, detail="", button="", status_line="", kind="info", t="Command line tool",
             s="Use `kinhin` in Terminal."):
    body = row(title, sbtn(button) if button else "", detail)
    if status_line:
        body += status(status_line, kind)
    return card(t, s, body)


def waiting_card(title, lines, hint, button="Update now"):
    left = vcol(T(title, 13, 500), *[T(l, 11, 400, TX2) for l in lines], gap=2, fill=False)
    inset = f'<Frame flex="row" w="fill" px={{10}} py={{8}} items="center" gap={{8}} rounded={{6}} bg="{BG}">{left}{sp()}{btn(button, "p")}</Frame>'
    return card("Updates", "", inset + status(hint))


def daemon_banner(text, action=""):
    return banner("warn", text, sbtn(action) if action else "")


def rtl_card(title, line, detail, button, primary=False):
    left = f'<Frame flex="col" w="fill" gap={{2}} items="end">{T(line, 13, 500)}{T(detail, 11, 400, TX2)}</Frame>'
    inset = (f'<Frame flex="row" w="fill" px={{10}} py={{8}} items="center" gap={{8}} rounded={{6}} bg="{BG}">'
             f'{btn(button, "p") if primary else sbtn(button)}{left}</Frame>')
    return f'<Frame flex="col" w="fill" p={{16}} gap={{12}} rounded={{10}} items="end" bg="{SURF}" stroke="{BOR}">{T(title, 13, 600)}{inset}</Frame>'


def daemon_banner_rtl(text, action):
    return (f'<Frame flex="row" w="fill" px={{12}} py={{8}} gap={{10}} items="center" justify="end" rounded={{8}} bg="{WARN}1F" stroke="{WARN}">'
            f'{sbtn(action)}<Frame flex="row" w="fill" justify="end">{T(text, 13, 500)}</Frame>{T("⚠", 13, 700, WARN)}</Frame>')


def column(name, *items, w=760):
    return f'<Frame name="{name}" flex="col" w={{{w}}} p={{24}} gap={{16}} rounded={{12}} bg="{BG}" stroke="{BOR}">{"".join(items)}</Frame>'


MISMATCH = "The background daemon runs 0.9.1, this app is 0.9.2."
HINT = "No new instances start meanwhile. Updating now stops running jobs: this app's VMs are deleted when it quits."

STATES = {
    "Settings · update waiting (states)": (1100, 0, column(
        "Settings · update waiting (states)",
        T("Update waiting — jobs and instances", 11, 600, TX2),
        waiting_card("kinhin 0.9.3 is waiting to restart", ["2 jobs still running", "1 instance still starting"], HINT),
        T("Update waiting — checking", 11, 600, TX2),
        waiting_card("kinhin 0.9.3 is waiting to restart", ["Checking that no job is running…"], HINT),
        T("Daemon version — restart", 11, 600, TX2),
        daemon_banner(MISMATCH, "Restart daemon"),
        T("Daemon version — runs another copy", 11, 600, TX2),
        daemon_banner(MISMATCH, "Use this app’s copy"),
        T("Daemon version — no LaunchAgent, or older than version reporting", 11, 600, TX2),
        daemon_banner("The background daemon runs an older build than this app (0.9.2)."),
        T("Daemon version — busy and failed", 11, 600, TX2),
        daemon_banner("Restarting the daemon…"),
        status("Couldn't restart the daemon: launchctl: Could not find service", "error"),
    )),
    "Settings · command line tool (states)": (1960, 0, column(
        "Settings · command line tool (states)",
        cli_card("Not installed", "Links the command into /opt/homebrew/bin.", "Install command line tool"),
        cli_card("Installed", "/opt/homebrew/bin/kinhin"),
        cli_card("Installed", "/Users/you/.local/bin/kinhin",
                 status_line="Add ~/.local/bin to your PATH if Terminal can't find kinhin."),
        cli_card("Points to another copy of kinhin", "/usr/local/bin/kinhin", "Use this copy"),
        cli_card("Another kinhin is already installed", "/opt/homebrew/bin/kinhin (brew formula). kinhin leaves it as it is."),
        cli_card("Not installed", "No writable folder: /opt/homebrew/bin, /usr/local/bin or ~/.local/bin."),
        cli_card("Not installed", "Available in the installed kinhin.app."),
        cli_card("Not installed", "Move kinhin to your Applications folder first."),
        cli_card("Not installed", "Links the command into /usr/local/bin.", "Install command line tool",
                 status_line="Couldn't create the link: permission denied", kind="error"),
    )),
    "Settings · install channels (German)": (2820, 0, column(
        "Settings · install channels (German)",
        waiting_card("kinhin 0.9.3 wartet auf den Neustart", ["2 Jobs laufen noch", "1 Instanz startet noch"],
                     "Bis dahin starten keine neuen Instanzen. Sofortiges Aktualisieren bricht laufende Jobs ab: Die VMs dieser App werden beim Beenden gelöscht.",
                     "Jetzt aktualisieren"),
        cli_card("Nicht installiert", "Verknüpft den Befehl in /opt/homebrew/bin.", "Befehlszeilenwerkzeug installieren",
                 t="Befehlszeilenwerkzeug", s="`kinhin` im Terminal verwenden."),
        daemon_banner("Der Hintergrunddienst läuft mit 0.9.1, diese App ist 0.9.2.", "Kopie dieser App verwenden"),
    )),
    # Right to left (Hebrew, Arabic): the layout mirrors, so buttons lead and text is right-aligned. The copy stays
    # English here because the headless export has no Hebrew or Arabic glyphs; the app takes it from the catalog.
    "Settings · install channels (RTL)": (3640, 0, column(
        "Settings · install channels (RTL)",
        rtl_card("Updates", "kinhin 0.9.3 is waiting to restart", "2 jobs still running", "Update now", primary=True),
        rtl_card("Command line tool", "Not installed", "Links the command into /opt/homebrew/bin.",
                 "Install command line tool"),
        daemon_banner_rtl(MISMATCH, "Restart daemon"),
    )),
}

MENU = (f'<Frame name="Menu · update waiting" flex="col" w={{360}} p={{8}} gap={{4}} rounded={{10}} bg="{SURF}" stroke="{BOR}">'
        + T("kinhin", 13, 700, TX2) + T("Running — queue 1 · desired 2 · cap 6", 12, 400)
        + T("⚠ " + MISMATCH, 12, 400, TX2)
        + f'<Frame w="fill" h={{1}} bg="{BOR}"/>'
        + T("Update Now — kinhin 0.9.3 is waiting", 13, 400, ACC) + T("kinhin 0.9.2", 11, 400, TX2)
        + T("Open Logs", 13) + T("Support kinhin…", 13) + T("Quit", 13) + "</Frame>")


def states():
    for name, (x, y, jsx) in STATES.items():
        js(f'for (const f of [...{page_js("Settings")}.children]) if (f.name==={json.dumps(name)}) f.remove(); return 1')
        draw("Settings", jsx, x=x, y=y)
    js(f'for (const f of [...{page_js("Setup & Menu")}.children]) if (f.name==="Menu · update waiting") f.remove(); return 1')
    draw("Setup & Menu", MENU, x=1260, y=1700)


def full_page():
    insert_before("Settings · full page", "Stack: Files", cli_card("Installed", "/opt/homebrew/bin/kinhin"))
    insert_before("Settings · full page", "Stack: Daemon mode", daemon_banner(MISMATCH, "Restart daemon"))


if __name__ == "__main__":
    scratch = os.path.join(tempfile.mkdtemp(), "kinhin-app.fig")
    shutil.copyfile(REAL, scratch)
    FIG = scratch
    if sys.argv[1:] != ["states"]:
        full_page()
    states()
    os.replace(scratch, REAL)
    print("done")
