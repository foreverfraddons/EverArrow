# the Undercity's floors and the part of the city the game itself gives each room (WMOAreaTable by the building's groups, name set 1 as placed).
# 4-yard squares; nine spots in each; every walkable floor of the model there (collision faces) with its room's name
exec(open('ucpt.py').read().split("if __name__=='__main__'")[0])
R1={int(r['WMOGroupID']):r for r in W if r['NameSetID']=='1'}
nm=lambda r: r['AreaName_lang'] or A[int(r['AreaTableID'])]['AreaName_lang']
assert all(nm(R1[g])==nm(R0[g]) for g in R1 if g in R0),'name sets differ'
names=sorted({n for n,_,_ in T3}); print(names)
loc={}
for l in 'deDE frFR esES itIT ptBR ruRU koKR zhCN zhTW esMX'.split():
    rows={r['ID']:r for r in csv.DictReader(open(f'wat_{l}.csv',encoding='utf8'))}
    t={}
    for g,r in R1.items():
        s=rows.get(r['ID'],{}).get('AreaName_lang')
        if r['AreaName_lang'] and s: t.setdefault(r['AreaName_lang'],set()).add(s)
    loc[l]={k:sorted(v) for k,v in t.items()}
print(loc['deDE']); print({l:len(v) for l,v in loc.items()})
C=4; X0,X1,Y0,Y1=1236,1880,-88,876
# faces into squares
cell=collections.defaultdict(list)
for n,g,K in T3:
    nn=np.cross(K[:,1]-K[:,0],K[:,2]-K[:,0]); L=np.linalg.norm(nn,axis=1)+1e-9; K=K[nn[:,2]/L>0.6]
    for t in K:
        a,b=t.min(0),t.max(0)
        for cx in range(int((a[0]-X0)//C),int((b[0]-X0)//C)+1):
            for cy in range(int((a[1]-Y0)//C),int((b[1]-Y0)//C)+1): cell[(cx,cy)].append((n,t))
def zs(x,y,l):
    o=set()
    for n,(a,b,c) in l:
        d=(b[1]-c[1])*(a[0]-c[0])+(c[0]-b[0])*(a[1]-c[1])
        if abs(d)<1e-9: continue
        u=((b[1]-c[1])*(x-c[0])+(c[0]-b[0])*(y-c[1]))/d; v=((c[1]-a[1])*(x-c[0])+(a[0]-c[0])*(y-c[1]))/d
        if u>=-1e-6 and v>=-1e-6 and u+v<=1+1e-6: o.add((round(u*a[2]+v*b[2]+(1-u-v)*c[2],1),n))
    return o
grid={}
for (cx,cy),l in cell.items():
    if not(0<=cx<(X1-X0)//C and 0<=cy<(Y1-Y0)//C): continue
    s=set()
    for i in (.17,.5,.83):
        for j in (.17,.5,.83): s|=zs(X0+(cx+i)*C,Y0+(cy+j)*C,l)
    e=set()
    for z,n in s: e.add((round((z+92)/2),names.index(n)))        # 2 yd steps
    if e: grid[(cx,cy)]=sorted(e)
print('squares',len(grid),'entries',sum(map(len,grid.values())),'max z',max(z for l in grid.values() for z,_ in l))
pickle.dump((names,loc,grid,(C,X0,X1,Y0,Y1)),open('rooms.pkl','wb'))
