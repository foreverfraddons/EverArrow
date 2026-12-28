# scan.pkl -> the blocks of Rooms.lua (and the pictures' ids). usage: build.py <instance> ...
# Only the dungeon's own land and buildings: the game's area id of each terrain square; a building counts by the square it stands on.
import pickle,sys,math,collections,csv,re
A={int(r['ID']):r for r in csv.DictReader(open('/home/claude/stairs/AreaTable.csv',encoding='utf8'))}
S=100/3; O=17066.6667
sq=lambda x,y:(math.floor((O-y)/S),math.floor((O-x)/S))
r1=lambda v:(('%.1f'%v).rstrip('0').rstrip('.') or '0').replace('-0','0') if abs(v)<.05 else ('%.1f'%v).rstrip('0').rstrip('.')
BY=collections.defaultdict(set)
for a in A.values(): BY[a['AreaName_lang']].add(int(a['ContinentID']))
foreign=lambda n,m: bool(n) and n in BY and m not in BY[n]
def boxes(s):
    s=set(s); o=[]
    while s:
        best=None
        for (b,a) in s:
            w=1
            while (b+w,a) in s: w+=1
            h=1
            while all((b+i,a+h) in s for i in range(w)): h+=1
            if best is None or w*h>best[0]: best=(w*h,a,b,h,w)
        _,a,b,h,w=best
        for i in range(h):
            for j in range(w): s.discard((b+j,a+i))
        o.append((O-(a+h)*S,O-a*S,O-(b+w)*S,O-b*S))
    return o
CFG={2970:{},2974:{},2994:dict(land=False),3001:dict(drop=('nd_titanoverlook03.wmo',)),   # (the gate outside, in Un'Goro: the portal of the open world stands in it)
 3039:{},3049:{},3052:dict(land=False),2981:dict(main=(16597,16590),win=(-5900,-4050,3500,6400))}
def build(m,title):
    r=pickle.load(open(f'{m}.pkl','rb')); C=r['C']; cfg=CFG.get(m,{}); T=r['T']
    own={k:v for k,v in C.items() if v[0] and int(A.get(v[0],{}).get('ContinentID',-1))==m}
    top=[a for a in {v[0] for v in own.values()} if A[a]['ParentAreaID']=='0']
    subs=collections.defaultdict(set)
    for k,v in own.items():
        if v[0] not in top: subs[A[v[0]]['AreaName_lang']].add(k)
    if m==2981:                                   # (its parts are areas of their own, far from each other)
        for k,v in own.items():
            n=A[v[0]]['AreaName_lang']
            if n!='Hyjal Summit': subs[n].add(k)
    win=cfg.get('win')
    inw=lambda x,y: not win or (win[0]<=x<=win[1] and win[2]<=y<=win[3])
    land0=cfg.get('land',True); subs0=set().union(*subs.values()) if subs else set()
    G=[]
    for g in r['G']:
        if 'collisionpane' in g['wmo'] or g['wmo'] in cfg.get('drop',()): continue
        X=sum(p[1] for p in g['pics'])/len(g['pics']); Y=sum(p[2] for p in g['pics'])/len(g['pics'])
        if cfg.get('land',True):
            a,b=sq(X,Y)
            if not any((a+i,b+j) in own for i in(-1,0,1) for j in(-1,0,1)): continue
        if inw(X,Y): G.append(g)
    # (a building that came along with a copy of the open world: its rooms carry the name of a place elsewhere, or it stands away from every named part)
    G=[g for g in G if not foreign(g['name'],m)]
    if land0 and subs0:
        near={g['uid'] for g in G if g['name'] and not foreign(g['name'],m)}
        for g in G:
            for p in g['pics']:
                a,b=sq(p[1],p[2])
                if any((a+i,b+j) in subs0 for i in range(-2,3) for j in range(-2,3)): near.add(g['uid'])
        out={(g['wmo'],g['uid']) for g in G if g['uid'] not in near}; G=[g for g in G if g['uid'] in near]
        if out: print('   left out, away from the named parts:',out)
    land=cfg.get('land',True)
    if land:
        subs={n:{k for k in s if inw(own[k][1]-S/2,own[k][2]-S/2)} for n,s in subs.items()}; subs={n:s for n,s in subs.items() if s}
    else: subs={}
    # what the map fits: the named parts, the buildings, the portal (all of the land when nothing in it has a name)
    P=[]
    for s in subs.values():
        for (a,b) in s: P+=[(O-b*S,O-a*S),(O-(b+1)*S,O-(a+1)*S)]
    for g in G:
        for p in g['pics']: P+=[(p[1]-p[4]/2,p[2]-p[3]/2),(p[1]+p[4]/2,p[2]+p[3]/2)] if True else []
    if land and not subs:
        for (a,b) in own: P+=[(O-b*S,O-a*S),(O-(b+1)*S,O-(a+1)*S)]
    box=[min(p[0] for p in P),max(p[0] for p in P),min(p[1] for p in P),max(p[1] for p in P)]
    gr=[]; miss=[]
    if land:
        Y=list(range(math.floor((O-box[1])/(S*16)),math.floor((O-box[0])/(S*16)-1e-6)+1)); Xs=list(range(math.floor((O-box[3])/(S*16)),math.floor((O-box[2])/(S*16)-1e-6)+1))
        # (a row or column of pictures at the edge with next to nothing of the dungeon on it is left away; no picture is taken out of the middle)
        cnt=lambda tx,ty: sum((tx*16+i,ty*16+j) in own for i in range(16) for j in range(16)) if T.get((tx,ty)) else 0
        while len(Y)>1 and sum(cnt(x,Y[0]) for x in Xs)<8: Y.pop(0)
        while len(Y)>1 and sum(cnt(x,Y[-1]) for x in Xs)<8: Y.pop()
        while len(Xs)>1 and sum(cnt(Xs[0],y) for y in Y)<8: Xs.pop(0)
        while len(Xs)>1 and sum(cnt(Xs[-1],y) for y in Y)<8: Xs.pop()
        for ty in Y:
            for tx in Xs:
                f=T.get((tx,ty)); f=f and f[7]
                if f: gr.append((f,O-(ty+.5)*S*16,O-(tx+.5)*S*16))
                else: miss.append((tx,ty))
    if gr: box=[max(box[0],min(q[1] for q in gr)-S*8),min(box[1],max(q[1] for q in gr)+S*8),max(box[2],min(q[2] for q in gr)-S*8),min(box[3],max(q[2] for q in gr)+S*8)]
    names=[]
    for g in sorted(G,key=lambda g:g['z0']):
        if g['name'] and g['name'] not in names: names.append(g['name'])
    names=sorted(names)+[n for n in sorted(subs) if n not in names]
    L=[f'  [{m}] = {{ -- {title}','    names = { '+', '.join('"%s"'%n.replace('"','\\"') for n in names)+' },']
    if land: L.append('    open = true,')
    if gr: L.append('    ground = { '+', '.join('%d, %s, %s'%(f,r1(x),r1(y)) for f,x,y in gr)+' },')
    L.append('    box = { '+', '.join(r1(v) for v in box)+' },')
    if subs:
        zz=sorted(z for n,s in subs.items() for k in s for z in (own[k][3][0],own[k][3][1])); L.append('    z = { %d, %d },'%(zz[len(zz)//50]-5,zz[-len(zz)//50]+5)); L.append('    areas = {')
        for n in sorted(subs): L.append('      { %d, %s },'%(names.index(n)+1,', '.join(r1(v) for q in boxes(subs[n]) for v in q)))
        L.append('    },')
    np=0
    for g in sorted(G,key=lambda g:g['z0']):
        q=[r1(g['z0']),r1(g['z1']),str((names.index(g['name'])+1 if g['name'] else 0)+(1000 if g['out'] else 0))]
        for p in g['pics']: q+=[str(p[0]),r1(p[1]),r1(p[2]),r1(p[3]),r1(p[4]),('%.3f'%p[5]).rstrip('0').rstrip('.') or '0']; np+=1
        L.append('    { '+', '.join(q)+' },')
    L.append('  },')
    return '\n'.join(L)+'\n',dict(rooms=len(G),pics=np,land=len(gr),miss=miss,names=names,box=box,areas={n:len(s) for n,s in subs.items()},ids=[f for f,_,_ in gr]+[p[0] for g in G for p in g['pics']])
if __name__=='__main__':
    N={int(r['ID']):r['MapName_lang'] for r in csv.DictReader(open('/tmp/Map.csv',encoding='utf8'))}
    for m in [int(a) for a in sys.argv[1:]] or CFG:
        b,i=build(m,N[m]); open(f'{m}.lua','w',encoding='utf8').write(b); pickle.dump(i,open(f'{m}.info','wb')); print(m,N[m],{k:v for k,v in i.items() if k!='ids'},len(b))
