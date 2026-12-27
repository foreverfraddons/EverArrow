import pickle,json
names,loc,grid,(C,X0,X1,Y0,Y1)=pickle.load(open('rooms.pkl','rb'))
ch=lambda n: chr(33+n)
rows=[]
for cx in range((X1-X0)//C):
    out='';prev='';run=0
    def flush():
        global out,run
    cells=[''.join(ch(z)+str(n) for z,n in grid.get((cx,cy),()) if z<=90) for cy in range((Y1-Y0)//C)]
    k=0
    while k<len(cells):
        j=k
        while j<len(cells) and cells[j]==cells[k] and j-k<90: j+=1
        assert len(cells[k])//2<=90
        out+=ch(j-k)+ch(len(cells[k])//2)+cells[k]; k=j
    rows.append(out)
# what the text says in each language the game has: all of a room's names, the English ones too
L=['enUS']+sorted(loc); tx=[]
for i,n in enumerate(names):
    s=[]
    for l in loc:
        for v in loc[l].get(n,[]):
            if v not in s and v!=n: s.append(v)
    tx.append([n]+s)
# one word for two rooms in any language?
allw=[w for t in tx for w in t]; print('words',len(allw),'twice',[w for w in set(allw) if allw.count(w)>1])
q=lambda s: json.dumps(s,ensure_ascii=False)
txt='''-- EverArrow: the Undercity's floors and the part of the city each room belongs to (generated - do not edit).
-- Read out of WoW Forever's own files (1.60.1.71619): the walkable faces of the city's building (its groups) and the name the game gives each group
-- (WMOAreaTable) - the very name it shows you as the subzone. Nothing is guessed: a square lists what the model has there.
-- names: a room's name in every language. rows: from x = x0 up in squares of c yards; in a row from y = y0 up: how many squares are alike, how many
-- floors, then for each its height ((z + 92) / 2) and its room's number. (tools/stairs/rooms.py in the repo)
local I = EverArrow
I.CITYFLOORS = { map = 1458, i = 0, c = %d, x0 = %d, y0 = %d, names = {
%s
}, rows = {
%s
} }
'''%(C,X0,Y0,'\n'.join('  { '+', '.join(q(w) for w in t)+' },' for t in tx),'\n'.join('[==['+r+']==],' for r in rows))
assert not any(r.startswith('\n') or ']==' in r for r in rows)
open('/home/claude/ea_work/addon/FloorNamesUC.lua','w',encoding='utf8').write(txt); print(len(txt)//1024,'KB')
