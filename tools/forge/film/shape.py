"""MakeHuman base (CC0) + targets, brought into the rest pose of the library skeleton. Blender axes (Z up, face -Y), metres."""
import gzip, json, sys, numpy as np
from pathlib import Path
import os; MH=Path(os.environ.get('MPFB_DATA','/tmp/mh/b/mpfb2-master/src/mpfb/data'))
def load_obj():
    v=[];vt=[];f=[];ft=[];g=[];cur=''
    for l in open(MH/'3dobjs/base.obj'):
        p=l.split()
        if not p: continue
        if p[0]=='v': v.append([float(x) for x in p[1:4]])
        elif p[0]=='vt': vt.append([float(x) for x in p[1:3]])
        elif p[0]=='g': cur=p[1]
        elif p[0]=='f':
            a=[q.split('/') for q in p[1:]]
            f.append([int(q[0])-1 for q in a]); ft.append([int(q[1])-1 for q in a]); g.append(cur)
    return np.array(v),np.array(vt),f,ft,g
def target(v,name,w):
    if abs(w)<1e-6: return
    p=MH/'targets'/(name+'.target.gz')
    for l in gzip.open(p,'rt'):
        q=l.split()
        if len(q)==4 and q[0][0]!='#': v[int(q[0])]+= w*np.array([float(x) for x in q[1:]])
def morph(v,rec):
    v=v.copy()
    age=rec['age']   # 0 young .. 1 old
    m=rec['muscle']; w=rec['weight']
    for a,ka in (('young',1-age),('old',age)):
        target(v,f'macrodetails/caucasian-male-{a}',ka)
        for mu,km in (('minmuscle',max(0,-m)),('averagemuscle',1-abs(m)),('maxmuscle',max(0,m))):
            for we,kw in (('minweight',max(0,-w)),('averageweight',1-abs(w)),('maxweight',max(0,w))):
                k=ka*km*kw
                if k>0: target(v,f'macrodetails/universal-male-{a}-{mu}-{we}',k)
    for n,k in rec['targets'].items(): target(v,n,k)
    return v
def joints(v):
    g=json.load(open(MH/'mesh_metadata/basemesh_vertex_groups.json'))
    return lambda n: np.mean([v[i] for a,b in g[n] for i in range(a,b+1)],axis=0)
def rot(a,b):
    a=a/np.linalg.norm(a); b=b/np.linalg.norm(b); c=a@b; x=np.cross(a,b)
    K=np.array([[0,-x[2],x[1]],[x[2],0,-x[0]],[-x[1],x[0],0]]); return np.eye(3)+K+K@K/(1+c)
def frame(d,s):
    d=d/np.linalg.norm(d); s=s-d*(s@d); s/=np.linalg.norm(s); return np.stack([d,s,np.cross(d,s)],1)
def to_library(v,lib,rec):
    """lib: name -> (head, tail). Returns verts (n,3) and dense weights over lib names."""
    v=np.stack([v[:,0],-v[:,2],v[:,1]],1)*0.1
    rig=json.load(open(MH/'rigs/standard/rig.game_engine.json')); rig=rig.get('bones',rig)
    J=joints(v)
    def pt(q): 
        if q.get('strategy')=='CUBE': return J(q['cube_name'])
        if q.get('strategy')=='VERTEX': return v[q['vertex_index']]
        if q.get('strategy')=='MEAN': return np.mean([v[i] for i in q['vertex_indices']],axis=0)
        raise SystemExit(q)
    B={('Head' if n=='head' else n):(pt(b['head']),pt(b['tail'])) for n,b in rig.items() if n!='Root'}
    W=json.load(open(MH/'rigs/standard/weights.game_engine.json'))['weights']
    names=[n for n in B]; M=np.zeros((len(v),len(names)))
    for n,l in W.items():
        n='Head' if n=='head' else n
        if n not in B: continue
        k=names.index(n)
        for i,w in l: M[i,k]=w
    s=M.sum(1); M/=np.where(s>0,s,1)[:,None]
    child={}
    for side in 'lr':
        child.update({f'upperarm_{side}':f'lowerarm_{side}',f'lowerarm_{side}':f'hand_{side}',f'thigh_{side}':f'calf_{side}',f'calf_{side}':f'foot_{side}',f'foot_{side}':f'ball_{side}',f'clavicle_{side}':f'upperarm_{side}',f'hand_{side}':f'middle_01_{side}'})
        for f in ('index','middle','ring','pinky','thumb'):
            for k in (1,2): child[f'{f}_0{k}_{side}']=f'{f}_0{k+1}_{side}'
    child.update({'pelvis':'spine_01','spine_01':'spine_02','spine_02':'spine_03','spine_03':'neck_01','neck_01':'Head'})
    hs=rec['head_scale']; out=np.zeros_like(v); wid=rec['width']
    # soles: feet keep their height from the ground
    for k,n in enumerate(names):
        h,t=B[n]; H,T=lib[n]
        if n in child: t=B[child[n]][0]; T=lib[child[n]][0]
        l=np.linalg.norm(t-h); L=np.linalg.norm(T-H); d=(t-h)/l; D=(T-H)/L
        side=n[-1]
        if n=='Head': R=np.eye(3)*hs; 
        elif n in ('pelvis','spine_01','spine_02','spine_03','neck_01'):
            R=np.diag([wid,wid,L*D[2]/(l*d[2])]) if n!='neck_01' else np.diag([hs,hs,L*D[2]/(l*d[2])])
        elif n.startswith(('foot','ball')): R=np.eye(3)*rec['foot_scale']; 
        else:
            if n.startswith('hand') or n[:-5] in ('index','middle','ring','pinky'):
                a=B[f'index_01_{side}'][0]-B[f'pinky_01_{side}'][0]; A=lib[f'index_01_{side}'][0]-lib[f'pinky_01_{side}'][0]
                Q=frame(D,A)@frame(d,a).T
            elif n.startswith('lowerarm'):
                a=B[f'index_01_{side}'][0]-B[f'pinky_01_{side}'][0]; A=lib[f'index_01_{side}'][0]-lib[f'pinky_01_{side}'][0]
                Q=frame(D,A)@frame(d,a).T
            else: Q=rot(d,D)
            thick=rec['limb'].get(n.split('_')[0],1.0)
            S=thick*np.eye(3)+(L/l-thick)*np.outer(d,d)
            R=Q@S
        if n=='Head': H=H+np.array(rec.get('head_move',[0,0,0]))
        out+=M[:,k:k+1]*((v-h)@R.T+H)
    for side in 'lr':  # ground the soles
        i=(M[:,names.index('foot_'+side)]+M[:,names.index('ball_'+side)])>.5
        out[i,2]-= 0
    return out,names,M,B
