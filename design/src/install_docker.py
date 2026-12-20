import sys;sys.path.insert(0,".")
from lib import *
# The install sheet with several methods (Docker): the chosen one's detail, with Docker Desktop's licence terms, shows
# below the list. sheets.py draws it with the page; run alone, it adds or replaces only its own frame.
def W(s,size=13,w=400,c=None): return T(s,size,w,c,fill=True)
def method(on,title,command): return hrow(chk(on,title),W(command,11,400,TX2),gap=12)
def draw():
    render(sheet("Install tool · Docker","Install Docker?",
      W("kinhin will run this with Homebrew. It may take several minutes, and some installers ask for your password or need a first launch afterwards.",12,400,TX2)
     +vcol(method(True,"Docker Desktop","brew install --cask docker-desktop"),
           method(False,"OrbStack","brew install --cask orbstack"),
           method(False,"Colima + Docker CLI","brew install colima docker && colima start"),gap=8)
     +W("The standard choice (large download). Open Docker once after installing to finish its setup. Free for companies with fewer than 250 employees and less than $10 million in yearly revenue; larger ones and government bodies need a paid subscription.",12,400,TX2),
      w=480,footer=hrow(sbtn("Copy Command"),sp(),btn("Cancel"),btn("Install","p"))),1200,1500,"install docker")
if __name__=="__main__":
    page("Sheets");draw();dedupe("Sheets")
