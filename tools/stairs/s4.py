# all stairs of both continents, in world places. Proof for each: "steps" (level treads, a riser apart, in the model), "name" (the game's own
# file name of the model or of the texture on the slope says stairs)
import pickle,re,math,collections,json,struct
from flights import *
G,M,D=pickle.load(open('w.pkl','rb')); PP,N=pickle.load(open('p.pkl','rb')); R,tx=pickle.load(open('r.pkl','rb'))
O=32*1600/3; MIN=2.4
def slopes(V,T,keep):
    A,B,C=V[T[:,0]],V[T[:,1]],V[T[:,2]]; Nn=np.cross(B-A,C-A); L=np.linalg.norm(Nn,axis=1); nz=Nn[:,2]/np.maximum(L,1e-9)
    idx=[i for i in np.where((nz>0.6)&(nz<0.965))[0] if keep[i]]
    K=[tuple(k) for k in np.round(V/0.05).astype(int)]; par={}
    def f(a):
        while par.setdefault(a,a)!=a: a=par[a]
        return a
    for i in idx:
        a,b,c=(f(K[j]) for j in T[i]); par[a]=b; par[f(c)]=f(b)
    comp=collections.defaultdict(list)
    for i in idx: comp[f(K[T[i][0]])].append(i)
    out=[]
    for ii in comp.values():
        P=V[T[ii].ravel()]; z=P[:,2]; lo,hi=z.min(),z.max()
        ar=float((L[ii]/2).sum())
        if hi-lo<MIN or ar<4: continue
        a=P[z<lo+0.35].mean(0); b=P[z>hi-0.35].mean(0)
        cen=V[T[ii]].mean(1); mid=[]
        for q in np.arange(lo+0.3,hi,0.6):
            s=np.abs(cen[:,2]-q)<0.6
            if s.any(): mid.append(cen[s].mean(0).round(2).tolist())
        out.append(dict(n=0,rise=float(hi-lo),lo=a.tolist(),hi=b.tolist(),mid=mid,why='name'))
    return out
S={}
for w in G:
    l=[dict(f,why='steps') for f in R[w] if f['rise']>=MIN]
    byname=re.search(r'stair',N[w].split('/')[-1],re.I)
    if tx[w] or byname:
        V,T,F,Q=model(G[w]); st=[any(STAIR.search(N.get(t[k],'')) and not NOT.search(N.get(t[k],'')) for k in (3,)) for t in M[w]]
        keep=[bool(byname) or (q<len(st) and st[q]) for q in Q]
        for s in slopes(V,T,keep):
            if not any(math.dist(s['lo'],f['lo'])<6 or math.dist(s['hi'],f['hi'])<6 for f in l): l.append(s)
    if l: S[w]=l
# M2s the game calls stairs
def m2(fid):
    d=rd(fid); md=None
    if d[:4]==b'MD21':
        i=0
        while i+8<=len(d):
            n=struct.unpack_from('<I',d,i+4)[0]
            if d[i:i+4]==b'MD21': md=d[i+8:i+8+n]; break
            i+=8+n
    ni,oi=struct.unpack_from('<2I',md,0xD8); nv,ov=struct.unpack_from('<2I',md,0xE0)
    if not ni: return None
    return np.frombuffer(md,np.float32,nv*3,ov).reshape(-1,3).astype(float),np.frombuffer(md,np.uint16,ni,oi).astype(int).reshape(-1,3)
from get import get
for w in {v[1] for v in PP.values() if v[0]=='m2' and re.search('stair',N.get(v[1],'').split('/')[-1],re.I)}:
    get([w]); q=m2(w)
    if q is None or not len(q[1]): print('no collision',N[w]); continue
    V,T=q; T=np.vstack([T,T[:,::-1]]); S[w]=[s for s in slopes(V,T,[True]*len(T))]; print(N[w],[round(s['rise'],1) for s in S[w]])
def rot(r):
    z,y,x=math.radians(r[1]+180),math.radians(r[0]),math.radians(r[2]); cz,sz,cy,sy,cx,sx=math.cos(z),math.sin(z),math.cos(y),math.sin(y),math.cos(x),math.sin(x)
    return np.array(((cz*cy,cz*sy*sx-sz*cx,cz*sy*cx+sz*sx),(sz*cy,sz*sy*sx+cz*cx,sz*sy*cx-cz*sx),(-sy,cy*sx,cy*cx)))
out=[]
for k,(kind,fid,pos,r,sc,ds,fl) in PP.items():
    for f in S.get(fid,()):
        Rm=rot(r); P=np.array((O-pos[2],O-pos[0],pos[1])); W=lambda p:(P+Rm@(np.array(p)*sc)).round(2).tolist()
        a,b=W(f['lo']),W(f['hi'])
        out.append(dict(i=k[0],lo=a,hi=b,mid=[W(p) for p in f['mid']],W=min(12,f.get('W',3)*sc),n=f['n'],why=f['why'],m=N[fid].split('/')[-1]))
json.dump(out,open('all.json','w')); print(len(out),collections.Counter(o['why'] for o in out),collections.Counter(o['i'] for o in out))
