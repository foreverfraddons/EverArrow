import numpy as np,heapq,sys,math,collections,pickle
d=np.load('ras.npz'); R=d['R']; X0,X1,Y0,Y1,C,nx,ny=d['p']; nx,ny=int(nx),int(ny)
col=collections.defaultdict(list)
for u,v,z,n in R: col[(int(u),int(v))].append((z,n))
F={}
for k,l in col.items():
    l.sort(); out=[]
    for i,(z,n) in enumerate(l):
        if n<0.6: continue
        # headroom: next surface of any slope above by >0.3 must be >=1.7
        if any(0.35<z2-z<1.7 for z2,_ in l): continue
        if out and z-out[-1]<0.35: out[-1]=z; continue
        out.append(z)
    if out: F[k]=out
steep=collections.defaultdict(list)
for k,l in col.items():
    s=[z for z,n in l if n<0.6]
    if s: steep[k]=s
pickle.dump(F,open('F.pkl','wb'))
def cell(x,y): return int((x-X0)/C),int((y-Y0)/C)
def pos(k): return X0+(k[0]+.5)*C,Y0+(k[1]+.5)*C
def near(x,y,z,r=4):
    a,b=cell(x,y); best=None
    for i in range(-r,r+1):
        for j in range(-r,r+1):
            for q,zz in enumerate(F.get((a+i,b+j),[])):
                e=abs(zz-z)*3+math.hypot(i,j)
                if best is None or e<best[0]: best=(e,(a+i,b+j,q))
    return best and best[1]
def path(s,g,UP=0.8,JUMP=1.5,DROP=14,JC=25,gap=3):
    D={s:0}; P={}; H=[(0,s)]; gx,gy=pos(g); 
    dirs=[(i,j) for i in range(-1,2) for j in range(-1,2) if i or j]
    far=[(i,j) for i in range(-gap*2,gap*2+1) for j in range(-gap*2,gap*2+1) if max(abs(i),abs(j))>1 and math.hypot(i,j)*C<=gap]
    while H:
        f,n=heapq.heappop(H); c=D[n]
        if f>c+math.hypot(pos(n)[0]-gx,pos(n)[1]-gy)+1e-6: continue
        if n==g: break
        u,v,q=n; z=F[(u,v)][q]
        def rel(m,w,how):
            nc=c+w
            if nc<D.get(m,1e9): D[m]=nc; P[m]=(n,how); heapq.heappush(H,(nc+math.hypot(pos(m)[0]-gx,pos(m)[1]-gy),m))
        for i,j in dirs:
            l=F.get((u+i,v+j)); h=math.hypot(i,j)*C
            if not l: continue
            for q2,z2 in enumerate(l):
                dz=z2-z
                if abs(dz)<=UP*max(1,h/C): rel((u+i,v+j,q2),math.hypot(h,dz),'w')
                elif 0<dz<=JUMP: rel((u+i,v+j,q2),h+JC,'jump up %.1f'%dz)
                elif -DROP<=dz<0: rel((u+i,v+j,q2),h+JC-dz*2,'drop %.1f'%dz)
        if gap:
          for i,j in far:
            l=F.get((u+i,v+j)); h=math.hypot(i,j)*C
            if not l: continue
            for q2,z2 in enumerate(l):
                dz=z2-z
                if -DROP<=dz<=JUMP*(1-h/(gap*2)): rel((u+i,v+j,q2),h+JC+max(0,-dz)*2,'leap %.1f, %.1f'%(h,dz))
    if g not in D: return None
    o=[]; n=g
    while n!=s: p,how=P[n]; o.append((*pos(n),F[n[:2]][n[2]],how)); n=p
    o.append((*pos(s),F[s[:2]][s[2]],'start')); return D[g],o[::-1]
if __name__=='__main__':
    for nme,x,y in (('ring',-7500,-1120),('ringE',-7495,-1158),('chain mid',-7520,-1146),('chain hi',-7490,-1159),('chain lo',-7552,-1131),('center',-7565,-1135),('dwarf',-7462,-1170),('ledge',-7485,-1180),('ledge2',-7500,-1195),('redplat',-7515,-1205),('balc1',-7530,-1212),('balc2',-7530,-1225),('spire',-7522.5,-1230),('walkwayS',-7600,-1240)): print(nme,x,y,[round(z) for z in F.get(cell(x,y),[])],'steep',[round(z) for z in steep.get(cell(x,y),[])])
    s=near(-7500,-1120,237); g=near(-7522.5,-1231,286); print(s,g)
    r=path(s,g)
    if r:
        print('cost',r[0]); last=None
        for i,(x,y,z,h) in enumerate(r[1]):
            if h!='w' or i%12==0: print('%.1f %.1f %.1f %s'%(x,y,z,h))
