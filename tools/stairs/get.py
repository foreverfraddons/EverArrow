import os,sys,subprocess,urllib.request,time
from concurrent.futures import ThreadPoolExecutor
B='1.60.1.71619'; D='/home/claude/stairs/f/'
def one(fid):
    p=D+str(fid)
    if os.path.exists(p): return
    for k in range(4):
        try:
            r=subprocess.run(['curl','-s','-o',p+'.t','-w','%{http_code}',f'https://wago.tools/api/casc/{fid}?version={B}'],capture_output=True,text=True,timeout=120).stdout
            if r=='200': os.rename(p+'.t',p); return
            if r=='404': open(p,'wb').close(); return
            time.sleep(2+3*k)
        except Exception as e: time.sleep(2+3*k)
    print('failed',fid)
def get(fids,n=8):
    fids=sorted(set(f for f in fids if f and not os.path.exists(D+str(f))))
    with ThreadPoolExecutor(n) as ex: list(ex.map(one,fids))
    return len(fids)
def rd(fid):
    p=D+str(fid)
    return open(p,'rb').read() if os.path.exists(p) else b''
