# City of Dalaran (2959): only what lies on the dungeon's own land (the game's area of each 33.3 yd square of terrain, land.py), not all of Hillsbrad
import re,pickle,math
T,C=pickle.load(open('/home/claude/stairs/land.pkl','rb'))[2959]
own={k for k,v in C.items() if v[0]}
# (a square's width round it: a room's middle can lie just over the edge)
def inside(x,y): a,b=math.floor((17066.667-y)/33.3333),math.floor((17066.667-x)/33.3333); return any((a+i,b+j) in own for i in(-1,0,1) for j in(-1,0,1))
A='/home/claude/ea_work/addon/'; s=open(A+'Rooms.lua',encoding='utf8').read(); i=s.index('  [2959] = {'); j=s.index('\n  },\n',i)+6
out=[];n=[0,0]
r=lambda v:('%.1f'%v).rstrip('0').rstrip('.')
G=[(T[(tx,ty)][7],17066.667-(ty+.5)*533.3333,17066.667-(tx+.5)*533.3333) for tx in(30,31,32) for ty in(30,31,32,33)]
for l in s[i:j].split('\n'):
    if re.match(r'    \{ -?\d',l):
        v=[float(x) for x in re.findall(r'-?\d+\.?\d*',l)]; P=[v[k:k+6] for k in range(3,len(v)-5,6)]
        keep=any(inside(p[1],p[2]) for p in P); n[keep]+=1
        if not keep: continue
    if l.startswith('    ground ='): l='    -- (tools/dungeons/land59.py, with ticket T-0047: the rooms and the land of the dungeon itself, no longer all of Hillsbrad and Alterac round it)\n    ground = { '+', '.join('%d, %s, %s'%(f,r(x),r(y)) for f,x,y in G)+' },'
    out.append(l)
s=s[:i]+'\n'.join(out)+s[j:]; open(A+'Rooms.lua','w',encoding='utf8').write(s); print('rooms left out, kept',n)
s=open(A+'Outline.lua').read(); m=re.search(r'(?m)^  \[2959\] = \{(.*)\},$',s)
if m:
    L=re.findall(r'\{([-\d,]+)\}',m.group(1)); K=[]
    for l in L:
        v=[int(x) for x in l.split(',')]; xs,ys=v[1::2],v[2::2]
        if inside(sum(xs)/len(xs),sum(ys)/len(ys)): K.append('{'+l+'}')
    print('outline',len(L),'->',len(K)); s=s[:m.start()]+'  [2959] = {'+','.join(K)+'},'+s[m.end():]; open(A+'Outline.lua','w').write(s)
s=open(A+'Stairs.lua').read(); m=re.search(r'(?m)^  \[2959\] = \{(.*)\},$',s); v=re.findall(r'-?\d+\.?\d*',m.group(1)); Q=[v[k:k+4] for k in range(0,len(v),4)]; K=[q for q in Q if inside(float(q[0]),float(q[1]))]
print('stairs',len(Q),'->',len(K)); s=s[:m.start()]+'  [2959] = { '+', '.join(x for q in K for x in q)+' },'+s[m.end():]; open(A+'Stairs.lua','w').write(s)
