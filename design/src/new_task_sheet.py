"""The New task frames on the Sheets page: one column, env/secret rows, and Check at the bottom."""
import sys; sys.path.insert(0, ".")
from lib import *
import lib


def W(s, size=13, w=400, c=None):
    return T(s, size, w, c, fill=True)


def fixed(w, content):
    if not content:
        return f'<Frame w={{{w}}} h={{16}}/>'
    return f'<Frame flex="row" w={{{w}}} items="center">{content}</Frame>'


def nt_eye(slash=False):
    dot = f'<Frame w={{4}} h={{4}} rounded={{2}} bg="{TX2}"/>'
    oval = (f'<Frame flex="row" w={{14}} h={{9}} rounded={{5}} stroke="{TX2}" items="center" '
            f'justify="center">{dot}</Frame>')
    line = (f'<Frame position="absolute" x={{1}} y={{8}} w={{14}} h={{1.5}} bg="{TX2}" '
            f'rotation={{-45}}/>') if slash else ''
    return f'<Frame flex="row" w={{16}} h={{16}} items="center" justify="center">{oval}{line}</Frame>'


def lc(s):
    return T(s, 11, 500, TX2)


def nt_input(value, w=None, ph=False, secure=False, eye=False, err=False):
    wattr = 'w="fill"' if w is None else f'w={{{w}}}'
    text = "••••••••••" if secure else value
    color = TX2 if ph else TX
    inner = T(text, 13, 400, color, fill=True)
    if eye:
        inner += nt_eye()
    return (f'<Frame flex="row" {wattr} px={{8}} py={{4}} items="center" gap={{6}} rounded={{6}} '
            f'bg="{SURF}" stroke="{ERR if err else BOR}">{inner}</Frame>')


def nt_text_field(label, value, ph=False, err=False):
    box = nt_input(value, ph=ph, err=err)
    return vcol(lc(label), box, gap=2, fill=True)


def nt_text_area(label, text):
    lines = "".join(T(line, 13, 400) for line in text.split("\n"))
    box = (f'<Frame flex="col" w="fill" px={{8}} py={{5}} rounded={{6}} bg="{SURF}" stroke="{BOR}" '
           f'gap={{2}}>{lines}</Frame>')
    return vcol(lc(label), box, gap=2, fill=True)


def nt_seg(label, opts, selected):
    segs = "".join(
        f'<Frame flex="row" px={{12}} py={{1}} rounded={{6}} bg="{SURF if o == selected else SIDE}">'
        f'{T(o, 12, 600 if o == selected else 400)}</Frame>'
        for o in opts)
    control = f'<Frame flex="row" p={{2}} rounded={{8}} bg="{SIDE}" gap={{2}}>{segs}</Frame>'
    return vcol(lc(label), control, gap=2, fill=False)


def nt_stepper(label, value):
    box = (f'<Frame flex="row" items="center" gap={{10}} px={{8}} py={{3}} rounded={{6}} bg="{SURF}" '
           f'stroke="{BOR}">{T("–", 13, 600, TX2)}{T(str(value), 13, 600)}{T("+", 13, 600, TX2)}</Frame>')
    return vcol(lc(label), box, gap=2, fill=False)


def nt_icon_button(symbol):
    return (f'<Frame flex="row" w={{28}} h={{26}} items="center" justify="center" rounded={{6}} '
            f'bg="{SURF}" stroke="{BOR}">{T(symbol, 13, 500, TX2)}</Frame>')


def nt_card(title, subtitle, body):
    head = vcol(T(title, 13, 600), T(subtitle, 11, 400, TX2, fill=True) if subtitle else "",
                gap=2, fill=True)
    return (f'<Frame flex="col" w="fill" p={{16}} gap={{12}} rounded={{10}} bg="{SURF}" stroke="{BOR}">'
            f'{head}{body}</Frame>')


def nt_source(button, path, hint):
    return vcol(
        hrow(btn(button), W(path, 12, 400, TX2), gap=12),
        W(hint, 11, 400, TX2),
        gap=4, fill=True)


def nt_analysis(german=False, error=False):
    if error:
        msg = "Cannot build a task from /Users/alex/Projects/acme-web/data.bin: the file is binary"
        return nt_card("From the source", "Read the folder's manifests, or the script's shebang and commands.",
                       status(msg, "error"))
    title = "Aus der Quelle" if german else "From the source"
    sub = ("Liest die Manifeste des Ordners oder Shebang und Befehle des Skripts." if german
           else "Read the folder's manifests, or the script's shebang and commands.")
    warn = ("pnpm ist nicht in kinhin-ci-linux enthalten: die Aufgabe installiert es zuerst." if german
            else "pnpm is not baked into kinhin-ci-linux: the task installs it first.")
    return nt_card(
        title, sub,
        row("Language" if not german else "Sprache", "JavaScript")
        + row("node", "node@20 · .nvmrc")
        + row("pnpm", "pnpm@9 · packageManager")
        + status(warn, "warn"))


DOCKER_HINT = ("A fresh, locked-down Docker container per run, deleted afterwards. It is weaker than a VM: it shares one "
               "Linux kernel with your other containers. Docker must be running, and the image needs bash and the tools "
               "the check lists. Leave the image empty to use the one your Docker runners use.")
DOCKER_HINT_DE = ("Ein neuer, abgeschotteter Docker-Container pro Lauf, der danach gelöscht wird. Er schützt weniger als eine "
                  "VM: Er teilt sich einen Linux-Kernel mit deinen anderen Containern. Docker muss laufen, und das Image "
                  "braucht bash und die Tools, die die Prüfung auflistet. Ohne Angabe gilt das Image deiner Docker-Runner.")
DOCKER_ENV_HINT = "A Docker task gets its secrets as files only. For Env, choose VM or Sandboxed."
DOCKER_ENV_HINT_DE = "Eine Docker-Aufgabe erhält Geheimnisse nur als Dateien. Wähle für Env VM oder Sandbox."


def nt_task_card(german=False, error=False, empty=False, docker=False, name=None, command=None, cron=None):
    title = "Aufgabe" if german else "Task"
    name_label = "Name"
    command_label = "Befehl oder Skript" if german else "Command or script"
    repeat_label = "Wiederholen" if german else "Repeat"
    repeat_opts = ["Cron", "Jede", "Von Hand"] if german else ["Cron", "Every", "By hand"]
    cron_label = "Cron-Ausdruck" if german else "Cron expression"
    zone_label = "Zeitzone" if german else "Time zone"
    overlap_label = "Wenn der vorige Lauf noch läuft" if german else "If the previous run is still going"
    overlap_opts = ["Überspringen", "Warteschlange", "Überlappen"] if german else ["Skip", "Queue", "Allow overlap"]
    missed_label = "Wenn der Mac währenddessen schlief" if german else "If the Mac was asleep at the time"
    missed_opts = ["Überspringen", "Einmal beim Aufwachen"] if german else ["Skip", "Run once on wake"]
    isolation_label = "Isolation"
    isolation_opts = ["VM", "Docker", "Sandbox", "Keine"] if german else ["VM", "Docker", "Sandboxed", "None"]
    runtime_label = "Laufzeit" if german else "Runtime"
    image_label = "Abbild (optional)" if german else "Image (optional)"
    timeout_label = "Zeitlimit (Min.)" if german else "Timeout (min)"
    retries_label = "Wiederholungen" if german else "Retries"

    if name is None:
        name = "" if empty else ("nächtliche-datenbanksicherung-produktion" if german else "nightly-backup")
    if command is None:
        command = "" if empty else ("npm ci && npm test" if german else "./scripts/backup.sh --target s3")
    if cron is None:
        cron = "" if empty else ("0 2 * *" if error else "0 2 * * *")
    name_block = nt_text_field(name_label, name, ph=not name, err=error and not name)
    if error and not name:
        name_block += status("Gib der Aufgabe einen Namen." if german else "Give the task a name.", "error")
    command_block = nt_text_area(command_label, command if command else " ")
    fields = (
        name_block
        + command_block
        + nt_seg(repeat_label, repeat_opts, repeat_opts[0])
        + hrow(
            vcol(lc(cron_label), nt_input(cron, w=258, ph=not cron, err=error), gap=2, fill=True),
            vcol(lc(zone_label), nt_input("Europe/Berlin  ⌄", w=258), gap=2, fill=True),
            gap=12)
    )
    if error:
        fields += status(
            "Ein Cron-Ausdruck hat 5 Felder: Minute, Stunde, Tag, Monat, Wochentag. Gefunden: 4." if german
            else "A cron expression has 5 fields: minute, hour, day, month, weekday. Found 4.", "error")
    else:
        slots = ("Nächste: 16. Dez. 2026 um 02:00, 17. Dez. 2026 um 02:00 und 18. Dez. 2026 um 02:00" if german
                 else "Next: Dec 16, 2026 at 2:00 AM, Dec 17, 2026 at 2:00 AM, and Dec 18, 2026 at 2:00 AM")
        fields += W(slots, 11, 400, TX2)
    isolation = nt_seg(isolation_label, isolation_opts, "None" if error else ("Docker" if docker else "VM"))
    if error:
        isolation += banner(
            "warn",
            "Keine Ausführung läuft als dein Benutzer mit vollem Zugriff. Wähle VM oder Sandbox, außer die Aufgabe braucht deinen Schlüsselbund oder deine Dateien."
            if german else
            "None runs as your user with full access. Choose VM or Sandboxed unless this task needs your own Keychain or files.")
        isolation += chk(False, "Ich verstehe, dass diese Aufgabe nicht isoliert ist" if german
                         else "I understand this task is not isolated")
    elif docker:
        isolation += nt_text_field(image_label, "Image", ph=True)
        isolation += W(DOCKER_HINT_DE if german else DOCKER_HINT, 11, 400, TX2)
    else:
        isolation += hrow(
            nt_seg(runtime_label, ["Tart VM", "Container"], "Container"),
            vcol(lc(image_label), nt_input("kinhin-ci-linux", ph=True), gap=2, fill=True),
            gap=12, items="start")
        isolation += W(
            "Ein frischer Tart-VM- oder Apple-Container-Lauf pro Ausführung, danach gelöscht. Das Abbild muss mit `kinhin image prepare` gebaut sein und die Werkzeuge der Prüfung schon enthalten."
            if german else
            "A fresh Tart VM or Apple container per run, deleted afterwards. The image must be one `kinhin image prepare` built, and it must already have the tools the check lists.",
            11, 400, TX2)
    fields += isolation
    fields += hrow(nt_stepper(timeout_label, 30), nt_stepper(retries_label, 0), gap=20, items="start")
    return nt_card(title, "", vcol(fields, gap=12, fill=True))


def nt_env_card(revealed=False, german=False, empty=False, rows=None):
    title = "Umgebung" if german else "Environment"
    hint = ("Klartextvariablen. Werte stehen als Text in config.yaml." if german
            else "Plain variables. Values are stored as text in config.yaml.")
    name_label = "Name"
    value_label = "Wert" if german else "Value"
    add_label = "Variable hinzufügen" if german else "Add variable"
    if rows is None:
        rows = [("", "")] if empty else [("REGION", "eu-west-1"), ("LOG_LEVEL", "info")]
    body = W(hint, 11, 400, TX2)
    if rows:
        body += hrow(
            fixed(170, lc(name_label)),
            T(value_label, 11, 500, TX2, fill=True),
            fixed(28, ""),
            gap=8)
        for name, value in rows:
            body += hrow(
                nt_input(name, w=170, ph=not name),
                nt_input(value, ph=not value, secure=not revealed, eye=True),
                nt_icon_button("−"),
                gap=8)
    body += hrow(sbtn("+ " + add_label), fill=False)
    return nt_card(title, "", vcol(body, gap=8, fill=True))


def nt_checkbox(on, disabled=False):
    check = CHECK if on else ""
    return (f'<Frame flex="row" w={{16}} h={{16}} items="center" justify="center" rounded={{4}} '
            f'bg="{ACCT if on else SURF}" stroke="{ACCT if on else BOR}" '
            f'opacity={{{0.4 if disabled else 1}}}>{check}</Frame>')


def nt_secrets_card(revealed=False, german=False, empty=False, env_disabled=False, docker=False, rows=None):
    env_disabled = env_disabled or docker
    title = "Geheimnisse" if german else "Secrets"
    hint = ("Werte liegen im Schlüsselbund. Mit Env wird der Wert zusätzlich als $NAME exportiert, für Programme, die die Umgebung lesen."
            if german else
            "Values go to the Keychain. Tick Env to also export the value as $NAME for programs that read the environment.")
    env_hint = ("Env braucht Isolation VM oder Sandbox (isolation strict). Unter Keine kann ein anderer Auftrag deines Benutzers die Umgebung lesen."
                if german else
                "Env needs Isolation VM or Sandboxed (isolation strict). Under None, another job of your user can read the environment.")
    if docker:
        env_hint = DOCKER_ENV_HINT_DE if german else DOCKER_ENV_HINT
    name_label = "Name"
    item_label = "Schlüsselbund-Eintrag" if german else "Keychain item"
    value_label = "Wert" if german else "Value"
    env_label = "Env"
    add_label = "Geheimnis hinzufügen" if german else "Add secret"
    stored_label = "gespeichert" if german else "stored"
    missing_label = "fehlt" if german else "missing"
    if rows is None:
        if empty:
            rows = [("", "", "", "", False)]
        else:
            rows = [
                ("API_TOKEN", "report-token", "••••••••••", "", True),
                ("DB_PASSWORD", "db-password", "", missing_label, False),
            ]
    body = W(hint, 11, 400, TX2)
    if env_disabled:
        body += W(env_hint, 11, 400, TX2)
    if rows:
        body += hrow(
            fixed(120, lc(name_label)),
            fixed(124, lc(item_label)),
            T(value_label, 11, 500, TX2, fill=True),
            fixed(30, lc(env_label)),
            fixed(64, ""),
            fixed(28, ""),
            gap=8)
        for name, item, value, state, env_on in rows:
            state_color = OKT if state in (stored_label,) else (ERRT if state in (missing_label,) else TX2)
            state_text = T(state, 11, 400, state_color) if state else ""
            if revealed and name == "API_TOKEN":
                value = "ghp_live_…"
                visible = True
            else:
                visible = False
            value_field = (f'<Frame flex="row" w="fill" px={{8}} py={{4}} items="center" gap={{6}} '
                           f'rounded={{6}} bg="{SURF}" stroke="{BOR}">'
                           f'{T(value, 13, 400, TX2 if not value else TX, fill=True)}{nt_eye(slash=visible)}</Frame>')
            body += hrow(
                nt_input(name, w=120, ph=not name),
                nt_input(item, w=124, ph=not item),
                value_field,
                fixed(30, nt_checkbox(env_on and not env_disabled, env_disabled)),
                fixed(64, state_text),
                nt_icon_button("−"),
                gap=8)
    body += hrow(sbtn("+ " + add_label), fill=False)
    return nt_card(title, "", vcol(body, gap=8, fill=True))


def nt_check_card(state, german=False):
    title = "Prüfen" if german else "Check"
    sub = ("Führt die Aufgabe einmal auf ihrem Runner aus und prüft jedes Werkzeug, das sie braucht." if german
           else "Runs the task once on its runner, with a probe for each tool it needs.")
    button = "Prüfen" if german else "Check"
    body = ""
    if state == "checked":
        body += row("node", "found · v20.11.1")
        body += row("pnpm", "missing")
        body += status("sh: pnpm: command not found", "error")
        body += status("missing pnpm · the run failed (exit 127)" if not german
                       else "fehlt pnpm · der Lauf ist fehlgeschlagen (Exit 127)", "error")
    elif state == "error":
        body += status("Not checked yet. A check is a real run, so it can have side effects."
                       if not german else
                       "Noch nicht geprüft. Eine Prüfung ist ein echter Lauf und kann Nebenwirkungen haben.")
    else:
        body += status("Not checked yet. A check is a real run, so it can have side effects."
                       if not german else
                       "Noch nicht geprüft. Eine Prüfung ist ein echter Lauf und kann Nebenwirkungen haben.")
    body += hrow(sp(), btn(button), gap=8)
    return nt_card(title, sub, vcol(body, gap=10, fill=True))


def nt_sheet(name, title, source, body, footer_title="Add Task", cancel="Cancel"):
    return sheet(name, title, vcol(source, body, gap=16, fill=True), w=600,
                 footer=hrow(sp(), btn(cancel), btn(footer_title, "p")))



def draw():
    page("Sheets")
    lib._remove("Sheets", 'c=>["New task","New task · unchecked","New task · long (German)",'
                      '"New task · error","New task · revealed","New task · Docker","New task · Docker · German"].includes(c.name)')

    en_source = nt_source(
        "Choose a File or Folder…", "~/Projects/acme-web",
        "kinhin reads the folder's manifests, or the script's shebang and commands, and fills the task in. A runner VM sees no folder of this Mac, so a script is copied into the task.")
    en_source_checked = en_source
    render(nt_sheet(
        "New task", "New task", en_source_checked,
        vcol(nt_analysis(), nt_task_card(), nt_env_card(), nt_secrets_card(),
             nt_check_card("checked"), gap=16, fill=True)), 0, 9600, "new task")

    render(nt_sheet(
        "New task · unchecked", "New task", en_source,
        vcol(nt_task_card(empty=True), nt_env_card(empty=True), nt_secrets_card(empty=True),
             nt_check_card("unchecked"), gap=16, fill=True)), 660, 9600, "new task unchecked")

    de_source = nt_source(
        "Datei oder Ordner wählen…", "~/Projekte/datenbank-sicherung",
        "kinhin liest die Manifeste des Ordners oder Shebang und Befehle des Skripts und füllt die Aufgabe aus. Eine Runner-VM sieht keinen Ordner dieses Macs, deshalb wird ein Skript in die Aufgabe kopiert.")
    render(nt_sheet(
        "New task · long (German)", "Neue Aufgabe", de_source,
        vcol(nt_analysis(german=True), nt_task_card(german=True), nt_env_card(german=True),
             nt_secrets_card(german=True), nt_check_card("checked", german=True),
             gap=16, fill=True), footer_title="Aufgabe hinzufügen", cancel="Abbrechen"),
        1320, 9600, "new task de")

    error_source = nt_source(
        "Choose a File or Folder…", "~/Projects/acme-web/data.bin",
        "kinhin reads the folder's manifests, or the script's shebang and commands, and fills the task in. A runner VM sees no folder of this Mac, so a script is copied into the task.")
    render(nt_sheet(
        "New task · error", "New task", error_source,
        vcol(nt_analysis(error=True), nt_task_card(error=True, empty=True), nt_env_card(empty=True),
             nt_secrets_card(empty=True, env_disabled=True), nt_check_card("error"), gap=16, fill=True)),
        1980, 9600, "new task err")

    render(nt_sheet(
        "New task · revealed", "New task", en_source,
        vcol(nt_analysis(), nt_task_card(), nt_env_card(revealed=True),
             nt_secrets_card(revealed=True), nt_check_card("checked"), gap=16, fill=True)),
        2640, 9600, "new task revealed")

    render(nt_sheet(
        "New task · Docker", "New task", en_source,
        vcol(nt_task_card(docker=True), nt_env_card(), nt_secrets_card(docker=True),
             nt_check_card("unchecked"), gap=16, fill=True)), 3300, 9600, "new task docker")

    render(nt_sheet(
        "New task · Docker · German", "Neue Aufgabe", de_source,
        vcol(nt_task_card(german=True, docker=True), nt_env_card(german=True),
             nt_secrets_card(german=True, docker=True), nt_check_card("unchecked", german=True),
             gap=16, fill=True), footer_title="Aufgabe hinzufügen", cancel="Abbrechen"),
        3960, 9600, "new task docker de")


if __name__ == "__main__":  # KFILE=../kinhin-app.fig python3 new_task_sheet.py: only these frames
    draw()
