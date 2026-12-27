import json
p='TFDuels/Assets/TFDuels.json'; m=json.load(open(p)); S=50000; out=[]
tmpl=[a for a in m['actors'] if a['name'] in('Arena1','Arena1Top')]
for i in range(13):
    for t in tmpl:
        a=dict(t); a['name']=t['name'].replace('Arena1','Arena%d'%(i+1) if i<12 else 'RestArena'); a['location']=[i%4*S,i//4*S,0]; out.append(a)
for a in m['actors']:
    if a['name'].startswith(('Arena','RestArena')): continue
    if a['name']=='SkyDome': a['location']=[1.5*S,1.5*S,0]
    out.append(a)
m['actors']=out; json.dump(m,open(p,'w'),indent=2); print(len(out),'actors')
