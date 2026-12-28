# the outlines of the maps whose rooms changed, and only those stairs that lie in a room that is still there
import re,sys
from put import outline,setline,A
R=open(A+'Rooms.lua',encoding='utf8').read(); O=open(A+'Outline.lua').read(); S=open(A+'Stairs.lua').read()
for m in map(int,sys.argv[1:]):
    b=re.search(r'(?ms)^  \[%d\] = \{.*?^  \},\n'%m,R).group(0); o=outline(b); O=setline(O,m,'  [%d] = {%s},'%(m,o))
    P=[v for l in re.findall(r'(?m)^    \{ (-?\d.*?) \},$',b) for v in [[float(x) for x in l.split(',')]]]
    q=re.search(r'(?m)^  \[%d\] = \{(.*)\},$'%m,S); n=[float(x) for x in q.group(1).split(',') if x.strip()] if q else []
    k=[]; 
    for i in range(0,len(n),4):
        x,y=n[i],n[i+1]
        if any(abs(v[j+1]-x)<=max(v[j+3],v[j+4])*.72+2 and abs(v[j+2]-y)<=max(v[j+3],v[j+4])*.72+2 for v in P for j in range(3,len(v)-5,6)): k+=n[i:i+4]
    if q and m!=48 and len(k)!=len(n): S=setline(S,m,'  [%d] = { %s },'%(m,', '.join('%.1f'%v for v in k)) if k else '  [%d] = {},'%m)
    print(m,'outline',o.count('{'),'stairs',len(n)//4,'->',len(k)//4)
open(A+'Outline.lua','w').write(O); open(A+'Stairs.lua','w').write(S)
