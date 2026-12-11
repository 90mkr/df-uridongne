import json,numpy as np,sys
S=json.load(open('/home/claude/schem/skel.json'))
X=np.array(S['X']);K=S['K'];N=S['N'];P=np.zeros((N,2))
for t,k in enumerate(K):P[k]=X[t]
for ch in S['chains']:
    a,b=P[ch[0]],P[ch[-1]];h=len(ch)-1
    for j in range(1,h):P[ch[j]]=a+(b-a)*j/h
json.dump({'nodes':S['nodes'],'P':P.tolist(),'edges':S['edges'],'color':S['color']},open('/home/claude/schem/raw.json','w'),ensure_ascii=False)
