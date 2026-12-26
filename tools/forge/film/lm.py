import sys
from scene import *
H=human(); v=H['v']; mv=H['morph']; import json
g=json.load(open(shape.MH/'mesh_metadata/basemesh_vertex_groups.json'))
t=lambda n:np.concatenate([mv[a:b+1] for a,b in g[n]])
rec=json.load(open('/tmp/film/rec.json')); b=lambda p:np.stack([p[:,0],-p[:,2],p[:,1]],1)*.1
h=H['B']['Head'][0]; X=lib()['Head'][0]+np.array(rec['head_move']); T=lambda p:(p-h)*rec['head_scale']+X
out={}
for s in 'lr':
    q=T(b(t(f'helper-{s}-eye'))); c=(q.min(0)+q.max(0))/2; out['eye_'+s]=[*c,*(q.max(0)-q.min(0))/2]
    q=T(b(t(f'helper-{s}-eyelashes-1'))); out['lashu_'+s]=q.tolist(); q=T(b(t(f'helper-{s}-eyelashes-2'))); out['lashl_'+s]=q.tolist()
for n in ('joint-mouth','joint-jaw'): out[n]=T(b(t(n))).mean(0).tolist()
hd=v[:13380]; f=hd[(abs(hd[:,0])<.01)&(hd[:,2]>1.5)]; i=f[:,1].argmin(); out['nose']=f[i].tolist()
json.dump(out,open('/tmp/film/lm.json','w')); print({k:np.round(x,4) if len(x)<8 else len(x) for k,x in out.items()})
pr=f[f[:,1]<-.02]; print(pr[pr[:,2].argsort()].round(3))
