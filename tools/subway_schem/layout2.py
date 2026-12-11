import json,math,sys
import numpy as np
from collections import defaultdict
G=json.load(open('graph.json'))
nodes=G['nodes']; idx={n:i for i,n in enumerate(nodes)}; N=len(nodes)
nb=defaultdict(set); eline={}
for a,b,ls in G['edges']:
    i,j=idx[a],idx[b]; nb[i].add(j); nb[j].add(i); eline[frozenset((i,j))]=ls
geo=np.zeros((N,2)); have=np.zeros(N,bool)
for n,i in idx.items():
    p=G['pos'][n]
    if p: geo[i]=[(p[1]-126.98)*math.cos(math.radians(37.5))*111,-(p[0]-37.55)*111]; have[i]=True
for _ in range(30):
    for i in range(N):
        if not have[i]:
            q=[geo[j] for j in nb[i] if have[j]]
            if q: geo[i]=np.mean(q,0)+[0.3,-0.3]; have[i]=True
# skeleton
isK=[len(nb[i])!=2 for i in range(N)]
# also lines change at node -> keep as K (two lines meeting end-to-end)
for i in range(N):
    if len(nb[i])==2:
        a,b=list(nb[i])
        if set(eline[frozenset((i,a))])!=set(eline[frozenset((i,b))]): isK[i]=True
chains=[]  # (k1, [mid...], k2)
seen=set()
for k in range(N):
    if not isK[k]: continue
    for j in nb[k]:
        if frozenset((k,j)) in seen: continue
        path=[k,j]; seen.add(frozenset((k,j)))
        while not isK[path[-1]]:
            cur=path[-1]; nx=[x for x in nb[cur] if x!=path[-2]][0]
            seen.add(frozenset((cur,nx))); path.append(nx)
        chains.append(path)
# pure cycles without K (unlikely) ignored
K=[i for i in range(N) if isK[i]]; kid={v:t for t,v in enumerate(K)}; M=len(K)
print('skeleton',M,'chains',len(chains),file=sys.stderr)
FA=float(sys.argv[2]) if len(sys.argv)>2 else 2.4
FB=float(sys.argv[3]) if len(sys.argv)>3 else 10
FMIN=float(sys.argv[4]) if len(sys.argv)>4 else 0.45
# shortest path distances on skeleton (hop weights)
INF=1e9; D=np.full((M,M),INF); np.fill_diagonal(D,0)
for p in chains:
    a,b=kid[p[0]],kid[p[-1]]
    tail=(len(nb[p[0]])==1 or len(nb[p[-1]])==1) and len(p)>6
    hub=len(nb[p[0]])>=3 and len(nb[p[-1]])>=3
    f=FMIN if tail else (FA if hub else 1.0)
    h=(len(p)-1)*f
    if a!=b: D[a,b]=D[b,a]=min(D[a,b],h)
for k in range(M): D=np.minimum(D,D[:,k:k+1]+D[k:k+1,:])
Dc=D.copy(); Dc[Dc>=INF/2]=Dc[Dc<INF/2].max()
# SMACOF
X=geo[K].copy()
gd=np.linalg.norm(X[:,None]-X[None],axis=2); m=(Dc>0)
s=(gd[m]*Dc[m]).sum()/(gd[m]**2).sum(); X*=s
alpha=float(sys.argv[1]) if len(sys.argv)>1 else 0.0
# SGD stress (Zheng et al.)
rng=np.random.default_rng(1)
ii,jj=np.triu_indices(M,1); dd=Dc[ii,jj]; ww=dd**-2.0
eta_max=float(sys.argv[5]) if len(sys.argv)>5 else 3.0; eta_min=0.01/ww.max(); T=80
lam=np.log(eta_max/eta_min)/(T-1)
G0=X.copy()
for t in range(T):
    eta=eta_max*np.exp(-lam*t)
    for o in rng.permutation(len(ii)):
        i,j=ii[o],jj[o]; v=X[i]-X[j]; l=np.hypot(v[0],v[1]) or 1e-9
        mu=min(1.0,eta*ww[o]); r=(l-dd[o])/2*mu*v/l
        X[i]-=r; X[j]+=r
    X+=(G0-X)*alpha
json.dump({'N':N,'nodes':nodes,'K':K,'X':X.tolist(),'chains':chains,'geo':geo.tolist(),'edges':G['edges'],'color':G['color']},open('skel.json','w'),ensure_ascii=False)
print('done',file=sys.stderr)
