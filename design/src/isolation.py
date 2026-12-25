import sys;sys.path.insert(0,".")
import lib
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
        ["Own kernel, disk and processes","One runner per VM by default","Tart VMs boot behind Softnet"],
        ["Apple containers can reach your LAN","Only two macOS VMs run at once"]),
       tier("Sandboxed",False,chip("Tasks",ACC),"A task runs on this Mac in a sandbox with its own home and temp folders.",
        ["Writes are limited to listed folders","Cannot read your home folder or other volumes","No network unless hosts are listed"],
        ["Shares the Mac's kernel: not a VM boundary","No iOS Simulator or login-Keychain signing"]),
       tier("None",False,chip("Unisolated",ERR),"Runs as your user with full access.",
        ["Xcode, simulators and Keychain work as for you"],["Anything it runs can read your files"]),gap=8,items="start"))
# gVisor (runsc) for strict container pools: the toggle is live only where doctor finds a runsc runtime.
def gvisor_row(detected=False):
    sub="Runs each strict container job under gVisor, a user-space kernel. Slower, with a smaller kernel attack surface."
    if detected:
        return row("gVisor (runsc) for strict containers",toggle(False),sub)
    return vcol(row("gVisor (runsc) for strict containers",toggle(False,dis=True),sub),
        status("Unavailable: no runsc runtime was found on this Mac. Install gVisor to turn this on.","warn"),gap=4)
jobs=card("CI jobs","",
  row("Fleet-wide isolation:",chip("not set (strict)",OK))
 +row("Project acme/web",chip("shared",TX2))
 +row("runner_sandbox",chip("Off",TX2),"Sandboxes each runner of a Linux guest that isn’t strict. They share the guest’s kernel.")
 +gvisor_row(detected=False)
 +T("Unset means strict: each runner serves one job, whatever its origin. For an account with many repositories, only its own or the top-level isolation: can loosen it.",12,400,TX2,fill=True)
 +T("Gitea or Forgejo runners on older servers can take a second job before they are deleted.",12,400,TX2,fill=True))
REFUSED="Strict starts no runner for this account, so its jobs wait."
def account(name,forge,value,refused=None):
    r=row(name,combo("",value,w=190),forge)
    return r if not refused else vcol(r,status(refused,"warn"),gap=4)
def accounts_card(state=""):
    if state=="de":
        return card("Konten","Ein Konto kann für seine Runner eine eigene Stufe wählen. Ohne Angabe gilt die der Flotte.",
            account("ado","Azure DevOps","Flotte (strict)","Strict startet für dieses Konto keinen Runner, seine Jobs warten.")
           +account("team","Bitbucket","shared")
           +T("shared oder none heißt: Du vertraust allem, was dieses Konto ausführt.",12,400,TX2,fill=True))
    failed=banner("error","Not saved — config.yaml has a problem.") if state=="failed" else ""
    return card("Accounts","An account can choose its own level for its runners. Unset follows the fleet.",
        failed+account("github","GitHub","Fleet (strict)")
       +account("ado","Azure DevOps","Fleet (strict)",REFUSED)
       +account("team","Bitbucket","shared")
       +T("shared or none means you trust everything that account runs.",12,400,TX2,fill=True))
prof=card("Sandbox profile","A task picks one with profile:, and adds hosts with network: and paths with allow_read:.",
  seg(["generic","node","xcode"],"generic")
 +hrow(vcol(T("Can write",12,600,TX2),T("‹run›/work · ‹run›/home · ‹run›/tmp",12),gap=4),
       vcol(T("Cannot read",12,600,TX2),T("/Users · /Volumes · /private/tmp · /private/var/folders",12),T("Other tasks' folders",12),gap=4),gap=24,items="start")
 +T("The run’s own folder, its tools and what allow_read: names can still be read.",12,400,TX2,fill=True)
 +T("Network allow-list",12,600,TX2)+T("No network.",12,400,TX2)
 +status("The iOS Simulator and code signing with the login Keychain are not available.","warn"))
cache=card("Shared toolchain cache","",T("Only for projects that turn share_cache on. Strict instances don't mount it; shared ones get a private copy, seeded read-only.",12,400,TX2,fill=True))
# The engine's tools, as the app shows them: a status dot, the name and the version or path found (IsolationView.engine).
def engine_row(name,detail,ok=True):
    line=hrow(dotc(OKT if ok else ERRT),vcol(T(name,13,500),T(detail,11,400,TX2),gap=2,fill=False),gap=8)
    return f'<Frame flex="row" w="fill" px={{10}} py={{8}} rounded={{6}} bg="{BG}">{line}</Frame>'
eng=card("Sandbox engine","kinhin uses Anthropic's open-source sandbox-runtime (srt), a beta, to build the sandbox.",
  engine_row("srt","0.0.83")+engine_row("node","v22.14.0")+engine_row("ripgrep","14.1")+engine_row("sandbox-exec","/usr/bin/sandbox-exec")
 +T("Sandboxes use Apple's Seatbelt, which Apple has deprecated but still ships.",12,400,TX2,fill=True))
host=card("Host (this Mac)","Tasks and routes that run directly on your Mac.",row("legacy-script",chip("Unisolated",ERR)))
# The sandbox users card, and the notice it shares with the New Task sheet (sandbox_user.py).
INSTALL='sudo "$(command -v kinhin)" sandbox install'
TOOLS='/opt/homebrew/bin/brew install node ripgrep && PATH="/opt/homebrew/bin:$PATH" /opt/homebrew/bin/npm install -g --prefix /opt/homebrew @anthropic-ai/sandbox-runtime@0.0.83'
UNREACHABLE=["node is not installed where the sandbox users can reach it (/usr/local or /opt/homebrew)",
             "srt is not installed where the sandbox users can reach it (/usr/local or /opt/homebrew)"]
def shell(cmd):  # like code(), but a long command wraps
    return f'<Frame flex="col" w="fill" p={{10}} rounded={{6}} bg="{BG}" stroke="{BOR}">{T(cmd,12,400,TX2,fill=True)}</Frame>'
def command(caption,cmd):
    return vcol(hrow(T(caption,12,400,TX2,fill=True),sbtn("Copy command")),shell(cmd),gap=4)
def notice(state):
    missing=state in ("missing","tools","de")
    if state=="de":
        return vcol(banner("warn","Die Sandbox-Benutzer sind nicht installiert. Strikte Sandbox-Aufgaben werden bis dahin abgelehnt."),
            hrow(T("Im Terminal installieren:",12,400,TX2,fill=True),sbtn("Befehl kopieren")),shell(INSTALL),gap=8)
    text=("The sandbox users aren't installed. Strict sandboxed tasks are refused until they are." if missing
          else "The sandbox users aren't ready. Strict sandboxed tasks may be refused.")
    problems={"tools":UNREACHABLE,"broken":["the user _kinhinsb2 is missing or changed"],
              "unreachable":UNREACHABLE[1:],"other":["the sandbox users are installed for sam, not for you"]}.get(state,[])
    parts=[banner("warn",text)]+[status(p,"error") for p in problems]
    if state in ("tools","unreachable"): parts.append(command("First, install the tools where the sandbox users can reach them (needs Homebrew in /opt/homebrew):" if missing else "Install the tools where the sandbox users can reach them (needs Homebrew in /opt/homebrew):",TOOLS))
    if missing: parts.append(command("Install the sandbox users in Terminal:",INSTALL))
    if state=="broken": parts.append(command("Repair them in Terminal:",INSTALL))
    return vcol(*parts,gap=8)
# Ephemeral per-task users: one fresh macOS user per task, read-only here; doctor reports whether this Mac can make them.
def per_task_row(available):
    return row("Ephemeral per-task users",chip("Available",OK) if available else chip("Not available",TX2),
        "Doctor: each task gets a fresh macOS user, deleted when it finishes." if available else "Doctor: this Mac can’t create per-task users.")
def users_card(state):
    chips={"ready":chip("Installed",OK),"missing":chip("Not installed",TX2),"tools":chip("Not installed",TX2),
           "de":chip("Nicht installiert",TX2)}
    if state=="checking": body=T("Checking the sandbox users…",12,400,TX2)
    else:
        body=row("Status",chips.get(state,chip("Needs attention",WARN)))
        if state=="ready":
            body+=row("_kinhinsb1",chip("Idle",TX2),"uid 450")+row("_kinhinsb2",chip("Busy",ACC),"uid 451")
            body+=per_task_row(True)
            body+=T("The app does not install them. Settings → Sandbox can remove them.",12,400,TX2,fill=True)
        else:
            body+=notice(state)+T("The app does not install them. Run these commands yourself.",12,400,TX2,fill=True)
    about=T("Tasks with isolation: strict and runtime: sandboxed run as one of these macOS users, not as you, so they can't read your processes.",12,400,TX2,fill=True)
    return card("Sandbox users","",about+body)
# The switch is off until an administrator turns it on; with it on the banner is the warning (sandbox_limits.py).
def own_user_card(allowed):
    return card("Sandbox as your own user","",row("Allow tasks sandboxed as you",toggle(allowed),"isolation: shared with runtime: sandboxed")
        +T("Off until an administrator turns it on, because such a task can read the variables of your other programs. Changing it asks for an administrator’s name and password. While it is off these tasks are refused, and isolation: strict runs them as a sandbox user.",12,400,TX2,fill=True))
BLOCKS=[head("Isolation","How jobs and tasks are kept apart from your Mac and from each other."),
  banner("info","Tested live against hostile jobs. Tasks sandboxed as your own user are off, so a sandboxed task runs as a separate user and reads only what every user of this Mac can.",info_button()),
  tiers,jobs,accounts_card(),prof,cache,eng,own_user_card(False),users_card("ready"),host]
if __name__=="__main__":
    # Only its own two frames: sandbox_limits.py draws the other states on this page, and clear() would delete them.
    page("Isolation");lib._remove("Isolation",'c=>["Isolation · full page","Isolation · engine missing"].includes(c.name)')
    render(window("Isolation","Isolation · full page","".join(BLOCKS),h=2696),0,0,"isolation")
    miss=head("Isolation","")+card("Sandbox engine","",banner("warn","Sandboxed tasks can't start until everything below is installed.",sbtn("Copy command")))
    render(window("Isolation","Isolation · engine missing",miss,h=360),1100,0,"engmiss")
