import sys;sys.path.insert(0,".")
from lib import *
# Isolation page: levels, CI jobs and their overrides, sandbox profile, shared cache, engine, host.
def tier(name,sel,badge,line,yes,no,w=232):
    ring=f'<Frame w={{16}} h={{16}} rounded={{8}} bg="{ACCT if sel else SURF}" stroke="{ACCT if sel else BOR}"/>'
    ys="".join(hrow(T("✓",12,700,OK),T(t,12,400,fill=True),gap=8,items="start") for t in yes)
    ns="".join(hrow(T("–",12,700,TX2),T(t,12,400,TX2,fill=True),gap=8,items="start") for t in no)
    return (f'<Frame flex="col" w={{{w}}} p={{16}} gap={{8}} rounded={{12}} bg="{SURF}" stroke="{ACC if sel else BOR}">'
            f'{hrow(ring,T(name,13,700),sp(),badge)}{T(line,12,400,TX2,fill=True)}{ys}{ns}</Frame>')
tiers=card("Isolation level","What a job or task can see and touch. Set in config.yaml.",
  hrow(tier("Virtual machine",True,chip("Default",OK),"A fresh Tart VM or Apple container. The default, isolation: strict.",
        ["Own kernel, disk and processes","One runner per VM under strict","Tart VMs boot behind Softnet"],
        ["Apple containers can reach your LAN","Only two macOS VMs run at once"]),
       tier("Sandboxed",False,chip("Tasks",ACC),"A task runs on this Mac in a sandbox with its own home and temp folders.",
        ["Writes are limited to listed folders","Cannot read your home folder or other volumes","No network unless hosts are listed"],
        ["Shares the Mac's kernel: not a VM boundary","No iOS Simulator or login-Keychain signing"]),
       tier("None",False,chip("Unisolated",ERR),"Runs as your user with full access.",
        ["Xcode, simulators and Keychain work as for you"],["Anything it runs can read your files"]),gap=8,items="start"))
jobs=card("CI jobs","",
  row("Fleet-wide isolation:",chip("not set (strict)",OK))
 +row("Project acme/web",chip("shared",TX2))
 +row("runner_sandbox",chip("Off",TX2),"Sandboxes each runner of a Linux guest that isn’t strict. They share the guest’s kernel.")
 +T("Unset means strict: each runner VM or container serves one job, whatever its origin. For an account with many repositories, only the top-level isolation: can loosen it.",12,400,TX2,fill=True)
 +T("Gitea, Forgejo and Bitbucket runners don’t deregister, so one can take a second job before it is deleted.",12,400,TX2,fill=True))
prof=card("Sandbox profile","A task picks one with profile:, and adds hosts with network: and paths with allow_read:.",
  seg(["generic","node","xcode"],"generic")
 +hrow(vcol(T("Can write",12,600,TX2),T("‹run›/work · ‹run›/home · ‹run›/tmp",12),gap=4),
       vcol(T("Cannot read",12,600,TX2),T("/Users · /Volumes · /private/tmp · /private/var/folders",12),T("Other tasks' folders",12),gap=4),gap=24,items="start")
 +T("The run’s own folder, its tools and what allow_read: names can still be read.",12,400,TX2,fill=True)
 +T("Network allow-list",12,600,TX2)+T("No network.",12,400,TX2)
 +status("The iOS Simulator and code signing with the login Keychain are not available.","warn"))
cache=card("Shared toolchain cache","",T("Only for projects that turn share_cache on. Strict instances don't mount it; shared ones get a private copy, seeded read-only.",12,400,TX2,fill=True))
eng=card("Sandbox engine","kinhin uses Anthropic's open-source sandbox-runtime (srt), a beta, to build the sandbox.",
  row("srt","0.0.83 ✓")+row("Node.js","22.14 ✓","Needs 22.12 or newer")+row("ripgrep","14.1 ✓")
 +T("Sandboxes use Apple's Seatbelt, which Apple has deprecated but still ships.",12,400,TX2,fill=True))
host=card("Host (this Mac)","Tasks and routes that run directly on your Mac.",row("legacy-script",chip("Unisolated",ERR)))
BLOCKS=[head("Isolation","How jobs and tasks are kept apart from your Mac and from each other."),
  banner("warn","Only partly tested against hostile jobs. Tart VMs and Softnet are not, and some attacks on the sandbox succeed."),
  tiers,jobs,prof,cache,eng,host]
if __name__=="__main__":
    page("Isolation");clear("Isolation")
    render(window("Isolation","Isolation · full page","".join(BLOCKS),h=1700),0,0,"isolation")
    miss=head("Isolation","")+card("Sandbox engine","",banner("warn","Sandboxed tasks can't start until everything below is installed.",sbtn("Copy command")))
    render(window("Isolation","Isolation · engine missing",miss,h=360),1100,0,"engmiss")
