# every floor of the building over a spot, with the part of the city the game gives its room
exec(open('ucarea.py').read().split("c=collections.Counter()")[0].replace("print(","(lambda *a:None)("))
import numpy as np,math,sys
exec(open('/tmp/ucgeo.py').read().split("def rot(r)")[1].join(["def rot(r)",""]).split("tris=[]")[0])
O=32*1600/3
R0={int(r['WMOGroupID']):r for r in W if r['NameSetID']=='0'}
pl=[v for v in PP.values() if v[0]=='wmo' and v[1]==w][0]; Pp=np.array((O-pl[2][2],O-pl[2][0],pl[2][1])); Rm=np.array(rot(pl[3]))
T3=[]
from flights import model
for f in G[w]:
    m=model([f])
    if not m: continue
    V,T,F,Q=m; X=Pp+(Rm@V.T).T; r=R0.get(gid[f][0]) or R0.get(-1); a=int(r['AreaTableID']); name=r['AreaName_lang'] or (A[a]['AreaName_lang'] if a in A else '?')
    keep=(F&0x20>0)|(F&0x8>0); T3.append((name,gid[f][0],X[T[keep]]))
def at(x,y):
    out=[]
    for n,g,K in T3:
        a,b,c=K[:,0],K[:,1],K[:,2]; d=(b[:,1]-c[:,1])*(a[:,0]-c[:,0])+(c[:,0]-b[:,0])*(a[:,1]-c[:,1]); ok=np.abs(d)>1e-9; d=np.where(ok,d,1)
        u=((b[:,1]-c[:,1])*(x-c[:,0])+(c[:,0]-b[:,0])*(y-c[:,1]))/d; v=((c[:,1]-a[:,1])*(x-c[:,0])+(a[:,0]-c[:,0])*(y-c[:,1]))/d; q=1-u-v
        for i in np.where(ok&(u>=0)&(v>=0)&(q>=0))[0]:
            nn=np.cross(b[i]-a[i],c[i]-a[i]); nz=nn[2]/(np.linalg.norm(nn)+1e-9)
            if nz>0.6: out.append((round(float(u[i]*a[i,2]+v[i]*b[i,2]+q[i]*c[i,2]),1),n))
    return sorted(set(out))
if __name__=='__main__':
    for p in [(1596.3,309.1),(1593.7,309.1),(1596,300),(1596,275),(1596,265),(1595,172),(1595,205),(1525,240),(1562,240),(1628,225),(1668,172),(1575,298),(1640,300),(1600,240)]: print(p,at(*p))
