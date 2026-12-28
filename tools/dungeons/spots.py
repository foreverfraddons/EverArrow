# the middle of a named part (the square, or the room's picture, nearest its centre) for bosses the guides put there
import pickle,math,sys,collections
from build import *
W={2970:["Deep Archives","Altar of the Serpent","Eternal Amphitheater","Abyssal Dais"],2974:["Defiled Peak","Festering Grotto","Bonesnout's Thicket"],3052:["Shimmering Cavern","Fungi Forest","Lucent Grotto","Silken Hollow"]}
for m,l in W.items():
    r=pickle.load(open(f'{m}.pkl','rb'))
    for n in l:
        q=[(v[1]-S/2,v[2]-S/2) for v in r['C'].values() if A.get(v[0],{}).get('AreaName_lang')==n] or [(p[1],p[2]) for g in r['G'] if g['name']==n for p in g['pics']]
        cx,cy=sum(a for a,_ in q)/len(q),sum(b for _,b in q)/len(q); c=min(q,key=lambda p:math.dist(p,(cx,cy))); print(m,n,len(q),'%.0f, %.0f'%c,'far',round(max(math.dist(p,c) for p in q)+17))
