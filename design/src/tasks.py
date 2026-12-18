import sys;sys.path.insert(0,".")
from lib import *
# Tasks page: list, empty, daemon-stopped, long-label (German) and task-detail states.
W1=[112,100,110,34,84]
def trow(name,when,kind,nxt,last,lk,on=True,warn=False):
    left=vcol(T(name,13,600),T(when,11,400,TX2),gap=2,fill=True)
    return (f'<Frame flex="row" w="fill" px={{10}} py={{8}} gap={{12}} items="center" rounded={{6}} bg="{BG}" opacity={{{1 if on else 0.6}}}>'
            f'{left}{cell(112,iso(kind))}{cell(100,T(nxt,12,400,TX2))}{cell(110,chip(last,FILL[lk]))}{cell(34,toggle(on))}{cell(84,sbtn("Run now"))}</Frame>')
def stat(t,v,s): return f'<Frame flex="col" w="fill" p={{16}} gap={{4}} rounded={{10}} bg="{SURF}" stroke="{BOR}">{T(t,11,600,TX2)}{T(v,22,700)}{T(s,11,400,TX2)}</Frame>'
stats=hrow(stat("NEXT RUN","in 12 min","nightly-backup"),stat("LAST 24 HOURS","38 succeeded","1 failed · 0 missed"),stat("RUNNING NOW","2 tasks","1 sandboxed · 1 in a VM · 0 unisolated"),gap=12)
lst=card("All tasks","CI jobs stay on Fleet. These are runs kinhin starts itself.",
  th(["TASK","ISOLATION","NEXT RUN","LAST RUN","ON",""],W1)
 +trow("nightly-backup","Every day at 02:00 · Europe/Berlin","sandbox-user","in 12 min","succeeded","ok")
 +trow("weekly-release-notes","Mondays at 09:00 · America/New_York","vm","in 2 days","succeeded","ok")
 +trow("sync-assets","Every 6 hours","sandbox","in 3 h","failed","error")
 +trow("db-vacuum","Disabled","sandbox-user","—","never run","info",on=False)
 +trow("legacy-script","Every day at 04:30 · consent required","none","in 6 h","succeeded","ok")
 +status("legacy-script is unisolated: it runs as your user with no sandbox. Switch it to Sandboxed in its settings.","warn")
 +status("docker-lint can't run: on a Mac, isolation strict doesn't allow Docker. Set runtime to tart, container or sandboxed, or isolation to shared, in config.yaml.","warn"),
 sbtn("Refresh"))
missed=banner("info","1 run was missed while your Mac slept. weekly-release-notes ran once when it woke (missed: run once).",sbtn("See run"))
tasks=head("Tasks","Cron jobs and one-off tasks, each run isolated.",hrow(btn("Gallery…"),btn("Run a Command…"),btn("New Task…","p"),fill=False))+missed+stats+lst
page("Tasks");clear("Tasks")
render(window("Tasks","Tasks · list",tasks,h=760),0,0,"tasks list")
# empty
empty=head("Tasks","Cron jobs and one-off tasks, each run isolated.",hrow(btn("Gallery…"),btn("New Task…","p"),fill=False))+card("","",
  vcol(T("No tasks yet",15,700),T("Schedule a script or command. Each run gets a fresh VM or a sandbox with its own folder, deleted afterwards, except the artifacts you keep.",13,400,TX2,fill=True),
  hrow(btn("New Task…","p"),btn("Run a Command…"),fill=False,gap=8),gap=10))
render(window("Tasks","Tasks · empty",empty,h=340),1100,0,"tasks empty")
# daemon stopped / config error
err=head("Tasks","")+banner("error","The kinhin daemon isn't running, so no scheduled task will start. Missed runs follow each task's missed setting when it returns.",sbtn("Start daemon"))+card("","",T("Tasks are read-only until the daemon is back.",13,400,TX2))
render(window("Tasks","Tasks · daemon stopped",err,h=400),1100,500,"tasks err")
# long labels (German) to check truncation and wrapping
de=head("Aufgaben","Cron-Jobs und einmalige Aufgaben, jeweils isoliert ausgeführt.",btn("Neue Aufgabe…","p"))+card("Alle Aufgaben","",
  th(["AUFGABE","ISOLATION","NÄCHSTER","ZULETZT","AN",""],W1)
 +trow("nächtliche-datenbanksicherung-produktion","Jeden Tag um 02:00 Uhr · Europe/Berlin","sandbox-user","in 12 Min.","erfolgreich","ok")
 +trow("wöchentliche-versionshinweise-erstellen","Montags um 09:00 Uhr · America/New_York","vm","in 2 Tagen","fehlgeschlagen","error"))
render(window("Tasks","Tasks · long labels (German)",de,h=420),1100,1000,"tasks de")
# detail
W2=[150,80,60,100]
hist=card("Run history","Last 30 days · logs kept 14 days",
  th(["STARTED","TRIGGER","DURATION","EXIT","RESULT"],W2)
 +hrow(T("Today 02:00",13,500,fill=True),cell(150,trig("schedule")),cell(80,T("3 min 12 s",12,400,TX2)),cell(60,T("0",12,400,TX2)),cell(100,chip("succeeded",OK)),gap=12)
 +hrow(T("Yesterday 02:00",13,500,fill=True),cell(150,trig("schedule")),cell(80,T("30 min 0 s",12,400,TX2)),cell(60,T("timeout",12,400,TX2)),cell(100,chip("failed",ERR)),gap=12)
 +hrow(T("Sun 14:31",13,500,fill=True),cell(150,trig("manual")),cell(80,T("3 min 3 s",12,400,TX2)),cell(60,T("0",12,400,TX2)),cell(100,chip("succeeded",OK)),gap=12)
 +hrow(T("Sat 02:00",13,500,fill=True),cell(150,trig("missed → run once")),cell(80,T("3 min 20 s",12,400,TX2)),cell(60,T("0",12,400,TX2)),cell(100,chip("succeeded",OK)),gap=12))
cfg=card("Settings","Edit changes apply to the next run.",
  row("Schedule","Every day at 02:00 · Europe/Berlin")+row("Command","./scripts/backup.sh --target s3")+row("Isolation",iso("sandbox-user"),"Profile: generic · runs as a separate sandbox user")
 +row("When a run overlaps","Skip the new run")+row("When missed","Run once on wake")+row("Timeout","30 min")+row("Network","s3.amazonaws.com, github.com","Everything else is blocked")
 +row("Keep artifacts","dist/*.tar.gz, report.json"),hrow(sbtn("Edit…"),fill=False))
fail=banner("error","Yesterday's run was stopped after 30 minutes (timeout). Retry now or raise the timeout.",hrow(sbtn("Retry"),sbtn("Edit timeout"),fill=False))
logv=log(["02:00:01 starting in sandbox (generic) · HOME=/private/var/kinhin/tasks/a91c/home","02:00:03 $ ./scripts/backup.sh --target s3","02:00:41 uploaded 412 files (1.8 GB)","02:03:12 done · exit 0 · artifacts: 2"])
art=card("Artifacts","Copied out before the sandbox was deleted",row("dist/backup-2026-12-09.tar.gz","1.8 GB")+row("report.json","12 KB"))
# The check: one real run on the task's own runner, with a probe in front of the command.
check=card("Check","Runs the task once on its runner and lists the tools it finds. It is a real run, with no retries.",
  row("node","found · v20.11.1")+row("pnpm","missing")
 +status("missing pnpm · the run failed (exit 127)","error")
 +code("sh: pnpm: command not found"),sbtn("Check"))
check_notrun=card("Check","Runs the task once on its runner and lists the tools it finds.",
  status("Not checked yet. A check starts the task's sandbox once and runs the command as written."),sbtn("Check"))
detail=head("nightly-backup","Every day at 02:00 · next run in 12 min",hrow(iso("sandbox-user"),toggle(True),sbtn("Run now"),btn("Edit…"),fill=False,gap=10))+fail+check+hist+logv+art+cfg
render(window("Tasks","Task detail · nightly-backup",detail,h=1380),0,1000,"detail")
detail_clean=head("db-vacuum","By hand · never run",hrow(iso("vm"),sbtn("Run now"),fill=False,gap=10))+check_notrun+hist+cfg
render(window("Tasks","Task detail · not checked",detail_clean,h=900),1100,2800,"detail not checked")
run=head("sync-assets","Running · started 12:04 · 1 of 3 retries used",hrow(iso("vm"),btn("Cancel run","x"),fill=False,gap=10))+log(["12:04:01 starting in VM (tart · xcode image) · fresh clone","12:04:19 $ ./sync.sh","12:05:02 fetching 214 assets…","12:05:40 ● running"],live=True)+status("Output shows the newest 500 lines. The full log is saved when the run ends.")
render(window("Tasks","Task detail · running",run,h=520),0,2800,"running")
