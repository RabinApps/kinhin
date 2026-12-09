import sys;sys.path.insert(0,".")
from lib import *
# Isolation page: tiers, defaults, sandbox profile, shared cache, engine, host mode.
def tier(name,sel,badge,line,yes,no,w=232,warn=False):
    ring=f'<Frame w={{16}} h={{16}} rounded={{8}} bg="{ACCT if sel else SURF}" stroke="{ACCT if sel else BOR}"/>'
    ys="".join(hrow(T("✓",12,700,OK),T(t,12,400,fill=True),gap=6) for t in yes)
    ns="".join(hrow(T("–",12,700,TX2),T(t,12,400,TX2,fill=True),gap=6) for t in no)
    return (f'<Frame flex="col" w={{{w}}} p={{16}} gap={{10}} rounded={{10}} bg="{SURF}" stroke="{ACC if sel else BOR}">'
            f'{hrow(ring,T(name,13,700),sp(),badge)}{T(line,12,400,TX2,fill=True)}{ys}{ns}</Frame>')
tiers=card("Isolation level","What a task can see and touch. Pick a default; each project, route and task can override it.",
  hrow(tier("VM per task",True,chip("Strongest",OK),"A fresh Tart VM or Apple container per task, deleted afterwards.",
        ["Own kernel, disk, network and processes","Reads the toolchain from a read-only base image","Softnet blocks other VMs and your LAN"],["Mac allows 2 macOS VMs at once"]),
       tier("Sandboxed",False,chip("Dense",ACC),"Your Mac or a guest runs the task in a sandbox with its own home and temp folder.",
        ["Writes only its own work folder","Cannot read ~/.ssh, Keychain or other tasks","Network limited to an allow-list"],["Shares the Mac's kernel: not a VM boundary"]),
       tier("None",False,chip("Unisolated",ERR),"Runs as your user with full access. Needs explicit consent per route.",
        ["Xcode, simulators and Keychain just work"],["Anything the task runs can read your files"]),gap=12,items="start"))
defaults=card("Defaults by source","The strictest rule that matches wins.",
  row("Pull requests from forks",hrow(chip("VM per task",OK),chip("locked",TX2),fill=False,gap=6),"Untrusted code")
 +row("Jobs from an unknown origin",hrow(chip("VM per task",OK),chip("locked",TX2),fill=False,gap=6),"Includes GitHub scale-set, Gitea and Forgejo jobs")
 +row("Trusted repositories",combo("","VM per task",w=180),"Your own repos and organizations")
 +row("Scheduled tasks",combo("","Sandboxed",w=180))
 +row("Agent tasks",combo("","Sandboxed",w=180)))
prof=card("Sandbox profile","What a sandboxed task may do. Profiles are starting points; add paths per task.",
  seg(["generic","node","xcode"],"xcode")
 +hrow(vcol(T("Can write",11,600,TX2),T("Its work folder · its own home and temp",12),T("~/Library/Developer/Xcode/DerivedData",12),T("Not available: iOS Simulator, code signing with the login Keychain",12,400,TX2),gap=4),
       vcol(T("Cannot read",11,600,TX2),T("~/.ssh · ~/Library/Keychains",12),T("Other tasks' folders · the daemon socket",12),T("Your documents and downloads",12),gap=4),gap=24,items="start")
 +T("Network allow-list",11,600,TX2)
 +row("github.com",sbtn("Remove"))+row("*.apple.com",sbtn("Remove"))+row("registry.npmjs.org",sbtn("Remove"))
 +hrow(field("","Add a domain, for example api.example.com",ph=True,w=320),sbtn("Add"),gap=8)
 +status("Everything not listed is blocked. Signing identities are not available to sandboxed tasks unless you add the Keychain item for this task.","warn"))
cache=card("Shared toolchain cache","Speeds up installs. Tasks get a private writable copy; they cannot change the shared one.",
  seg(["Off","Read-only seed + private copy"],"Read-only seed + private copy")
 +row("Updated by","Trusted tasks only","Fork PRs and unknown origins never write to it")
 +row("Size",hrow(T("3.4 GB",13,400,TX2),sbtn("Clear cache"),fill=False,gap=10)))
eng=card("Sandbox engine","kinhin uses Anthropic's open-source sandbox-runtime (srt) to build the sandbox.",
  row("srt","0.0.83 ✓","Pinned · Beta research preview, its settings may change")+row("Node.js","22.14 ✓","Needs 22.12 or newer")+row("ripgrep","14.1 ✓")
 +status("Sandboxes use Apple's Seatbelt, which Apple has deprecated but still ships.","info"))
engmiss=card("Sandbox engine","",banner("warn","Sandboxed tasks can't start: Node.js 22.12 or newer is missing.",hrow(sbtn("Copy command"),btn("Install Node","p"),fill=False)))
host=card("Host (this Mac)","Tasks and routes that run directly on your Mac.",
  row("Sandbox host tasks",toggle(True),"On by default. Turn off per route with isolation: none and consent.")
 +banner("info","3 existing host routes ran in check-only mode. The sandbox would have blocked writes to ~/Library/Preferences. See which",sbtn("Review"))
 +row("legacy-script",hrow(iso("none"),sbtn("Move to sandbox"),fill=False,gap=6)))
body=head("Isolation","How tasks are kept apart from your Mac and from each other.")+tiers+defaults+prof+cache+eng+host
page("Isolation");clear("Isolation")
render(window("Isolation","Isolation · full page",body,h=2120),0,0,"isolation")
miss=head("Isolation","")+engmiss
render(window("Isolation","Isolation · engine missing",miss,h=360),1100,0,"engmiss")
conf=head("Isolation","Unsaved change")+card("Isolation level","",T("Moving Trusted repositories from VM per task to Sandboxed lowers the boundary from a separate kernel to a sandbox on this Mac.",13,400,fill=True)
 +hrow(btn("Cancel"),btn("Use Sandboxed","p"),fill=False,gap=8))
render(window("Isolation","Isolation · confirm lowering",conf,h=360),1100,450,"conf")
