# everything the client's files hold of a dungeon: buildings and their minimap pictures (as _Navmesh/mm/gen.py, without the client: wago's files),
# terrain squares with the game's area, portals, water. -> scan.pkl
import sys,struct,csv,math,pickle,collections
sys.path.insert(0,'/home/claude/stairs')
import os; os.chdir('/home/claude/stairs')
from get import get,rd
from s1c import chunks
from land import wdt,cells,A
import numpy as np
O=32*1600/3
exec(open('/tmp/ucgeo.py').read()[open('/tmp/ucgeo.py').read().index('def rot(r)'):].split('tris=[]')[0]) if os.path.exists('/tmp/ucgeo.py') else None
blocks=collections.defaultdict(lambda:collections.defaultdict(list))
for r in csv.DictReader(open('db_WMOMinimapTexture.csv',encoding='utf8')): blocks[int(r['WMOID'])][int(r['GroupNum'])].append((int(r['BlockX']),int(r['BlockY']),int(r['FileDataID'])))
names={(int(r['WMOID']),int(r['NameSetID']),int(r['WMOGroupID'])):(r['AreaName_lang'],int(r['AreaTableID'])) for r in csv.DictReader(open('WMOAreaTable.csv',encoding='utf8'))}
L={}
for l in open('listfile.csv',encoding='utf8',errors='ignore'):
    a,_,b=l.partition(';'); L[int(a)]=b.strip()
def scan(m,w):
    T,mw=wdt(w); C=cells(T); get([f[1] for f in T.values()]+[f[2] for f in T.values()]); pl={}; por=[]
    def modf(c):
        for i in range(0,len(c),64):
            fid,uid=struct.unpack_from('<II',c,i); pos=struct.unpack_from('<3f',c,i+8); ro=struct.unpack_from('<3f',c,i+20); fl,ds,ns,sc=struct.unpack_from('<4H',c,i+56)
            pl[(fid,uid)]=(fid,pos,ro,sc/1024 if fl&4 else 1.0,ns)
    if mw: modf(mw)
    for f in T.values():
        for k in(1,2):
            for t,c in chunks(rd(f[k])):
                if t=='MODF': modf(c)
                if t=='MDDF':
                    for i in range(0,len(c),36):
                        q,u,a,b,cc,ra,rb,rc=struct.unpack_from('<II6f',c,i); n=L.get(q,'')
                        if 'portal' in n.lower(): por.append((n.split('/')[-1],round(O-cc,1),round(O-a,1),round(b,1),round(rb)))
    get([p[0] for p in pl.values()]); G=[]
    roots={}
    for fid in {p[0] for p in pl.values()}:
        rc={}
        for t,b in chunks(rd(fid)): rc.setdefault(t,b)
        if 'MOHD' in rc: roots[fid]=rc
    get([x for rc in roots.values() if struct.unpack_from('<I',rc['MOHD'],32)[0] in blocks for x in struct.unpack('<%dI'%(len(rc['GFID'])//4),rc['GFID'])])
    get([p[2] for rc in roots.values() for l in blocks.get(struct.unpack_from('<I',rc['MOHD'],32)[0],{}).values() for p in l])
    for (fid,uid),(_,pos,ro,sc,ns) in pl.items():
        rc=roots.get(fid)
        if not rc: continue
        ng,=struct.unpack_from('<I',rc['MOHD'],4); wid,=struct.unpack_from('<I',rc['MOHD'],32); gf=struct.unpack('<%dI'%(len(rc['GFID'])//4),rc['GFID'])
        R=np.array(rot(ro)); P=np.array((O-pos[2],O-pos[0],pos[1])); wp=lambda x,y,z: P+R@(np.array((x,y,z))*sc)
        for g,rows in sorted(blocks.get(wid,{}).items()):
            if g>=ng: continue
            flags,=struct.unpack_from('<I',rc['MOGI'],g*32); box=struct.unpack_from('<6f',rc['MOGI'],g*32+4); gid=-1
            for t,b in chunks(rd(gf[g]) if g<len(gf) else b''):
                if t=='MOGP': gid,=struct.unpack_from('<I',b,56); break
            nm=names.get((wid,ns,gid)) or names.get((wid,0,gid)); name=(nm[0] or (A[nm[1]]['AreaName_lang'] if nm[1] in A else '')) if nm else ''
            pics=[]
            for bx,by,pf in rows:
                d=rd(pf)
                if d[:4]!=b'BLP2': continue
                pw,ph=struct.unpack('<II',d[12:20]); x0,y0=box[0]+bx*128,box[1]+by*128; zc=(box[2]+box[5])/2
                c=wp(x0+pw/4,y0+ph/4,zc); o=wp(x0,y0,zc); du=wp(x0+1,y0,zc)-o
                pics.append((pf,round(c[0],1),round(c[1],1),pw/2*sc,ph/2*sc,round(math.atan2(du[0],-du[1]),3)))
            if pics:
                z=[wp(box[0],box[1],box[2])[2],wp(box[3],box[4],box[5])[2]]
                G.append(dict(uid=uid,wmo=L.get(fid,str(fid)).split('/')[-1],z0=round(min(z),1),z1=round(max(z),1),name=name.strip(),out=not flags&0x2000,pics=pics,g=g))
    return dict(T=T,C=C,G=G,por=por,pl=[(L.get(p[0],str(p[0])).split('/')[-1],round(O-p[1][2],1),round(O-p[1][0],1),round(p[1][1],1)) for p in pl.values()],gwmo=bool(mw))
if __name__=='__main__':
    M=dict(a.split(':') for a in sys.argv[1:])
    for m,w in M.items():
        r=scan(int(m),int(w)); pickle.dump(r,open(f'/home/claude/dun/{m}.pkl','wb'))
        print(m,'tiles',len(r['T']),'placed',len(r['pl']),'pieces with pictures',len(r['G']),'portals',r['por'][:4],'global' if r['gwmo'] else '',flush=True)
