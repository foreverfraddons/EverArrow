# the list the addon ships: a line for each flight: its number of the staircase it belongs to, under the ground (1), how wide, then its way from foot to top
import json,math
K=[s for s in json.load(open('keep.json')) if s['hi'][2]-s['lo'][2]>=2.4]
def simp(P,e=0.5):
    if len(P)<3: return P
    a,b=P[0],P[-1]; L=math.dist(a,b) or 1; best=(0,0)
    for i in range(1,len(P)-1):
        t=max(0,min(1,sum((P[i][k]-a[k])*(b[k]-a[k]) for k in range(3))/L/L)); d=math.dist(P[i],[a[k]+(b[k]-a[k])*t for k in range(3)])
        if d>best[0]: best=(d,i)
    if best[0]<=e: return [a,b]
    i=best[1]; return simp(P[:i+1],e)[:-1]+simp(P[i:],e)
out=[]; drop=0
for s in K:
    mid=[p for p in s['mid'] if s['lo'][2]-0.2<=p[2]<=s['hi'][2]+0.2]
    w=[s['lo']]+[p for p in mid if math.dist(p[:2],s['lo'][:2])>0.3 and math.dist(p[:2],s['hi'][:2])>0.3]+[s['hi']]
    L=sum(math.dist(a[:2],b[:2]) for a,b in zip(w,w[1:]))
    if s['hi'][2]-s['lo'][2]>1.4*L: continue          # (steeper than 54 degrees: a model lying on its side - a wreck)
    # (a pyramid's steps are rings: their middles jump from side to side. The straight way from the foot to the top, when it is one; a slope with
    # a stairs' name that does that is two flights in one: left out)
    dirs=[math.atan2(b[1]-a[1],b[0]-a[0]) for a,b in zip(w,w[1:]) if math.dist(a[:2],b[:2])>.15]
    t=[(q-p+math.pi)%(2*math.pi)-math.pi for p,q in zip(dirs,dirs[1:])]; D=math.dist(w[0][:2],w[-1][:2])
    if sum(map(abs,t))-abs(sum(t))>2.5:
        if s['why']=='name' and sum(map(abs,t))-abs(sum(t))>6 or D<0.7*(s['hi'][2]-s['lo'][2]): drop+=1; continue
        w=[w[0],w[-1]]; L=D
    out.append(dict(i=s['i'],w=simp(w),L=L,W=s.get('W',3),u=1 if s['i']==0 and 1237.84<=s['lo'][0]<=1877.95 and -86.18<=s['lo'][1]<=873.19 and s['lo'][2]<-20 else 0,m=s['m']))
# doubles out
keep=[]
for s in out:
    if any(t['i']==s['i'] and math.dist(t['w'][0],s['w'][0])<2.5 and math.dist(t['w'][-1],s['w'][-1])<2.5 for t in keep): continue
    keep.append(s)
# the walking map has a floor under the flight's own line (within 2 yd), for more than 60 % of it: else it isn't proven that one walks there
import subprocess
open('line_in.txt','w').write('\n'.join(' '.join(map(str,[k,s['i']]+[v for p in s['w'] for v in p])) for k,s in enumerate(keep))+'\n')
share={int(a):float(b) for a,b in (l.split() for l in subprocess.run(['texlua','line.lua'],capture_output=True,text=True).stdout.splitlines() if l[:1].isdigit())}
assert len(share)==len(keep); n0=len(keep); keep=[s for k,s in enumerate(keep) if share[k]>0.6]; print('no floor under their line',n0-len(keep))
par=list(range(len(keep)))
def f(a):
    while par[a]!=a: a=par[a]
    return a
for a,s in enumerate(keep):
    for b,t in enumerate(keep):
        if a!=b and s['i']==t['i'] and math.dist(s['w'][-1][:2],t['w'][0][:2])<7 and abs(s['w'][-1][2]-t['w'][0][2])<0.8: par[f(a)]=f(b)
ids={}; lines={0:[],1:[]}
for a,s in enumerate(keep):
    g=ids.setdefault(f(a),len(ids)+1)
    lines[s['i']].append(' '.join([str(g),str(s['u']),'%g'%round(s['W'],1)]+['%g'%round(v,1) for p in s['w'] for v in p]))
txt='''-- EverArrow: the stairs of the Eastern Kingdoms (0) and Kalimdor (1) (generated - do not edit).
-- Read out of WoW Forever's own files (1.60.1.71619): a building's model has them step by step (level treads, each a riser above the last: 5 or
-- more of them, 2.4 yd or more in all), or the game's own name for the model or for the picture on the slope says stairs. Each was then
-- checked on
-- ForeverDB's walking map: it leads from the foot to the top, and has a floor under the flight's own line. The ones where it doesn't are left out. Ramps are not stairs.
-- a line: the staircase it is a flight of, 1 = down in the Undercity, how wide (yd), then x y z of its way from the foot to the top
local I = EverArrow
I.WSTAIRS = {
'''
for i in (0,1): txt+='  [%d] = [[\n%s\n]],\n'%(i,'\n'.join(lines[i]))
txt+='}\n'
open('/home/claude/ea_work/addon/StairsWorld.lua','w').write(txt); print('left out',drop); print(len(keep),'flights',len(ids),'staircases',len(txt)//1024,'KB',{i:len(l) for i,l in lines.items()})
