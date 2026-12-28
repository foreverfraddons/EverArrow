# each new dungeon's land: which 33.3 yd square of its terrain files belongs to which of its own areas (AreaTable), its height, and the land's picture
import struct,sys,csv,pickle
from get import get,rd
from s1c import chunks
A={int(r['ID']):r for r in csv.DictReader(open('AreaTable.csv',encoding='utf8'))}
def wdt(fid):
    get([fid]); d=rd(fid); mp=None; maid=None; mwmo=None
    for t,c in chunks(d):
        if t=='MAID': maid=c
        if t=='MAIN': mp=c
        if t=='MODF': mwmo=c
    T={}
    if maid:
        for y in range(64):
            for x in range(64):
                f=struct.unpack_from('<8I',maid,(y*64+x)*32)
                if f[0]: T[(x,y)]=f          # root,obj0,obj1,tex0,lod,mapTex,mapTexN,minimap
    return T,mwmo
def cells(T):
    get([f[0] for f in T.values()]); out={}
    for (x,y),f in T.items():
        for t,c in chunks(rd(f[0])):
            if t!='MCNK': continue
            ix,iy=struct.unpack_from('<II',c,4); area=struct.unpack_from('<I',c,0x34)[0]; px,py,pz=struct.unpack_from('<3f',c,0x68)
            fl,=struct.unpack_from('<I',c,0); hz=[pz]
            for tt,cc in chunks(c[0x80:]):
                if tt=='MCVT': h=struct.unpack_from('<145f',cc); hz=[pz+min(h),pz+sum(h)/145,pz+max(h)]
            out[(x*16+ix,y*16+iy)]=(area,px,py,hz)
    return out
if __name__=='__main__':
    import collections
    M={2959:6982267,2970:6992746,2974:7011642,2994:7244526,2998:7252920,2999:7255103,3001:7278158,3039:7540069,3052:7642759,3065:7713294,2981:7096265}
    R={}
    for m,w in M.items():
        T,mw=wdt(w); C=cells(T); R[m]=(T,C); n=collections.Counter(v[0] for v in C.values())
        print(m,'tiles',len(T),'global wmo' if mw else '',[(k,A[k]['AreaName_lang'] if k in A else '?',A[k]['ContinentID'] if k in A else '',v) for k,v in n.most_common(14)])
    pickle.dump(R,open('land.pkl','wb'))
