import json,sys,cairocffi as cairo
D=json.load(open(sys.argv[1] if len(sys.argv)>1 else 'layout.json'))
P=D['P']; nodes=D['nodes']; idx={n:i for i,n in enumerate(nodes)}
xs=[p[0] for p in P]; ys=[p[1] for p in P]
S=float(sys.argv[3]) if len(sys.argv)>3 else 34
mx,my=min(xs),min(ys); W=int((max(xs)-mx)*S+120); H=int((max(ys)-my)*S+120)
sf=cairo.ImageSurface(cairo.FORMAT_RGB24,W,H); c=cairo.Context(sf)
c.set_source_rgb(0.15,0.17,0.2); c.paint()
X=lambda p:((p[0]-mx)*S+60,(p[1]-my)*S+60)
def hexc(h): h=h.lstrip('#'); return tuple(int(h[i:i+2],16)/255 for i in (0,2,4))
lines={}
for a,b,ls in D['edges']:
    for k,l in enumerate(ls):
        off=(k-(len(ls)-1)/2)*4.5
        pa,pb=X(P[idx[a]]),X(P[idx[b]])
        dx,dy=pb[0]-pa[0],pb[1]-pa[1]; n=(dx*dx+dy*dy)**.5 or 1
        ox,oy=-dy/n*off,dx/n*off
        c.set_source_rgb(*hexc(D['color'][l])); c.set_line_width(4); c.set_line_cap(cairo.LINE_CAP_ROUND)
        c.move_to(pa[0]+ox,pa[1]+oy); c.line_to(pb[0]+ox,pb[1]+oy); c.stroke()
deg={}
for a,b,ls in D['edges']:
    for n in (a,b): deg.setdefault(n,set()).update(ls)
c.select_font_face('Pretendard',0,0)
for n,i in idx.items():
    x,y=X(P[i]); inter=len(deg.get(n,()))>1
    c.set_source_rgb(1,1,1); c.arc(x,y,4.5 if inter else 2.5,0,6.29); c.fill()
    c.set_font_size(10 if inter else 8.5); c.set_source_rgb(1,1,1) if inter else c.set_source_rgb(.75,.78,.82)
    c.move_to(x+6,y-4); c.show_text(n)
sf.write_to_png(sys.argv[2] if len(sys.argv)>2 else 'out.png'); print(W,H)
