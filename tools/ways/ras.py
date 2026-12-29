import numpy as np,math,pickle
from numba import njit
X0,X1,Y0,Y1=-7700.,-7440.,-1290.,-990.; C=0.5; Z0,Z1=130.,345.
T=[]; seen=set()
for n in ('33_45','33_46','34_45','34_46'):
    d=np.load(n+'.npz'); V,F=d['V'],d['T']; t=V[F]; mn=t.min(1); mx=t.max(1)
    m=(mx[:,0]>=X0)&(mn[:,0]<=X1)&(mx[:,1]>=Y0)&(mn[:,1]<=Y1)&(mx[:,2]>=Z0)&(mn[:,2]<=Z1); T.append(t[m])
T=np.concatenate(T); k=np.unique(np.round(T.reshape(len(T),9),2),axis=0); T=k.reshape(-1,3,3); print(len(T),'triangles')
N=np.cross(T[:,1]-T[:,0],T[:,2]-T[:,0]); L=np.linalg.norm(N,axis=1); ok=L>1e-6; T=T[ok]; nz=np.abs(N[ok][:,2]/L[ok])
nx,ny=int((X1-X0)/C),int((Y1-Y0)/C)
@njit
def ras(T,nz,nx,ny,X0,Y0,C):
    out=[]
    for i in range(len(T)):
        a,b,c=T[i]; 
        if nz[i]<0.05: continue
        x0=min(a[0],b[0],c[0]);x1=max(a[0],b[0],c[0]);y0=min(a[1],b[1],c[1]);y1=max(a[1],b[1],c[1])
        d=(b[1]-c[1])*(a[0]-c[0])+(c[0]-b[0])*(a[1]-c[1])
        if abs(d)<1e-9: continue
        for u in range(max(0,int((x0-X0)/C-.5)),min(nx-1,int((x1-X0)/C+.5))+1):
            for v in range(max(0,int((y0-Y0)/C-.5)),min(ny-1,int((y1-Y0)/C+.5))+1):
                x=X0+(u+.5)*C;y=Y0+(v+.5)*C
                l=((b[1]-c[1])*(x-c[0])+(c[0]-b[0])*(y-c[1]))/d; m=((c[1]-a[1])*(x-c[0])+(a[0]-c[0])*(y-c[1]))/d; n=1-l-m
                if l<-1e-6 or m<-1e-6 or n<-1e-6: continue
                out.append((u,v,l*a[2]+m*b[2]+n*c[2],nz[i]))
    return out
R=np.array(ras(T,nz,nx,ny,X0,Y0,C)); print(len(R)); np.savez('ras.npz',R=R,p=np.array([X0,X1,Y0,Y1,C,nx,ny]))
