import subprocess,socket,time,os,json,statistics as st
S=os.path.dirname(os.path.abspath(__file__))
BIN={'dart':S+'/dart/server','rust':S+'/rust/target/release/server'}
env=dict(os.environ,FIXTURE=S+'/fixture.json')
def ping(p):
    try:
        s=socket.socket(socket.AF_UNIX); s.settimeout(2); s.connect(p); s.sendall(b'{"id":1,"method":"ping"}\n'); d=s.recv(100); s.close(); return b'"ok":true' in d
    except OSError: return False
def start(k,n):
    p=f'/tmp/claude-501/kb-{k}-{n}.sock'
    if os.path.exists(p): os.unlink(p)
    t=time.perf_counter(); pr=subprocess.Popen([BIN[k],p],env=env)
    while not ping(p):
        time.sleep(0.0005)
        if time.perf_counter()-t>10: raise SystemExit(k+' no start')
    return pr,p,(time.perf_counter()-t)*1000
rss=lambda pid:int(subprocess.check_output(['ps','-o','rss=','-p',str(pid)]))/1024
def load(*a): 
    o=subprocess.check_output([S+'/load/load',*map(str,a)]).split(); return [float(x) for x in o]
res={k:{} for k in BIN}
def add(k,m,v): res[k].setdefault(m,[]).append(v)
for k in BIN: pr,p,_=start(k,'warm'); pr.kill(); pr.wait()
for rnd in range(5):
    order=['dart','rust'] if rnd%2==0 else ['rust','dart']
    for k in order:
        colds=[]
        for i in range(10):
            pr,p,ms=start(k,i); colds.append(ms); pr.kill(); pr.wait()
        add(k,'cold start ms',st.median(colds))
        pr,p,_=start(k,'x'); time.sleep(0.5); add(k,'idle RSS MB',rss(pr.pid))
        for name,m,c in [('ping c1','ping',1),('ping c8','ping',8),('status20 c8','status',8),('status500 c8','status500',8),('spawn+parse c8','spawn',8),('heavy(2.8MB parse) c4','heavy',4)]:
            r=load(p,m,c,3); add(k,name+' req/s',r[0]); add(k,name+' p99 ms',r[2]); add(k,name+' fails',r[3])
            add(k,'peak-ish RSS MB after '+name,rss(pr.pid))
        r=load(p,'ping',4,4,'heavy'); add(k,'ping while heavy p50 ms',r[1]); add(k,'ping while heavy p99 ms',r[2])
        time.sleep(3); add(k,'RSS MB 3s after load',rss(pr.pid))
        pr.kill(); pr.wait()
    print('round',rnd,'load',os.getloadavg()[0],flush=True)
print(f"{'metric':40} {'dart':>10} {'rust':>10}   (median of 5; min-max)")
for m in res['dart']:
    d,r=res['dart'][m],res['rust'][m]
    print(f"{m:40} {st.median(d):10.2f} {st.median(r):10.2f}   d {min(d):.1f}-{max(d):.1f} r {min(r):.1f}-{max(r):.1f}")
