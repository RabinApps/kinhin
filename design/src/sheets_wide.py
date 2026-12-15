"""The three sheets that used to be wider than the smallest window (700, 640, 620). A sheet is at most 600pt wide, so
it fits inside a 650pt window. Shared by sheets.py (initial draw) and compact.py (redraws them in place)."""
import sys;sys.path.insert(0,".")
from lib import *
def W(s,size=13,w=400,c=None): return T(s,size,w,c,fill=True)
SHEET_MAX=600
def opt(n,sm,pre,inst,mat):
    # three options share the 560pt body: 3 x 176 + 2 x 16 gap
    return f'<Frame flex="col" w={{176}} p={{12}} gap={{6}} rounded={{8}} bg="{BG}" stroke="{BOR}">{hrow(W(n,13,700),maturity(mat) if mat else "")}{W(sm,11,400,TX2)}{W(pre,11,400,TX2)}{chip("installed ✓",OK) if inst else ""}{btn("Start install","p")}</Frame>'
def linux_chooser():
    return sheet("Linux runtime chooser","Choose a Linux runtime",hrow(opt("Apple container","Fast native Linux VMs","Needs macOS 15+ and the container tool",False,"Untested"),opt("Docker","Widest compatibility","Needs Docker Desktop",True,"Untested"),opt("Tart (Linux VM)","Reuses tart","Needs tart",False,""),gap=16,items="start"),w=SHEET_MAX,footer=hrow(sp(),btn("Cancel")))
def test_workflow():
    return sheet("Test workflow","Test a workflow",hrow(btn("Choose Workflow File…"),W(".github/workflows/ci.yml",12,400,TX2))+combo("Job","All jobs",w=200)+row("build","✓ 0:41")+row("test","running"),w=SHEET_MAX,footer=hrow(sbtn("Run Workflow"),sp(),btn("Cancel"),btn("Done","p")))
def make_video():
    return sheet("Make a video","Make a video",hrow(btn("Choose Repository…"),W("~/Projects/kinhin",12,400,TX2))+combo("Video","launch",w=240)+hrow(field("","New video name (default: launch)",ph=True,w=300),sbtn("New Video"))+hrow(chk(True,"Fast preview"),btn("Build","p"),status("Done.","ok"),sbtn("Show in Finder"),gap=12)+field("Search free music (CC0 and public domain)","",w=420)+status("Builds run in a container; the first build downloads the video image."),w=SHEET_MAX,footer=hrow(sp(),btn("OK","p")))
