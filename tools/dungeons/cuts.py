# which pictures end in a straight cut: opaque along an edge, nothing of the same room next to it, and the edge isn't the room's own end
import pickle,sys,io,collections,math
sys.path.insert(0,'/home/claude/stairs')
import numpy as np
from PIL import Image
from get import get,rd
import re
s=open('/home/claude/ea_work/addon/Rooms.lua',encoding='utf8').read()
IDS=[int(a) for a in sys.argv[1:]] or [int(x) for x in re.findall(r'(?m)^  \[(\d+)\] = \{',s)]
for m in IDS:
    b=re.search(r'(?ms)^  \[%d\] = \{.*?^  \},\n'%m,s).group(0); rows=[[float(x) for x in l.split(',')] for l in re.findall(r'(?m)^    \{ (-?\d.*?) \},$',b)]
    get([int(v[j]) for v in rows for j in range(3,len(v)-5,6)]); bad=[]
    for v in rows:
        P=[v[j:j+6] for j in range(3,len(v)-5,6)]
        for f,x,y,w,h,a in P:
            try: al=np.asarray(Image.open(io.BytesIO(rd(int(f)))).convert('RGBA'))[...,3]>100
            except Exception: bad.append((int(f),'no picture')); continue
            ca,sa=math.cos(a),math.sin(a)
            for nm,e,(u,t) in (('L',al[:,0],(-w,0)),('R',al[:,-1],(w,0)),('T',al[0],(0,h)),('B',al[-1],(0,-h))):
                if e.mean()<.12: continue
                east,north=u*ca-t*sa,u*sa+t*ca; X,Y=x+north,y-east
                if not any(abs(p[1]-X)<w*.6 and abs(p[2]-Y)<h*.6 for p in P if p[0]!=f): bad.append((int(f),nm,round(float(e.mean()),2)))
    if bad: print(m,len(bad),sorted(bad,key=lambda t:-t[-1] if len(t)>2 else 0)[:10])
