import sys;sys.path.insert(0,".")
from lib import *
def W(s,size=13,w=400,c=None): return T(s,size,w,c,fill=True)
page("Sheets");clear("Sheets")
def pair(a,b): return hrow(a,b,gap=16,items="start",fill=False)
x=0;y=0
def put(j,xx,yy,l): render(j,xx,yy,l)
put(sheet("Add Route","Add Route",W("Send a repository, or one workflow, to a runtime. Use owner/repo or owner/repo@Workflow Name.",12,400,TX2)+field("Repository or workflow pattern","acme/api@Release Build",w=420)+combo("Runtime","Host — this Mac, no isolation",w=420)+chk(True,"Host only: run this repo's code directly on my Mac, unisolated")+status("Enter a repository (owner/repo) first. · A route for ‘acme/api’ already exists.","error"),footer=hrow(sp(),btn("Cancel"),btn("Add","p"))),0,0,"route")
put(sheet("Container Pool","Container pool",hrow(field("Name","big",w=180),field("Labels","gpu, big",w=240),gap=12)+hrow(field("CPUs","4",w=80),field("Memory (GB)","16",w=100),field("Max runners","no limit",ph=True,w=100),field("Idle runners","1",w=100),gap=12)+vcol(W("Docker",11,500,TX2),seg(["Default (on)","On","Off"],"Default (on)"),gap=4)+chk(False,"Takes the jobs no pool's labels claim")+status("One pool is the default: it takes the container jobs no pool's labels claim that it can run — the job's architecture (x64 or arm64) and any tool labels it asks for match — and the instances whose pool is unknown. Marking this pool clears another pool's mark. If the marked pool is off or cannot run a job, the enabled pool with the fewest labels that can run it takes the job; with no mark, that pool is the default.")+field("Image","kinhin-big:latest",w=420)+field("Base image","inherits kinhin-linux",ph=True,w=420)+field("Run flags (one per line)","--cpus 4\n--memory 16g",w=420)+status("Blank inherits the container: default. Lowercase, digits, inner hyphens; max 32.")+status("CPUs must be a whole number, 1 or more.","error"),w=480,footer=hrow(sp(),btn("Cancel"),btn("Save","p"))),600,0,"pool")
put(sheet("Edit YAML","Edit config.yaml",code("max_runners: 6\nmin_runners: 1\nruntimes:\n  default: container\n  budget: {tart: 0.5, container: 0.3, docker: 0.2}")+status("Saved only if the whole file still passes the engine's config validation.")+status("config.yaml: max_runners must be ≥ min_runners.","error"),w=560,footer=hrow(sp(),btn("Cancel"),btn("Save","p"))),0,820,"yaml")
put(sheet("Alert webhook","Add webhook",field("Name","slack-ops",w=420)+field("URL","https://hooks.slack.com/…",secure=False,w=420)+combo("Format","Slack",w=200)+field("Token (optional bearer, stored in Keychain)","",secure=True,w=420)+combo("Minimum severity","Default",w=200)+chk(False,"All event types")+hrow(chk(True,"Launch failures"),chk(True,"Healing fixes"),chk(False,"Capacity"),gap=16)+status("Pick at least one event type, or choose all of them.","error"),w=480,footer=hrow(sp(),btn("Cancel"),btn("Save","p"))),600,820,"webhook")
# install flow
put(sheet("Install tool","Install tart?",W("kinhin installs tart with Homebrew.",12,400,TX2)+vcol(hrow(chk(True,"Homebrew"),W("brew install cirruslabs/cli/tart",11,400,TX2),gap=12),hrow(chk(False,"Download"),W("From github.com/cirruslabs/tart",11,400,TX2),gap=12),gap=6),w=480,footer=hrow(sbtn("Copy Command"),sp(),btn("Cancel"),btn("Install","p"))),0,1500,"install")
put(sheet("Missing Homebrew","Homebrew isn't installed",W("kinhin installs tart with Homebrew. Install Homebrew first, or download tart yourself.",12,400,TX2),w=420,footer=hrow(sp(),btn("Download tart"),btn("Get Homebrew"),btn("Cancel"))),600,1500,"brew")
def opt(n,sm,pre,inst,mat): return f'<Frame flex="col" w={{200}} p={{12}} gap={{6}} rounded={{8}} bg="{BG}" stroke="{BOR}">{hrow(W(n,13,700),maturity(mat) if mat else "")}{W(sm,11,400,TX2)}{W(pre,11,400,TX2)}{chip("installed ✓",OK) if inst else ""}{btn("Start install","p")}</Frame>'
put(sheet("Linux runtime chooser","Choose a Linux runtime",hrow(opt("Apple container","Fast native Linux VMs","Needs macOS 15+ and the container tool",False,"Untested"),opt("Docker","Widest compatibility","Needs Docker Desktop",True,"Untested"),opt("Tart (Linux VM)","Reuses tart","Needs tart",False,""),gap=10,items="start"),w=700,footer=hrow(sp(),btn("Cancel"))),0,2200,"linux")
# confirmations
put(alert("Delete instance","Delete vm-b1?","This cancels any job it is running. The VM is removed.",[btn("Delete","x"),btn("Cancel")]),0,2900,"delvm")
put(alert("Remove pool","Remove container pool “small”?","Its image stays on disk.",[btn("Remove","x"),btn("Cancel")]),360,2900,"rmpool")
put(alert("Rebuild image","Rebuild the Linux image?","This can take 10–30 minutes and a big download. Only runner agents are baked in.",[btn("Rebuild Image","p"),btn("Cancel")]),720,2900,"rebuild")
put(alert("Reset 1","Reset kinhin",  "What should be erased?",[btn("Credentials only"),btn("The daemon"),btn("Everything","x"),btn("Cancel")]),0,3250,"r1")
put(alert("Reset 2","Reset kinhin — everything?","Deletes config.yaml, tokens, the daemon, logs and kinhin VMs. This can't be undone.",[btn("Continue","x"),btn("Cancel")]),360,3250,"r2")
put(alert("Reset 3","Type reset to confirm","",[field("","reset",w=280),btn("Erase","x"),btn("Cancel")]),720,3250,"r3")
# job views
put(sheet("Pipeline · jobs","GitHub · build — acme/web",hrow(chip("vm-a1",TX2),W("Running on this VM",11,400,TX2))+row("build","running · 2:14 · this VM",hrow(W("›",13,600,TX2),fill=False))+row("test","pending")+row("lint","passed · 0:41"),w=560,footer=hrow(sbtn("‹ All jobs"),sp(),sbtn("Open in browser"),btn("Close"))),0,3700,"pipe1")
put(sheet("Pipeline · output","build — steps",row("Set up job","✓ 0:03")+row("Checkout","✓ 0:08")+row("pnpm build","running","live")+f'<Frame flex="col" w="fill" p={{10}} rounded={{6}} bg="{BG}" gap={{2}}>{"".join(W(l,11,400,TX2) for l in ("● live","> pnpm build","vite v5 building for production…","✓ 142 modules transformed."))}</Frame>'+status("Showing only the most recent output. · GitHub reports jobs, not individual steps."),w=560,footer=hrow(sbtn("‹ Steps"),sp(),sbtn("Open in browser"),btn("Close"))),600,3700,"pipe2")
put(sheet("Test workflow","Test a workflow",hrow(btn("Choose Workflow File…"),W(".github/workflows/ci.yml",12,400,TX2))+combo("Job","All jobs",w=200)+row("build","✓ 0:41")+row("test","running"),w=620,footer=hrow(sbtn("Run Workflow"),sp(),btn("Cancel"),btn("Done","p"))),0,4350,"wf")
put(sheet("Make a video","Make a video",hrow(btn("Choose Repository…"),W("~/Projects/kinhin",12,400,TX2))+combo("Video","launch",w=240)+hrow(field("","New video name (default: launch)",ph=True,w=300),sbtn("New Video"))+hrow(chk(True,"Fast preview"),btn("Build","p"),status("Done.","ok"),sbtn("Show in Finder"),gap=12)+field("Search free music (CC0 and public domain)","",w=420)+status("Builds run in a container; the first build downloads the video image."),w=640,footer=hrow(sp(),btn("OK","p"))),700,4350,"video")
# New task: the source and its Check card sit in a left column beside the fields, so the whole sheet, Check card
# included, fits a normal screen. The controls use the compact heights of the app's fields (22 pt) and segments (24 pt).
def mfield(label, text):
    box = f'<Frame flex="col" w="fill" px={{8}} py={{2}} rounded={{6}} bg="{SURF}" stroke="{BOR}" gap={{2}}>' + "".join(T(l,13,400) for l in text.split("\\n")) + '</Frame>'
    return vcol(T(label,11,500,TX2), box, gap=2, fill=False)
def nseg(opts, sel):
    return '<Frame flex="row" p={2} rounded={8} bg="%s" gap={2}>%s</Frame>' % (SIDE, "".join(f'<Frame flex="row" px={{12}} py={{1}} rounded={{6}} bg="{SURF if o==sel else SIDE}">{T(o,12,600 if o==sel else 400)}</Frame>' for o in opts))
def nfield(label, val, w=328, err=False):
    box = f'<Frame flex="row" w={{{w}}} px={{8}} py={{2}} rounded={{6}} bg="{SURF}" stroke="{ERR if err else BOR}">{T(val,13,400)}</Frame>'
    return vcol(T(label,11,500,TX2), box, gap=2, fill=False) if label else box
def nstepper(label, val):
    box = f'<Frame flex="row" items="center" gap={{10}} px={{8}} py={{3}} rounded={{6}} bg="{SURF}" stroke="{BOR}">{T("–",13,600,TX2)}{T(str(val),13,600)}{T("+",13,600,TX2)}</Frame>'
    return vcol(T(label,11,500,TX2), box, gap=2, fill=False)
def nt_card(title, sub, body, right=""):
    left = f'<Frame flex="col" w="fill" gap={{2}}>{T(title,13,600)}{T(sub,11,400,TX2,fill=True)}</Frame>' if sub else T(title,13,600)
    head = f'<Frame flex="row" w="fill" gap={{8}} items="start">{left}{right}</Frame>'
    return f'<Frame flex="col" w="fill" p={{16}} gap={{12}} rounded={{10}} bg="{SURF}" stroke="{BOR}">{head}{body}</Frame>'
def nt_source(button, path):
    return vcol(hrow(btn(button), W(path,12,400,TX2)),
      W("kinhin reads the folder's manifests, or the script's shebang and commands, and fills the task in. A runner VM sees no folder of this Mac, so a script is copied into the task.",11,400,TX2),
      gap=4, fill=True)
def nt_fields(name="acme-web", command="npm ci && npm test", cron="0 2 * * *"):
    return vcol(mfield("Name",name)+mfield("Command or script",command)
      +vcol(W("Repeat",11,500,TX2),nseg(["Cron","Every","By hand"],"Cron"),gap=4)
      +hrow(nfield("Cron expression",cron,w=158),nfield("Time zone","Europe/Berlin  ⌄",w=158),gap=12)
      +W("Next: Dec 14, 2026 at 2:00 AM, Dec 15, 2026 at 2:00 AM, and Dec 16, 2026 at 2:00 AM",11,400,TX2)
      +vcol(W("If the previous run is still going",11,500,TX2),nseg(["Skip","Queue","Allow overlap"],"Skip"),gap=4)
      +vcol(W("If the Mac was asleep at the time",11,500,TX2),nseg(["Skip","Run once on wake"],"Skip"),gap=4)
      +vcol(W("Isolation",11,500,TX2),nseg(["VM","Sandboxed","None"],"VM"),gap=4)
      +vcol(W("Runtime",11,500,TX2),nseg(["Tart VM","Container"],"Container"),gap=4)
      +nfield("Image (optional)","kinhin-ci-linux",w=328)
      +W("A fresh Tart VM or Apple container per run, deleted afterwards. The image must be one `kinhin image prepare` built, and it must already have the tools the check lists.",11,400,TX2)
      +hrow(nstepper("Timeout (min)",30),nstepper("Retries",0),gap=20,fill=False),gap=12,fill=True)
def nt_sheet(name, title, source, left, right, footer_title="Add Task", cancel="Cancel"):
    return sheet(name, title, vcol(source, hrow(left, right, gap=20, items="start"), gap=14, fill=True), w=720,
      footer=hrow(sp(),btn(cancel),btn(footer_title,"p")))
newtask=nt_sheet("New task","New task", nt_source("Choose a File or Folder…","~/Projects/acme-web"),
  vcol(nt_card("From the source","Read the folder's manifests, or the script's shebang and commands.",
      row("Language","JavaScript")+row("node","node@20 · .nvmrc","node --version")+row("pnpm","pnpm@9 · packageManager","pnpm --version")
      +status("pnpm is not baked into kinhin-ci-linux: the task installs it first.","warn"))
    +nt_card("Check","Runs the task once on its runner, with a probe for each tool it needs.",
      row("node","found · v20.11.1")+row("pnpm","missing")+status("sh: pnpm: command not found","error")
      +status("missing pnpm · the run failed (exit 127)","error"),right=sbtn("Check")),
    gap=12, fill=True), nt_fields())
render(newtask,0,5500,"new task")
newtask_unchecked=nt_sheet("New task · unchecked","New task", nt_source("Choose a File or Folder…","~/Projects/acme-web"),
  vcol(nt_card("Check","Runs the task once on its runner, with a probe for each tool it needs.",
      status("Not checked yet. A check is a real run, so it can have side effects."),right=sbtn("Check")),gap=12,fill=True),
  nt_fields(name="",command="",cron=""))
render(newtask_unchecked,760,5500,"new task unchecked")
nt_de_fields = vcol(
  mfield("Name","nächtliche-datenbanksicherung-produktion")+mfield("Befehl oder Skript","npm ci && npm test")
  +vcol(W("Wiederholen",11,500,TX2),nseg(["Cron","Jede","Von Hand"],"Cron"),gap=4)
  +hrow(nfield("Cron-Ausdruck","0 2 * * *",w=158),nfield("Zeitzone","Europe/Berlin  ⌄",w=158),gap=12)
  +W("Nächste: 14. Dez. 2026 um 02:00, 15. Dez. 2026 um 02:00 und 16. Dez. 2026 um 02:00",11,400,TX2)
  +vcol(W("Wenn der vorige Lauf noch läuft",11,500,TX2),nseg(["Überspringen","Warteschlange","Überlappen"],"Überspringen"),gap=4)
  +vcol(W("Wenn der Mac währenddessen schlief",11,500,TX2),nseg(["Überspringen","Einmal beim Aufwachen"],"Überspringen"),gap=4)
  +vcol(W("Isolation",11,500,TX2),nseg(["VM","Sandbox","Keine"],"VM"),gap=4)
  +vcol(W("Laufzeit",11,500,TX2),nseg(["Tart VM","Container"],"Container"),gap=4)
  +nfield("Abbild (optional)","kinhin-ci-linux",w=328)
  +W("Ein frischer Tart-VM- oder Apple-Container-Lauf pro Ausführung, danach gelöscht. Das Abbild muss mit `kinhin image prepare` gebaut sein und die Werkzeuge der Prüfung schon enthalten.",11,400,TX2)
  +hrow(nstepper("Zeitlimit (Min.)",30),nstepper("Wiederholungen",0),gap=20,fill=False),gap=12,fill=True)
nt_de_source = vcol(hrow(btn("Datei oder Ordner wählen…"), W("~/Projekte/datenbank-sicherung",12,400,TX2)),
  W("kinhin liest die Manifeste des Ordners oder Shebang und Befehle des Skripts und füllt die Aufgabe aus. Eine Runner-VM sieht keinen Ordner dieses Macs, deshalb wird ein Skript in die Aufgabe kopiert.",11,400,TX2),
  gap=4, fill=True)
newtask_de=nt_sheet("New task · long (German)","Neue Aufgabe", nt_de_source,
  vcol(nt_card("Aus der Quelle","Liest die Manifeste des Ordners oder Shebang und Befehle des Skripts.",
      row("Sprache","JavaScript")+row("node","node@20 · .nvmrc","node --version")
      +status("pnpm ist nicht in kinhin-ci-linux enthalten: die Aufgabe installiert es zuerst.","warn"))
    +nt_card("Prüfen","Führt die Aufgabe einmal auf ihrem Runner aus und prüft jedes Werkzeug, das sie braucht.",
      row("node","gefunden · v20.11.1")+row("pnpm","fehlt")+status("fehlt pnpm · der Lauf ist fehlgeschlagen (Exit 127)","error"),right=sbtn("Prüfen")),
    gap=12, fill=True), nt_de_fields, footer_title="Aufgabe hinzufügen", cancel="Abbrechen")
render(newtask_de,1520,5500,"new task de")
newtask_err=nt_sheet("New task · error","New task",
  vcol(hrow(btn("Choose a File or Folder…"), W("~/Projects/acme-web/data.bin",12,400,TX2)),
    status("Cannot build a task from /Users/alex/Projects/acme-web/data.bin: the file is binary","error"),gap=4,fill=True),
  vcol(nt_card("From the source","Read the folder's manifests, or the script's shebang and commands.",
      status("Cannot build a task from /Users/alex/Projects/acme-web/data.bin: the file is binary","error"))
    +nt_card("Check","Runs the task once on its runner, with a probe for each tool it needs.",
      status("Not checked yet. A check is a real run, so it can have side effects."),right=sbtn("Check")),gap=12,fill=True),
  vcol(mfield("Name","")+status("Give the task a name.","error")+mfield("Command or script","")
    +vcol(W("Repeat",11,500,TX2),nseg(["Cron","Every","By hand"],"Cron"),gap=4)
    +hrow(nfield("Cron expression","0 2 * *",w=158,err=True),nfield("Time zone","Europe/Berlin  ⌄",w=158),gap=12)
    +status("A cron expression has 5 fields: minute, hour, day, month, weekday. Found 4.","error")
    +vcol(W("Isolation",11,500,TX2),nseg(["VM","Sandboxed","None"],"None"),gap=4)
    +banner("warn","None runs as your user with full access. Choose VM or Sandboxed unless this task needs your own Keychain or files.")
    +chk(False,"I understand this task is not isolated"),gap=12,fill=True))
render(newtask_err,2280,5500,"new task err")
put(sheet("Sponsor","★ Support kinhin",W("kinhin is free and built by one developer.",12,400,TX2)+row("GitHub Sponsors","↗")+row("PayPal","↗")+row("Buy Me a Coffee","↗")+W("Want your logo here? Become a sponsor ↗",12,500,ACC),w=380),0,5000,"sponsor")
