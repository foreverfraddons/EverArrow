# Excavation Site: Wetlands (2998): its blocks for Rooms.lua and Outline.lua. The areas: the game's own area of each 33.3 yd square of terrain
# (land.py); of the land without a name of its own only what can be walked to from the portal (the walking map); the outline: that walkable ground
import sys,re,math,collections
import numpy as np, cv2
sys.path.insert(0,'/tmp'); from g98 import G
g=collections.defaultdict(list)
for l in open('/tmp/grid98.txt'): x,y,h=l.split(); g[(int(x)//2,int(y)//2)].append(float(h))
st=[((-3704//2,-2370//2),min(g[(-3704//2,-2370//2)],key=lambda h:abs(h-169)))]; seen=set(st)
while st:
    (x,y),h=st.pop()
    for d in ((1,0),(-1,0),(0,1),(0,-1)):
        k=(x+d[0],y+d[1])
        for h2 in g.get(k,()):
            if abs(h2-h)<=2 and (k,h2) not in seen: seen.add((k,h2)); st.append((k,h2))
cell={k for k,_ in seen}; zs=sorted(h for _,h in seen); print('ground',len(cell)*4,'sq yd','z',zs[0],zs[len(zs)//100],zs[-len(zs)//100],zs[-1])
print('x',min(k[0] for k in cell)*2,max(k[0] for k in cell)*2,'y',min(k[1] for k in cell)*2,max(k[1] for k in cell)*2)
sq=collections.Counter((math.floor((17066.667-k[0]*2)/33.3333),math.floor((17066.667-k[1]*2)/33.3333)) for k in cell)
N={'16732':"Excavation Site: Wetlands",'16877':'Lost Marsh','16878':"Stalker's Thicket",'16879':'Site of the Guardian','16880':'Lost Dig Site'}
names=sorted(N.values()); by=collections.defaultdict(set)
ok={k for k,(a,d,z) in G.items() if d!='-'}
# (in one piece with the portal's square: no lone cave under the hills)
main=set(); st=[(623,583)]
while st:
    k=st.pop()
    if k in main or k not in ok: continue
    main.add(k); st+=[(k[0]+a,k[1]+b) for a,b in((1,0),(-1,0),(0,1),(0,-1))]
print('squares walked to',len(ok),'in one piece',len(main),'left out',sorted(ok-main))
for k in main: by[N[G[k][0]]].add(k)
for k,(a,d,z) in G.items():
    if a!='16732': by[N[a]].add(k)
cell={c for c in cell if (math.floor((17066.667-c[0]*2)/33.3333),math.floor((17066.667-c[1]*2)/33.3333)) in main}; zs=sorted(h for c,h in seen if c in cell)
r=lambda v: ('%.1f'%v).rstrip('0').rstrip('.')
def boxes(s):
    s=set(s); o=[]
    while s:
        best=None
        for (a,b) in s:
            w=1
            while (a,b+w) in s: w+=1
            h=1
            while all((a+h,b+i) in s for i in range(w)): h+=1
            if best is None or w*h>best[0]: best=(w*h,a,b,h,w)
        _,a,b,h,w=best
        for i in range(h):
            for j in range(w): s.discard((a+i,b+j))
        o.append((17066.667-(a+h)*33.3333,17066.667-a*33.3333,17066.667-(b+w)*33.3333,17066.667-b*33.3333))
    return o
ar=[]
for i,n in enumerate(names,1):
    b=boxes(by[n]); print(n,len(by[n]),len(b)); ar.append('      { %d, %s },'%(i,', '.join(r(v) for q in b for v in q)))
P=[(7287260,34,38),(7287262,35,38),(7287264,36,38),(7473476,37,38),(7287266,34,39),(7287268,35,39),(7287270,36,39),(7473482,37,39)]
ground=', '.join('%d, %s, %s'%(f,r(17066.667-(ty+.5)*533.3333),r(17066.667-(tx+.5)*533.3333)) for f,tx,ty in P)
rooms='''  [2998] = { -- Excavation Site: Wetlands
    -- (tools/dungeons/land98.py, ticket T-0047: the dungeon is a part of the hills only - all the land in its files was drawn, with holes. areas: name
    -- index, x0, x1, y0, y1, ... boxes of 33.3 yd, the game's own area of each piece of terrain; the land without a name: where you can walk)
    names = { %s },
    ground = { %s },
    open = true, z = { %d, %d },
    areas = {
%s
    },
  },
'''%(', '.join('"%s"'%n for n in names),ground,math.floor(zs[len(zs)//500])-5,math.ceil(zs[-len(zs)//500])+5,'\n'.join(ar))
M=np.zeros((560,400),np.uint8); X1,Y1=-3480,-1440
for a,b in cell: M[(Y1-b*2)//2,(X1-a*2)//2]=1
M=cv2.morphologyEx(M,cv2.MORPH_CLOSE,cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(5,5))); big=cv2.GaussianBlur(cv2.resize(M*255,None,fx=2,fy=2,interpolation=cv2.INTER_LINEAR),(5,5),0)
cs,_=cv2.findContours((big>127).astype(np.uint8),cv2.RETR_CCOMP,cv2.CHAIN_APPROX_NONE); ol=[]
for c in cs:
    if cv2.contourArea(c)<400: continue
    q=cv2.approxPolyDP(c,1.6,True)[:,0]
    if len(q)>=3: ol.append('{145,'+','.join('%d,%d'%(X1-a,Y1-b) for a,b in q)+'}')
print('outline',len(ol),'lines',sum(o.count(',') for o in ol)//2,'points')
A='/home/claude/ea_work/addon/'
s=open(A+'Rooms.lua',encoding='utf8').read(); i=s.index('  [2998] = {'); j=s.index('\n  },\n',i)+6; open(A+'Rooms.lua','w',encoding='utf8').write(s[:i]+rooms+s[j:])
s=open(A+'Outline.lua').read(); s,n=re.subn(r'(?m)^  \[2998\] = .*$','  [2998] = {'+','.join(ol)+'},',s); assert n==1; open(A+'Outline.lua','w').write(s)
s=open(A+'Stairs.lua').read(); s,n=re.subn(r'(?m)^  \[2998\] = .*$','  [2998] = {},',s); assert n==1; open(A+'Stairs.lua','w').write(s)
print(rooms)
