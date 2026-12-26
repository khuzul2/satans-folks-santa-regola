"""Stage A: every worn and bare part as a low and a high mesh in the rest pose, one atlas."""
import sys
from scene import *
import bmesh
from mathutils.bvhtree import BVHTree
arm=start(); H=human(); L=lib(); names=H['names']; ix={n:i for i,n in enumerate(names)}
P=np.load('pose.npz'); MATS=P['mats']; rng=np.random.default_rng(7)
def edges(o): e=np.empty(len(o.data.edges)*2,int); o.data.edges.foreach_get('vertices',e); return e.reshape(-1,2)
def lap(M,e,n,k=.5,lock=None):
    M=M.copy()
    c=np.zeros(len(M)); np.add.at(c,e[:,0],1); np.add.at(c,e[:,1],1); iso=c==0; c[iso]=1
    for _ in range(n):
        A=np.zeros_like(M); np.add.at(A,e[:,0],M[e[:,1]]); np.add.at(A,e[:,1],M[e[:,0]]); N=(1-k)*M+k*A/c[:,None]; N[iso]=M[iso]
        if lock is not None: N[lock]=M[lock]
        M=N
    return M
def co(o): v=np.empty(len(o.data.vertices)*3); o.data.vertices.foreach_get('co',v); return v.reshape(-1,3)
def setco(o,v): o.data.vertices.foreach_set('co',np.asarray(v,float).ravel()); o.data.update()
def bodyweights(pts,V,F,W,k=1e-4):
    t=BVHTree.FromPolygons([tuple(p) for p in V],[tuple(q) for q in F]); M=np.zeros((len(pts),W.shape[1]))
    for a,p in enumerate(pts):
        c,n,i,d=t.find_nearest(Vector(p)); q=list(F[i]); w=np.array([1/(k+(Vector(V[j])-c).length) for j in q]); M[a]=(w[:,None]*W[q]).sum(0)/w.sum()
    return M
def faces(a): return [[int(x) for x in q if x>=0] for q in a]
def unpose(v,M):
    T=np.einsum('vb,bij->vij',M,MATS); return np.einsum('vij,vj->vi',np.linalg.inv(T),np.c_[v,np.ones(len(v))])[:,:3]
def top4(M):
    M=M.copy(); i=np.argsort(M,1)[:,:-4]; np.put_along_axis(M,i,0,1); M[M<.01]=0; return M/M.sum(1)[:,None]
def boundary(o):
    bm=bmesh.new(); bm.from_mesh(o.data); r=[(e.verts[0].index,e.verts[1].index) for e in bm.edges if e.is_boundary]; bm.free(); return np.array(r)
HI={};LO={}
# ---- garments
C=np.load('tunic.npz'); G=np.load('gugel.npz'); G0=np.load('gugel_init.npz')['gugel_v']
def garment(name,v,f,M,init,tris,smooth_n):
    o=obj(name+'_hi',v,f); e=edges(o); b=boundary(o)
    v=lap(v,b,10)                                  # the hem loses its voxel steps
    v=.35*lap(v,e,2)+.65*v if smooth_n==0 else lap(v,e,smooth_n)
    M=top4(lap(M,e,10)); r=unpose(v,M); setco(o,r)
    lo=o.copy(); lo.data=o.data.copy(); lo.name=name; bpy.context.collection.objects.link(lo)
    weights(lo,names,M)
    for k in range(3):
        a=lo.data.attributes.new('init%d'%k,'FLOAT','POINT'); a.data.foreach_set('value',init[:,k].astype(np.float32))
    m=o.modifiers.new('s','SUBSURF'); m.levels=m.render_levels=1
    m=lo.modifiers.new('d','DECIMATE'); m.use_collapse_triangulate=True; m.ratio=tris/(2*len(f)); bpy.context.view_layer.objects.active=lo; bpy.ops.object.modifier_apply(modifier='d')
    HI[name]=o; LO[name]=lo; return o,lo
garment('tunic',C['tunic_v'],faces(C['tunic_f']),C['tunic_w'],C['tunic_r'],8400,1)
gw=bodyweights(G['gugel_v'],P['body'],H['f'],H['M'])
# the loose collar hangs on neck and chest, never on the head
gw[:,ix['spine_03']]+=.75*gw[:,ix['Head']]; gw[:,ix['neck_01']]+=.25*gw[:,ix['Head']]; gw[:,ix['Head']]=0
g0=obj('tmp',G['gugel_v'],faces(G['gugel_f'])); gw=lap(gw,edges(g0),25); bpy.data.objects.remove(g0)
garment('gugel',G['gugel_v'],faces(G['gugel_f']),gw,G0,6200,3)
print({k:len(o.data.polygons) for k,o in LO.items()})
# ---- the body
V=H['v']; F=H['f']; W=H['M']
used=np.unique(np.concatenate([np.array(q) for q in F])); mp=-np.ones(len(V),int); mp[used]=np.arange(len(used))
bf=[[int(mp[i]) for i in q] for q in F]; hi=obj('body_hi',V[used],bf)
uv=hi.data.uv_layers.new(name='uv'); uv.data.foreach_set('uv',H['vt'][np.concatenate([np.array(t) for t in H['ft']])].ravel())
W=W[used]; bw=top4(W)
def g(*n): return bw[:,[ix[x] for x in n]].sum(1)
def grp(s): return bw[:,[i for i,n in enumerate(names) if n.split('_')[0] in s]].sum(1)
v=co(hi); shank=grp(('calf','foot','ball','thigh'))
# limit surface
m=hi.modifiers.new('s','SUBSURF'); m.levels=1; w1=baked(hi)[:len(v)]; hi.modifiers.clear()
lo=hi.copy(); lo.data=hi.data.copy(); lo.name='body'; bpy.context.collection.objects.link(lo); setco(lo,w1)
nrm=np.empty(len(v)*3); lo.data.vertices.foreach_get('normal',nrm); nrm=nrm.reshape(-1,3)
trunk=((v[:,2]>.6)&(v[:,2]<1.49)&(abs(v[:,0])<.60))
hose=(v[:,2]<=.6)&(v[:,2]>.09); foot=v[:,2]<=.09
d=np.zeros(len(v)); d[trunk]=-.008; d[hose]=.004; d[foot]=-.006
d=lap(d[:,None],edges(lo),3)[:,0]
setco(lo,w1+nrm*d[:,None]); setco(hi,v+nrm*d[:,None])
m=hi.modifiers.new('s','SUBSURF'); m.levels=m.render_levels=2
weights(lo,names,bw)
for tag,mask,ratio in (('trunk',trunk,.13),('hose',hose|foot,.4),('hand',None,.55)):
    q=lo.vertex_groups.new(name='_d'); vv=co(lo)
    if tag=='trunk': idx=[i for i in range(len(vv)) if .6<vv[i,2]<1.47 and abs(vv[i,0])<.58]
    elif tag=='hose': idx=[i for i in range(len(vv)) if vv[i,2]<.58]
    else: idx=[i for i in range(len(vv)) if abs(vv[i,0])>.6]
    q.add(idx,1.0,'REPLACE')
    n0=sum(len(p.vertices)-2 for p in lo.data.polygons); inn=set(idx); part=sum(len(p.vertices)-2 for p in lo.data.polygons if all(i in inn for i in p.vertices))
    m=lo.modifiers.new('d','DECIMATE'); m.use_collapse_triangulate=True; m.vertex_group='_d'; m.vertex_group_factor=1; m.ratio=1-part*(1-ratio)/n0
    bpy.context.view_layer.objects.active=lo; bpy.ops.object.modifier_apply(modifier='d'); lo.vertex_groups.remove(lo.vertex_groups['_d'])
    print(tag,part,sum(len(p.vertices)-2 for p in lo.data.polygons))
HI['body']=hi; LO['body']=lo
# ---- leg wraps and shoes
B1=baked(hi)
def lathe(side,z0,z1,nz,na,f):
    s=1 if side=='l' else -1; pts=B1[(B1[:,0]*s>0)]; vv=[]
    for a in range(nz):
        z=z0+(z1-z0)*a/(nz-1); p=pts[abs(pts[:,2]-z)<.022]; c=np.array([p[:,0].mean(),(p[:,1].min()+p[:,1].max())/2])
        an=np.arctan2(p[:,1]-c[1],p[:,0]-c[0]); r=np.hypot(*(p[:,:2]-c).T); 
        th=np.linspace(0,2*np.pi,na,endpoint=False)
        R=np.array([np.average(r,weights=np.exp(-(np.angle(np.exp(1j*(an-t)))/.22)**2)+1e-9) for t in th])
        R=R+f(z,th); vv.append(np.stack([c[0]+R*np.cos(th),c[1]+R*np.sin(th),np.full(na,z)],1))
    return np.concatenate(vv),[(a*na+i,a*na+(i+1)%na,(a+1)*na+(i+1)%na,(a+1)*na+i) for a in range(nz-1) for i in range(na)]
def wrap(side):
    s=1 if side=='l' else -1; ph=0 if s>0 else 2.1
    def f(z,th):
        u=z/.048+s*(th+ph)/(2*np.pi)+.10*np.sin(2*th+ph)+.05*np.sin(z*60+3*th); fr=u-np.floor(u); k=np.floor(u)
        return .0065+.0055*(1-fr)**.7+.0025*np.sin(k*2.4)+.0012*np.sin(9*th+k*5)*fr
    return f
def bind(o,smooth=2):
    M=top4(lap(bodyweights(co(o),v,bf,W),edges(o),smooth)); weights(o,names,M)
for side in 'lr':
    LO['wrap_'+side]=obj('wrap_'+side,*lathe(side,.075,.445,40,26,wrap(side))); HI['wrap_'+side]=obj('wrap_hi_'+side,*lathe(side,.075,.445,260,160,wrap(side))); bind(LO['wrap_'+side])
    s=1 if side=='l' else -1
    keep=[q for q in bf if all(v[i,2]<.125 and v[i,0]*s>0 for i in q)]; k=sorted({i for q in keep for i in q}); r={a:b for b,a in enumerate(k)}
    n0=np.empty(len(v)*3); hi.data.vertices.foreach_get('normal',n0); n0=n0.reshape(-1,3)
    o=obj('shoe_'+side,(v+n0*.0095)[k],[[r[i] for i in q] for q in keep]); bm=bmesh.new(); bm.from_mesh(o.data); bmesh.ops.holes_fill(bm,edges=[e for e in bm.edges if e.is_boundary]); bm.to_mesh(o.data); bm.free()
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active=o; o.data.remesh_voxel_size=.0065; bpy.ops.object.voxel_remesh()
    p=lap(co(o),edges(o),14); zmin=p[:,2].min(); p[:,2]=np.where(p[:,2]<zmin+.010,zmin+.002,p[:,2]); 
    p=p+0; setco(o,p)
    bm=bmesh.new(); bm.from_mesh(o.data); bmesh.ops.delete(bm,geom=[f for f in bm.faces if f.calc_center_median().z>.112],context='FACES'); bm.to_mesh(o.data); bm.free()
    o.data.polygons.foreach_set('use_smooth',[True]*len(o.data.polygons)); p=co(o); p=lap(p,boundary(o),6); 
    # creases over the instep
    a=np.clip((p[:,2]-.03)/.05,0,1)*np.exp(-((p[:,1]+.02)/.05)**2); p[:,2]+=.0025*a*np.sin(p[:,1]*330+p[:,0]*60); setco(o,p)
    l=o.copy(); l.data=o.data.copy(); bpy.context.collection.objects.link(l); m=l.modifiers.new('d','DECIMATE'); m.ratio=900/(2*len(o.data.polygons)); m.use_collapse_triangulate=True; bpy.context.view_layer.objects.active=l; bpy.ops.object.modifier_apply(modifier='d')
    m=o.modifiers.new('s','SUBSURF'); m.levels=m.render_levels=1; HI['shoe_'+side]=o; LO['shoe_'+side]=l; bind(l,1)
# ---- belt: follows the gathered waist of the tunic
T=co(HI['tunic']); Tn=T[(abs(T[:,2]-1.0)<.035)&(abs(T[:,0])<.3)]; cy=(Tn[:,1].min()+Tn[:,1].max())/2; an=np.arctan2(Tn[:,1]-cy,Tn[:,0]); rr=np.hypot(Tn[:,0],Tn[:,1]-cy)
prof=[(-.021,-.004),(-.0205,.0035),(-.015,.0055),(0,.006),(.015,.0055),(.0205,.0035),(.021,-.004)]
def belt(na):
    th=np.linspace(0,2*np.pi,na,endpoint=False); R=np.array([np.quantile(rr[abs(np.angle(np.exp(1j*(an-t))))<.12],.45) for t in th]); R=np.convolve(np.r_[R[-3:],R,R[:3]],np.ones(7)/7,'valid')
    q=[np.stack([(R+o)*np.cos(th),cy+(R+o)*np.sin(th),1.0+z+.006*np.sin(th+1)+.004*np.sin(3*th)],1) for z,o in prof]; n=len(q)
    return np.concatenate(q),[(a*na+i,a*na+(i+1)%na,(a+1)*na+(i+1)%na,(a+1)*na+i) for a in range(n-1) for i in range(na)],R
b=belt(40); LO['belt']=obj('belt',b[0],b[1]); b2=belt(240); HI['belt']=obj('belt_hi',b2[0],b2[1]); bind(LO['belt'],6)
# hanging tail of the belt
def tail(n):
    p=[];x0=.045; t0=-math.pi/2+.28; R=np.interp(t0%(2*np.pi),np.linspace(0,2*np.pi,240,endpoint=False),b2[2])+.009
    for k in range(n):
        u=k/(n-1); c=np.array([R*math.cos(t0)+.012*u,cy+R*math.sin(t0)-.012*math.sin(u*2.2)-.012*u,.99-.26*u]); w=.0135*(1 if u<.94 else .7)
        for dx,dy in ((-w,0),(-w*.9,-.003),(w*.9,-.003),(w,0),(w*.9,.003),(-w*.9,.003)): p.append(c+np.array([dx,dy,0]))
    f=[(k*6+i,k*6+(i+1)%6,(k+1)*6+(i+1)%6,(k+1)*6+i) for k in range(n-1) for i in range(6)]+[tuple((n-1)*6+i for i in range(6))]; return p,f
LO['tail']=obj('tail',*tail(9)); HI['tail']=obj('tail_hi',*tail(60)); 
M=np.zeros((len(LO['tail'].data.vertices),len(names))); z=co(LO['tail'])[:,2]; u=np.clip((.99-z)/.26,0,1); M[:,ix['pelvis']]=1-.55*u; M[:,ix['thigh_l']]=.55*u; weights(LO['tail'],names,M)
for d_ in (LO,HI):
    for n,o in d_.items():
        if n=='body': continue
        bm=bmesh.new(); bm.from_mesh(o.data)
        if n in('belt','tail') or n[:4]=='wrap': bmesh.ops.recalc_face_normals(bm,faces=bm.faces)
        bm.to_mesh(o.data); bm.free()
# outward check
for n in LO:
    o=LO[n]; p=co(o); c=p.mean(0); s=0
    for q in o.data.polygons: s+=(np.array(q.center)-[c[0],c[1],q.center[2]])@np.array(q.normal)*q.area
    if s<0:
        for d_ in (LO,HI): d_[n].data.flip_normals()
    print(n,'flip' if s<0 else 'ok',len(o.data.polygons))
for n,o in HI.items(): o['part']=n; o['hi']=1
for n,o in LO.items(): o['part']=n; o['hi']=0; o.name=n
bpy.ops.wm.save_as_mainfile(filepath='/tmp/film/geo.blend')
