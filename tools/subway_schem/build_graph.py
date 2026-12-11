import json,re,sys
R='/home/claude/df-uridongne/web/data/subway/'
kr=json.load(open(R+'kric_routes.json'))
cap=json.load(open(R+'lines_capital.json'))
def norm(n): return re.sub(r'\(.*?\)','',n).replace('역','',1 if n.endswith('역') else 0).strip()
LN={'공항':'공항철도','신분당':'신분당선','에버라인':'에버라인','김포골드라인':'김포골드라인','경춘':'경춘선','경의중앙':'경의중앙선','경강':'경강선','서해선':'서해선','수인분당':'수인분당선','우이신설':'우이신설선','의정부':'의정부경전철','신림선':'신림선','GTX-A':'GTX-A'}
color={l['l']:l['c'] for l in cap['lines']}
pos={}
for l in cap['lines']:
    for n,la,lo in l['s']: pos.setdefault(norm(n),(la,lo))
edges={}  # (a,b) -> set(lines)
order=[]
miss=set()
for ln in kr['regions']['01']:
    name=LN.get(ln['name'],ln['name'])
    if name not in color: print('no color',ln['name'],file=sys.stderr); continue
    for r in ln['routes']:
        st=[norm(x) for x in r['st']]
        for x in st:
            if x not in pos: miss.add(x)
        for a,b in zip(st,st[1:]):
            if a==b: continue
            k=tuple(sorted((a,b)))
            edges.setdefault(k,set()).add(name)
print('missing',len(miss),sorted(miss)[:60],file=sys.stderr)
nodes=sorted({x for k in edges for x in k})
print('nodes',len(nodes),'edges',len(edges),file=sys.stderr)
json.dump({'nodes':nodes,'pos':{n:pos.get(n) for n in nodes},'edges':[[a,b,sorted(s)] for (a,b),s in edges.items()],'color':color},open('graph.json','w'),ensure_ascii=False)
