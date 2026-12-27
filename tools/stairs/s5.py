import json,math,collections
A=json.load(open('all.json')); bad=collections.Counter(); keep=[]; ex=collections.defaultdict(list)
T=collections.defaultdict(list)
for l in open('v.txt'):
    t=l.split('\t')
    if t[0].strip().isdigit(): T[int(t[0])//10].append([None if x.strip()=='-' else float(x) for x in t[1:4]])
for k,s in enumerate(A):
    way=[s['lo']]+s['mid']+[s['hi']]; L=sum(math.dist(a[:2],b[:2]) for a,b in zip(way,way[1:])); s['L']=L; rs=[]
    for ha,hb,ln in T[k]:
        if ha is None or hb is None: rs.append((3,'no floor'))
        elif abs(ha-s['lo'][2])>2.5 or abs(hb-s['hi'][2])>2.5 or hb-ha<0.6*(s['hi'][2]-s['lo'][2]) and not (abs(ha-s['lo'][2])<=1.3 and abs(hb-s['hi'][2])<=1.3): rs.append((2,'floor at another height'))
        elif ln is None: rs.append((1,'no way'))
        elif ln>(L+5)*1.5+4: rs.append((0,'way goes elsewhere'))
        else: rs.append((-1,None))
    r=min(rs,key=lambda x:x[0])[1]; ha,hb,ln=T[k][1]
    if r: bad[r]+=1; ex[r].append((s['m'],[round(x) for x in s['lo']],round(s['hi'][2]-s['lo'][2],1),ha,hb,ln,round(L,1)))
    else: keep.append(s)
print(len(keep),bad)
for r,e in ex.items():
    c=collections.Counter(x[0] for x in e); print(r,c.most_common(14)); print('   ',e[::max(1,len(e)//5)][:5])
json.dump(keep,open('keep.json','w'))
def at(i,x,y,r=60): return [(s['m'],s['n'],s['why'],s['lo'],s['hi']) for s in keep if s['i']==i and math.dist(s['lo'][:2],(x,y))<r]
print('Brill inn',at(0,2271,243)); print('Goldshire inn',at(0,-9460,20)); print('Stormwind',sum(s['i']==0 and -9100<s['lo'][0]<-8300 and 300<s['lo'][1]<1200 for s in keep)); print('Undercity',sum(s['i']==0 and 1237<s['lo'][0]<1878 and -86<s['lo'][1]<873 for s in keep)); print('Orgrimmar',sum(s['i']==1 and 1300<s['lo'][0]<2200 and -4850<s['lo'][1]<-4000 for s in keep)); print('Andorhal',at(0,1453,-1280,80))
