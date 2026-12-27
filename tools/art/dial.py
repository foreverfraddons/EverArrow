# the dial's pictures: a solid disc, the whole ring, half of it (12 to 6 o'clock) and the thin cut between two pieces, each in three sizes -
# the game has no smaller copies of a picture and shrinks a big one roughly (jagged edges); so the one nearest above the size on the screen is used
import numpy as np, struct, os
from PIL import Image
M='/home/claude/ea_work/addon/Media/'
def tga(p,a):
    h,w=a.shape[:2]; open(p,'wb').write(struct.pack('<BBBHHBHHHHBB',0,0,2,0,0,0,0,0,w,h,32,8)+a[::-1][...,[2,1,0,3]].astype(np.uint8).tobytes())
RO,RI=0.932,0.775                      # the ring's edges (1 = the dial's own)
def make(n):
    ss=8; g=(np.arange(n*ss)+.5)/(n*ss)*2-1; X,Y=np.meshgrid(g,-g); R=np.hypot(X,Y); px=2/n
    soft=1.5*px                       # (an edge fades over a pixel and a half: smooth when it is shrunk by up to half)
    ramp=lambda d: np.clip(d/soft+.5,0,1)
    box=lambda a: a.reshape(n,ss,n,ss).mean((1,3))
    def out(name,a):
        v=np.full((n,n,4),255,float); v[...,3]=np.round(box(a)*255); tga(f'{M}{name}{n}.tga',v)
    out('dl_disc',ramp(1-px*1.2-R))
    ring=ramp(RO-R)*ramp(R-RI); out('dl_ring',ring)
    out('dl_half',ring*ramp(X))
    out('dl_cut',ramp(RO+.02-R)*ramp(R-RI+.02)*ramp(.016-np.abs(X))*(Y>0))
for n in (64,128,256): make(n)
