"""The Toolchains page of design/kinhin-app.fig, reworked around repo inspection.

The page is repo-first: a summary of counts, the list of repos the `projects:` config selects (with each repo's
coverage), and a repo detail that shows its dependencies, what kinhin recommends, what the config declares, and its
image. Base images and the catalog sit below the list. Every state the code can reach is drawn: overview, loading,
empty, repo detail and a repo that could not be inspected. Each is drawn at 1000pt and at 650pt (compact).

This script replaces the Toolchains frames of the earlier design (acct.py's and compact.py's toolchains sections).
It clears the whole Toolchains page first, then draws it. Run from design/src:

    KFILE=../kinhin-app.fig python3 toolchains.py
"""
import sys;sys.path.insert(0,".")
from lib import *

CW=550  # content width of a 650pt window (compact), as in compact.py

def state_chip(label, color):
    """A status chip: a colored dot and primary text on a tint, so the label clears WCAG AA."""
    return (f'<Frame flex="row" px={{8}} py={{3}} gap={{6}} items="center" rounded={{10}} bg="{color}26">'
            + dotc(color, 8) + T(label, 11, 600) + '</Frame>')

def coverage_chip(kind):
    """The status chip of one repo row: covered, missing, no recommendations, or not inspected."""
    return {
        "covered": state_chip("Covered", OK),
        "missing": state_chip("Missing", WARN),
        "none": state_chip("No recommendations", TX2),
        "notinspected": state_chip("Not inspected", ERR),
    }[kind]

def repo_row(name, owner, kind, line, selected=False):
    border = ACC if selected else BOR
    return (f'<Frame flex="col" w="fill" p={{12}} gap={{4}} rounded={{8}} bg="{BG}" stroke="{border}">'
            + hrow(T(name, 13, 600), sp(), coverage_chip(kind), gap=8)
            + T(owner, 11, 400, TX2)
            + T(line, 11, 400, TX2, fill=True)
            + '</Frame>')

def summary_row():
    return hrow(
        chip("12 repos"), chip("3 owners"), chip("4 with .kinhin/config.yml"),
        chip("6 with recommendations"), state_chip("3 covered", OK), state_chip("2 missing", WARN),
        state_chip("1 not inspected", ERR), gap=6)

def repos_card(rows, body_extra=""):
    search = field("Filter repos", "acme", w=280)
    return card("Repos", "Selected by the projects: entries in config.yaml. Select a repo to see what it needs.",
                hrow(search, sp(), sbtn("Inspect again"), gap=8, items="end")
                + vcol(*rows, gap=8) + body_extra)

def overview_rows():
    return [
        repo_row("acme/api", "github · projects: acme/api", "missing",
                 "Recommends node@22 and pnpm · declares go@1.23 · missing node@22, pnpm", selected=True),
        repo_row("acme/web", "github · projects: acme/*", "covered",
                 "Recommends node@22 and pnpm · from .kinhin/config.yml"),
        repo_row("acme/docs", "github · projects: acme/*", "none",
                 "No toolchain files found · base image only"),
        repo_row("acme/tool", "github · projects: acme/*", "notinspected",
                 "Could not read: the forge cannot list this repo's files in full"),
    ]

def base_images_card():
    return card("Base images", "Rebuilt per runtime. The base image itself is chosen in Runtimes.",
                row("macOS image (Tart)", sbtn("Rebuild base image…"))
                + row("Linux image (Apple container)", sbtn("Rebuild base image…"), "Base image: kinhin-linux")
                + row("Linux image (Docker)", sbtn("Rebuild base image…"), "Base image: kinhin-ci-linux"))

def catalog_card():
    return card("Catalog", "What you can ask for. Copy a line into a repo's .kinhin/config.yml.",
                hrow(chip("Languages", TX2), chip("Build tools", TX2), chip("Stacks", TX2), chip("Examples", TX2),
                     gap=6)
                + row("node", "22.x", "macOS · Linux")
                + row("flutter (stack)", "3.x", "macOS only · needs the Xcode image")
                + hrow(sbtn("Copy"), T("Examples: Go and Node · web app with pnpm · Flutter · JVM with Gradle",
                                        11, 400, TX2), gap=10), collapsed=True)

def guide_card():
    return card("How toolchains work", "Repos declare what they need, in .kinhin/config.yml or in config.yaml.",
                T("kinhin reads each repo's files, recommends the toolchains they need, and bakes them into a "
                  "derived image. Nothing is edited here.", 12, 400, TX2)
                + code("toolchains:\n  specs: [\"node@22\", \"pnpm\"]"), collapsed=True)

def overview(loading=False, empty=False):
    head_ = head("Toolchains", "What each repo needs, and whether its config already declares it.",
                 sbtn("Inspect again"))
    if empty:
        return (head_
                + banner("info", "No repos selected. Add a projects: entry to config.yaml to inspect repos.", "")
                + base_images_card() + catalog_card())
    if loading:
        return (head_ + summary_row()
                + card("Repos", "Reading the repos config.yaml selects…",
                       hrow(T("Reading 12 repos from github…", 13), status("working"), sp(),
                            sbtn("Cancel"), gap=10))
                + base_images_card() + catalog_card())
    return (head_ + summary_row() + repos_card(overview_rows())
            + base_images_card() + catalog_card() + guide_card())

def dependency(spec, source, reason):
    return hrow(T(spec, 13, 600), chip(source, TX2), sp(), T(reason, 11, 400, TX2), gap=8)

def detail(not_inspected=False):
    back = sbtn("‹ Repos")
    if not_inspected:
        return (hrow(back, sp(), gap=8)
                + head("acme/tool", "github · projects: acme/*")
                + banner("error", "acme/tool could not be read: the forge cannot list this repo's files in full.",
                         sbtn("Try again"))
                + card("Declared", "What config.yaml gives this repo.",
                       hrow(chip("node@22", TX2), chip("pnpm", TX2), gap=6)))
    deps = (dependency("node@22", "package.json", "engines.node ^22.1")
            + dependency("pnpm@9", "package.json", "packageManager pnpm@9.1.0")
            + dependency("go@1.23", "go.mod", "go 1.23.4"))
    return (hrow(back, sp(), gap=8)
            + head("acme/api", "github · projects: acme/api · config.yaml")
            + card("Dependencies", "What the repo's files need, with the file each came from.", deps)
            + card("Recommended", "The toolchains kinhin would declare for this repo.",
                   hrow(chip("node@22"), chip("pnpm@9"), chip("go@1.23"), gap=6)
                   + code("toolchains:\n  specs: [\"node@22\", \"pnpm@9\", \"go@1.23\"]")
                   + sbtn("Copy"))
            + card("Declared", "The toolchains config.yaml gives this repo.",
                   hrow(chip("go@1.23", TX2), gap=6)
                   + status("Missing: node@22 and pnpm@9. Add them to the projects: entry for this repo.", "warn"))
            + card("Image", "The derived image this repo's jobs use.",
                   row("kinhin-api-def456", "0.9 GB", "Last used yesterday")))

page("Toolchains")
clear("Toolchains")
render(window(3, "Toolchains · overview", overview(), h=1250), 0, 0, "tool")
render(window(3, "Toolchains · loading", overview(loading=True), h=720), 1100, 0, "tool-loading")
render(window(3, "Toolchains · empty", overview(empty=True), h=720), 2200, 0, "tool-empty")
render(window(3, "Toolchains · repo detail", detail(), h=980), 3300, 0, "tool-detail")
render(window(3, "Toolchains · repo not inspected", detail(not_inspected=True), h=720), 4400, 0, "tool-detail-error")
render(window(3, "Toolchains · overview · Compact 650", overview(), h=1250, w=650), 5500, 0, "tool-compact")
render(window(3, "Toolchains · repo detail · Compact 650", detail(), h=980, w=650), 6650, 0, "tool-detail-compact")
