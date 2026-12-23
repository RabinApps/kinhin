import sys;sys.path.insert(0,".")
from lib import *
def forgechip(n,sel,mat=""):
    ic=T("✓" if sel else "○",13,700,ACC if sel else TX2)
    return f'<Frame flex="row" px={{12}} py={{8}} gap={{8}} items="center" rounded={{8}} bg="{ACC+"1F" if sel else SURF}" stroke="{ACC if sel else BOR}">{ic}{T(n,13,500)}{maturity(mat) if mat else ""}</Frame>'
chips=vcol(T("Where does your code live?",13,600),T("Select every forge kinhin should serve; each gets its own card below.",11,400,TX2),hrow(forgechip("GitHub",True),forgechip("GitLab",True),gap=8),hrow(forgechip("Gitea",True),forgechip("Forgejo",False),gap=8),hrow(forgechip("Buildkite",False),forgechip("Azure DevOps",False),gap=8),hrow(forgechip("Bitbucket",False),gap=8),gap=8)
perm=lambda n,lines: f'<Frame flex="col" w="fill" p={{10}} gap={{4}} rounded={{6}} bg="{BG}">{T("Token permissions needed ⌄",12,600)}{T(n,11,600,TX2)}{"".join(T("• "+l,11,400,TX2) for l in lines)}{sbtn("Create token…")}</Frame>'
def forge(name,st,stk,instance,inst_dis,scope,scope_dis,btn_t,extra=""):
    return card(name,"",
      status(st,stk)
     +hrow(field("Server address",instance,dis=inst_dis,w=300),field("Access token","",secure=True,w=240),btn(btn_t,"p"),gap=12,items="end")
     +hrow(combo("Repository or org",scope,w=340),status("Pick from the repos your token can see, or type an org name.") ,gap=12,items="end")
     +extra,sbtn("Remove"))
gh=forge("GitHub","Connected ✓ — 24 repositories visible. Pick one below.","ok","github.com (optional)",True,"acme",False,"Replace",
   status("Token stored in your Keychain ✓ — paste a new one only to replace it.")+perm("Fine-grained token",["Repository: Actions (read), Administration (read & write)","Organization: Self-hosted runners (read & write)"]))
gt=forge("Gitea","That token didn't work — 401 unauthorized. It needs: repo, read:org.","error","https://gitea.example.com",False,"Connect first to choose a repository",True,"Connect",
   perm("Access token",["repository: read/write","organization: read","Create at https://gitea.example.com/user/settings/applications"]))
more=card("More accounts…","Serve additional accounts (another org, a second server, a GitLab group) with their own tokens.",
  row("GitHub · client-b @ github.example.com",hrow(sbtn("Remove"),fill=False),"No token yet — paste one to connect.")
 +hrow(field("","Paste a GitHub access token",ph=True,secure=False,w=300),btn("Connect","p"),gap=8)
 +T("Add an account",13,600)+hrow(combo("Forge","GitLab",w=160),field("Name","work",w=140),field("Group or project","acme/platform",w=240),gap=12,items="end")+hrow(field("Server (required for Gitea, Forgejo, Azure DevOps)","https://gitlab.com (optional)",w=420),gap=12,items="end")+perm("Group access token",["api","read_repository"])+hrow(btn("Add account"),status("Added ‘work’ — paste its token below.","ok"),gap=10))
accounts=head("Accounts","Where kinhin picks up jobs. Tokens live in your Keychain, never in a file.")+chips+gh+gt+more
page("Accounts");clear("Accounts")
render(window(2,"Accounts · full page",accounts,h=1560),0,0,"acct")
accerr=head("Accounts","")+banner("error","config.yaml has a problem — accounts: duplicate name ‘github’. Fix it in Runtimes → Edit YAML.",sbtn("Open config"))+card("More accounts…","The add form is hidden until config.yaml loads.","")
render(window(2,"Accounts · config error",accerr,h=380),1100,0,"acct-err")
confirm=alert("Remove confirmation","Stop serving GitHub?","This removes its account and token.",[btn("Remove account and token","x"),btn("Cancel")])
render(confirm,1100,500,"confirm")
