import sys,os; sys.path.insert(0,'/home/claude/stairs'); sys.path.insert(0,'/home/claude/forever-db/tools/navmesh'); sys.path.insert(0,'/home/claude/brm/stub')
import numpy as np, get as g, geom
class S:
    def read(self,f):
        g.get([f]); d=g.rd(f); return d or None
geom.M2MIN=1.0
w=geom.World(S(),775971)
print('tiles',len(w.maid))
for tx in (33,34):
    for ty in (45,46):
        g.get([e for e in w.maid[(tx,ty)][:4]])
        V,T,A,box=geom.tile_geometry(w,tx,ty,14.0)
        np.savez(f'{tx}_{ty}.npz',V=np.array(V,float).reshape(-1,3),T=np.array(T,int).reshape(-1,3)); print(tx,ty,len(T),box,flush=True)
# doodads and wmos near the mountain
for tx in (33,34):
    for ty in (45,46):
        for p in w.placements(tx,ty):
            if p[0]=='wmo' : print(p)
