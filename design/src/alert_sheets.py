"""The Alert webhook sheet and the Stop fleet / Pause fleet confirmations on the Sheets page, with their states.

sheets.py draws them with the page. Run alone, from design/src, it adds or replaces only its own frames and leaves the
document as it is (safe to rerun). It binds the tokens of its own frames too: bind.js and `lint --fix` walk every page,
and would re-lay out frames this script does not own.
  KFILE=../kinhin-app.fig python3 alert_sheets.py
"""
import sys;sys.path.insert(0,".")
import lib
from lib import *

# AlertEventKind.selectable, in order. The names are config values: never localized, never mirrored.
KINDS=["disk","credentials","queue","spawn-backoff","orphans","startup","image-update"]
PICKED=("disk","credentials","spawn-backoff")
COLUMN=212  # two equal columns in the sheet's 440pt content width: 2 x 212 + 16
EN=dict(title="Add webhook",name="Name",url="URL",format="Format",token="Token (optional bearer, stored in Keychain)",
        severity="Minimum severity",default="Default",all="All event types",
        error="Pick at least one event type, or choose all of them.",cancel="Cancel",save="Save")
AR=dict(title="إضافة webhook",name="الاسم",url="URL",format="التنسيق",token="الرمز (bearer اختياري، يُحفظ في Keychain)",
        severity="الحد الأدنى للخطورة",default="الافتراضي",all="كل أنواع الأحداث",error="",cancel="إلغاء",save="حفظ")

def event_grid(picked=()):
    """Two leading-aligned columns, read row by row; the seventh name sits alone in the last row."""
    def cell(k): return chk(k in picked,k).replace("<Frame ",f'<Frame name="Event: {k}" w={{{COLUMN}}} ',1)
    rows=[hrow(*[cell(k) for k in KINDS[i:i+2]],gap=16) for i in range(0,len(KINDS),2)]
    return vcol(*rows,gap=8).replace("<Frame ",'<Frame name="Event types" ',1)

def rfield(label,val,w=420):
    """field() for right-to-left: the value starts at the right edge of its box."""
    box=f'<Frame flex="row" w={{{w}}} px={{8}} py={{5}} justify="end" rounded={{6}} bg="{SURF}" stroke="{BOR}">{T(val,13)}</Frame>'
    return vcol(T(label,11,500,TX2),box,gap=4,fill=False)

def rbtn(label,kind="d",w=None):
    """btn() for Arabic: the headless layout measures its heavier weights too wide, so long labels get a width."""
    jsx=btn(label,kind)
    return jsx.replace("<Text ",f'<Text w={{{w}}} name="Button label" ',1) if w else jsx

def webhook(name="Alert webhook",all_events=False,picked=(),error=False,rtl=False):
    s=AR if rtl else EN
    lib._RTL["on"]=rtl
    try:
        if rtl:
            fields=(rfield(s["name"],"slack-ops"),rfield(s["url"],"https://hooks.slack.com/…"),
                    rfield(s["format"],"⌄  Slack",200),rfield(s["token"],"••••••••••••"),
                    rfield(s["severity"],s["default"]+"  ⌄",200))
        else:
            fields=(field(s["name"],"slack-ops",w=420),field(s["url"],"https://hooks.slack.com/…",w=420),
                    combo(s["format"],"Slack",w=200),field(s["token"],"",secure=True,w=420),
                    combo(s["severity"],s["default"],w=200))
        body=(*fields,chk(all_events,s["all"]),"" if all_events else event_grid(picked),
              status(s["error"],"error") if error else "")
        # The sheet aligns its children to the left, so the mirrored body goes in one trailing-aligned stack.
        body=vcol(*body,gap=16) if rtl else "".join(body)
        jsx=sheet(name,s["title"],body,w=480,footer=hrow(sp(),btn(s["cancel"]),rbtn(s["save"],"p",24 if rtl else None)))
    finally: lib._RTL["on"]=False
    return jsx

# (title, message, confirm, cancel)
STOP={"en":("Stop the fleet?","This removes every runner and cancels any job running on one. To let running jobs finish, pause the fleet instead.","Stop Fleet","Cancel"),
      "de":("Flotte stoppen?","Dadurch wird jeder Runner entfernt und jeder darauf laufende Job abgebrochen. Sollen laufende Jobs noch fertig werden, stattdessen die Flotte pausieren.","Flotte stoppen","Abbrechen"),
      "ar":("إيقاف الأسطول؟","يؤدي هذا إلى إزالة كل المشغّلات وإلغاء أي مهمة تعمل عليها. للسماح للمهام الجارية بالانتهاء، أوقف الأسطول مؤقتًا بدلًا من ذلك.","إيقاف الأسطول","إلغاء")}
PAUSE={"en":("Pause the fleet?","Running jobs finish, but no new ones start until you resume.","Pause Fleet","Cancel"),
       "de":("Flotte pausieren?","Laufende Jobs werden beendet, aber bis zum Fortsetzen starten keine neuen.","Flotte pausieren","Abbrechen"),
       "ar":("إيقاف الأسطول مؤقتًا؟","تنتهي المهام الجارية، لكن لن تبدأ مهام جديدة حتى تستأنف الأسطول.","إيقاف الأسطول مؤقتًا","إلغاء")}

def confirm(name,copy,lang,kind):
    title,msg,ok,cancel=copy[lang]
    lib._RTL["on"]=lang=="ar"
    try: jsx=alert(name,title,msg,[rbtn(ok,kind,{"x":76,"p":100}[kind] if lang=="ar" else None),btn(cancel)])
    finally: lib._RTL["on"]=False
    return jsx

def frames():
    """name -> (jsx, x, y)"""
    out={"Alert webhook":(webhook(error=True),600,820)}
    for i,(suffix,opts) in enumerate((("event types picked",dict(picked=PICKED)),("all event types",dict(all_events=True)),
                                      ("right-to-left",dict(picked=PICKED,rtl=True)))):
        n=f"Alert webhook · {suffix}"; out[n]=(webhook(n,**opts),1140+i*540,820)
    for lang,suffix,x,y in (("en","",1080,2900),("de"," · German",1080,3250),("ar"," · right-to-left",1800,2900)):
        out["Stop fleet"+suffix]=(confirm("Stop fleet"+suffix,STOP,lang,"x"),x,y)
        out["Pause fleet"+suffix]=(confirm("Pause fleet"+suffix,PAUSE,lang,"p"),x+360,y)
    return out

def _eval(code):
    r=lib._call(["eval","--args",json.dumps({"code":code}),"--json"])
    if r.returncode: raise RuntimeError((r.stderr+r.stdout)[-300:])
    print(r.stdout.strip()[-300:])

def _mine(): return f'figma.root.children.find(p=>p.name==="Sheets").children.filter(c=>{json.dumps(list(frames()))}.includes(c.name))'

def draw():
    for name,(jsx,x,y) in frames().items(): render(jsx,x,y,name)
    # The renderer ignores a text's `align`: center the check marks, and align right-to-left titles and messages.
    _eval(f"""let n=0;const walk=(t,rtl)=>{{if(t.type==="TEXT"&&t.textAutoResize!=="WIDTH_AND_HEIGHT"){{
const mid=["check","Button label"].includes(t.name);if(mid||rtl){{t.textAlignHorizontal=mid?"CENTER":"RIGHT";n++}}}}
(t.children||[]).forEach(c=>walk(c,rtl))}};
{_mine()}.forEach(f=>walk(f,f.name.endsWith("right-to-left")));return {{aligned:n}}""")

# Only the tokens whose value is exactly the drawn color, as on the rest of the page. The text, secondary and border
# tokens hold other values than lib.py draws, so binding them would make these frames paler than their neighbours.
COLORS={SURF:"surface",ACCT:"accent-text",ERRT:"error-text"}
def bind():
    """bind.js on these frames only, plus the colors that `lint --fix` would bind."""
    code=open("bind.js").read()
    loop="for (const page of figma.root.children) {"
    assert loop in code,"bind.js changed: update alert_sheets.bind()"
    _eval(code.replace(loop,f"for (const page of {_mine()}) {{").replace("return st;",f"""
const colors={json.dumps(COLORS)};st.color=0;
const hex=c=>"#"+[c.r,c.g,c.b].map(v=>Math.round(v*255).toString(16).padStart(2,"0")).join("").toUpperCase();
for(const f of {_mine()}) for(const n of walk(f)) for(const field of ["fills","strokes"])
  (n[field]||[]).forEach((p,i)=>{{const t=p.type==="SOLID"&&colors[hex(p.color)];
    if(t&&bind(n,field+"/"+i+"/color","color/"+t))st.color++}});
return st;"""))

if __name__=="__main__":
    page("Sheets")
    lib._remove("Sheets",f"c=>{json.dumps(list(frames()))}.includes(c.name)")
    draw();bind()
