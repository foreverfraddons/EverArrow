import sys; sys.path.insert(0,'/home/claude/stairs'); sys.path.insert(0,'/home/claude/forever-db/tools/navmesh'); sys.path.insert(0,'/home/claude/brm/stub')
import numpy as np, get as g, geom
class S:
    def read(self,f):
        g.get([f]); d=g.rd(f); return d or None
geom.M2MIN=1.0
S_=S()
for root,tiles in ((782779,[(35,33),(36,33),(35,34),(36,34)]),(775971,[(29,52),(29,53),(28,52),(28,53)])):
    w=geom.World(S_,root); print(root,'tiles',len(w.maid),flush=True)
    for tx,ty in tiles:
        g.get([e for e in w.maid[(tx,ty)][:4]])
        V,T,A,box=geom.tile_geometry(w,tx,ty,14.0)
        np.savez(f'{root}_{tx}_{ty}.npz',V=np.array(V,float).reshape(-1,3),T=np.array(T,int).reshape(-1,3)); print(tx,ty,len(T),box,flush=True)
        for p in w.placements(tx,ty):
            if p[0]=='wmo': print('  ',p)
