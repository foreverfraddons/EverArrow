# the maps made earlier, put right from the client's files: land without holes and without blank pictures, the rooms' names of the set the game
# placed, no buildings that came along with a copy of the open world
import pickle,re,math,collections,csv,io,sys
import numpy as np
sys.path.insert(0,'/home/claude/stairs')
from PIL import Image
from build import A,BY,foreign,sq,S,O,r1
from get import get,rd
AD='/home/claude/ea_work/addon/'; s=open(sys.argv[1],encoding='utf8').read()   # (Rooms.lua as it was before)
NEW={2970,2974,2981,2994,3001,3039,3049,3052,2998,2999}
spw=collections.defaultdict(list)
for l in open('/tmp/spawns.txt'): i,x,y=l.split(); spw[int(i)].append((float(x),float(y)))
def flat(f):
    try: a=np.asarray(Image.open(io.BytesIO(rd(f))).convert('L')).astype(float); return a.std()<3
    except Exception: return True
# (a name the game has on another continent only: these maps are pieces of the world at its own coordinates, so most names are true. Not true:
# the ones that are only the name of the building's model)
MODEL={"Temple of Bethekk","Bolgan's Hole","Bandit Hideout","Shadow Hold","Slither Rock","Galardell Valley","Arathi Basin","Durotar"}
# buildings out of reach of the dungeon (walked on its walking map): copies of Ashenvale round Demon Fall Canyon
DROP={2784:{50215464,50215227,50214948}}
ARR={209:[(1213.5,841.6)],36:[(-16.4,-383.1)],129:[(2592.6,1107.5)],289:[(196.4,127.1)],309:[(-11916.1,-1230.5)],33:[(-229.1,2109.2)],469:[(-7673,-1106.1)],509:[(-8429.7,1512.1)],533:[(3005.7,-3447.8)]}
rep=[]
for q in list(re.finditer(r'(?ms)^  \[(\d+)\] = \{( -- [^\n]*)?\n(.*?)^  \},\n',s))[::-1]:
    m=int(q.group(1)); b=q.group(3)
    if m in NEW or m==329: continue
    r=pickle.load(open(f'{m}.pkl','rb')); C=r['C']; T=r['T']
    nm=[x.replace('\\"','"') for x in re.findall(r'"((?:[^"\\]|\\.)*)"',re.search(r'names = \{(.*?)\},\n',b,re.S).group(1))]
    byf=collections.defaultdict(list)
    for g in r['G']:
        for p in g['pics']: byf[p[0]].append((p[1],p[2],g))
    own={k for k,v in C.items() if v[0] and int(A.get(v[0],{}).get('ContinentID',-1))==m}
    R=[]; ch=collections.Counter(); dr=collections.Counter()
    for l in re.findall(r'(?m)^    \{ (-?\d.*?) \},$',b):
        v=[x.strip() for x in l.split(',')]; k=int(float(v[2]))%1000; out=int(float(v[2]))>=1000; n=nm[k-1] if k else ''
        c=byf.get(int(float(v[3])),[]); x,y=float(v[4]),float(v[5]); near=[t for t in c if abs(t[0]-x)+abs(t[1]-y)<3] or (c if len(c)==1 or r['gwmo'] else [])
        n2=near[0][2]['name'] if near else n.strip()
        if near and near[0][2]['uid'] in DROP.get(m,()): dr[n2]+=1; continue
        if n2 in MODEL and foreign(n2,m) or n2 in ('Durotar','Arathi Basin'): ch[(n2,'')]+=1; n2=''
        if m>2700 and own and near and m!=2902:       # (2902: a hive half over the edge stays whole, as far as there's land drawn)
            a,cc=sq(x,y)
            if not any((a+i,cc+j) in own for i in(-1,0,1) for j in(-1,0,1)): dr['(off its land) '+n2]+=1; continue
        if m==2959 and foreign(n2,m): dr[n2]+=1; continue
        if n2!=n: ch[(n,n2)]+=1
        R.append((v,out,n2))
    # the land
    op='open = true' in b; gr=[]; note=''
    if T:
        if m==531: tl={(math.floor((O-2010.6)/(S*16)),math.floor((O+8231.3)/(S*16)))}   # (the courtyard you come in by)
        elif m<2700:
            P=[(float(v[i+1]),float(v[i+2]),max(float(v[i+3]),float(v[i+4]))/2) for v,_,_ in R for i in range(3,len(v)-5,6)]; sp=spw.get(m,[])
            tl=set()
            old=[float(x) for x in re.findall(r'-?\d+\.?\d*',(re.search(r'ground = \{(.*?)\}',b) or [0,''])[1])]
            if old:
                for x,y in ARR.get(m,()): tl.add((math.floor((O-y)/(S*16)),math.floor((O-x)/(S*16))))
                for x,y in sp: tl.add((math.floor((O-y)/(S*16)),math.floor((O-x)/(S*16))))
                for x,y,h in P: tl.add((math.floor((O-y)/(S*16)),math.floor((O-x)/(S*16))))
            if m==209: tl={t for t in tl if O-(t[1]+1)*S*16<2000}   # (two things of the open world far north, out of reach)
        elif m==2832: tl=set(T)
        elif m==2875: tl={t for t in T if any((t[0]*16+i,t[1]*16+j) in own for i in range(16) for j in range(16))}
        elif m in (2959,): tl=None
        elif m==2856:
            sub=[k for k,v in C.items() if v[0] and A.get(v[0],{}).get('ParentAreaID')=='16236']; tl={(a//16,c//16) for a,c in sub}
        elif re.search(r'ground = ',b): tl=set(T)
        else: tl=set()
        if tl is None: gr=None
        elif tl:
            X=range(min(t[0] for t in tl),max(t[0] for t in tl)+1); Y=range(min(t[1] for t in tl),max(t[1] for t in tl)+1)
            full=[(x,y) for y in Y for x in X] if m!=2832 else sorted(tl,key=lambda t:(t[1],t[0]))
            get([T[t][7] for t in full if t in T and T[t][7]])
            ok=[t for t in full if t in T and T[t][7] and not flat(T[t][7])]
            if len(ok)==len(full) or op or m==2832: gr=ok; note=f'{len(ok)}/{len(full)}'
            else:
                # (indoors, and the land has gaps: no land behind the rooms at all, rather than a piece of it)
                gr=ok if len(ok)>=.9*len(full) else []; note=f'{len(ok)}/{len(full)} -> {len(gr)}'
    if m==48:                                     # (ten pictures of the lake and Aku'mai's cave the first tool left out)
        for v,_,_ in R:
            for g in r['G']:
                P=[p for p in g['pics']]
                if any(int(p[0])==int(float(v[3])) for p in P):
                    have={int(float(v[j])) for j in range(3,len(v)-5,6)}
                    for p in P:
                        if int(p[0]) not in have: v+=['%d'%p[0],r1(p[1]-O),r1(p[2]-O),'%d'%p[3],'%d'%p[4],str(p[5])]
    if op and gr and m>2700:                      # (nothing hangs in the air beside the land)
        gp=[(O-(t[1]+.5)*S*16,O-(t[0]+.5)*S*16) for t in gr]; n0=len(R)
        R=[q2 for q2 in R if any(abs(float(q2[0][j+1])-x)<266.7 and abs(float(q2[0][j+2])-y)<266.7 for j in range(3,len(q2[0])-5,6) for x,y in gp)]
        if len(R)<n0: dr['(beside the land)']+=n0-len(R)
    names=[]
    for _,_,n in R:
        if n and n not in names: names.append(n)
    L=['    names = { '+', '.join('"%s"'%n.replace('\\','\\\\').replace('"','\\"') for n in names)+' },' if names else '    names = {  },']
    if op: L.append('    open = true,')
    for l in b.split('\n'):
        if l.startswith('    --'): L.append(l)
        if gr is None and l.startswith('    ground'): L.append(l)
    if gr: L.append('    ground = { '+', '.join('%d, %s, %s'%(T[t][7],r1(O-(t[1]+.5)*S*16),r1(O-(t[0]+.5)*S*16)) for t in gr)+' },')
    if m==2856: 
        bx=[(O-(c+1)*S,O-c*S,O-(a+1)*S,O-a*S) for a,c in sub]; L.append('    box = { %s },'%', '.join(r1(v) for v in (min(t[0] for t in bx),max(t[1] for t in bx),min(t[2] for t in bx),max(t[3] for t in bx))))
    if m==209: L.append('    box = { 1180, 1950, 620, 1333.3 },')
    if m==47: L.append('    box = { 1874, 2323, 1325, 2108 },')   # (its one picture is mostly empty)
    if m==2832:
        left=set(gr); parts=[]
        while left:
            st=[left.pop()]; c=set(st)
            while st:
                x,y=st.pop()
                for d in((1,0),(-1,0),(0,1),(0,-1)):
                    t=(x+d[0],y+d[1])
                    if t in left: left.discard(t); c.add(t); st.append(t)
            parts.append((O-(max(t[1] for t in c)+1)*S*16,O-min(t[1] for t in c)*S*16,O-(max(t[0] for t in c)+1)*S*16,O-min(t[0] for t in c)*S*16,len(c)))
        # (each piece's zone: the one most of its own squares lie in)
        def zone(p):
            c=collections.Counter()
            for (a,cc) in own:
                x,y=O-(cc+.5)*S,O-(a+.5)*S
                if p[0]<x<p[1] and p[2]<y<p[3]:
                    e=A[C[(a,cc)][0]]; c[e['AreaName_lang'] if e['ParentAreaID']=='0' else A[int(e['ParentAreaID'])]['AreaName_lang']]+=1
            print(p,c.most_common(5)); return c.most_common(1)[0][0]
        parts=sorted((zone(p),)+p[:4] for p in parts); L.append('    parts = { '+', '.join('{ "%s", %s }'%(p[0],', '.join(r1(v) for v in p[1:])) for p in parts)+' },'); note+=' parts %d'%len(parts)
    if op and m>2700 and m not in (2856,2832,2959):
        ow=own or {k for k,v in C.items() if v[0]}; gt=set(gr)
        ow=[k for k in ow if (k[0]//16,k[1]//16) in gt]
        L.append('    box = { %s },'%', '.join(r1(v) for v in (O-(max(k[1] for k in ow)+1)*S,O-min(k[1] for k in ow)*S,O-(max(k[0] for k in ow)+1)*S,O-min(k[0] for k in ow)*S))); note+=' box'
    for v,out,n in R:
        v=list(v); v[2]=str((names.index(n)+1 if n else 0)+(1000 if out else 0)); L.append('    { '+', '.join(v)+' },')
    s=s[:q.start(3)]+'\n'.join(L)+'\n'+s[q.end(3):]
    rep.append((m,'open' if op else '',len(R),'land',note,'renamed',ch.most_common(12),'dropped',dr.most_common(12)))
for x in rep[::-1]: print(*x)
if '-w' in sys.argv: open(AD+'Rooms.lua','w',encoding='utf8').write(s); print('written')
