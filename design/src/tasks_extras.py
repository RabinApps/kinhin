import sys;sys.path.insert(0,".")
from lib import *
# Additive frames for the Tasks / Isolation work on existing pages. Does not clear any page: names are unique,
# and `dedupe` removes older copies of the same name on re-run.
def W(s,size=13,w=400,c=None): return T(s,size,w,c,fill=True)
# ---- Sheets: schedule editor (valid + error), install sandbox engine
page("Sheets")
prev=card("","",vcol(T("Every day at 02:00 (Europe/Berlin)",13,600),T("Next: Tue 10 Dec 02:00 · Wed 11 Dec 02:00 · Thu 12 Dec 02:00 · Fri 13 Dec 02:00 · Sat 14 Dec 02:00",11,400,TX2,fill=True),gap=4))
sched=sheet("Schedule editor","New task",
  field("Name","nightly-backup",w=440)+field("Command or script","./scripts/backup.sh --target s3",w=440)
 +vcol(W("Repeat",11,500,TX2),seg(["Cron","Every"],"Cron"),gap=4)
 +hrow(field("Cron expression","0 2 * * *",w=200),combo("Time zone","Europe/Berlin",w=220),gap=12,items="end")
 +prev
 +vcol(W("If the previous run is still going",11,500,TX2),seg(["Skip","Queue","Allow overlap"],"Skip"),gap=4)
 +vcol(W("If the Mac was asleep at the time",11,500,TX2),seg(["Skip","Run once on wake"],"Run once on wake"),gap=4)
 +vcol(W("Isolation",11,500,TX2),seg(["VM","Sandboxed","None"],"VM"),W("A fresh Tart VM per run, deleted afterwards. It needs a prepared image and Softnet, and can’t limit the network to listed hosts.",11,400,TX2),gap=4)
 +hrow(stepper("Timeout (min)",30),stepper("Retries",1),gap=20,fill=False),w=520,footer=hrow(sp(),btn("Cancel"),btn("Add Task","p")))
render(sched,0,5500,"schedule")
sched_err=sheet("Schedule editor · error","New task",
  field("Name","",ph=True,w=440,err=True)+status("Give the task a name.","error")
 +hrow(field("Cron expression","0 2 * *",w=200,err=True),combo("Time zone","Europe/Berlin",w=220),gap=12,items="end")
 +status("A cron expression has 5 fields: minute, hour, day, month, weekday. Found 4.","error")
 +vcol(W("Isolation",11,500,TX2),seg(["VM","Sandboxed","None"],"None"),gap=4)
 +banner("warn","None runs as your user with full access. Choose VM or Sandboxed unless this task needs your own Keychain or files.")
 +chk(False,"I understand this task is not isolated"),w=520,footer=hrow(sp(),btn("Cancel"),btn("Add Task","p")))
render(sched_err,620,5500,"schedule err")
inst=sheet("Install sandbox engine","Install the sandbox engine?",W("Sandboxed tasks need sandbox-runtime (srt) 0.0.83 and Node.js 22.12 or newer.",12,400,TX2)
 +vcol(hrow(chk(True,"npm"),W("npm install -g @anthropic-ai/sandbox-runtime@0.0.83",11,400,TX2),gap=12),hrow(chk(False,"Homebrew"),W("brew install node ripgrep",11,400,TX2),gap=12),gap=6)
 +status("srt is a beta research preview and kinhin pins this version.","warn"),w=520,footer=hrow(sbtn("Copy Command"),sp(),btn("Cancel"),btn("Install","p")))
render(inst,0,6300,"install srt")
dedupe("Sheets")
# ---- Fleet: isolation badge + source chip on instances
page("Fleet")
def inst_row(n,src,kind,state,sc): return row(n,hrow(trig(src),iso(kind),chip(state,sc),fill=False,gap=6),"")
fl=head("Fleet","Instances now running",sbtn("Pause"))+card("Instances","Each row shows where the work came from and how it is isolated.",
  inst_row("vm-a1","CI job · acme/api","vm","running",OK)+inst_row("vm-a2","CI job · acme/web","vm","warm",TX2)
 +inst_row("task-91c2","task · sync-assets","vm","running",OK)+inst_row("sbx-7f10","task · nightly-backup","sandbox-user","running",OK)
 +inst_row("host-3","CI job · acme/legacy","none","running",WARN)+status("host-3 runs unisolated. Open Isolation to move it into a sandbox.","warn"))
render(window(0,"Fleet · isolation badges",fl,h=520),0,8300,"fleet iso")
dedupe("Fleet")
# ---- Diagnostics: Isolation tab
page("Diagnostics")
def drow(t,d,ok=True,warn=""):
    return f'<Frame flex="row" w="fill" px={{10}} py={{8}} gap={{10}} items="start" rounded={{6}} bg="{BG}">{dotc(OK if ok else ERR,10)}{vcol(T(t,13,600),T(d,12,400,TX2,fill=True),T("⚠ "+warn,11,500,WARN,fill=True) if warn else "",gap=2,fill=True)}</Frame>'
diag=head("Diagnostics","")+seg(["Health","Logs","Benchmarks","Containers","Tools","Isolation"],"Isolation")+card("Isolation posture","Checked 12:08",
  drow("Softnet","on · runner VMs cannot reach each other or your LAN")
 +drow("Sandbox engine","srt 0.0.83 · Node.js 22.14 · ripgrep 14.1")
 +drow("Shared guests","1 route runs several runners per VM on GitLab",False,"No per-runner users there. Set runners_per_vm to 1 or isolation to shared.")
 +drow("Unisolated routes","legacy-script (task) and acme/legacy (host route)",False,"Move them to Sandboxed in Isolation, or keep consent.")
 +drow("Shared toolchain cache","read-only seed · 3.4 GB · updated by trusted tasks only")
 +drow("Runner sandbox","off")
 +drow("Hostile-job test suite","partly run — Tart VMs, Softnet and Docker are not attacked (docs/isolation.md)",False)
 +hrow(sbtn("Re-check"),fill=False))
render(window(4,"Diagnostics · Isolation",diag,h=700),2200,0,"diag iso")
dedupe("Diagnostics")
# ---- Setup & Menu: menu with tasks
page("Setup & Menu")
sep=f'<Frame w="fill" h={{1}} bg="{BOR}"/>'
def mrow(s,r="",c=None): return hrow(T(s,13,400,c),sp(),T(r,12,400,TX2),gap=8)
menu=(f'<Frame name="Menu · tasks" flex="col" w={{360}} p={{8}} gap={{4}} rounded={{10}} bg="{SURF}" stroke="{BOR}">{T("kinhin",13,700,TX2)}'
  f'{T("Running — queue 3 · desired 4 · cap 6",12,400)}{sep}{T("Tasks",11,600,TX2)}'
  f'{mrow("Running: sync-assets","VM")}{mrow("Next: nightly-backup","in 12 min")}{mrow("Last failed: sync-assets","12:05",ERRT)}'
  f'{mrow("Run Task ▸")}{mrow("Open Tasks…","⌘T")}{sep}{mrow("Stop Fleet","⌘K")}{mrow("Open kinhin","⌘O")}</Frame>')
render(menu,1260,1700,"menu tasks")
dedupe("Setup & Menu")
# ---- Components: new shared pieces
page("Components")
comp=(f'<Frame name="Tasks and isolation components" flex="col" w={{760}} p={{16}} gap={{12}} rounded={{10}} bg="{SURF}" stroke="{BOR}">'
  +T("Tasks and isolation components",13,700)+T("Isolation badge",11,600,TX2)+hrow(iso("vm"),iso("sandbox"),iso("none"),fill=False,gap=8)
  +T("Trigger chip",11,600,TX2)+hrow(trig("schedule"),trig("manual"),trig("missed → run once"),fill=False,gap=8)
  +T("Result chip",11,600,TX2)+hrow(chip("succeeded",OK),chip("failed",ERR),chip("running",ACC),chip("never run",TX2),fill=False,gap=8)
  +T("Log viewer",11,600,TX2)+log(["12:04:01 starting","12:04:19 $ ./sync.sh","12:05:40 ● running"],live=True)
  +T("Tier option",11,600,TX2)+hrow(chk(True,"VM per task"),chk(False,"Sandboxed"),chk(False,"None"),fill=False,gap=16)
  +T("Task isolation, VM chosen",11,600,TX2)+row("Isolation",iso("vm"),"A fresh Tart VM per run, deleted afterwards")+row("Isolation",iso("vm"),"A fresh Apple container per run, deleted afterwards")
  +W("A fresh Tart VM per run, deleted afterwards. It needs a prepared image and Softnet, and can’t limit the network to listed hosts.",12,400,TX2)
  +T("Softnet states",11,600,TX2)+drow("Softnet","on — runner VMs cannot reach each other or your LAN")
  +drow("Softnet","on for strict VMs only — other runner VMs share one network",False)
  +drow("Softnet","required but not installed — VMs will not start",False,"brew install openai/tools/softnet")+'</Frame>')
render(comp,0,1600,"components")
dedupe("Components")
