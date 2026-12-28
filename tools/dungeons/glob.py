# dungeons that are one building: the map's pictures against the client's, by picture id (their origin differs by a constant)
import re,pickle,collections,math
s=open('/home/claude/ea_work/addon/Rooms.lua',encoding='utf8').read()
for m in (34,43,48,70,90,109,229,230,249,349,389,409,429,329,33,36,47,129,189,289,469,531,533,509,309,209):
    b=re.search(r'(?ms)^  \[%d\] = \{.*?^  \},\n'%m,s).group(0); r=pickle.load(open(f'{m}.pkl','rb'))
    have=collections.defaultdict(list)
    for l in re.findall(r'(?m)^    \{ (-?\d.*?) \},$',b):
        v=[float(x) for x in l.split(',')]
        for j in range(3,len(v)-5,6): have[int(v[j])].append((v[j+1],v[j+2]))
    want=collections.defaultdict(list)
    for g in r['G']:
        for p in g['pics']: want[int(p[0])].append((p[1],p[2]))
    d=collections.Counter()
    for f in have:
        if f in want and len(have[f])==1 and len(want[f])==1: d[(round(have[f][0][0]-want[f][0][0]),round(have[f][0][1]-want[f][0][1]))]+=1
    miss=[f for f in want if f not in have]; extra=[f for f in have if f not in want]
    print(m,'pics',sum(map(len,have.values())),'client',sum(map(len,want.values())),'missing',len(miss),miss[:12],'extra',len(extra),extra[:6],'offsets',d.most_common(3),len(d))
