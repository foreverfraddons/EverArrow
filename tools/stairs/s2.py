import struct,pickle,time,re,collections
from get import *
from s1c import chunks
P,N=pickle.load(open('p.pkl','rb')); t=time.time()
W=sorted({v[1] for v in P.values() if v[0]=='wmo'}); get(W)
G={}; M={}; D={}
for w in W:
    ng=0; g=[]; tex=[]; modn=[]
    for tag,b in chunks(rd(w)):
        if tag=='MOHD': ng=struct.unpack_from('<I',b,4)[0]
        elif tag=='GFID': g=list(struct.unpack_from('<%dI'%(len(b)//4),b))
        elif tag=='MOMT': tex=[struct.unpack_from('<16I',b,i*64) for i in range(len(b)//64)]
        elif tag=='MODI': modn=list(struct.unpack_from('<%dI'%(len(b)//4),b))
    G[w]=g[:ng]; M[w]=tex; D[w]=modn
print('groups',sum(map(len,G.values())),'got',get([x for g in G.values() for x in g]),time.time()-t)
pickle.dump((G,M,D),open('w.pkl','wb'))
c=collections.Counter()
for w,ts in M.items():
    for m in ts:
        for k in (3,6,9):
            n=N.get(m[k],'')
            if re.search('stair|step',n): c[n]+=1
print(len(c)); print('\n'.join(f'{v} {k}' for k,v in c.most_common(120)))
dd=collections.Counter(N.get(x,'') for m in D.values() for x in m if re.search('stair|step|ladder',N.get(x,'')))
print(dd.most_common(80))
print('no name for texture',sum(1 for ts in M.values() for m in ts if m[3] and m[3] not in N),'of',sum(len(t) for t in M.values()))
