import walk
from walk import *
# strict floors: 50 degrees
F.clear()
for k,l in col.items():
    if not(-7580<X0+k[0]*C<-7440 and -1240<Y0+k[1]*C<-1060): continue
    out=[]
    for z,n in sorted(l):
        if z<225 or n<0.643: continue
        if any(0.35<z2-z<1.7 for z2,_ in l): continue
        if out and z-out[-1]<.35: out[-1]=z; continue
        out.append(z)
    if out: F[k]=out
def show(name,r):
    if not r: print(name,'none'); return
    print(name,'cost %.0f'%r[0]); 
    for i,(x,y,z,h) in enumerate(r[1]):
        if h!='w' or i%10==0 or i==len(r[1])-1: print('  %.1f %.1f %.1f %s'%(x,y,z,h))
s=near(-7500,-1120,266); e=near(-7522,-1210,288.5); b=near(-7528,-1212,285.5); p=near(-7522.5,-1230,286)
print([ (pos(q),F[q[:2]][q[2]]) for q in (s,e,b,p)])
show('ring>ledge no jumps',path(s,e,UP=.6,JUMP=0,DROP=0,gap=0))
show('ring>ledge, hops of 1.5',path(s,e,UP=.6,JUMP=1.5,DROP=4,JC=8,gap=2))
show('ledge>balcony',path(e,b,UP=.6,JUMP=1,DROP=5,JC=8,gap=3))
show('balcony>portal',path(b,p,UP=.8,JUMP=1,DROP=1,JC=8,gap=0))
# the chain's top line
print('chain'); 
for x in range(-7560,-7446,-1*-6):
    best=[]
    for y in np.arange(-1185,-1120,.5):
        for z,n in col.get(cell(x+.1,y+.1),[]):
            if 252<z<305 : best.append((round(z,1),round(y,1),round(n,2)))
    q=[t for t in best if abs(t[1]-(-1131-(x+7554)*.4595))<4]
    print(x,'exp y %.0f'%(-1131-(x+7554)*.4595),sorted(q,reverse=True)[:1],'ring',min([t[0] for t in best],default=None))
