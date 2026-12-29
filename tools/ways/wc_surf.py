import numpy as np,sys
def load(names):
    P=[]
    for n in names:
        d=np.load('/home/claude/wcdm/'+n+'.npz'); P.append(d['V'][d['T']])
    return np.concatenate(P)
class G:
    def __init__(s,names,x0,x1,y0,y1,z0,z1):
        t=load(names); mn=t.min(1); mx=t.max(1)
        t=t[(mx[:,0]>=x0)&(mn[:,0]<=x1)&(mx[:,1]>=y0)&(mn[:,1]<=y1)&(mx[:,2]>=z0)&(mn[:,2]<=z1)]
        t=np.unique(np.round(t.reshape(-1,9),3),axis=0).reshape(-1,3,3); s.t=t
        n=np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0]); L=np.linalg.norm(n,axis=1); s.n=np.where(L>1e-9,abs(n[:,2])/np.maximum(L,1e-9),0); s.mn=t.min(1); s.mx=t.max(1)
    def at(s,x,y,mina=0.0):
        k=np.where((s.mn[:,0]<=x)&(s.mx[:,0]>=x)&(s.mn[:,1]<=y)&(s.mx[:,1]>=y)&(s.n>max(mina,1e-3)))[0]; o=[]
        for i in k:
            a,b,c=s.t[i]; d=(b[1]-c[1])*(a[0]-c[0])+(c[0]-b[0])*(a[1]-c[1])
            if abs(d)<1e-9: continue
            u=((b[1]-c[1])*(x-c[0])+(c[0]-b[0])*(y-c[1]))/d; v=((c[1]-a[1])*(x-c[0])+(a[0]-c[0])*(y-c[1]))/d
            if u>=-1e-6 and v>=-1e-6 and u+v<=1+1e-6: o.append((round(float(u*a[2]+v*b[2]+(1-u-v)*c[2]),1),round(float(s.n[i]),2)))
        return sorted(set(o))
