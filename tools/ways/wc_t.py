from body import *
import itertools
P=[(-576.5,-2104.5,46.4),(-572.0,-2108.0,47.6),(-569.0,-2111.0,49.9),(-567.4,-2112.6,50.7),(-566.75,-2114.2,51.3),(-567.6,-2115.4,52.0),(-567.6,-2119.0,52.9),(-567.3,-2121.3,52.4)]
Q=[(-567.3,-2123.7,52.3),(-569.2,-2125.3,53.2),(-571.2,-2127.2,53.8),(-572.4,-2128.6,53.9),(-573.4,-2129.6,52.6),(-574.6,-2130.4,52.4),(-576.0,-2131.0,51.4)]
for L in (P,Q):
    for i,p in enumerate(L): L[i]=(p[0],p[1],round(floor(*p) or 0,1))
print([tuple(map(float,p)) for p in P+Q])
for nm,W in (('in',P),('in2',Q),('out',Q[::-1]),('out2',P[::-1])):
    for a,b in zip(W,W[1:]):
        r=leg(a,b); print(nm,a,'>',b,'clear' if not r else r[:3], len(r) or '')
for a,b in ((P[-1],Q[0]),(Q[0],P[-1])):
    for m in ('run','walk'): r=leg(a,b,m); print('hop',m,a,b,'clear' if not r else r[:3],len(r) or '')
