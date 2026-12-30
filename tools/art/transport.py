# Public Transportation's pictures (r144), white, coloured by the addon. Each in three sizes, drawn for that size: the game has no smaller copies of a
# picture and shrinks a big one roughly (jagged edges), so the one nearest above the size on the screen is used (PublicTransportation.lua, pic)
import cairocffi as c, math, struct, sys
import numpy as np
M=sys.argv[1] if len(sys.argv)>1 else '/home/claude/ea_work/addon/Media/'
SS=16
def out(name,n,draw):
    N=n*SS; s=c.ImageSurface(c.FORMAT_ARGB32,N,N); x=c.Context(s); x.scale(N/64,N/64)
    x.set_source_rgba(1,1,1,1); x.set_line_join(c.LINE_JOIN_ROUND); x.set_line_cap(c.LINE_CAP_ROUND)
    draw(x,64/n)                                   # (second: one pixel of this size)
    a=np.frombuffer(bytes(s.get_data()),np.uint8).reshape(N,N,4)[...,3].astype(float).reshape(n,SS,n,SS).mean((1,3))
    v=np.full((n,n,4),255,np.uint8); v[...,3]=np.round(a)
    open(f'{M}{name}{n}.tga','wb').write(struct.pack('<BBBHHBHHHHBB',0,0,2,0,0,0,0,0,n,n,32,8)+v[::-1].tobytes())
def cut(x): x.set_operator(c.OPERATOR_CLEAR)
def ink(x): x.set_operator(c.OPERATOR_OVER)
def rr(x,X,Y,W,H,R):
    x.new_sub_path(); x.arc(X+W-R,Y+R,R,-math.pi/2,0); x.arc(X+W-R,Y+H-R,R,0,math.pi/2); x.arc(X+R,Y+H-R,R,math.pi/2,math.pi); x.arc(X+R,Y+R,R,math.pi,1.5*math.pi); x.close_path()
def poly(x,p):
    x.new_path(); x.move_to(*p[0]); [x.line_to(*q) for q in p[1:]]; x.close_path()
def soft(x,p,w=3):                                  # (a filled shape with rounded corners)
    poly(x,p); x.fill_preserve(); x.set_line_width(w); x.stroke()

def gear(x,px):
    big=px>=4
    t=8; ro,ri=28.5,(20.5 if big else 21); wo,wi=(.19,.27) if big else (.17,.26)
    p=[]
    for k in range(t):
        a=k*2*math.pi/t-math.pi/2
        for r,d in((ri,-wi),(ro,-wo),(ro,wo),(ri,wi)): p.append((32+r*math.cos(a+d),32+r*math.sin(a+d)))
    soft(x,p,2.5)
    x.new_path(); x.arc(32,32,ri,0,2*math.pi); x.fill()
    cut(x); x.new_path(); x.arc(32,32,9.5 if big else 9,0,2*math.pi); x.fill(); ink(x)
def close(x,px):
    x.set_line_width(max(7,1.9*px)); e=13
    for a,b in(((e,e),(64-e,64-e)),((64-e,e),(e,64-e))): x.move_to(*a); x.line_to(*b); x.stroke()
def zeppelin(x,px):
    # tail fins, the long balloon with its seams, the cabin under it
    soft(x,[(50,24),(60,12),(61,12),(59,24),(61,37),(60,37),(50,27)],3)
    x.new_path(); x.move_to(3,25); x.curve_to(6,10,30,8.5,42,12.5); x.curve_to(52,16,58,21,60,24.5); x.curve_to(58,29,52,34,42,37.5); x.curve_to(30,41.5,6,40,3,25); x.close_path(); x.fill()
    cut(x)
    w=max(2.2,px*.8); x.set_line_width(w)
    if px<4:
        for y0,y1 in((19.5,19.5),(30.5,30.5)): x.new_path(); x.move_to(9,25+(y0-25)*.75); x.curve_to(20,y0-1 if y0<25 else y0+1,38,y0,50,25+(y1-25)*.55); x.stroke()
    ink(x)
    x.set_line_width(max(2.6,px*.9))
    for X,Y in((21,25),(38,35)): x.move_to(X,38); x.line_to(X+(1 if X<30 else -1),46); x.stroke()
    soft(x,[(18,46.5),(42,46.5),(38,54),(23,54)],4)
def boat(x,px):
    g=max(2.2,px*.55)
    x.new_path(); x.move_to(33-g,5); x.curve_to(27,18,18,30,9.5,37); x.line_to(33-g,37); x.close_path(); x.fill()
    x.new_path(); x.move_to(33+g,12); x.curve_to(45,17,52,28,53.5,37); x.line_to(33+g,37); x.close_path(); x.fill()
    x.new_path(); x.move_to(4,42.5); x.line_to(60,42.5); x.curve_to(58,51,54,56,49,59); x.line_to(15,59); x.curve_to(10,56,6,51,4,42.5); x.close_path(); x.fill()
def tram(x,px):
    w=max(4.6,px*1.25); x.set_line_width(w)
    for a,b in(((20,50),(11.5,60)),((44,50),(52.5,60))): x.move_to(*a); x.line_to(*b); x.stroke()
    x.new_path(); rr(x,12,3.5,40,46.5,10); x.fill()
    cut(x); x.new_path(); rr(x,18.5,13,27,15,3.5); x.fill()
    for X in(21.5,42.5): x.new_path(); x.arc(X,39.5,max(3.3,px*.95),0,2*math.pi); x.fill()
    ink(x)
def disc(x,px): x.new_path(); x.arc(32,32,32-.75*px,0,2*math.pi); x.fill()
for n in(16,32,64,128):
    for k,f in(('gear',gear),('close',close),('zeppelin',zeppelin),('boat',boat),('tram',tram),('disc',disc)):
        if n<128 or k=='disc': out('pt_'+k,n,f)
