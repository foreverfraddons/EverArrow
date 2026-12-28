# every dungeon map against the client's files: land and buildings that aren't the dungeon's, holes in the land, room names of another set
import pickle,re,math,collections,csv,os,sys
from build import A,BY,foreign,sq,S,O
N={int(r['ID']):r for r in csv.DictReader(open('/tmp/Map.csv',encoding='utf8'))}
s=open('/home/claude/ea_work/addon/Rooms.lua',encoding='utf8').read()
spw=collections.defaultdict(list)
if os.path.exists('/tmp/spawns.txt'):
    for l in open('/tmp/spawns.txt'): i,x,y=l.split(); spw[int(i)].append((float(x),float(y)))
for m,b in re.findall(r'(?ms)^  \[(\d+)\] = \{(.*?)^  \},',s):
    m=int(m)
    if not os.path.exists(f'{m}.pkl'): print(m,'not scanned'); continue
    r=pickle.load(open(f'{m}.pkl','rb')); C=r['C']
    nm=re.findall(r'"((?:[^"\\]|\\.)*)"',re.search(r'names = \{(.*?)\},\n',b,re.S).group(1))
    G=[]
    for l in re.findall(r'(?m)^    \{ (-?\d.*?) \},$',b):
        v=[float(x) for x in l.split(',')]; k=int(v[2])%1000; G.append((nm[k-1] if k else '',[v[i:i+6] for i in range(3,len(v)-5,6)],v))
    byf={}
    for g in r['G']:
        for p in g['pics']: byf.setdefault((p[0],round(p[1]),round(p[2])),g)
    own=sum(1 for v in C.values() if v[0] and int(A.get(v[0],{}).get('ContinentID',-1))==m)
    wrong=collections.Counter(); nf=0; off=0
    for n,P,v in G:
        g=next((byf.get((int(P[0][0]),round(P[0][1])+i,round(P[0][2])+j)) for i in(-1,0,1) for j in(-1,0,1) if byf.get((int(P[0][0]),round(P[0][1])+i,round(P[0][2])+j))),None)
        if g is None: nf+=1
        elif g['name']!=n: wrong[(n,g['name'])]+=1
        if own:
            a,c=sq(sum(p[1] for p in P)/len(P),sum(p[2] for p in P)/len(P)); o=[C.get((a+i,c+j)) for i in(-1,0,1) for j in(-1,0,1)]
            if not any(q and q[0] and int(A.get(q[0],{}).get('ContinentID',-1))==m for q in o): off+=1
    gr=[float(x) for x in re.findall(r'-?\d+\.?\d*',(re.search(r'ground = \{(.*?)\}',b) or [0,''])[1])]; gr=[gr[i:i+3] for i in range(0,len(gr),3)]
    ho=0
    if gr:
        xs=sorted({q[1] for q in gr}); ys=sorted({q[2] for q in gr}); W=round((xs[-1]-xs[0])/533.33+1)*round((ys[-1]-ys[0])/533.33+1); ho=W-len(gr)
    ext=''
    if G:
        X=[p[1] for _,P,_ in G for p in P]; Y=[p[2] for _,P,_ in G for p in P]; ext='%dx%d'%(max(X)-min(X),max(Y)-min(Y))
    sp=spw.get(m,[]); out=0
    if len(sp)>=15 and G:
        for n,P,v in G:
            if not any(any(abs(x-p[1])<p[3]/2+p[4]/2+60 and abs(y-p[2])<p[3]/2+p[4]/2+60 for p in P) for x,y in sp): out+=1
    fr=[n for n in nm if foreign(n,m)]
    print(m,N[m]['MapName_lang'] if m in N else '?','type',N[m]['InstanceType'] if m in N else '','| rooms',len(G),ext,'| land',len(gr),'holes',ho,'OPEN' if 'open = true' in b else '','| own squares',own,'rooms off them',off,'| no spawn near',out if len(sp)>=15 else '-','| names wrong',sum(wrong.values()),wrong.most_common(6),'| foreign',fr[:12],'| not found',nf)
