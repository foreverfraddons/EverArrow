# puts the built blocks into Rooms.lua, Outline.lua (from the rooms' own pictures and the areas), Stairs.lua (none known: no walking map)
import re,sys,math,io,os,pickle
import numpy as np, cv2
from PIL import Image
sys.path.insert(0,'/home/claude/stairs'); from get import get,rd
A='/home/claude/ea_work/addon/'
def setblock(s,m,b):
    r=re.search(r'(?ms)^  \[%d\] = \{.*?^  \},\n'%m,s)
    if r: return s[:r.start()]+b+s[r.end():]
    for q in re.finditer(r'(?m)^  \[(\d+)\] = \{',s):
        if int(q.group(1))>m: return s[:q.start()]+b+s[q.start():]
    i=s.rindex('\n}')+1; return s[:i]+b+s[i:]
def setline(s,m,l):
    s,n=re.subn(r'(?m)^  \[%d\] = .*$'%m,lambda _:l,s)
    if n: return s
    for q in re.finditer(r'(?m)^  \[(\d+)\] = ',s):
        if int(q.group(1))>m: return s[:q.start()]+l+'\n'+s[q.start():]
    i=s.rindex('\n}')+1; return s[:i]+l+'\n'+s[i:]
def outline(b):
    K=1.0; num=lambda t:[float(x) for x in re.findall(r'-?\d+\.?\d*',t)]
    G=[num(l) for l in re.findall(r'(?m)^    \{ (-?\d.*?) \},$',b)]; AR=[num(l)[1:] for l in re.findall(r'(?m)^      \{ (\d+,.*?) \},$',b)]
    zz=re.search(r'z = \{ (-?\d+), (-?\d+) \}',b)
    P=[(v[0],v[i:i+6]) for v in G for i in range(3,len(v)-5,6)]
    xs=[p[1]+d for _,p in P for d in(-p[3],p[3])]+[a for l in AR for i in range(0,len(l),4) for a in l[i:i+2]]; ys=[p[2]+d for _,p in P for d in(-p[3],p[3])]+[a for l in AR for i in range(0,len(l),4) for a in l[i+2:i+4]]
    if not xs: return ''
    X1,Y1=max(xs)+5,max(ys)+5; H,W=int((X1-min(xs)+5)*K)+1,int((Y1-min(ys)+5)*K)+1; fl={}
    get([int(p[0]) for _,p in P])
    for z,(f,x,y,w,h,a) in sorted(P,key=lambda t:t[0]):
        k=next((k for k in fl if abs(k-z)<=12),None)
        if k is None: k=z; fl[k]=np.zeros((H,W),np.uint8)
        try: im=np.asarray(Image.open(io.BytesIO(rd(int(f)))).convert('RGBA'))[...,3]
        except Exception: continue
        ih,iw=im.shape; c,s=math.cos(a),math.sin(a); sx,sy=w*K/iw,h*K/ih; cx,cy=(Y1-y)*K,(X1-x)*K
        M=np.array([[c*sx,s*sy,0],[-s*sx,c*sy,0]],float); M[0,2]=cx-(M[0,0]*iw/2+M[0,1]*ih/2); M[1,2]=cy-(M[1,0]*iw/2+M[1,1]*ih/2)
        fl[k]=np.maximum(fl[k],cv2.warpAffine(im,M,(W,H),flags=cv2.INTER_AREA))
    if AR:
        m=np.zeros((H,W),np.uint8)
        for l in AR:
            for i in range(0,len(l),4): x0,x1,y0,y1=l[i:i+4]; m[max(0,int((X1-x1)*K)):int((X1-x0)*K)+1,max(0,int((Y1-y1)*K)):int((Y1-y0)*K)+1]=255
        fl['land']=cv2.GaussianBlur(m,(0,0),14)
    t,area=1.0,60
    ker=cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(5,5)); M2={k:cv2.morphologyEx((v>=(100 if k!='land' else 127)).astype(np.uint8),cv2.MORPH_CLOSE,ker) for k,v in fl.items()}
    while True:
        out=[]
        for k,mk in M2.items():
            for c in cv2.findContours(mk,cv2.RETR_CCOMP,cv2.CHAIN_APPROX_NONE)[0]:
                if cv2.contourArea(c)<area: continue
                q=cv2.approxPolyDP(c,t,True)[:,0]
                if len(q)>=3: out.append((round(k) if k!='land' else round((int(zz.group(1))+int(zz.group(2)))/2),[(round(X1-b/K),round(Y1-a/K)) for a,b in q]))
        n=sum(len(p) for _,p in out)
        if n<=1100: break
        t*=1.2; area*=1.25
    return ','.join('{%d,'%k+','.join('%d,%d'%p for p in q)+'}' for k,q in out)
if __name__=='__main__':
    R=open(A+'Rooms.lua',encoding='utf8').read(); O=open(A+'Outline.lua').read(); S=open(A+'Stairs.lua').read()
    for m in map(int,sys.argv[1:]):
        b=open(f'/home/claude/dun/{m}.lua',encoding='utf8').read(); R=setblock(R,m,b); o=outline(b); O=setline(O,m,'  [%d] = {%s},'%(m,o)); S=setline(S,m,'  [%d] = {},'%m); print(m,'outline',o.count('{'),'lines',o.count(',')//2,'points')
    open(A+'Rooms.lua','w',encoding='utf8').write(R); open(A+'Outline.lua','w').write(O); open(A+'Stairs.lua','w').write(S)
