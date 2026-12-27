import sys;sys.path.insert(0,".")
from lib import *
PH={"busy":("▶",OK),"warm":("◆",WARN),"ready":("✓",OK),"booting":("…",ACC),"cloning":("…",ACC),"registering":("…",ACC),"deleting":("×",TX2),"failed":("⚠",ERR)}
def inst(name,ph,detail,pipeline=False,err=False):
    g,c=PH[ph]
    d=T(detail,11,400,ERR if err else TX2)
    right=(sbtn("Pipeline") if pipeline else "")+sbtn("Delete")
    return f'<Frame flex="row" w="fill" px={{10}} py={{7}} gap={{10}} items="center" rounded={{6}} bg="{BG}">{T(g,13,700,c)}{T(name,13,500)}{T(ph,11,600,c)}{d}{sp()}{right}</Frame>'
def lane(name,color,cnt,rows,extra=""):
    return card(name,cnt,vcol(*rows,gap=6),dotc(color,10)+extra)
def modebadge(s): return f'<Frame flex="row" px={{8}} py={{3}} rounded={{6}} bg="{SIDE}" stroke="{BOR}">{T(s,11,500,TX2)}</Frame>'
def header(state,sc,mode,btns,sub=""):
    return head("Fleet",sub,hrow(chip(state,sc),modebadge(mode),sp(),*btns,fill=False,gap=8))
STATUSLINES=vcol(T("Queue 3 · Desired 4 · Cap 6 · 8 job slots",13,500),status("Queue age 42s · checking every 15s"),status("Host CPU 34% · RAM 21 / 64 GB"),status("↳ queued: acme/api ×2, acme/web ×1"),status("▶ running: acme/api ×1, acme/web ×2"),gap=3)
def qrow(rank,name,repo,pool,age,eta="",pinned=False,act=True):
    left=vcol(hrow(T(name,13,500,fill=True),T(eta,11,400,TX2) if eta else "",gap=6),T(repo,11,400,TX2,fill=True),gap=2)
    num=f'<Frame flex="row" w={{24}} justify="end">{T("▲" if pinned else rank,13,600,ACCT if pinned else TX2)}</Frame>'
    tag=chip("Next",ACC,solid=True) if pinned else ""
    btn_=(sbtn("Clear") if pinned else sbtn("Run next")) if act else ""
    bg=ACC+"1A" if pinned else BG
    return f'<Frame flex="row" w="fill" px={{10}} py={{8}} items="center" gap={{10}} rounded={{6}} bg="{bg}">{num}{left}{tag}{chip(pool,ACC)}{T(age,11,400,TX2)}{btn_}</Frame>'
QJOBS=[("1","build","acme/web","macOS (Tart)","waiting 6m","≈ 1m 18s left"),("2","test","acme/api","Linux (Apple container)","waiting 4m","≈ 1m 18s left"),("3","lint","acme/api","Linux (Apple container)","waiting 4m","≈ 1m 18s left"),("4","e2e","acme/web","macOS (Tart)","waiting 2m","≈ 1m 18s left"),("5","deploy","acme/infra","Docker","waiting 40s","≈ 1m 18s left")]
def qpin(order,name,repo,pool,age,eta="",lifted=False):
    """A pinned row in the priority list: a drag handle, its place (▲1, ▲2) and Clear."""
    left=vcol(hrow(T(name,13,500,fill=True),T(eta,11,400,TX2) if eta else "",gap=6),T(repo,11,400,TX2,fill=True),gap=2)
    handle=T("≡",15,600,TX2)
    num=f'<Frame flex="row" w={{28}} justify="end">{T("▲"+str(order),13,600,ACCT)}</Frame>'
    stroke=f' stroke="{ACC}"' if lifted else ""
    op=' opacity={0.85}' if lifted else ""
    return f'<Frame flex="row" w="fill" px={{10}} py={{8}} items="center" gap={{10}} rounded={{6}} bg="{ACC+"1A"}"{stroke}{op}>{handle}{num}{left}{chip("Next",ACC,solid=True)}{chip(pool,ACC)}{T(age,11,400,TX2)}{sbtn("Clear")}</Frame>'
def dropline(): return f'<Frame w="fill" h={{3}} rounded={{2}} bg="{ACC}"/>'
def qlist(rows,more=0,pin=None,note=""):
    body=[qrow(*r) for r in rows]
    if pin is not None:  # the pinned job moves to the top; the rest keep their order
        j=rows[pin]; body=[qrow(j[0],j[1],j[2],j[3],j[4],j[5] if len(j)>5 else "",pinned=True)]+[qrow(*r) for i,r in enumerate(rows) if i!=pin]
    if note: body.append(status(note,"warn"))
    if more: body.append(T(f"and {more} more — kinhin queue lists all",11,400,TX2))
    return vcol(*body,gap=6)
def tail0(daemon,forge): return forge if not daemon else ""
def queued(daemon=False,state="list",de=False):
    forge=row("GitHub · acme",hrow(sbtn("Requeue"),sbtn("Skip"),fill=False),"3 queued")+row("GitLab · group/x",hrow(sbtn("Requeue"),sbtn("Skip"),fill=False),"0 queued")
    if state=="empty":
        return card("Queued work","Oldest first",T("No jobs queued.",13,400,TX2))
    if state=="de":
        rows=[("1","Bauen und Testen der Release-Pakete","acme/mobile-app-ios-und-android","Linux (Apple container)","wartet seit 6 Min.","≈ 1m 18s übrig"),("2","Integrationstests","acme/api","macOS (Tart)","wartet seit 4 Min.","≈ 1m 18s übrig")]
        return card("Wartende Jobs","Älteste zuerst · 14 insgesamt",qlist(rows,more=12).replace("and 12 more — kinhin queue lists all","und 12 weitere — kinhin queue zeigt alle"))
    if state=="stale":
        return card("Queued work","Oldest first · last checked 3m ago",qlist(QJOBS[:2])+status("Couldn't reach GitHub · acme — showing the last result.","warn"))
    if state=="pinned":
        return card("Queued work","Oldest first · 1 pinned · 5 queued",qlist(QJOBS,pin=3)+status("Pinned jobs get priority for the next free VM slot when their runtime can take one. The forge still picks which job a runner takes.")+tail0(daemon,forge))
    if state in ("pinned-order","dragging"):
        drag=state=="dragging"
        e2e=("e2e","acme/web","macOS (Tart)","waiting 2m","≈ 1m 18s left"); deploy=("deploy","acme/infra","Docker","waiting 40s","≈ 1m 18s left")
        pins=([dropline()] if drag else [])+[qpin(1,*e2e)]+[qpin(2,*deploy,lifted=drag)]
        rest=[qrow(*r) for r in QJOBS[:3]]
        hint=status("Drag pinned jobs to set which runtime gets priority for the next free VM. The forge still picks which job a runner takes.")
        sub="Oldest first · 2 pinned · 5 queued"
        return card("Queued work",sub,vcol(*pins,*rest,hint,gap=6)+tail0(daemon,forge))
    if state=="pin-error":
        return card("Queued work","Oldest first · 5 queued",qlist(QJOBS,note="Couldn't pin e2e — it is no longer queued.")+tail0(daemon,forge))
    more=12 if state=="long" else 0
    tail=status("Requeue and Skip need forge access, which the daemon does not give the app. Use kinhin requeue or kinhin skip, or switch to the in-process engine.","warn") if daemon else forge
    sub=("Oldest first · 17 queued" if more else "Oldest first · 5 queued")
    return card("Queued work",sub,qlist(QJOBS,more=more)+tail)
def jrow(l,loc,label="View job",eta=""):
    """One Current jobs row: title with ETA, then location and a View job button."""
    title=hrow(T(l,13,500),T(eta,11,400,TX2) if eta else "",gap=6,fill=False)
    left=vcol(title,gap=2,fill=False)
    right=hrow(T(loc,13,400,TX2),sbtn(label),gap=8,fill=False)
    return f'<Frame flex="row" w="fill" px={{10}} py={{8}} items="center" gap={{8}} rounded={{6}} bg="{BG}">{left}{sp()}{right}</Frame>'
def jobs(de=False):
    if de:
        return card("Aktuelle Jobs","",vcol(jrow("build — acme/web","runner-a1 · beschäftigt",label="Job ansehen",eta="≈ 48s übrig"),jrow("test — acme/api","vm-b1 · Runner 1 · beschäftigt",label="Job ansehen",eta="≈ 1m 5s übrig"),jrow("Job läuft","kinhin-3 · beschäftigt",label="Job ansehen"),gap=6))
    # Every row is a busy VM, and a busy VM always opens its pipeline (FleetDiagramModel.opensPipeline), so every row has the button.
    return card("Current jobs","",vcol(jrow("build — acme/web","runner-a1 · busy",eta="≈ 48s left"),jrow("test — acme/api","vm-b1 · runner 1 · busy",eta="≈ 1m 5s left"),jrow("lint — acme/api","vm-b1 · runner 2 · busy",eta="≈ 40s left"),jrow("Running a job","kinhin-3 · busy"),gap=6))
def running(daemon):
    c=header("Running",OK,"background daemon" if daemon else "in-process engine",[btn("Pause"),btn("Stop")])
    c+=banner("warn","Disk is almost full — new VMs are held until space frees up.",sbtn("Dismiss"))
    c+=banner("error","Couldn't apply your last settings change: config.yaml: max_runners must be ≥ min_runners.")
    if daemon: c+=banner("warn","Stale daemon LaunchAgent: its binary is missing — run `kinhin daemon uninstall`.")
    c+=card("","",STATUSLINES)
    c+=status("Baking image for acme/api (go@1.22.5), using base meanwhile.")
    c+=lane("macOS (Tart)",TART,"3 instances · cap 2",[inst("vm-a1","busy","acme/web · build · CPU 120% · RAM 3.2/8 GB",True),inst("vm-a2","warm","ready to claim"),inst("vm-a3","booting","cloning image…")])
    c+=lane("Linux (Apple container)",CONT,"2 instances · cap 4",[inst("vm-b1","busy","pool big · acme/api · 2 jobs: test, lint · CPU 80% · RAM 2/4 GB",True),inst("vm-b2","failed","⚠︎ image not found: kinhin-linux",err=True)])
    c+=lane("Docker",DOCK,"idle",[],"")
    c+=jobs()+queued(daemon)
    return c
if __name__=="__main__":
    page("Fleet");clear("Fleet")
    render(window(0,"Fleet · Running (in-process)",running(False),h=1500),0,0,"run")
    render(window(0,"Fleet · Running (daemon)",running(True),h=1560),1100,0,"daemon")
    paused=header("Paused",WARN,"in-process engine",[btn("Stop"),btn("Resume","p")])+status("Auto-resume is on — the engine resumes on its own once the queue is empty.")+card("","",vcol(T("Queue 0 · Desired 0 · Cap 6 · 8 job slots",13,500),gap=3))+lane("macOS (Tart)",TART,"1 instance · cap 2",[inst("vm-a2","warm","ready to claim")])+card("Current jobs","",T("No jobs running.",13,400,TX2))
    render(window(0,"Fleet · Paused",paused,h=620),0,1650,"paused")
    stopped=header("Stopped",TX2,"in-process engine",[btn("Start","p")])+card("","",T("Fleet is stopped. Start it to pick up queued jobs.",13,400,TX2))+card("Runtimes","",T("No runtimes — the fleet is idle.",13,400,TX2))
    render(window(0,"Fleet · Stopped",stopped,h=420),1100,1650,"stopped")
    unreach=header("Not responding",ERR,"background daemon",[btn("Stop"),btn("Start","p")])+banner("error","Fleet not responding — the daemon socket did not answer within 5s.")+card("Runtimes","",T("Fleet not responding — check the daemon in Settings → Daemon.",13,400,TX2),"")
    render(window(0,"Fleet · Not responding",unreach,h=420),0,2300,"unreach")
    setup=header("Needs setup",WARN,"—",[btn("Set up…","p")])+card("","",T("Needs setup — finish the first-run wizard to connect a forge and choose where jobs run.",13,400,TX2))
    render(window(0,"Fleet · Needs setup",setup,h=420),1100,2300,"setup")
    # starting / stopping in-flight
    inflight=header("Stopping…",WARN,"in-process engine",[btn("Stopping…"),btn("Pause")])+card("","",T("Stopping the fleet… (controls disabled)",13,400,TX2))
    render(window(0,"Fleet · In-flight",inflight,h=360),0,2850,"inflight")
