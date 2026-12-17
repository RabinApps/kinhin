"""Compact (650pt) frames for every page of design/kinhin-app.fig.

The window is 650-859pt wide in the Compact class: the sidebar is the 52pt icon rail and the content is 550-704pt
(550 here, the narrowest). The rules these frames record (also in CONTRIBUTING.md, "Design first (desktop app)"):
  * names are one line with middle truncation; controls keep their natural size;
  * a row that doesn't fit moves its trailing items to a second line (SwiftUI ViewThatFits);
  * groups of fields and steppers wrap (a small wrapping Layout);
  * a card is at most 680pt wide, so it fills the content;
  * sheets are at most 600pt wide.
This script APPENDS to each page without clear(): the 1000pt frames and their vector icons stay. Each frame is named
"<state> · Compact 650"; rerunning deletes its own old frames first and redraws them. Run from design/src:

    KFILE=../kinhin-app.fig python3 compact.py [fleet tasks runtimes accounts toolchains isolation diagnostics settings setup components sheets]
    KFILE=../kinhin-app.fig python3 compact.py post     # fill the rail icons, size the rails, then bind/lint/export as usual

Draw first, then run `post` once: it copies the traced icons into the rails and sets each rail's height to its window.
"""
import sys, re, json, os;sys.path.insert(0,".")
import lib
from lib import *
from fleet import PH, QJOBS
from fleet import modebadge

CW=550              # content width of a 650pt window: 650 - 52 rail - 2 x 24 padding
INNER=CW-32         # inside a 16pt-padded card
SUFFIX=" · Compact 650"
X0=3600             # to the right of the existing frames on every page (the widest, Diagnostics, ends at 3200)
mine=[]             # names of the frames this run draws, per page

# ---------- helpers: the three reflow patterns ----------
def mt(s,keep=11):
    """Middle truncation, as SwiftUI .truncationMode(.middle) draws it."""
    return s if len(s)<=2*keep+1 else s[:keep]+"…"+s[-keep:]
def est(jsx):
    """Rough natural width of a piece of JSX, to decide where a row wraps."""
    ws=[int(m) for m in re.findall(r'\bw=\{(\d+)\}',jsx)]
    txt=sum(len(t)*7.0 for t in re.findall(r'>([^<>]+)</Text>',jsx))
    px=sum(int(m)*2 for m in re.findall(r'\bpx=\{(\d+)\}',jsx)[:1])
    return max(max(ws,default=0),int(txt+px+(16 if px else 0)+(8 if txt else 0)))
def wrapgrp(*items,maxw=INNER,gap=12,align="start"):
    """The wrapping Layout: items keep their natural size and flow onto the next line."""
    lines=[[]];used=0
    for it in items:
        if not it: continue
        w=est(it)
        if lines[-1] and used+gap+w>maxw: lines.append([]);used=0
        used+=w+(gap if lines[-1] else 0);lines[-1].append(it)
    return vcol(*[hrow(*l,gap=gap,fill=True,items=align) for l in lines],gap=10)
def arow(lead,trail=(),pad=10,bg=BG,maxw=None):
    """Adaptive row (ViewThatFits): one line when lead + trail fit, otherwise trail drops to a second line."""
    maxw=maxw or INNER-2*pad
    trail=[t for t in trail if t]
    if not trail: inner=lead
    elif est(lead)+sum(est(t)+8 for t in trail)<=maxw: inner=hrow(lead,sp(),*trail,gap=8)
    else: inner=vcol(lead,hrow(sp(),*trail,gap=8),gap=6)
    return f'<Frame flex="col" w="fill" px={{{pad}}} py={{8}} gap={{6}} rounded={{6}} bg="{bg}">{inner}</Frame>'
def hdr(title,sub="",*ctl):
    """Page header: title and subtitle first, controls on their own line below."""
    return vcol(T(title,22,700,fill=True),T(sub,13,400,TX2,fill=True) if sub else "",wrapgrp(*ctl,maxw=CW,gap=8) if ctl else "",gap=6)
def bannerc(k,text,*acts):
    c=FILL[k]
    body=vcol(hrow(T("⚠",13,700,c),T(text,13,500,TX,fill=True),gap=10,items="start"),hrow(sp(),*acts,gap=8) if acts else "",gap=8)
    return f'<Frame flex="col" w="fill" px={{12}} py={{8}} rounded={{8}} bg="{c}1F" stroke="{c}">{body}</Frame>'
def cardc(title,sub="",body="",right=""):
    """A card whose header stacks (title above subtitle, trailing control beside the title when it is small)."""
    h=hrow(T(title,13,600,fill=True),right,gap=8) if title else ""
    s=T(sub,11,400,TX2,fill=True) if sub else ""
    return f'<Frame flex="col" w="fill" p={{16}} gap={{12}} rounded={{10}} bg="{SURF}" stroke="{BOR}">{h}{s}{body}</Frame>'
def nm(s,w=None,size=13,wt=500): return T(mt(s),size,wt,fill=len(s)>22)  # long names fill and truncate; short ones hug
def stack(*a,gap=6): return vcol(*a,gap=gap)
def sec(t): return T(t,12,600,TX2,fill=True)

# ---------- frame bookkeeping ----------
def win(active,name,content,x,y,label,w=650,right_to_left=False,h=None):
    fn=name+SUFFIX
    mine.append(fn)
    lib._RTL["on"]=right_to_left
    try: jsx=window(active,fn,content,h=h,w=w)
    finally: lib._RTL["on"]=False
    if right_to_left: jsx=align_trailing(jsx)
    render(jsx,x,y,label)
def clear_mine(pg,names):
    """Remove only the frames this script owns (suffix ' · Compact 650'), never the 1000pt ones."""
    lib._remove(pg,f'(c)=>c.name.endsWith({json.dumps(SUFFIX)})')

def align_trailing(jsx):
    """Right-to-left: text that fills its row aligns to the trailing (right) edge."""
    return re.sub(r'<Text ([^>]*?w="fill")',r'<Text align="right" \1',jsx)
def rtl(fn,*a,**k):
    lib._RTL["on"]=True
    try: return fn(*a,**k)
    finally: lib._RTL["on"]=False

# ====================== FLEET ======================
def inst_c(name,ph,detail,pipeline=False,err=False,dele="Delete",pipe="Pipeline"):
    g,c=PH[ph]
    lead=vcol(hrow(T(g,13,700,c),nm(name),T(ph,11,600,c),gap=8),T(detail,11,400,ERR if err else TX2,fill=True),gap=2)
    return arow(lead,[sbtn(pipe) if pipeline else "",sbtn(dele)])
def lane_c(name,color,cnt,rows):
    return cardc(name,cnt,vcol(*rows,gap=6) if rows else "",dotc(color,10))
def qrow_c(rank,name,repo,pool,age,eta="",pinned=False,nxt="Next",clear_="Clear",run="Run next"):
    num=T("▲" if pinned else str(rank),13,600,ACCT if pinned else TX2)
    lead=vcol(hrow(num,nm(name),T(eta,11,400,TX2) if eta else "",chip(nxt,ACC,solid=True) if pinned else "",gap=8),T(mt(repo,18),11,400,TX2,fill=True),gap=2)
    meta=hrow(chip(pool,ACC),T(age,11,400,TX2),sp(),sbtn(clear_ if pinned else run),gap=8)
    return f'<Frame flex="col" w="fill" px={{10}} py={{8}} gap={{6}} rounded={{6}} bg="{ACC+"1A" if pinned else BG}">{lead}{meta}</Frame>'
def jrow_c(l,loc,label="View job",eta=""): return arow(vcol(hrow(nm(l),T(eta,11,400,TX2) if eta else "",gap=6),T(loc,11,400,TX2,fill=True),gap=2),[sbtn(label)])
def status_c(*lines): return vcol(*[T(l,13 if i==0 else 11,500 if i==0 else 400,TX if i==0 else TX2,fill=True) for i,l in enumerate(lines)],gap=3)
def fleet_header(title,state,sc,mode,*btns,sub=""):
    return hdr(title,sub,chip(state,sc),modebadge(mode),*btns)
def fleet_running(daemon=True):
    c=fleet_header("Fleet","Running",OK,"background daemon" if daemon else "in-process engine",btn("Pause"),btn("Stop"))
    c+=bannerc("warn","Disk is almost full — new VMs are held until space frees up.",sbtn("Dismiss"))
    c+=bannerc("error","Couldn't apply your last settings change: config.yaml: max_runners must be ≥ min_runners.")
    if daemon: c+=bannerc("warn","Stale daemon LaunchAgent: its binary is missing — run `kinhin daemon uninstall`.")
    c+=cardc("","",status_c("Queue 3 · Desired 4 · Cap 6 · 8 job slots","Queue age 42s · checking every 15s","Host CPU 34% · RAM 21 / 64 GB","↳ queued: acme/api ×2, acme/web ×1","▶ running: acme/api ×1, acme/web ×2"))
    c+=cardc("Queue ETA","From 24 finished jobs · last 30 days",vcol(T("≈ 1m 18s to clear 5 queued jobs",13,500,fill=True),T("Mean 1m 18s · median 1m 12s · 8 job slots",11,400,TX2,fill=True),gap=3))
    c+=T("Baking image for acme/api (go@1.22.5), using base meanwhile.",11,400,TX2,fill=True)
    c+=lane_c("macOS (Tart)",TART,"3 instances · cap 2",[inst_c("vm-a1","busy","acme/web · build · CPU 120% · RAM 3.2/8 GB",True),inst_c("vm-a2","warm","ready to claim"),inst_c("vm-a3","booting","cloning image…")])
    c+=lane_c("Linux (Apple container)",CONT,"2 instances · cap 4",[inst_c("vm-b1","busy","pool big · acme/api · 2 jobs: test, lint · CPU 80% · RAM 2/4 GB",True),inst_c("vm-b2","failed","⚠︎ image not found: kinhin-linux",err=True)])
    c+=lane_c("Docker",DOCK,"idle",[])
    c+=cardc("Current jobs","",vcol(jrow_c("build — acme/web","runner-a1 · busy",eta="≈ 48s left"),jrow_c("test — acme/api","vm-b1 · runner 1 · busy",eta="≈ 1m 5s left"),jrow_c("lint — acme/api","vm-b1 · runner 2 · busy",eta="≈ 40s left"),jrow_c("Running a job","kinhin-3 · busy"),gap=6))
    q=[qrow_c(*r) for r in QJOBS[:2]]
    q=[qrow_c("1","build","acme/web","Next","","",)] if False else q
    pinned=qrow_c("4","e2e","acme/web","macOS (Tart)","waiting 2m","≈ 1m 18s left",pinned=True)
    q=[pinned]+[qrow_c(*r) for r in [QJOBS[0],QJOBS[1],QJOBS[2]]]+[T("and 12 more — kinhin queue lists all",11,400,TX2,fill=True)]
    c+=cardc("Queued work","Oldest first · 1 pinned · 17 queued",vcol(*q,gap=6)+T("Pinned jobs get priority for the next free VM slot when their runtime can take one. The forge still picks which job a runner takes.",11,400,TX2,fill=True)
       +vcol(arow(vcol(nm("GitHub · acme"),T("3 queued",11,400,TX2),gap=2),[sbtn("Requeue"),sbtn("Skip")]),arow(vcol(nm("GitLab · group/x"),T("0 queued",11,400,TX2),gap=2),[sbtn("Requeue"),sbtn("Skip")]),gap=6))
    return c
def fleet_de():
    c=fleet_header("Flotte","Läuft",OK,"Hintergrund-Daemon",btn("Pausieren"),btn("Stoppen"),sub="Wo Jobs laufen und wie viele.")
    c+=bannerc("warn","Der Datenträger ist fast voll — neue VMs werden zurückgehalten, bis wieder Speicher frei ist.",sbtn("Ausblenden"))
    c+=cardc("Warteschlange · ETA","Aus 24 abgeschlossenen Jobs · letzte 30 Tage",vcol(T("≈ 1m 18s zum Leeren von 5 wartenden Jobs",13,500,fill=True),T("Mittelwert 1m 18s · Median 1m 12s · 8 Job-Slots",11,400,TX2,fill=True),gap=3))
    c+=lane_c("macOS (Tart)",TART,"3 Instanzen · Limit 2",[
        inst_c("vm-release-build-sehr-langer-instanzname-0042","busy","acme/mobile-app-ios-und-android · Bauen und Testen der Release-Pakete · CPU 120 % · RAM 3,2/8 GB",True,dele="Löschen"),
        inst_c("vm-a2","warm","bereit zur Übernahme",dele="Löschen"),
        inst_c("vm-a3","booting","Image wird geklont …",dele="Löschen")])
    c+=lane_c("Linux (Apple container)",CONT,"2 Instanzen · Limit 4",[inst_c("vm-b2","failed","⚠︎ Image nicht gefunden: kinhin-linux",err=True,dele="Löschen")])
    c+=cardc("Aktuelle Jobs","",vcol(jrow_c("Bauen und Testen der Release-Pakete — acme/mobile-app-ios-und-android","runner-a1 · beschäftigt","Job ansehen",eta="≈ 48s übrig"),jrow_c("Integrationstests — acme/api","vm-b1 · Runner 1 · beschäftigt","Job ansehen",eta="≈ 1m 5s übrig"),gap=6))
    c+=cardc("Wartende Jobs","Älteste zuerst · 14 insgesamt",vcol(
        qrow_c("1","Bauen und Testen der Release-Pakete","acme/mobile-app-ios-und-android","Linux (Apple container)","wartet seit 6 Min.","≈ 1m 18s übrig",run="Als Nächstes",clear_="Entfernen"),
        qrow_c("2","Integrationstests","acme/api","macOS (Tart)","wartet seit 4 Min.","≈ 1m 18s übrig",run="Als Nächstes",clear_="Entfernen"),
        T("und 12 weitere — kinhin queue zeigt alle",11,400,TX2,fill=True),gap=6))
    return c
def fleet_ar():
    c=fleet_header("الأسطول","قيد التشغيل",OK,"عملية الخلفية",btn("إيقاف مؤقت"),btn("إيقاف"),sub="أين تعمل المهام وكم عددها.")
    c+=bannerc("warn","القرص ممتلئ تقريبًا — تُحجز الأجهزة الافتراضية الجديدة حتى تتوفر مساحة.",sbtn("إخفاء"))
    c+=cardc("قائمة الانتظار · ETA","من 24 مهمة منتهية · آخر 30 يومًا",vcol(T("≈ 1د 18ث لتفريغ 5 مهام في الانتظار",13,500,fill=True),T("المتوسط 1د 18ث · الوسيط 1د 12ث · 8 خانات مهام",11,400,TX2,fill=True),gap=3))
    c+=lane_c("macOS (Tart)",TART,"٣ نسخ · الحد ٢",[
        inst_c("vm-a1","busy","acme/web · build · المعالج ١٢٠٪ · الذاكرة ٣٫٢/٨ ج.ب",True,dele="حذف",pipe="خط المعالجة"),
        inst_c("vm-a2","warm","جاهز للاستخدام",dele="حذف")])
    c+=cardc("المهام الحالية","",vcol(jrow_c("build — acme/web","runner-a1 · مشغول","عرض المهمة",eta="≈ 48s left"),gap=6))
    c+=cardc("العمل في الانتظار","الأقدم أولًا · ١٧ في الانتظار",vcol(qrow_c("1","build","acme/web","macOS (Tart)","ينتظر منذ ٦ د","≈ 1m 18s left",run="التالي",clear_="مسح"),gap=6))
    return c
def fleet_small():
    p=fleet_header("Fleet","Paused",WARN,"in-process engine",btn("Stop"),btn("Resume","p"))+T("Auto-resume is on — the engine resumes on its own once the queue is empty.",11,400,TX2,fill=True)+cardc("Current jobs","",T("No jobs running.",13,400,TX2))
    n=fleet_header("Fleet","Needs setup",WARN,"—",btn("Set up…","p"))+cardc("","",T("Needs setup — finish the first-run wizard to connect a forge and choose where jobs run.",13,400,TX2,fill=True))
    u=fleet_header("Fleet","Not responding",ERR,"background daemon",btn("Stop"),btn("Start","p"))+bannerc("error","Fleet not responding — the daemon socket did not answer within 5s.")
    return p,n,u
def draw_fleet():
    page("Fleet");clear_mine("Fleet",None)
    win(0,"Fleet · Running (daemon)",fleet_running(True),X0,0,"run")
    win(0,"Fleet · German",fleet_de(),X0+800,0,"de")
    win(0,"Fleet · Right-to-left (Arabic)",rtl(fleet_ar),X0+1600,0,"ar",right_to_left=True)
    p,n,u=fleet_small()
    win(0,"Fleet · Paused",p,X0,2400,"paused",h=480);win(0,"Fleet · Needs setup",n,X0+800,2400,"setup",h=480);win(0,"Fleet · Not responding",u,X0+1600,2400,"unreach",h=480)

# ====================== TASKS ======================
def stat_row(t,v,s): return arow(vcol(T(t,11,600,TX2,fill=True),T(s,11,400,TX2,fill=True),gap=2),[T(v,17,700)],pad=0,bg=SURF)
def trow_c(name,when,kind,nxt,last,lk,on=True):
    l1=hrow(T(mt(name),13,600,fill=True),toggle(on),gap=8)
    meta=hrow(iso(kind),T(nxt,12,400,TX2),chip(last,FILL[lk]),sp(),sbtn("Run now"),gap=8)
    return f'<Frame flex="col" w="fill" px={{10}} py={{8}} gap={{6}} rounded={{6}} bg="{BG}" opacity={{{1 if on else 0.6}}}>{l1}{T(when,11,400,TX2,fill=True)}{meta}</Frame>'
def tasks_list():
    c=hdr("Tasks","Cron jobs and one-off tasks, each run isolated.",btn("Run a Command…"),btn("New Task…","p"))
    c+=bannerc("info","1 run was missed while your Mac slept. weekly-release-notes ran once when it woke (missed: run once).",sbtn("See run"))
    c+=cardc("","",vcol(stat_row("NEXT RUN","in 12 min","nightly-backup"),stat_row("LAST 24 HOURS","38 succeeded","1 failed · 0 missed"),stat_row("RUNNING NOW","2 tasks","1 sandboxed · 1 in a VM · 0 unisolated"),gap=10))
    c+=cardc("All tasks","CI jobs stay on Fleet. These are runs kinhin starts itself.",vcol(
        trow_c("nightly-backup","Every day at 02:00 · Europe/Berlin","sandbox","in 12 min","succeeded","ok"),
        trow_c("weekly-release-notes","Mondays at 09:00 · America/New_York","vm","in 2 days","succeeded","ok"),
        trow_c("sync-assets","Every 6 hours","sandbox","in 3 h","failed","error"),
        trow_c("db-vacuum","Disabled","sandbox","—","never run","info",on=False),
        trow_c("legacy-script","Every day at 04:30 · consent required","none","in 6 h","succeeded","ok"),
        T("legacy-script is unisolated: it runs as your user with no sandbox. Switch it to Sandboxed in its settings.",11,400,WARNT,fill=True),gap=6),sbtn("Refresh"))
    return c
def tasks_de():
    return (hdr("Aufgaben","Cron-Jobs und einmalige Aufgaben, jeweils isoliert ausgeführt.",btn("Neue Aufgabe…","p"))
      +cardc("Alle Aufgaben","",vcol(trow_c("nächtliche-datenbanksicherung-produktion","Jeden Tag um 02:00 Uhr · Europe/Berlin","sandbox","in 12 Min.","erfolgreich","ok"),
        trow_c("wöchentliche-versionshinweise-erstellen","Montags um 09:00 Uhr · America/New_York","vm","in 2 Tagen","fehlgeschlagen","error"),gap=6)))
def run_c(started,trig_,dur,exit_,res,rc):
    return (f'<Frame flex="col" w="fill" px={{10}} py={{8}} gap={{6}} rounded={{6}} bg="{BG}">{hrow(T(started,13,500,fill=True),chip(res,rc),gap=8)}'
            f'{hrow(trig(trig_),T(dur,12,400,TX2),T("exit "+exit_,12,400,TX2),gap=10)}</Frame>')
def task_detail():
    c=hdr("nightly-backup","Every day at 02:00 · next run in 12 min",iso("sandbox"),toggle(True),sbtn("Run now"),btn("Edit…"))
    c+=bannerc("error","Yesterday's run was stopped after 30 minutes (timeout). Retry now or raise the timeout.",sbtn("Retry"),sbtn("Edit timeout"))
    c+=cardc("Run history","Last 30 days · logs kept 14 days",vcol(run_c("Today 02:00","schedule","3 min 12 s","0","succeeded",OK),run_c("Yesterday 02:00","schedule","30 min 0 s","timeout","failed",ERR),run_c("Sun 14:31","manual","3 min 3 s","0","succeeded",OK),run_c("Sat 02:00","missed → run once","3 min 20 s","0","succeeded",OK),gap=6))
    c+=log(["02:00:01 starting in sandbox (generic)","HOME=/private/var/kinhin/tasks/a91c/home","02:00:03 $ ./scripts/backup.sh --target s3","02:00:41 uploaded 412 files (1.8 GB)","02:03:12 done · exit 0 · artifacts: 2"])
    c+=cardc("Artifacts","Copied out before the sandbox was deleted",vcol(arow(nm("dist/backup-2026-12-09.tar.gz"),[T("1.8 GB",13,400,TX2)]),arow(nm("report.json"),[T("12 KB",13,400,TX2)]),gap=6))
    c+=cardc("Settings","Edit changes apply to the next run.",vcol(
        arow(T("Schedule",13,500),[T("Every day at 02:00 · Europe/Berlin",13,400,TX2)]),arow(T("Command",13,500),[T("./scripts/backup.sh --target s3",13,400,TX2)]),
        arow(vcol(T("Isolation",13,500),T("Profile: generic · own HOME and temp folder",11,400,TX2,fill=True),gap=2),[iso("sandbox")]),
        arow(T("When a run overlaps",13,500),[T("Skip the new run",13,400,TX2)]),arow(T("When missed",13,500),[T("Run once on wake",13,400,TX2)]),arow(T("Timeout",13,500),[T("30 min",13,400,TX2)]),
        arow(vcol(T("Network",13,500),T("Everything else is blocked",11,400,TX2,fill=True),gap=2),[T("s3.amazonaws.com, github.com",13,400,TX2)]),
        arow(T("Keep artifacts",13,500),[T("dist/*.tar.gz, report.json",13,400,TX2)]),gap=6),sbtn("Edit…"))
    return c
def draw_tasks():
    page("Tasks");clear_mine("Tasks",None)
    win("Tasks","Tasks · list",tasks_list(),X0,0,"list")
    win("Tasks","Tasks · detail",task_detail(),X0+800,0,"detail")
    win("Tasks","Tasks · long labels (German)",tasks_de(),X0,2300,"de")
    win("Tasks","Tasks · empty",hdr("Tasks","Cron jobs and one-off tasks, each run isolated.",btn("New Task…","p"))+cardc("","",vcol(T("No tasks yet",15,700),T("Schedule a script or command. Each run gets a fresh VM or a sandbox with its own folder, deleted afterwards, except the artifacts you keep.",13,400,TX2,fill=True),wrapgrp(btn("New Task…","p"),btn("Run a Command…"),gap=8),gap=10)),X0+800,2300,"empty",h=480)

# ====================== RUNTIMES ======================
def rhead_c(name,color,chips_,tog,sub):
    return vcol(hrow(dotc(color,12),T(mt(name,16),15,700,fill=True),tog,gap=10),T(sub,11,400,TX2,fill=True),wrapgrp(*chips_,gap=8) if chips_ else "",gap=6)
def rcard_c(name,color,chips_,tog,sub,body):
    return f'<Frame flex="col" w="fill" p={{16}} gap={{14}} rounded={{10}} bg="{SURF}" stroke="{BOR}">{rhead_c(name,color,chips_,tog,sub)}{body}</Frame>'
def srow_c(name,color,default,p,inst):
    top=hrow(dotc(color,10),nm(name),chip("default",ACC) if default else "",sbtn("Lock"),gap=10)
    bot=hrow(slider(p,w=INNER-190),field("",f"{int(p*100)}%",w=54),T(inst,11,400,TX2),gap=10)
    return vcol(top,bot,gap=6)
def runtimes():
    cap=cardc("Fleet capacity","Applies to every runtime. Changes stage until you press Apply.",
      wrapgrp(stepper("Most VMs at once",6),stepper("Fewest kept ready",1),stepper("Jobs per VM",1),stepper("Look for jobs every (s)",15),gap=24)
      +vcol(chk(True,"Resume on its own once the queue is empty"),chk(True,"Fresh VM for every job (recommended)"),gap=8)
      +sec("Each VM")+wrapgrp(stepper("CPU cores",4),stepper("Memory (GB)",8),gap=24)+sec("Keep free for your Mac")+wrapgrp(stepper("CPU",2),stepper("Memory (GB)",4),stepper("Disk (GB)",20),gap=24))
    seg_=lambda w,col: f'<Frame w={{{w}}} h={{10}} rounded={{5}} bg="{col}"/>'
    bar=f'<Frame flex="row" w="fill" h={{10}} rounded={{5}} gap={{2}}>{seg_(257,TART)}{seg_(154,CONT)}{seg_(103,DOCK)}</Frame>'
    split=cardc("Split between runtimes","Shares always total 100%. Drag or type a number; lock a pool to keep its share.",bar+vcol(srow_c("macOS (Tart)",TART,False,.5,"cap 2"),srow_c("Linux (Apple container)",CONT,True,.3,"cap 4"),srow_c("Docker",DOCK,False,.2,"cap 2"),gap=12)+T("Capped at 50% — macOS (Tart) can hold 2 of 6 VMs.",11,400,WARNT,fill=True))
    named=lambda n,warm,idle,ready: vcol(arow(hrow(T(n,13,600),status("ready ✓" if ready else "not prepared yet","ok" if ready else "warn"),gap=10),[sbtn("Rebuild…" if ready else "Prepare"),sbtn("Remove")],pad=0,bg=SURF),wrapgrp(field("Run jobs with labels","xcode",w=160),combo("Base image","macos-tahoe-xcode:latest",w=300),stepper("VMs kept ready",warm),stepper("Keep idle",idle)),gap=8)
    tart=rcard_c("macOS (Tart)",TART,[chip("ready",OK)],toggle(True),"labels: self-hosted, macos, arm64",
      arow(vcol(T("tart",13,500),T("Homebrew · /opt/homebrew/bin/tart",11,400,TX2,fill=True),gap=2),[T("installed ✓",13,400,TX2)])
      +wrapgrp(combo("Base image","ghcr.io/cirruslabs/macos-tahoe-base:latest",w=380),sbtn("Pin…"),sbtn("Rebuild image…"),status("Ready ✓","ok"),align="end")
      +T("Rebuilding takes 20–60 min and downloads about 60 GB.",11,400,TX2,fill=True)
      +wrapgrp(stepper("Keep idle",1,"macOS allows 2 VMs per Mac across all images"),stepper("Warm VMs",1,"Booted but unregistered; ≤ most VMs at once"),gap=24)
      +sec("More images")+named("xcode",1,1,True)+named("lint-small",0,2,False)+wrapgrp(field("","New image name",ph=True,w=160),combo("","macos-tahoe-xcode:latest",w=300),sbtn("Add image"),gap=8,align="end")
      +T("macOS allows 2 VMs per Mac: your idle floors add up to 4 (default 1 + xcode 1 + lint-small 2 = 4).",11,400,ERRT,fill=True)
      +chk(False,"Also serve Linux jobs with tart (Linux VM)")+status("Tart Linux serves jobs with the macos label removed.")+maturity("Untested"))
    pool=lambda n,built,det,img,default=False,enabled=True: f'<Frame flex="col" w="fill" p={{12}} gap={{6}} rounded={{8}} bg="{BG}">{hrow(T(n,13,600,fill=True),"" if enabled else chip("Off",TX2),chip("built" if built else "not built",OK if built else WARN),gap=8)}{T(det,11,400,TX2,fill=True)}{T(img,11,400,TX2,fill=True)}{hrow(chk(default,"Default"),sp(),sbtn("Edit…"),sbtn("Remove"),gap=8)}</Frame>'
    cont=rcard_c("Linux (Apple container)",CONT,[chip("ready",OK),chip("default",ACC),maturity("Untested")],toggle(True,True),"labels: self-hosted, linux, arm64 · kinhin-container",
      arow(T("Container service",13,500),[T("installed ✓ · service running",13,400,TX2)])
      +wrapgrp(combo("Base image","kinhin-linux:latest",w=300),sbtn("Build image…"),status("Built ✓","ok"),align="end")
      +wrapgrp(stepper("Keep idle",1,"Used by the default pool"),stepper("CPU / memory per instance","4 · 8 GB"),gap=24)
      +sec("Pools")+pool("big",True,"4 vCPU · 16 GB · at most 2 at once · min idle 1 · Docker on · takes unmatched jobs","image: kinhin-big:latest",default=True)+pool("small",False,"2 vCPU · 4 GB · at most 4 at once · min idle 0 · Docker off","image: kinhin-small:latest",enabled=False)+sbtn("Add Container Pool…")
      +T("The default pool and any pool a route names stay on.",11,400,TX2,fill=True))
    dock=rcard_c("Docker",DOCK,[chip("needs attention",WARN),maturity("Untested")],toggle(True),"labels: self-hosted, linux, arm64 · kinhin-docker",
      bannerc("warn","Docker Desktop isn't running.",sbtn("Open Docker"))
      +wrapgrp(combo("Base image","kinhin-ci-linux:latest",w=300),sbtn("Build image…"),align="end")
      +wrapgrp(combo("Architecture","arm64 (native)",w=180),stepper("Most at once",3,"docker.max_slots"),stepper("Keep idle",5,"Exceeds most at once (3)",True),gap=24)
      +status("Rebuild the Docker image after changing architecture."))
    host=rcard_c("Host (this Mac)",HOST,[chip("unisolated",ERR)],"","Runs jobs directly on your Mac, no isolation. Used only by routes you add.",T("No enable switch — add a route to a repo you trust. Each Host route needs explicit consent.",13,400,TX2,fill=True))
    def route(p,rt,warn=False): return arow(nm(p),[chip(rt,TX2),chip("unisolated",ERR) if warn else "",sbtn("Remove")])
    routes=cardc("Routes","Send a repository, or one workflow, to a runtime.",vcol(route("acme/api","Apple container"),route("acme/web@Release Build","macOS (Tart)"),route("acme/legacy","Host",True),gap=6)
      +wrapgrp(sbtn("Add Route…"),T("No routes — every job uses the default pool.",11,400,TX2))
      +vcol(combo("Jobs with no route run on","Linux (Apple container)",w=280),T("The default pool also keeps whatever share the others leave.",11,400,TX2,fill=True),gap=6)
      +wrapgrp(field("Fleet base labels (every runner)","self-hosted, kinhin",w=250),field("Container extra labels","big, gpu",w=250),gap=16)
      +status("Jobs must request a subset of these via runs-on.")+wrapgrp(sbtn("Edit YAML…"),T("Every setting without a control lives in config.yaml.",11,400,TX2)))
    apply_=f'<Frame flex="col" w="fill" px={{16}} py={{10}} gap={{8}} rounded={{10}} bg="{SURF}" stroke="{WARN}">{T("2 unapplied changes — Apply restarts the fleet if needed.",11,400,WARNT,fill=True)}{hrow(sp(),btn("Revert"),btn("Apply","p"),gap=8)}</Frame>'
    return hdr("Runtimes","Where jobs run, how many, and how they're routed.")+cap+split+tart+cont+dock+host+routes+apply_
def draw_runtimes():
    page("Runtimes");clear_mine("Runtimes",None)
    win(1,"Runtimes · full page",runtimes(),X0,0,"runtimes")
    win(1,"Runtimes · config unreadable",hdr("Runtimes","")+bannerc("error","config.yaml has a problem — runtimes.budget: shares must total 100.",sbtn("Open config")),X0+800,0,"err",h=480)

# ====================== ACCOUNTS / TOOLCHAINS ======================
def forgechip_c(n,sel,mat=""):
    ic=T("✓" if sel else "○",13,700,ACC if sel else TX2)
    return f'<Frame flex="row" px={{12}} py={{8}} gap={{8}} items="center" rounded={{8}} bg="{ACC+"1F" if sel else SURF}" stroke="{ACC if sel else BOR}">{ic}{T(n,13,500)}{maturity(mat) if mat else ""}</Frame>'
def perm_c(n,lines): return f'<Frame flex="col" w="fill" p={{10}} gap={{4}} rounded={{6}} bg="{BG}">{T("Token permissions needed ⌄",12,600,fill=True)}{T(n,11,600,TX2,fill=True)}{"".join(T("• "+l,11,400,TX2,fill=True) for l in lines)}{hrow(sbtn("Create token…"),fill=False)}</Frame>'
def forge_c(name,st,stk,instance,inst_dis,scope,btn_t,extra=""):
    return cardc(name,"",status(st,stk)
      +wrapgrp(field("Server address",instance,dis=inst_dis,w=300),field("Access token","",secure=True,w=190),align="end")
      +hrow(btn(btn_t,"p"),sbtn("Remove"),gap=8)
      +vcol(combo("Repository or org",scope,w=340),T("Pick from the repos your token can see, or type an org name.",11,400,TX2,fill=True),gap=6)+extra)
def accounts():
    chips_=vcol(T("Where does your code live?",13,600,fill=True),T("Select every forge kinhin should serve; each gets its own card below.",11,400,TX2,fill=True),wrapgrp(forgechip_c("GitHub",True),forgechip_c("GitLab",True),forgechip_c("Gitea",True),forgechip_c("Forgejo",False),forgechip_c("Buildkite",False,"Experimental"),forgechip_c("Azure DevOps",False,"Experimental"),forgechip_c("Bitbucket",False,"Experimental"),gap=8),gap=8)
    gh=forge_c("GitHub","Connected ✓ — 24 repositories visible. Pick one below.","ok","github.com (optional)",True,"acme","Replace",status("Token stored in your Keychain ✓ — paste a new one only to replace it.")+perm_c("Fine-grained token",["Repository: Actions (read), Administration (read & write)","Organization: Self-hosted runners (read & write)"]))
    gt=forge_c("Gitea","That token didn't work — 401 unauthorized. It needs: repo, read:org.","error","https://gitea.example.com",False,"Connect first to choose a repository","Connect",perm_c("Access token",["repository: read/write","organization: read","Create at https://gitea.example.com/user/settings/applications"]))
    more=cardc("More accounts…","Serve additional accounts (another org, a second server, a GitLab group) with their own tokens.",
      arow(vcol(nm("GitHub · client-b @ github.example.com"),T("No token yet — paste one to connect.",11,400,TX2,fill=True),gap=2),[sbtn("Remove")])
      +wrapgrp(field("","Paste a GitHub access token",ph=True,w=300),btn("Connect","p"),gap=8)
      +T("Add an account",13,600,fill=True)+wrapgrp(combo("Forge","GitLab",w=160),field("Name","work",w=140),field("Group or project","acme/platform",w=240))
      +field("Server (required for Gitea, Forgejo, Azure DevOps)","https://gitlab.com (optional)",w=INNER))
    return hdr("Accounts","Where kinhin picks up jobs. Tokens live in your Keychain, never in a file.")+chips_+gh+gt+more
def tcard_c(title,src,txt,tools,brew,stacks,base,derived):
    chips_=lambda l,vals: hrow(T(l,11,600,TX2),*[chip(v,TX2) for v in vals],gap=6,fill=False) if vals else ""
    return f'<Frame flex="col" w="fill" p={{12}} gap={{6}} rounded={{8}} bg="{BG}">{hrow(nm(title,wt=600),T(src,11,500,TX2),gap=8)}{T(txt,12,400,TX2,fill=True)}{chips_("Tools",tools)}{chips_("Homebrew",brew)}{chips_("Stacks",stacks)}{T(base,11,400,TX2,fill=True)}{"".join(T(d,11,400,TX2,fill=True) for d in derived)}</Frame>'
def toolchains():
    guide=cardc("How toolchains work","Nothing is chosen in this app — repos describe what they need.",
      T("Every repo needs its own toolchains. kinhin reads them from the repo or from config.yaml and bakes a derived image.",12,400,TX2,fill=True)
      +vcol(vcol(T(".kinhin/config.yml (in the repo)",11,600,fill=True),code("toolchains:\n  tools: [node@22, go@1.23]"),hrow(sbtn("Copy"),fill=False),gap=4),vcol(T("config.yaml: repo_file: true",11,600,fill=True),code("repo_file: true"),hrow(sbtn("Copy"),fill=False),gap=4),vcol(T("config.yaml: toolchains.specs",11,600,fill=True),code("toolchains:\n  specs: ..."),hrow(sbtn("Copy"),fill=False),gap=4),gap=10)
      +T("Repos with neither get the plain base image.",11,400,TX2,fill=True)+status("Read the docs: per-project toolchains","info"),sbtn("Collapse"))
    repos=cardc("Repos","3 repos use derived images",vcol(
      tcard_c("acme/web",".kinhin/config.yml honored","Toolchains come from the repo's .kinhin/config.yml.",["node@22","pnpm"],["jq"],[],"Base image: kinhin-macos-15 · 62 GB",["Derived image: kinhin-web-abc123 · 9.1 GB · last used 2 hours ago"]),
      tcard_c("acme/api","Project toolchains","Toolchains come from config.yaml.",["go@1.23"],[],["backend"],"Base image: kinhin-linux · 1.8 GB",["Derived image: kinhin-api-def456 · 0.9 GB · last used yesterday"]),
      tcard_c("Other repos","No toolchains baked","These repos get the plain base image.",[],[],[],"Base image: kinhin-linux · 1.8 GB",[]),gap=8))
    base=cardc("Base images","Rebuilt per runtime. The base image itself is chosen in Runtimes.",vcol(
      arow(T("macOS image (Tart)",13,500),[sbtn("Rebuild base image…")]),arow(vcol(T("Linux image (Apple container)",13,500),T("Base image: kinhin-linux",11,400,TX2,fill=True),gap=2),[sbtn("Rebuild base image…")]),arow(vcol(T("Linux image (Docker)",13,500),T("Base image: kinhin-ci-linux",11,400,TX2,fill=True),gap=2),[sbtn("Rebuild base image…")]),
      arow(T("Rebuilding the Linux image (Apple container)… this can take a while.",13,400,fill=True),[status("working"),btn("Cancel")]),gap=6))
    cat_=cardc("Catalog","What you can ask for. Copy a line into a repo's .kinhin/config.yml.",
      wrapgrp(chip("Languages",TX2),chip("Build tools",TX2),chip("Databases",TX2),chip("Stacks",TX2),chip("Examples",TX2),gap=6)
      +vcol(arow(vcol(T("node",13,500),T("macOS · Linux · Requires: none",11,400,TX2,fill=True),gap=2),[T("22.x",13,400,TX2)]),arow(vcol(T("flutter (stack)",13,500),T("macOS only · needs Xcode image",11,400,TX2,fill=True),gap=2),[T("3.x",13,400,TX2)]),gap=6)
      +wrapgrp(sbtn("Copy"),T("Examples: Go + Node · Web app with pnpm and Playwright · Flutter · Expo · JVM with Gradle",11,400,TX2))
      +T("How images bake: first job for a repo builds a derived image from the base plus its toolchains; later jobs reuse it.",11,400,TX2,fill=True))
    return hdr("Toolchains","What every runner image has installed.")+guide+repos+base+cat_
def draw_accounts():
    page("Accounts");clear_mine("Accounts",None)
    win(2,"Accounts · full page",accounts(),X0,0,"acct")
def draw_toolchains():
    page("Toolchains");clear_mine("Toolchains",None)
    win(3,"Toolchains · full page",toolchains(),X0,0,"tool")

# ====================== ISOLATION ======================
def tier_c(name,sel,badge,line,yes,no):
    ring=f'<Frame w={{16}} h={{16}} rounded={{8}} bg="{ACCT if sel else SURF}" stroke="{ACCT if sel else BOR}"/>'
    ys="".join(hrow(T("✓",12,700,OK),T(t,12,400,fill=True),gap=8,items="start") for t in yes)
    ns="".join(hrow(T("–",12,700,TX2),T(t,12,400,TX2,fill=True),gap=8,items="start") for t in no)
    return f'<Frame flex="col" w="fill" p={{16}} gap={{8}} rounded={{12}} bg="{SURF}" stroke="{ACC if sel else BOR}">{hrow(ring,T(name,13,700,fill=True),badge,gap=8)}{T(line,12,400,TX2,fill=True)}{ys}{ns}</Frame>'
def isolation():
    tiers=cardc("Isolation level","What a job or task can see and touch. Set in config.yaml.",vcol(
      tier_c("Virtual machine",True,chip("Default",OK),"A fresh Tart VM or Apple container. The default, isolation: strict.",["Own kernel, disk and processes","One runner per VM under strict","Tart VMs boot behind Softnet"],["Apple containers can reach your LAN","Only two macOS VMs run at once"]),
      tier_c("Sandboxed",False,chip("Tasks",ACC),"A task runs on this Mac in a sandbox with its own home and temp folders.",["Writes are limited to listed folders","Cannot read ~/.ssh or the Keychains folder","No network unless hosts are listed"],["Shares the Mac's kernel: not a VM boundary","No iOS Simulator or login-Keychain signing"]),
      tier_c("None",False,chip("Unisolated",ERR),"Runs as your user with full access.",["Xcode, simulators and Keychain work as for you"],["Anything it runs can read your files"]),gap=10))
    jobs=cardc("CI jobs","",vcol(arow(T("Fleet-wide isolation:",13,500),[chip("not set (strict)",OK)]),arow(T("Project acme/web",13,500),[chip("shared",TX2)]),
      arow(vcol(T("runner_sandbox",13,500),T("Sandboxes each runner of a Linux guest that isn’t strict. They share the guest’s kernel.",11,400,TX2,fill=True),gap=2),[chip("Off",TX2)]),gap=6)
      +T("Unset means strict: each runner VM or container serves one job, whatever its origin. For an account with many repositories, only the top-level isolation: can loosen it.",12,400,TX2,fill=True)
      +T("Gitea, Forgejo and Bitbucket runners don’t deregister, so one can take a second job before it is deleted.",12,400,TX2,fill=True))
    prof=cardc("Sandbox profile","A task picks one with profile: and adds hosts with network:.",seg(["generic","node","xcode"],"generic")
      +vcol(vcol(T("Can write",12,600,TX2),T("‹run›/work · ‹run›/home · ‹run›/tmp",12,400,fill=True),gap=4),vcol(T("Cannot read",12,600,TX2),T("~/.ssh · ~/Library/Keychains",12,400,fill=True),T("Other tasks' folders",12),gap=4),gap=10)
      +T("Everything else your user can read, including your documents, stays readable.",12,400,TX2,fill=True)+sec("Network allow-list")+T("No network.",12,400,TX2)+status("The iOS Simulator and code signing with the login Keychain are not available.","warn"))
    eng=cardc("Sandbox engine","kinhin uses Anthropic's open-source sandbox-runtime (srt), a beta, to build the sandbox.",vcol(arow(T("srt",13,500),[T("0.0.83 ✓",13,400,TX2)]),arow(vcol(T("Node.js",13,500),T("Needs 22.12 or newer",11,400,TX2,fill=True),gap=2),[T("22.14 ✓",13,400,TX2)]),arow(T("ripgrep",13,500),[T("14.1 ✓",13,400,TX2)]),gap=6)+T("Sandboxes use Apple's Seatbelt, which Apple has deprecated but still ships.",12,400,TX2,fill=True))
    return (hdr("Isolation","How jobs and tasks are kept apart from your Mac and from each other.")+bannerc("warn","Only partly tested against hostile jobs. Tart VMs and Softnet are not, and some attacks on the sandbox succeed.")
      +tiers+jobs+prof+cardc("Shared toolchain cache","",T("Only for projects that turn share_cache on. Strict instances don't mount it; shared ones get a private copy, seeded read-only.",12,400,TX2,fill=True))+eng
      +cardc("Host (this Mac)","Tasks and routes that run directly on your Mac.",arow(T("legacy-script",13,500),[chip("Unisolated",ERR)])))
def draw_isolation():
    page("Isolation");clear_mine("Isolation",None)
    win("Isolation","Isolation · full page",isolation(),X0,0,"iso")

# ====================== DIAGNOSTICS ======================
def tabs_c(sel): return seg(["Health","Logs","Benchmarks","Containers","Tools","Isolation"],sel)
def drow_c(title,detail,ok=True,warn=""):
    return f'<Frame flex="row" w="fill" px={{10}} py={{8}} gap={{10}} items="start" rounded={{6}} bg="{BG}">{dotc(OK if ok else ERR,10)}{vcol(T(title,13,600,fill=True),T(detail,12,400,TX2,fill=True),T("⚠ "+warn,11,500,WARN,fill=True) if warn else "",gap=2)}</Frame>'
def hitem_c(outcome,oc,when,detail,btns=(),adv=""):
    return f'<Frame flex="col" w="fill" p={{10}} gap={{6}} rounded={{6}} bg="{BG}">{hrow(chip(outcome,oc),T(when,11,400,TX2,fill=True),gap=8)}{T(detail,12,400,fill=True)}{T(adv,11,400,TX2,fill=True) if adv else ""}{hrow(sp(),*btns,gap=8) if btns else ""}</Frame>'
def diag_health():
    health=cardc("Health","Checked 12:08 · probes run when you open Diagnostics",vcol(
      drow_c("Host","10 cores · 32 GB RAM · 210 GB free · Apple silicon"),drow_c("Tart (macOS VMs)","healthy · 0.31.0"),
      drow_c("Base image (macOS VMs)","tag ‘latest’ is mutable",True,"Pin a digest so rebuilds are reproducible."),
      drow_c("Apple container (Linux)","image not built yet (kinhin image prepare --container)",False,"container is ad-hoc signed and its data is on an external volume (/Volumes/Fast/container). Install Apple's signed package instead."),
      drow_c("Disk pressure","Only 8 GB free — spawns are held",False),drow_c("Capacity","6 VMs · 8 job slots — limited by memory"),
      drow_c("Storage · container_app_root","/Volumes/Slow/container — the volume does not have ownership enabled\nFix: run `sudo diskutil enableOwnership /Volumes/Slow`",False),
      drow_c("Docker Hub cache","running at 127.0.0.1:5000 ✓ · UNHEALTHY: 3 broken entries (pulls of them fail with unexpected EOF): blobs/ab12, blobs/cd34, blobs/ef56 (+1 more)",False),gap=6),sbtn("Re-check"))
    healing=cardc("Healing","Safe fixes run automatically; the rest wait for your approval.",status("Advisor: Claude Haiku")+sec("Waiting for your approval")
      +hitem_c("Needs approval",WARN,"2 min ago","Free 3.2 GB by removing 2 unused images.",(btn("Approve","p"),btn("Dismiss")),"Advisor's reasoning: disk pressure blocks new VMs; these images are unused for 30+ days.")
      +sec("Needs you")+hitem_c("Needs you",ERR,"12 min ago","Docker Desktop is not running — start it.",(btn("Dismiss"),))+sec("Recent")+hitem_c("Fixed",OK,"yesterday","Rebuilt a stale derived image for acme/web."))
    kc=cardc("Keychain access","",T("Restore this build's access to tokens saved by an earlier build. Click Always Allow on every prompt.",12,400,TX2,fill=True)+hrow(sbtn("Restore Keychain access"),fill=False))
    return hdr("Diagnostics","Health, logs, benchmarks and tools in one place.")+tabs_c("Health")+health+healing+kc
def logline_c(t,lvl,m,c): return vcol(hrow(T(t,11,400,TX2),T(lvl,11,700,c),gap=10,fill=False),T(m,12,400,c if c!=TX2 else TX,fill=True),gap=1)
def diag_logs():
    return (hdr("Diagnostics","")+tabs_c("Logs")+cardc("Logs","",wrapgrp(field("","Search logs (message, component, level)",ph=True,w=250),seg(["All","Info+","Warnings+","Errors"],"All"),chk(True,"Follow"),T("1,204 lines",11,400,TX2))
      +f'<Frame flex="col" w="fill" p={{12}} gap={{8}} rounded={{6}} bg="{BG}">{logline_c("12:04:11","INFO","runner vm-a1 started",TX2)}{logline_c("12:05:30","INFO","job acme/web build picked up",TX2)}{logline_c("12:07:02","WARN","forge poll slow (2.4s)",WARN)}{logline_c("12:08:40","ERROR","vm-b2: image not found: kinhin-linux — check the Linux image in Runtimes",ERR)}</Frame>'))
def diag_bench():
    def brow(n,a,b,c_): return f'<Frame flex="col" w="fill" px={{10}} py={{8}} gap={{4}} rounded={{6}} bg="{BG}">{T(n,13,600,fill=True)}{hrow(T("Tart "+a,12,400,TX2),T("Container "+b,12,400,TX2),T("Docker "+c_,12,400,TX2),gap=16,fill=False)}</Frame>'
    return (hdr("Diagnostics","")+tabs_c("Benchmarks")+cardc("Run a benchmark","Last run 2 hours ago: macOS boot 41 s, Linux boot 4 s.",wrapgrp(chk(True,"Boot"),chk(True,"Workload steps"),chk(False,"Toolchains"),gap=24)+hrow(seg(["Quick","Thorough"],"Quick"),sp(),btn("Run…","p"),btn("Cancel"),gap=8)+T("A thorough toolchains run takes 15–30 minutes or more. Running pauses the fleet if VMs are live.",11,400,WARNT,fill=True))
      +cardc("Boot comparison","Median of 3 runs",vcol(brow("Boot","41 s","4 s","6 s"),brow("Workload steps","2:10","1:05","1:12"),gap=6)))
def draw_diag():
    page("Diagnostics");clear_mine("Diagnostics",None)
    win(4,"Diagnostics · Health",diag_health(),X0,0,"health")
    win(4,"Diagnostics · Logs",diag_logs(),X0+800,0,"logs")
    win(4,"Diagnostics · Benchmarks",diag_bench(),X0+800,1500,"bench")

# ====================== SETTINGS ======================
def srow_s(l,ctl,sub=""): return arow(vcol(T(l,13,500,fill=True),T(sub,11,400,TX2,fill=True) if sub else "",gap=2),[ctl])
def settings():
    tel=cardc("Telemetry","Send metrics and traces to your own collector",vcol(srow_s("Send telemetry",toggle(True),"Telemetry is on, exporting metrics, traces."),srow_s("Exported by",T("the daemon",13,400,TX2)),srow_s("Prometheus URL",T("http://127.0.0.1:9464/metrics",13,400,TX2)),gap=6)
      +wrapgrp(field("Prometheus address","127.0.0.1:9464",w=240),sbtn("Save"),sbtn("Refresh"),gap=8,align="end")+status("No export problems reported.")+status("Set OTEL_EXPORTER_OTLP_HEADERS for authenticated endpoints; a port-only value binds to localhost."))
    alerts=cardc("Alerts","Webhooks for failures and healing events",vcol(srow_s("Send alerts",toggle(True)),arow(vcol(nm("slack-ops"),T("hooks.slack.com · warning+ · all events",11,400,TX2,fill=True),gap=2),[sbtn("Test"),sbtn("Edit"),sbtn("Remove")]),gap=6)+wrapgrp(sbtn("Add webhook…"),sbtn("Refresh"))+status("Webhook URLs are kept in config.yaml without their path. Tokens go in the Keychain."))
    return (hdr("Settings")
      +cardc("Launch","",vcol(arow(vcol(T("Show at launch",13,500),T("Window only hides the menu bar item and quits when you close the window.",11,400,TX2,fill=True),gap=2),[seg(["Window + menu bar","Window only","Menu bar only"],"Window + menu bar")]),srow_s("Launch kinhin at login",toggle(True)),srow_s("Start the fleet when kinhin opens",toggle(True)),gap=6)+status("Applies to the installed kinhin.app — no effect while running from swift run."))
      +cardc("Updates","",srow_s("kinhin 0.9.2 — last checked today 09:10",btn("Check for Updates…"),"Update available — kinhin 0.9.3 (you have 0.9.2)."))
      +cardc("Files","Everything here is saved in config.yaml — open it for settings that have no control.",vcol(srow_s("config.yaml",sbtn("Open config file")),srow_s("Logs",sbtn("Open logs folder")),gap=6))
      +tel+alerts
      +bannerc("warn","Stale daemon LaunchAgent: its binary is missing — run `kinhin daemon uninstall`.")
      +cardc("Daemon mode","Run the fleet inside this app, or in a background LaunchAgent that survives restarts.",vcol(srow_s("Installed",T("Yes",13,400,TX2)),srow_s("Running",T("Serving the fleet",13,400,TX2)),gap=6)+hrow(btn("Uninstall daemon…"),gap=10,fill=False))
      +cardc("Reset","",srow_s("Reset kinhin…",btn("Reset kinhin…","x"),"Erase credentials, the daemon, or everything. Three confirmations."))
      +cardc("Feedback","",wrapgrp(btn("Report an issue"),T("Opens a GitHub issue in your browser.",11,400,TX2)))
      +cardc("Support kinhin","kinhin is free and built by one developer.",wrapgrp(btn("Support kinhin…"),status("Opens the same sheet as the sidebar star."))))
def draw_settings():
    page("Settings");clear_mine("Settings",None)
    win(5,"Settings · full page",settings(),X0,0,"settings")

# ====================== SETUP WIZARD ======================
def wiz_c(step,title,sub,body,blocker="",cont="Continue",back=True,w=650):
    prog=wrapgrp(*[chip(f"{i}",ACC if i==step else TX2,solid=(i==step)) for i in (1,2,3)],T(f"Step {step} of 3 — {title}",13,600),gap=8)
    foot=vcol(T(blocker,11,400,WARNT,fill=True) if blocker else "",hrow(sbtn("Skip for now") if step<3 else "",sbtn("Open config.yaml"),gap=8,fill=False),hrow(sp(),btn("Back") if back else "",btn(cont,"p"),gap=10),gap=8)
    fn=f"Setup · step {step}{SUFFIX}";mine.append(fn)
    return f'<Frame name="{fn}" flex="col" w={{{w}}} p={{24}} gap={{16}} bg="{BG}" rounded={{10}} stroke="{BOR}">{prog}{T(title,22,700,fill=True)}{T(sub,13,400,TX2,fill=True)}{body}{foot}</Frame>'
def draw_setup():
    page("Setup & Menu");clear_mine("Setup & Menu",None)
    W2=602  # 650 - 2 x 24 padding
    s1=vcol(T("Where does your code live?",13,600),wrapgrp(forgechip_c("GitHub",True),forgechip_c("GitLab",False),forgechip_c("Gitea",False),forgechip_c("Forgejo",False),forgechip_c("Buildkite",False,"Experimental"),forgechip_c("Azure DevOps",False,"Experimental"),forgechip_c("Bitbucket",False,"Experimental"),maxw=W2,gap=8),
      cardc("GitHub","Not connected yet.",wrapgrp(field("Server address","github.com (optional)",ph=True,w=260),field("Access token","",secure=True,w=240),maxw=W2-32,align="end")+hrow(btn("Connect","p"),fill=False)+combo("Repository or org","Connect first to choose a repository",w=380)+status("Not connected yet.","warn")),gap=12)
    render(wiz_c(1,"Connect your code","Pick every forge kinhin should serve and paste a token. It stays in your Keychain.",s1,"Connect GitHub and choose a repository, project or group (step 1).",back=False),X0,0,"w1")
    s2=cardc("macOS jobs (optional)","Run macOS workflows in disposable virtual machines powered by tart. Skip this if you only need Linux jobs.",vcol(arow(vcol(T("tart",13,500),T("not installed",11,400,TX2),gap=2),[btn("Install…")],maxw=W2-52),arow(vcol(T("Base image",13,500),T("needs tart first",11,400,TX2),gap=2),[btn("Prepare image")],maxw=W2-52),gap=6)+status("Prepare takes 20–60 min and downloads about 60 GB."))+cardc("Linux jobs (optional)","Pick where Linux jobs run.",hrow(btn("Choose a Linux runtime…"),fill=False))
    render(wiz_c(2,"Get this Mac ready","Install what you need to run jobs. You can add more later in Runtimes.",s2,"Set up something to run jobs on (step 2)."),X0+700,0,"w2")
    s3=cardc("Review","",code("Serving:\n  • acme @ github.com — GitHub\nRuns on: Apple container (Linux)\nImage: still being prepared (about 60 GB)\nCapacity: apple container 100%\n\nStill needed:\n  • nothing"))+arow(T("Start the fleet automatically whenever kinhin opens",13,500,fill=True),[toggle(True)],maxw=W2-20)
    render(wiz_c(3,"Review & Start","Check the summary, then start. Change any of it later in Accounts and Runtimes.",s3,cont="Start fleet"),X0,900,"w3")

# ====================== COMPONENTS ======================
def draw_components():
    page("Components");clear_mine("Components",None)
    row_inst=inst_c("vm-b1-with-a-very-long-instance-name","busy","pool big · acme/api · 2 jobs: test, lint · CPU 80% · RAM 2/4 GB",True)
    row_q=qrow_c("4","e2e","acme/web","macOS (Tart)","waiting 2m","≈ 1m 18s left",pinned=True)
    row_j=jrow_c("build — acme/web","runner-a1 · busy",eta="≈ 48s left")
    hd=hdr("Page header","Title, subtitle, then the controls on their own line.",btn("Secondary"),btn("Primary","p"))
    grp=wrapgrp(field("Field","value",w=200),stepper("Stepper",2),stepper("Stepper with hint",1,"Applies on Apply"),combo("Combo","Linux (Apple container)",w=240),gap=16)
    trow=arow(vcol(nm("weekly-release-notes"),T("Mondays at 09:00 · America/New_York",11,400,TX2,fill=True),gap=2),[iso("vm"),chip("succeeded",OK),sbtn("Run now")])
    def col(t,*a): return cardc(t,"",vcol(*a,gap=8))
    rules=cardc("Window classes and the size rules","",vcol(
      T("Regular: window 860 and up · sidebar 200 (or 52 when the user folds it, Cmd-Opt-S) · content about 610–704",12,400,TX2,fill=True),
      T("Compact: window 650–859 · sidebar forced to the 52pt icon rail · content about 550–704 · the toggle is disabled",12,400,TX2,fill=True),
      T("Minimum 650 × 480 · default 1000 × 680, clamped to the screen · sheets are at most 600 wide · cards are fill, max 680",12,400,TX2,fill=True),
      T("Names are one line with middle truncation; controls keep their natural size; a row that doesn't fit moves its trailing items to a second line; groups of fields and steppers wrap.",12,400,TX2,fill=True),gap=6))
    body=hdr("Compact components (650)")+col("Page header",hd)+col("Instance row (one line when it fits, trailing items below when not)",row_inst,inst_c("vm-a2","warm","ready to claim"))+col("Queue row",row_q)+col("Current-job row",row_j)+col("Table row",trow)+col("Form-field group (wraps)",grp)+rules
    fn="Compact components"+SUFFIX;mine.append(fn)
    render(f'<Frame name="{fn}" flex="col" w={{650}} p={{24}} gap={{14}} bg="{BG}" rounded={{10}}>{body}</Frame>',1100,0,"components")

# ====================== SHEETS (the three that were wider than 600) ======================
def draw_sheets():
    from sheets_wide import linux_chooser,test_workflow,make_video
    page("Sheets")
    # Sheets stay on the page at their old positions; only these three change width, so they are replaced in place.
    lib._remove("Sheets",'(c)=>["Linux runtime chooser","Test workflow","Make a video"].includes(c.name)')
    render(linux_chooser(),0,2200,"linux");render(test_workflow(),0,4350,"wf");render(make_video(),700,4350,"video")

# ---------- post: icons and rail heights ----------
POST_JS=r"""
const names=['server.rack','clock','cpu','person.2','wrench.and.screwdriver','lock.shield','stethoscope','gearshape','star.fill'];
const src={};
function walk(n,f){f(n);(n.children||[]).forEach(c=>walk(c,f));}
figma.root.children.forEach(p=>walk(p,n=>{ if(n.name&&n.name.startsWith('Icon: ')&&!n.name.includes('Rail')){const k=n.name.slice(6); if(!src[k]) src[k]=n;} }));
let filled=0,rails=0,miss=[];
figma.root.children.forEach(p=>walk(p,n=>{
  if(n.name&&n.name.startsWith('Rail icon: ')&&n.children.length===0){
    const k=n.name.slice(11); const s=src[k]; if(!s){miss.push(k);return;}
    const c=s.clone(); n.appendChild(c); c.x=0;c.y=0; filled++;
  }
  if(n.name==='Sidebar (icon rail)'&&n.parent&&n.parent.name.endsWith(' · Compact 650')){ n.resize(n.width,n.parent.height); rails++; }
}));
return {filled,rails,miss,have:Object.keys(src)};
"""
def post():
    r=lib._call(["eval","--args",json.dumps({"code":POST_JS}),"--json"]);print(r.stdout[-600:],r.stderr[-300:])

ALL={"fleet":draw_fleet,"tasks":draw_tasks,"runtimes":draw_runtimes,"accounts":draw_accounts,"toolchains":draw_toolchains,"isolation":draw_isolation,"diagnostics":draw_diag,"settings":draw_settings,"setup":draw_setup,"components":draw_components,"sheets":draw_sheets}
if __name__=="__main__":
    args=sys.argv[1:] or list(ALL)
    for a in args:
        if a=="post": post()
        else: ALL[a]()
