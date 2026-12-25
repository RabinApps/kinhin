"""The task gallery: ready-made tasks a user adds to config.yaml after customizing them.

Frames on the "Task Gallery" page: the gallery at 1000pt and 650pt (compact), the customize sheet with the
template's inputs, and its error state. The six templates are the catalog in
Sources/KinhinKit/Tasks/TaskTemplateCatalog.swift; the copy here must match it.
"""
import sys; sys.path.insert(0, ".")
from lib import *
import lib
from new_task_sheet import (nt_card, nt_text_field, nt_seg, nt_task_card, nt_env_card,
                            nt_secrets_card, nt_check_card, nt_sheet, W, lc, nt_input)

# (name, purpose, isolation, schedule summary)
TEMPLATES = [
    ("Nightly dependency audit", "Clones the repository, runs npm audit, and fails on advisories at or above the chosen level.", "sandbox", "Daily 03:00"),
    ("Stale branches", "Lists the branches of a repository with no commit in the given number of days, as stale-branches.txt. It only reports, and deletes nothing.", "sandbox", "Mondays 08:00"),
    ("Outdated dependencies", "Installs a repository's npm dependencies and saves what is outdated as outdated.json. It never fails for outdated packages, only when the check itself breaks.", "sandbox", "Tuesdays 07:00"),
    ("Endpoint uptime", "Requests a URL every 15 minutes and fails, which raises an alert, when the status is not the expected one or the request times out.", "sandbox", "Every 15 minutes"),
    ("Certificate expiry", "Warn before a host's TLS certificate expires.", "sandbox", "Daily 09:00"),
    ("API report", "Fetch a report from an API with a token kept in the Keychain.", "sandbox", "Daily 06:00"),
    ("Repository mirror", "Keep a weekly git bundle of a repository, copied out as an artifact.", "sandbox", "Sundays 04:00"),
]

def gcard(name, purpose, kind, sched):
    return (f'<Frame name="Template: {name}" flex="col" w="fill" p={{16}} gap={{10}} rounded={{10}} bg="{SURF}" stroke="{BOR}">'
            + T(name, 13, 600, fill=True) + T(purpose, 12, 400, TX2, fill=True)
            + hrow(iso(kind), chip(sched, TX2), fill=False, gap=6)
            + hrow(sp(), btn("Customize…", "p"), gap=8)
            + '</Frame>')

def gallery_body(two_columns):
    cards = [gcard(*t) for t in TEMPLATES]
    if not two_columns:
        return vcol(*cards, gap=12)
    left = vcol(*cards[0::2], gap=12)
    right = vcol(*cards[1::2], gap=12)
    return hrow(left, right, gap=12, items="start")

def gallery_head(compact=False):
    return vcol(sbtn("‹ Tasks"),
                 head("Task gallery", "Ready-made tasks. Customize one, then add it to your setup. Add the same one again with a new name."),
                 gap=8)

def template_card(title, purpose, rows):
    """The customize sheet's first card: the template's own inputs, above the task fields it fills in."""
    body = W(purpose, 12, 400, TX2) + "".join(rows)
    return nt_card("From the gallery · " + title, "", vcol(body, gap=10, fill=True))

AUDIT_ROWS = [
    nt_text_field("Repository (HTTPS)", "https://github.com/acme/web.git"),
    nt_seg("Fail on", ["Moderate", "High", "Critical"], "High"),
]
API_PURPOSE = "Fetches the report with a token kept in the Keychain. The token is a file the run reads, never part of the command."
API_ROWS = [
    nt_text_field("Report URL (HTTPS)", "https://api.example.com/report"),
    nt_text_field("Keychain item for the token", "api-token"),
]
AUDIT_PURPOSE = "Clones the repository, runs npm audit, and saves audit.json as an artifact. The run fails when an advisory at or above the level is found, which raises an alert."

def draw():
    page("Task Gallery")
    clear("Task Gallery")

    # 1. Gallery, regular width (two columns)
    render(window("Tasks", "Task gallery · regular", vcol(gallery_head(), gallery_body(True), gap=16, fill=True), h=900),
           0, 0, "gallery 1000")

    # 2. Gallery, compact (650pt): one column, icon rail
    render(window("Tasks", "Task gallery · compact", vcol(gallery_head(), gallery_body(False), gap=16, fill=True), h=1260, w=650),
           1100, 0, "gallery 650")

    # 3. Customize sheet for the API report template: its inputs, the task fields they fill in, and its secret
    source = template_card("API report", API_PURPOSE, API_ROWS)
    body = vcol(
        nt_task_card(name="api-report",
                     command="printf 'Authorization: Bearer %s' \"$(cat \"$KINHIN_SECRETS_DIR/API_TOKEN\")\" \\\n  | curl -fsS -H @- https://api.example.com/report -o report.json",
                     cron="0 6 * * *"),
        nt_env_card(rows=[]),
        nt_secrets_card(rows=[("API_TOKEN", "api-token", "", "missing", False)]),
        nt_check_card("unchecked"),
        gap=16, fill=True)
    render(nt_sheet("Customize · API report", "Customize task", source, body, footer_title="Add Task"),
           0, 960, "customize")

    # 4. Error state: the repository is empty, the sheet explains what to fill in
    err_rows = [
        nt_text_field("Repository (HTTPS)", "", ph=True, err=True)
        + status("Enter an https:// repository URL, for example https://github.com/acme/web.git.", "error"),
        nt_seg("Fail on", ["Moderate", "High", "Critical"], "High"),
    ]
    err_source = template_card("Nightly dependency audit", AUDIT_PURPOSE, err_rows)
    err_body = vcol(
        nt_task_card(name="nightly-dependency-audit", command="", cron="0 3 * * *", error=False),
        nt_check_card("error"),
        gap=16, fill=True)
    render(nt_sheet("Customize · error", "Customize task", err_source, err_body, footer_title="Add Task"),
           680, 1360, "customize error")

if __name__ == "__main__":
    draw()
