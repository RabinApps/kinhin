"""Kinhin Relay frames: the first-run choice, relay sign-in, the Relay account card, Fleet's relay card and Jobs, and
the Relay settings. It adds its frames to the existing pages and leaves every other frame alone.

Usage, from design/src. Headless, with `python3 headless-fonts.py` run once so text renders:
  KFILE=../kinhin-app.fig python3 relay.py
Rerunning first deletes the frames it drew before, so it is safe to repeat. Afterwards bind tokens and fix lint:
  openpencil eval ../kinhin-app.fig -w -q --stdin < bind.js
  openpencil lint ../kinhin-app.fig --fix -o ../kinhin-app.fig
"""
import json, os, subprocess, sys
sys.path.insert(0, ".")
from lib import *

FIG = os.path.abspath(os.environ.get("KFILE", "../kinhin-app.fig"))
PREFIXES = ["Setup · choose", "Setup · self-host", "Setup · relay sign-in", "Setup · step 1 (relay)",
            "Accounts · relay", "Fleet · relay", "Settings · relay", "Relay · "]


def remove_old():
    """Delete the frames an earlier run drew (matched by name prefix) on every page."""
    code = "let n=0; for (const p of figma.root.children) for (const f of [...p.children]) if (" + json.dumps(PREFIXES) + \
        ".some(x=>f.name.startsWith(x))) { f.remove(); n++ } return n"
    r = subprocess.run(["openpencil", "eval", FIG, "-w", "-c", code], capture_output=True, text=True)
    if r.returncode:
        raise RuntimeError(r.stderr + r.stdout)


def link(s): return T(s, 13, 500, ACC)


def disclosure(title, open_):
    return hrow(T("⌄" if open_ else "›", 13, 700, TX2), T(title, 13, 600), gap=8, fill=False)


# ---- first-run choice

def single_col():
    body = vcol(
        T("Single host", 17, 700),
        T("Jobs run on this Mac. You connect each forge with its own access token, the way kinhin has always worked.",
          13, 400, TX2, fill=True),
        sp(), hrow(btn("Set up this Mac"), fill=False), gap=10)
    return f'<Frame name="Choice: single host" flex="col" w="fill" p={{20}} gap={{12}} rounded={{10}} bg="{SURF}" stroke="{BOR}">{body}</Frame>'


def multi_col():
    body = vcol(
        T("Multi-host", 17, 700),
        T("Jobs reach this Mac through a relay, so several Macs and other providers can share the work.",
          13, 400, TX2, fill=True),
        sp(),
        vcol(hrow(btn("Self-host with one-click deploy"), fill=False),
             T("Deploys your own relay with alchemy.new, then signs this Mac in to it.", 11, 400, TX2, fill=True), gap=4),
        vcol(T("If you already run a relay, enter its address to sign this Mac in to it.", 11, 400, TX2, fill=True),
             hrow(f'<Frame name="Relay address" flex="row" w="fill" px={{8}} py={{5}} rounded={{6}} bg="{SURF}" stroke="{BOR}">'
                  f'{T("https://relay.example.com", 13, 400, TX2)}</Frame>', btn("Sign in"), gap=8), gap=4),
        vcol(hrow(btn("Use the hosted service", "p"), fill=False),
             T("7-day free trial", 11, 600, OKT), gap=4),
        gap=10)
    return f'<Frame name="Choice: multi-host" flex="col" w="fill" p={{20}} gap={{12}} rounded={{10}} bg="{SURF}" stroke="{ACC}">{body}</Frame>'


COMPARE = [
    ("Machines", "This Mac only", "Several Macs, all through one relay"),
    ("External providers such as Blacksmith", "Not available", "Jobs can go to them when you add one"),
    ("Failover when this Mac is off or offline", "Jobs wait until this Mac is back",
     "Jobs move to another machine or provider"),
    ("Forge access token on this Mac", "Needed for every forge", "Not needed: the relay holds the forge connection"),
    ("Cost", "Free", "Free to self-host. The hosted service starts with a 7-day free trial."),
    ("Where it runs", "On this Mac", "On this Mac, your other Macs and any provider you add"),
]


def tw(s, w, size=13, wt=400, c=None):
    """Text wrapped at a fixed width (a table cell)."""
    return T(s, size, wt, c).replace("<Text ", f"<Text w={{{w}}} ", 1)


def compare_table():
    cols = (200, 240, 300)
    head_ = f'<Frame flex="row" w="fill" px={{10}} gap={{12}}>{tw("", cols[0], 12)}{tw("Single host", cols[1], 12, 600, TX2)}{tw("Multi-host", cols[2], 12, 600, TX2)}</Frame>'
    rows = "".join(
        f'<Frame flex="row" w="fill" px={{10}} py={{8}} gap={{12}} rounded={{6}} bg="{BG}">'
        f'{tw(a, cols[0], 13, 500)}{tw(b, cols[1], 13, 400, TX2)}{tw(c, cols[2])}</Frame>'
        for a, b, c in COMPARE)
    return f'<Frame name="Compare table" flex="col" w="fill" gap={{6}}>{head_}{rows}</Frame>'


def choice(open_=False, name="Setup · choose", h=520):
    cols = f'<Frame flex="row" w="fill" gap={{16}} items="stretch">{single_col()}{multi_col()}</Frame>'
    extra = compare_table() if open_ else ""
    foot = T("You can change this later in Accounts, or from Setup… in the menu bar.", 11, 400, TX2)
    return (f'<Frame name="{name}" flex="col" w={{820}} h={{{h}}} p={{28}} gap={{16}} bg="{BG}" rounded={{10}} stroke="{BOR}">'
            f'{T("How do you want to run jobs?", 22, 700)}'
            f'{T("Pick one to start. Both run jobs on this Mac.", 13, 400, TX2)}'
            f'{cols}{disclosure("Compare", open_)}{extra}<Frame w="fill" h={{1}}/>{foot}</Frame>')


def selfhost(state):
    st = {"idle": "",
          "checking": status("Checking the address…"),
          "error": status("That address didn't answer as a relay. Check it and try again.", "error")}[state]
    body = (T("Deploy the relay with alchemy.new, then paste the address it gives you.", 13, 400, TX2, fill=True)
            + hrow(btn("Open alchemy.new"), fill=False)
            + field("Relay address", "https://relay.example.com", ph=(state == "idle"), w=436, err=(state == "error")) + st)
    foot = hrow(sp(), btn("Cancel"), btn("Sign in", "p"), gap=8)
    return sheet(f"Setup · self-host ({state})", "Connect to your own relay", body, footer=foot)


def signin(state):
    code_ = f'<Frame flex="row" w="fill" justify="center" py={{12}} rounded={{8}} bg="{BG}" stroke="{BOR}">{T("WDJB-MJHT", 22, 700)}</Frame>'
    if state == "waiting":
        body = (T("Enter this code on the page that opened in your browser, then approve this Mac.", 13, 400, TX2, fill=True)
                + code_ + hrow(sbtn("Copy code"), sbtn("Open the page again"), gap=8) + status("Waiting for you to approve this Mac…"))
        foot = hrow(sp(), btn("Cancel"), gap=8)
    elif state == "expired":
        body = status("The code expired before it was approved. Start again to get a new one.", "error")
        foot = hrow(sp(), btn("Cancel"), btn("Start again", "p"), gap=8)
    else:  # update
        body = status("This relay needs a newer kinhin. Update kinhin from Settings, then sign in again.", "error")
        foot = hrow(sp(), btn("Close"), btn("Open Settings", "p"), gap=8)
    return sheet(f"Setup · relay sign-in ({state})", "Sign in to your relay", body, footer=foot)


# ---- the Relay account card, shared by the wizard and Accounts

def relay_card(state="signed-in", de=False):
    if state == "signed-out":
        return card("Kinhin Relay", "Take jobs from a relay as well as from your forges.",
                    T("Sign in once and this Mac takes jobs from the relay's workspaces. No forge token is needed for them.",
                      12, 400, TX2, fill=True)
                    + hrow(btn("Use the hosted service", "p"), btn("Use my own relay…"),
                           T("7-day free trial", 11, 600, OKT), gap=10))
    if state == "revoked":
        return card("Kinhin Relay", "relay.kinhin.dev · machine godspeed",
                    status("Kinhin Relay no longer accepts this Mac's machine token (it was removed or its token revoked). Sign it in again: kinhin auth relay", "error")
                    + hrow(btn("Sign in again", "p"), gap=8), sbtn("Remove"))
    if state == "empty":
        return card("Kinhin Relay", "relay.kinhin.dev · machine godspeed",
                    status("Connected. This Mac takes jobs from 0 workspaces.", "ok")
                    + sub("Workspaces", T("This Mac takes jobs from the workspaces you tick.", 11, 400, TX2),
                          T("Your relay account has no workspaces yet. Create one on the relay's dashboard.", 11, 400, TX2))
                    + sub("Sharing", hrow(seg(["Only me", "Anyone in these workspaces"], "Anyone in these workspaces"), fill=False),
                          T("Anyone in these workspaces may send this Mac jobs.", 11, 400, TX2)), sbtn("Remove"))
    if state == "loading":
        return card("Kinhin Relay", "relay.kinhin.dev · machine godspeed",
                    status("Loading workspaces and sharing…"), sbtn("Remove"))
    ws = sub("Workspaces", T("This Mac takes jobs from the workspaces you tick.", 11, 400, TX2),
             chk(True, "acme"), chk(True, "acme-mobile"), chk(False, "side-projects"))
    share = sub("Sharing", hrow(seg(["Only me", "Anyone in these workspaces"], "Only me"), fill=False),
                T("Only me keeps your jobs on your own machines.", 11, 400, TX2))
    trial = status("6 days left in your free trial.", "warn")
    connected = status("Connected. This Mac takes jobs from 2 workspaces.", "ok")
    if state == "error":
        connected = status("Couldn't save that change: the relay didn't answer. Try again.", "error")
    return card("Kinhin Relay", "relay.kinhin.dev · machine godspeed", connected + trial + ws + share, sbtn("Remove"))


def wiz_relay():
    prog = hrow(*[chip(f"{i}", ACC if i == 1 else TX2, solid=(i == 1)) for i in (1, 2, 3)],
                T("Step 1 of 3 — Connect your relay", 13, 600), gap=8, fill=False)
    foot = hrow(sbtn("Skip for now"), sbtn("Open config.yaml"), sp(), btn("Back"), btn("Continue", "p"), gap=10)
    body = relay_card("signed-in") + T("Want to serve a forge directly as well? Add it later in Accounts.", 11, 400, TX2)
    return (f'<Frame name="Setup · step 1 (relay)" flex="col" w={{820}} h={{720}} p={{28}} gap={{16}} bg="{BG}" rounded={{10}} stroke="{BOR}">'
            f'{prog}{T("Connect your relay", 22, 700)}'
            f'{T("Jobs come through the relay, so this step needs no forge token.", 13, 400, TX2)}{body}'
            f'<Frame w="fill" h={{1}}/>{foot}</Frame>')


# ---- Fleet: waiting and spill, and the Jobs card

def relay_fleet(state="busy"):
    if state == "paused":
        return card("Kinhin Relay", "relay.kinhin.dev",
                    banner("warn", "The relay paused jobs for this Mac: Paused by jon from the dashboard.") + T(
                        "Jobs already running here finish first.", 11, 400, TX2))
    if state == "quiet":
        return card("Kinhin Relay", "relay.kinhin.dev", status("Connected. No jobs are waiting for this Mac.", "ok"))
    lines = (status("Connected.", "ok")
             + row("3 jobs are waiting for a free slot on this Mac", sbtn("Raise capacity…"),
                   "The oldest has waited 4 minutes.")
             + row("2 jobs went to another provider", "", "This Mac was full when they arrived."))
    return card("Kinhin Relay", "relay.kinhin.dev", lines)


CONC = {"success": ("Succeeded", OK), "failure": ("Failed", ERR), "cancelled": ("Cancelled", TX2)}


def jobrow(name, repo, right, kind=None):
    c = chip(*CONC[kind]) if kind else chip("Running", ACC)
    return row(name, hrow(c, T(right, 11, 400, TX2), sbtn("View job"), gap=8, fill=False), repo)


def relay_jobs(state="list"):
    if state == "empty":
        return card("Relay jobs", "This week", T("No relay jobs have run on this Mac this week.", 13, 400, TX2))
    if state == "error":
        return card("Relay jobs", "This week", status("Couldn't load jobs from the relay. Showing the last list.", "warn")
                    + jobrow("build", "acme/web", "started 2m ago"))
    return card("Relay jobs", "This week · 1 running · 3 finished",
                vcol(jobrow("build", "acme/web · macOS (Tart)", "started 2m ago"),
                     jobrow("test", "acme/api · Linux (Apple container)", "1m 12s", "success"),
                     jobrow("e2e", "acme/web · macOS (Tart)", "6m 40s", "failure"),
                     jobrow("lint", "acme/api · Docker", "8s", "cancelled"), gap=6)
                + status("The relay keeps a week of jobs. Older ones are on its dashboard."))


# ---- Settings: notifications, caches and local network

def relay_settings(state="idle"):
    err = state == "error"
    st = {"idle": status("Saved on the relay. The changes apply to the next job."),
          "loading": "",
          "error": status("You have changes that aren't saved yet.", "warn")}[state]
    notif = card("Notifications", "",
                 row("Notify me when a relay job fails", toggle(True),
                     "The notification names the job and the reason the relay gave."))
    if state == "loading":
        body = status("Loading the settings from the relay…")
    else:
        body = (hrow(stepper("Cache per repo (GB)", 10),
                     stepper("Total cache (GB)", 5 if err else 50, err=err,
                             hint="Couldn't save: the cache total must be at least the per-repo size." if err else ""),
                     stepper("Keep unused caches (days)", 7), stepper("Docker cache (GB)", 20), gap=16, items="start")
                + row("Let jobs reach the local network", toggle(False),
                      "Off keeps jobs away from devices and services on your network. macOS VMs need softnet for that.")
                + hrow(st, sp(), btn("Save"), gap=8)
                + hrow(T("Caches on this Mac: 3 repos, 4.2 GB of tool caches.", 12, 400, TX2), sp(),
                       btn("Clear Caches…"), gap=8))
    caches = card("Kinhin Relay: caches and network", "Machine settings, kept on the relay for this Mac.", body)
    return notif + caches


# ---- Quit When It's Done, the crash report offer and Clear Caches

def quit_alert():
    return alert("Relay · quit alert", "A relay job is running on this Mac",
                 "If you quit now, the job fails and the relay runs it again on another machine. "
                 "Quit When It's Done takes no new relay jobs and quits once this one ends.",
                 [btn("Quit When It's Done", "p"), btn("Quit Now", "x"), btn("Cancel")], w=340)


def quitting_menu():
    sep_ = f'<Frame w="fill" h={{1}} bg="{BOR}"/>'
    def mrow(t, c=None, k=""): return hrow(T(t, 13, 400, c), sp(), T(k, 12, 400, TX2), gap=8)
    lines = T("Quitting when the relay job is done", 12, 400) + T("1 relay job is running. No new relay jobs start.", 12, 400, TX2)
    return (f'<Frame name="Relay · quitting when done" flex="col" w={{360}} p={{8}} gap={{4}} rounded={{10}} bg="{SURF}" stroke="{BOR}">'
            f'{T("kinhin", 13, 700, TX2)}{lines}{sep_}{mrow("Open kinhin")}{mrow("Settings…", k="⌘,")}{sep_}'
            f'{mrow("Don’t Quit When It’s Done", ACC)}{mrow("Quit Now", k="⌘Q")}</Frame>')


def crash_alert():
    return alert("Relay · crash report offer", "kinhin quit unexpectedly last time",
                 "Send a crash report to your relay so the problem can be fixed? It has the error and the last lines "
                 "of kinhin's log, with tokens removed.",
                 [btn("Send Report", "p"), btn("Don’t Send")], w=340)


def clear_alert():
    return alert("Relay · clear caches alert", "Clear the relay caches on this Mac?",
                 "This deletes every repo's tool cache and Docker cache. Jobs running now keep theirs, and the next "
                 "jobs start without one.", [btn("Clear Caches", "x"), btn("Cancel")], w=340)


def back_on_step_one():
    """Step 1 gains Back (to the first screen): copy step 2's Back button in front of Continue. Safe to rerun."""
    code = """const p=figma.root.children.find(p=>p.name==="Setup & Menu");
const s1=p.children.find(f=>f.name==="Setup · step 1"), s2=p.children.find(f=>f.name==="Setup · step 2");
const cont=s1.findAll(n=>n.name==="Row: Continue")[0], row=cont.parent;
if (row.children.some(n=>n.name==="Row: Back")) return "kept";
const back=s2.findAll(n=>n.name==="Row: Back")[0].clone();
row.insertChild(row.children.indexOf(cont), back); return "added";"""
    r = subprocess.run(["openpencil", "eval", FIG, "-w", "-c", code], capture_output=True, text=True)
    if r.returncode:
        raise RuntimeError(r.stderr + r.stdout)


def main():
    remove_old()
    back_on_step_one()
    page("Setup & Menu")
    render(choice(), 0, 2700, "choose")
    render(choice(True, "Setup · choose (compare open)", h=900), 900, 2700, "choose-open")
    render(selfhost("idle"), 0, 3600, "selfhost")
    render(selfhost("error"), 560, 3600, "selfhost-err")
    render(signin("waiting"), 0, 4000, "signin")
    render(signin("expired"), 560, 4000, "signin-exp")
    render(signin("update"), 1120, 4000, "signin-upd")
    render(wiz_relay(), 0, 4400, "wiz-relay")
    render(quit_alert(), 0, 5200, "quit")
    render(quitting_menu(), 400, 5200, "quitting")
    render(crash_alert(), 800, 5200, "crash")
    page("Accounts")
    render(window(2, "Accounts · relay signed in", head("Accounts") + relay_card(), h=620), 0, 1700, "acct-relay")
    render(window(2, "Accounts · relay signed out", head("Accounts") + relay_card("signed-out"), h=360), 1100, 1700, "acct-out")
    render(window(2, "Accounts · relay revoked", head("Accounts") + relay_card("revoked"), h=320), 1100, 2160, "acct-rev")
    render(window(2, "Accounts · relay loading", head("Accounts") + relay_card("loading"), h=260), 1100, 2580, "acct-load")
    render(window(2, "Accounts · relay save error", head("Accounts") + relay_card("error"), h=620), 0, 2420, "acct-err")
    render(window(2, "Accounts · relay no workspaces", head("Accounts") + relay_card("empty"), h=420), 1100, 3000, "acct-empty")
    page("Fleet")
    render(window(0, "Fleet · relay waiting and jobs", head("Fleet") + relay_fleet() + relay_jobs(), h=760), 0, 8300, "fleet-relay")
    render(window(0, "Fleet · relay paused", head("Fleet") + relay_fleet("paused") + relay_jobs("empty"), h=420), 1100, 8300, "fleet-paused")
    render(window(0, "Fleet · relay quiet, jobs error", head("Fleet") + relay_fleet("quiet") + relay_jobs("error"), h=420), 1100, 8820, "fleet-err")
    page("Settings")
    render(window(5, "Settings · relay", head("Settings") + relay_settings(), h=660), 1100, 0, "settings-relay")
    render(window(5, "Settings · relay save error", head("Settings") + relay_settings("error"), h=680), 1100, 720, "settings-err")
    render(window(5, "Settings · relay loading", head("Settings") + relay_settings("loading"), h=420), 1100, 1460, "settings-load")
    render(clear_alert(), 2200, 0, "clear")


if __name__ == "__main__":
    main()
