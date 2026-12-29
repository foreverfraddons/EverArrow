from surf import *
g=G(['c40_782779_35_33','c40_782779_36_33'],-640,-540,-2150,-2060,25,95)
for x in np.arange(-578,-556,1.5):
    print('%.1f'%x,' | '.join('%.1f:'%y+','.join('%.1f(%.2f)'%(z,a) for z,a in g.at(x+.01,y+.01) if 34<z<72) for y in np.arange(-2128,-2104,1.5)))
