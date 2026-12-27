# flights of real steps in a building's own model: level treads, each one a riser above the last, walked from the first to the last
import struct,pickle,math,sys,collections,re
import numpy as np
from get import rd
from s1c import chunks
STAIR=re.compile(r'stair|step',re.I); NOT=re.compile(r'burningstep|stairtrim|stairdecor|stairwall|steppes',re.I)
def model(groups):
    """all faces of all groups: verts, tris, flags, material"""
    V=[];T=[];F=[];Q=[];n=0
    for g in groups:
        for tag,b in chunks(rd(g)):
            if tag!='MOGP': continue
            if struct.unpack_from('<I',b,8)[0]&0x04000000: continue
            mopy=movi=movt=None; st=2
            for t2,b2 in chunks(b[0x44:]):
                if t2=='MOPY': mopy=np.frombuffer(b2,np.uint8).reshape(-1,2)
                elif t2=='MPY2': mopy=np.frombuffer(b2,np.uint16).reshape(-1,2)
                elif t2=='MOVI': movi=np.frombuffer(b2,np.uint16).astype(np.int64)
                elif t2=='MOVX': movi=np.frombuffer(b2,np.uint32).astype(np.int64)
                elif t2=='MOVT': movt=np.frombuffer(b2,np.float32).reshape(-1,3).astype(float)
            if mopy is None or movi is None or movt is None: continue
            k=min(len(mopy),len(movi)//3)
            V.append(movt);T.append(movi[:k*3].reshape(-1,3)+n);F.append(mopy[:k,0].astype(int));Q.append(mopy[:k,1].astype(int));n+=len(movt)
    if not V: return None
    return np.vstack(V),np.vstack(T),np.concatenate(F),np.concatenate(Q)
def find(par,a):
    while par[a]!=a: par[a]=par[par[a]]; a=par[a]
    return a
def treads(V,T):
    A,B,C=V[T[:,0]],V[T[:,1]],V[T[:,2]]
    N=np.cross(B-A,C-A); L=np.linalg.norm(N,axis=1); ok=L>1e-4
    nz=np.zeros(len(T)); nz[ok]=N[ok,2]/L[ok]
    idx=np.where(nz>0.97)[0]
    if not len(idx): return []
    key={}; par={i:i for i in idx}; edge={}
    R=np.round(V/0.03).astype(int)
    for i in idx:
        t=T[i]
        for a,b in ((0,1),(1,2),(2,0)):
            p,q=tuple(R[t[a]]),tuple(R[t[b]]); e=(p,q) if p<q else (q,p)
            if e in edge:
                x,y=find(par,i),find(par,edge[e]); par[x]=y
            else: edge[e]=i
    cnt=collections.Counter(); own={}
    for i in idx:
        t=T[i]
        for a,b in ((0,1),(1,2),(2,0)):
            p,q=tuple(R[t[a]]),tuple(R[t[b]]); e=(p,q) if p<q else (q,p); cnt[e]+=1; own[e]=(i,V[t[a]],V[t[b]])
    P=collections.defaultdict(lambda:{'a':0.0,'c':np.zeros(3),'e':[],'v':[]})
    for i in idx:
        r=find(par,i); ar=L[i]/2; p=P[r]; p['a']+=ar; p['c']+=ar*(V[T[i]].mean(0)); p['v'].extend(V[T[i]])
    for e,(i,a,b) in own.items():
        if cnt[e]==1: P[find(par,i)]['e'].append((a,b))
    out=[]
    for p in P.values():
        if p['a']<0.12: continue
        p['c']/=p['a']; out.append(p)
    return out
def flights(P,minrise=2.4):
    # boundary edges by place
    cell=collections.defaultdict(list)
    for k,p in enumerate(P):
        for a,b in p['e']:
            l=math.hypot(*(b-a)[:2])
            if l<0.45: continue
            n=max(1,int(l/0.5))
            for j in range(n):
                m=a+(b-a)*((j+0.5)/n); cell[(int(m[0]//0.5),int(m[1]//0.5))].append((k,m[0],m[1],m[2],(b-a)[0]/l,(b-a)[1]/l,l/n))
    up=collections.defaultdict(lambda:collections.defaultdict(float))
    for (cx,cy),ls in cell.items():
        near=[e for dx in (-1,0,1) for dy in (-1,0,1) for e in cell.get((cx+dx,cy+dy),())]
        for k,x,y,z,ux,uy,w in ls:
            for k2,x2,y2,z2,vx,vy,w2 in near:
                if k2==k: continue
                dz=z2-z
                if dz<0.08 or dz>0.75: continue
                if abs(ux*vx+uy*vy)<0.93: continue
                ox,oy=x2-x,y2-y; al=ox*ux+oy*uy; ac=abs(-ox*uy+oy*ux)
                if ac>0.22 or abs(al)>0.3: continue
                up[k][k2]=max(up[k][k2],0)+w/2
    # one tread to the next: wide enough, and moving on (not shelves over each other)
    step=collections.defaultdict(list)
    for k,d in up.items():
        for k2,w in d.items():
            if w<0.45: continue
            a,b=P[k]['c'],P[k2]['c']; h=math.hypot(b[0]-a[0],b[1]-a[1])
            small=min(P[k]['a'],P[k2]['a'])
            if h<0.12: continue
            step[k].append(k2)
    # long ways up through steps only (big level places end or join flights)
    big=lambda k:P[k]['a']>14
    res=[]; import functools
    sys.setrecursionlimit(10000)
    @functools.lru_cache(None)
    def best(k):
        r=(1,(k,))
        for k2 in step.get(k,()):
            if P[k2]['c'][2]<=P[k]['c'][2]+0.05: continue
            if big(k2): c=(2,(k,k2))
            else:
                n,ch=best(k2); c=(n+1,(k,)+ch)
            if c[0]>r[0]: r=c
        return r
    below=set(k2 for k,ks in step.items() for k2 in ks)
    starts=[k for k in step if k not in below or big(k)]
    # (big ones: each way up from it)
    for k in starts:
        for k2 in step[k]:
            if big(k2): continue
            n,ch=best(k2); ch=(k,)+ch
            rise=P[ch[-1]]['c'][2]-P[ch[0]]['c'][2]
            if len(ch)<5 or rise<0.9: continue
            res.append(ch)
    # the same steps found twice: the longest
    res.sort(key=lambda c:-len(c)); used=set(); out=[]
    for c in res:
        inner=[k for k in c if not big(k)]
        if sum(k in used for k in inner)>len(inner)*0.3: continue
        used.update(inner); out.append(c)
    return out
if __name__=='__main__':
    G,M,D=pickle.load(open('w.pkl','rb')); PP,N=pickle.load(open('p.pkl','rb'))
    inv=[w for w in G if re.search(sys.argv[1],N.get(w,''))]
    for w in inv[:int(sys.argv[2]) if len(sys.argv)>2 else 10]:
        m=model(G[w])
        if not m: print(N[w],'no faces'); continue
        V,T,F,Q=m; P=treads(V,T); fl=flights(P)
        print(N[w],'faces',len(T),'level',len(P),'flights',len(fl))
        for c in sorted(fl,key=lambda c:-(P[c[-1]]['c'][2]-P[c[0]]['c'][2]))[:14]:
            a,b=P[c[0]]['c'],P[c[-1]]['c']; z=[P[k]['c'][2] for k in c]
            print('   steps',len(c),'rise %.1f'%(z[-1]-z[0]),'from',a.round(1),'to',b.round(1),'riser %.2f'%np.median(np.diff(z)))
