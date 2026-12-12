import json,math,sys
import numpy as np
S=json.load(open('skel.json'))
K=S['K']; X=np.array(S['X']); geo=np.array(S['geo']); N=S['N']
g=float(sys.argv[1]) if len(sys.argv)>1 else 1.0
# 12-12 부산: 역 수에 비해 두 환승역이 너무 가까우면 옆으로 휘어 돌아가게 (역 사이 최소 간격, 0 이면 끔 — 수도권은 끔)
MINHOP=float(sys.argv[2]) if len(sys.argv)>2 else 0.0
# snap to grid with collision resolve (process by importance: degree)
occ={}; KP={}
order=sorted(range(len(K)),key=lambda t:-len([c for c in S['chains'] if c[0]==K[t] or c[-1]==K[t]]))
for t in order:
    x,y=X[t]/g; bx,by=round(x),round(y); best=None
    for r in range(0,6):
        for dx in range(-r,r+1):
            for dy in range(-r,r+1):
                if max(abs(dx),abs(dy))!=r: continue
                c=(bx+dx,by+dy)
                if c in occ: continue
                d=(c[0]-x)**2+(c[1]-y)**2
                if best is None or d<best[0]: best=(d,c)
        if best: break
    occ[best[1]]=t; KP[K[t]]=np.array(best[1],float)*g
# 12-12 부산: 환승역·끝역 자리를 손으로 정한 표(hubs_<권역>.json)가 있으면 그대로 씀 (역이 적은 권역은 계산보다 깔끔)
if len(sys.argv)>3:
    HB=json.load(open(sys.argv[3])); nm={n:i for i,n in enumerate(S['nodes'])}
    for n,(x,y) in HB.items():
        if n in nm and nm[n] in KP: KP[nm[n]]=np.array([x,y],float)*g
        elif n in nm: print('not a hub',n,file=sys.stderr)
    miss=[S['nodes'][k] for k in KP if S['nodes'][k] not in HB]
    if miss: print('hubs without place',miss,file=sys.stderr)
P=np.zeros((N,2)); placed=np.zeros(N,bool)
for k,v in KP.items(): P[k]=v; placed[k]=True
segs=[]
placed_segs=[]
def coll(p,q,r,s_):
    # collinear overlap length of segment pq and rs
    d1=q-p; d2=s_-r
    if abs(d1[0]*d2[1]-d1[1]*d2[0])>1e-6: return 0.0
    if abs((r-p)[0]*d1[1]-(r-p)[1]*d1[0])>1e-6: return 0.0
    L=np.dot(d1,d1)
    if L==0: return 0.0
    t1=np.dot(r-p,d1)/L; t2=np.dot(s_-p,d1)/L
    lo,hi=max(0,min(t1,t2)),min(1,max(t1,t2))
    return max(0,hi-lo)*math.sqrt(L)
def clash(poly):
    c=0
    for i in range(len(poly)-1):
        for (r,s_) in placed_segs: c+=coll(poly[i],poly[i+1],r,s_)
    return c*4
def unit(v): n=np.linalg.norm(v); return v/n if n else v
for ch in S['chains']:
    a,b=ch[0],ch[-1]; pa,pb=P[a],P[b]; d=pb-pa; dx,dy=d
    if abs(dx)<1e-9 or abs(dy)<1e-9 or abs(abs(dx)-abs(dy))<1e-9:
        poly=[pa,pb]
    else:
        m=min(abs(dx),abs(dy)); diag=np.array([math.copysign(m,dx),math.copysign(m,dy)])
        o1=[pa,pa+diag,pb]; o2=[pa,pb-diag,pb]
        gdir=unit(geo[ch[1]]-geo[a]) if len(ch)>2 else unit(d)
        s1=np.dot(unit(o1[1]-o1[0]),gdir); s2=np.dot(unit(o2[1]-o2[0]),gdir)
        c1=clash(o1); c2=clash(o2)
        poly=o1 if (c1-s1*0.5)<=(c2-s2*0.5) else o2
    h=len(ch)-1
    tot0=sum(np.linalg.norm(poly[i+1]-poly[i]) for i in range(len(poly)-1))
    hubs=sum(1 for c in S['chains'] if a in (c[0],c[-1]))>=3 and sum(1 for c in S['chains'] if b in (c[0],c[-1]))>=3
    if MINHOP>0 and hubs and h>2 and tot0<h*MINHOP and np.linalg.norm(pb-pa)>0:
        k=math.ceil((h*MINHOP-tot0)/2/g)*g
        cen=np.mean([P[x] for x in KP],0); mid=(pa+pb)/2
        dirs=[np.array(v,float) for v in [(1,0),(-1,0),(0,1),(0,-1),(1,1),(1,-1),(-1,1),(-1,-1)]]
        u=unit(pb-pa)
        # 두 끝을 잇는 선에 가장 수직인 방향 중 지도 가운데에서 먼 쪽 (실제 노선이 휘는 쪽이면 더 좋음)
        gm=np.mean([geo[x] for x in ch[1:-1]],0)-(geo[a]+geo[b])/2
        best=max(dirs,key=lambda v:-abs(np.dot(unit(v),u))*3+np.dot(unit(v),unit(gm))*2+np.dot(unit(v),unit(mid-cen))*0.5)
        n=unit(best)*k*(math.sqrt(2) if abs(best[0])==abs(best[1])==1 else 1)
        n=np.round(n/g)*g
        qa,qb=pa+n,pb+n; dd=qb-qa
        if abs(dd[0])<1e-9 or abs(dd[1])<1e-9 or abs(abs(dd[0])-abs(dd[1]))<1e-9: mids=[qa,qb]
        else:
            m=min(abs(dd[0]),abs(dd[1])); dg=np.array([math.copysign(m,dd[0]),math.copysign(m,dd[1])]); mids=[qa,qa+dg,qb]
        poly=[pa]+mids+[pb]
    seglen=[np.linalg.norm(poly[i+1]-poly[i]) for i in range(len(poly)-1)]; tot=sum(seglen)
    for j in range(1,h):
        t=tot*j/h; acc=0
        for i,sl in enumerate(seglen):
            if acc+sl>=t-1e-9:
                P[ch[j]]=poly[i]+(poly[i+1]-poly[i])*((t-acc)/sl if sl else 0); break
            acc+=sl
    segs.append([ch,[p.tolist() for p in poly]])
    for i in range(len(poly)-1): placed_segs.append((poly[i],poly[i+1]))
json.dump({'nodes':S['nodes'],'P':P.tolist(),'edges':S['edges'],'color':S['color'],'segs':segs},open('octi.json','w'),ensure_ascii=False)
