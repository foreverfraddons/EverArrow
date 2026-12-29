import numpy as np,math
T=[]
for n in ('33_45','33_46','34_45','34_46'):
    d=np.load(n+'.npz'); t=d['V'][d['T']]; mn=t.min(1); mx=t.max(1)
    m=(mx[:,0]>=-7560)&(mn[:,0]<=-7440)&(mx[:,1]>=-1260)&(mn[:,1]<=-1090)&(mx[:,2]>=225)&(mn[:,2]<=320); T.append(t[m])
T=np.unique(np.round(np.concatenate(T).reshape(-1,9),3),axis=0).reshape(-1,3,3); e1=T[:,1]-T[:,0]; e2=T[:,2]-T[:,0]
def ray(o,d):
    L=np.linalg.norm(d); 
    if L<1e-6: return []
    d=d/L; h=np.cross(d,e2); a=(e1*h).sum(1); ok=np.abs(a)>1e-9; f=np.where(ok,1/np.where(ok,a,1),0); s=o-T[:,0]; u=f*(s*h).sum(1); q=np.cross(s,e1); v=f*(q@d); t=f*(e2*q).sum(1)
    m=ok&(u>=0)&(v>=0)&(u+v<=1)&(t>1e-3)&(t<L); return sorted(t[m])
def floor(x,y,z):
    r=ray(np.array([x,y,z+1.2]),np.array([0,0,-14.])); return z+1.2-r[0] if len(r) else None
def leg(a,b,jump=False,w=.35):
    a,b=np.array(a,float),np.array(b,float); d=b-a; n=np.array([-d[1],d[0],0]); n/=max(1e-6,np.linalg.norm(n)); bad=[]
    if jump:
        # run off / jump: level for the horizontal part, then falling (parabola): checked in short pieces
        L=math.hypot(d[0],d[1]); N=12; P=[]; 
        for i in range(N+1):
            t=i/N; tt=t*L/7; z=a[2]+ (6.0*tt-9.645*tt*tt if jump=='run' else -9.645*tt*tt); P.append(np.array([a[0]+d[0]*t,a[1]+d[1]*t,max(z,b[2])]))
        P.append(b)
    else:
        L=math.hypot(d[0],d[1]); N=max(1,int(L/.8)); P=[]; z=a[2]
        for i in range(N+1):
            t=i/N; x,y=a[0]+d[0]*t,a[1]+d[1]*t; f=floor(x,y,z); 
            if f is None or abs(f-z)>1.3: bad.append(('floor',round(x,1),round(y,1),round(z,1),f)); f=z
            z=f; P.append(np.array([x,y,z]))
    for p,q in zip(P,P[1:]):
        for h in (.8,1.3,1.9):
            for s in (-w,0,w):
                o=p+n*s+[0,0,h]; r=ray(o,q-p)
                if r: bad.append(('hit',np.round(o+(q-p)/np.linalg.norm(q-p)*r[0],1).tolist(),'side',s,'h',h))
    return bad
if __name__=='__main__':
    R={'mine balcony (wrong)':[(-7521.8,-1209.8,288.7,1),(-7525.2,-1211.4,285.4),(-7530.8,-1216.2,285.8)],
       'chain up':[(-7500.8,-1153,270.2),(-7499.6,-1154.7,271),(-7483,-1163.6,278.4)],
       'off the chain':[(-7483,-1163.6,278.4,1),(-7476.3,-1162.9,273.2)],
       'under chain':[(-7476.3,-1162.9,273.2),(-7471.6,-1168,273.4),(-7471.6,-1178.2,273.6),(-7471.6,-1185.7,275),(-7479.1,-1190.2,279)],
       'ledge':[(-7479.1,-1190.2,279),(-7503.8,-1201.2,282.6),(-7521.8,-1209.4,288.7)],
       'balcony new':[(-7521.8,-1209.4,288.7,1),(-7527.2,-1210.0,285.4),(-7531.5,-1213.2,285.4),(-7532.2,-1216.2,285.8),(-7528,-1221,285.7),(-7522.5,-1231,285.7)]}
    for k,P in R.items():
        print(k)
        for a,b in zip(P,P[1:]):
            for mode in (['run','walk'] if len(a)>3 else [False]):
                x=leg(a[:3],b[:3],mode); print('  ',a[:2],'>',b[:2],mode or '', 'clear' if not x else x[:4], '' if not x else len(x))
