# every building placed on the two continents
import struct,pickle,time
from get import *
def chunks(d):
    i=0
    while i+8<=len(d):
        t=d[i:i+4][::-1].decode('latin1'); n=struct.unpack_from('<I',d,i+4)[0]; yield t,d[i+8:i+8+n]; i+=8+n
W={0:775971,1:782779}; O=32*1600/3
t=time.time(); get(W.values())
maid={}
for m,w in W.items():
    for tag,b in chunks(rd(w)):
        if tag=='MAID':
            for i in range(4096):
                e=struct.unpack_from('<8I',b,i*32)
                if e[0]: maid[(m,i%64,i//64)]=e
print('tiles',len(maid)); print('fetched',get([e[1] for e in maid.values()]),time.time()-t)
P={}
for (m,tx,ty),e in maid.items():
    for tag,b in chunks(rd(e[1])):
        if tag=='MODF':
            for i in range(len(b)//64):
                nid,uid=struct.unpack_from('<2I',b,i*64); pos=struct.unpack_from('<3f',b,i*64+8); rot=struct.unpack_from('<3f',b,i*64+20)
                lo=struct.unpack_from('<3f',b,i*64+32); hi=struct.unpack_from('<3f',b,i*64+44); fl,ds,ns,sc=struct.unpack_from('<4H',b,i*64+56)
                P[(m,uid)]=('wmo',nid,pos,rot,sc/1024 if fl&4 else 1.0,ds,fl)
        elif tag=='MDDF':
            for i in range(len(b)//36):
                nid,uid=struct.unpack_from('<2I',b,i*36); pos=struct.unpack_from('<3f',b,i*36+8); rot=struct.unpack_from('<3f',b,i*36+20); sc,fl=struct.unpack_from('<2H',b,i*36+32)
                P[(m,'d',uid)]=('m2',nid,pos,rot,sc/1024.0,0,fl)
names={}
need={v[1] for v in P.values()}
for l in open('listfile.csv',encoding='utf8'):
    a,b=l.rstrip('\n').split(';',1)
    names[int(a)]=b
pickle.dump((P,names),open('p.pkl','wb'))
w={v[1] for v in P.values() if v[0]=='wmo'}; d={v[1] for v in P.values() if v[0]=='m2'}
print('wmo placed',sum(v[0]=='wmo' for v in P.values()),'different',len(w),'m2 different',len(d),'fids by name',sum(not(v[6]&(8 if v[0]=='wmo' else 0x40)) for v in P.values()))
import re
r=re.compile(r'stair|steps|ladder|_step')
print([names.get(x,x) for x in d if r.search(names.get(x,''))][:80]); print([names.get(x,x) for x in w if r.search(names.get(x,''))][:40])
