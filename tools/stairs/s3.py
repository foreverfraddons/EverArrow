import pickle,re,math,time,sys,json
import numpy as np
from multiprocessing import Pool
from flights import *
G,M,D=pickle.load(open('w.pkl','rb')); PP,N=pickle.load(open('p.pkl','rb'))
def edge_mid(P,a,b):
    # where tread a meets b: middle of a's boundary points nearest b's
    A=np.array([(p+q)/2 for p,q in P[a]['e']]); B=np.array([(p+q)/2 for p,q in P[b]['e']])
    d=np.hypot(A[:,None,0]-B[None,:,0],A[:,None,1]-B[None,:,1]); k=np.where(d.min(1)<=d.min()+0.15)[0]
    return A[k].mean(0)
def job(w):
    m=model(G[w])
    if not m: return w,[],0
    V,T,F,Q=m; P=treads(V,T); out=[]
    for c in flights(P):
        big=[P[k]['a']>14 for k in c]
        z=[float(P[k]['c'][2]) for k in c]
        lo=edge_mid(P,c[0],c[1]) if big[0] else P[c[0]]['c']; hi=edge_mid(P,c[-1],c[-2]) if big[-1] else P[c[-1]]['c']
        mid=[P[k]['c'].round(2).tolist() for k,b in zip(c,big) if not b]
        wd=[]
        for q,k in enumerate(c):
            if big[q]: continue
            nb=c[q+1] if q+1<len(c) else c[q-1]; d=(P[nb]['c']-P[k]['c'])[:2]; n=np.array((-d[1],d[0]))/max(1e-6,np.linalg.norm(d)); v=np.array(P[k]['v'])[:,:2]@n; wd.append(float(v.max()-v.min()))
        w0=float(np.median([P[k]['a'] for k,b in zip(c,big) if not b])) if mid else 0
        out.append(dict(n=len(c)-1,rise=z[-1]-z[0],lo=[float(x) for x in lo],hi=[float(x) for x in hi],mid=mid,r=float(np.median(np.diff(z))),area=w0,W=float(np.median(wd)) if wd else 3))
    # faces with a texture the game itself calls stairs, sloping (the steps are painted on)
    s=[i for i,t in enumerate(M[w]) if any(STAIR.search(N.get(t[k],'')) and not NOT.search(N.get(t[k],'')) for k in (3,))]
    return w,out,int(np.isin(Q,s).sum()) if s else 0
if __name__=='__main__':
    t=time.time(); R={}; tx={}
    with Pool(2) as p:
        for w,o,s in p.imap_unordered(job,list(G),chunksize=4): R[w]=o; tx[w]=s
    pickle.dump((R,tx),open('r.pkl','wb')); print('%.0f s'%(time.time()-t),'models with steps',sum(bool(o) for o in R.values()),'flights',sum(map(len,R.values())))
    cnt={}
    for v in PP.values():
        if v[0]=='wmo': cnt[v[1]]=cnt.get(v[1],0)+1
    for m in (1.5,2,2.4,3,4): print('rise >=',m,'placed',sum(cnt[w]*sum(f['rise']>=m for f in o) for w,o in R.items()))
    print('stair texture but no steps found:',[(N[w].split('/')[-1],s,cnt[w]) for w,s in tx.items() if s and not R[w]])
    top=sorted(R,key=lambda w:-len(R[w]))[:25]; print([(N[w].split('/')[-1],len(R[w])) for w in top])
