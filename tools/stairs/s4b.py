import json,math
A=json.load(open('all.json'))
def ext(p,q,d):
    h=math.dist(p[:2],q[:2]) or 1
    return [p[0]+(p[0]-q[0])/h*d,p[1]+(p[1]-q[1])/h*d,p[2]]
f=open('in.txt','w')
for k,s in enumerate(A):
    w=[s['lo']]+[m for m in s['mid'] if math.dist(m[:2],s['lo'][:2])>.6 and math.dist(m[:2],s['hi'][:2])>.6]+[s['hi']]
    for j,(da,db) in enumerate(((0,0),(1.2,1.2),(1.2,0),(0,1.2),(2.2,2.2),(-.5,2.2),(2.2,-.5))):
        a=ext(w[0],w[1],da); b=ext(w[-1],w[-2],db); f.write(' '.join(map(str,[k*10+j,s['i'],*a,*b]))+'\n')
