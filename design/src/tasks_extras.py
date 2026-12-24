import sys;sys.path.insert(0,".")
from lib import *
# Additive frames for the Tasks / Isolation work on existing pages. Does not clear any page: names are unique,
# and `dedupe` removes older copies of the same name on re-run.
def W(s,size=13,w=400,c=None): return T(s,size,w,c,fill=True)
# ---- Sheets: install sandbox engine. The New task sheet now lives in sheets.py, with its source analysis and check.
page("Sheets")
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
 +drow("Hostile-job test suite","run — a task sandboxed as you can read the variables of your other programs (docs/isolation.md)",False)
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
