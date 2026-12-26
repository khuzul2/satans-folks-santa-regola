import bpy,sys,numpy as np,math,time
from scene import *; import render
from mathutils.bvhtree import BVHTree
FR=int(sys.argv[1]) if len(sys.argv)>1 else 80
arm=start(); H=human(); L=lib()
body=obj('body',H['v'],H['f'],True)
import bmesh
bm=bmesh.new(); bm.from_mesh(body.data); bmesh.ops.delete(bm,geom=[v for v in bm.verts if not v.link_faces],context='VERTS'); 
lay=bm.verts.layers.int.new('src')
bm.free()
weights(body,H['names'],H['M']); rig(body,arm)
used=np.unique(np.concatenate([np.array(q) for q in H['f']])); V=H['v']; bv=V[used]; W=H['M']
arms=W[:, [i for i,n in enumerate(H['names']) if n.split('_')[0] in('upperarm','lowerarm','hand','index','middle','ring','pinky','thumb')]].sum(1)
trunk=used[arms[used]<.4]
def ring(z,ease,n=48,flo=0.0,depth=1.0):
    p=V[trunk]; p=p[abs(p[:,2]-z)<.03]
    a=np.linspace(0,2*np.pi,n,endpoint=False); c=np.array([0,(p[:,1].min()+p[:,1].max())/2])
    r=[]
    for t in a:
        d=np.array([np.cos(t),np.sin(t)]); r.append(((p[:,:2]-c)@d).max())   # support function: hull
    r=np.array(r); hull=np.stack([np.cos(a)*r,np.sin(a)*r],1)
    # hull radius along direction from support function
    out=np.array([min(r[k]/max(1e-3,np.cos(t-a[k])) for k in range(n) if np.cos(t-a[k])>.2) for t in a])
    return np.stack([c[0]+np.cos(a)*(out+ease),c[1]+np.sin(a)*(out+ease),np.full(n,z)],1)
def tube(rings,cap=True):
    n=len(rings[0]); v=np.concatenate(rings); f=[]
    for k in range(len(rings)-1):
        for i in range(n): j=(i+1)%n; f.append((k*n+i,k*n+j,(k+1)*n+j,(k+1)*n+i))
    f.append(tuple(range(n))[::-1]); f.append(tuple((len(rings)-1)*n+i for i in range(n)))
    return v,f
hem=.50
zs=[(hem-.03,.10),(.62,.095),(.75,.08),(.88,.065),(.98,.05),(1.08,.05),(1.2,.045),(1.33,.035),(1.43,.02)]
R=[]
for z,e in zs:
    q=ring(max(z,.86),e)
    q[:,2]=z; R.append(q)
nk=np.array([0,.02]); t=np.linspace(0,2*np.pi,48,endpoint=False)
R.append(np.stack([.135*np.cos(t),.02+.105*np.sin(t),np.full(48,1.50)],1)); R.append(np.stack([.085*np.cos(t),.015+.082*np.sin(t),np.full(48,1.56)],1))
parts=[obj('t0',*tube(R))]
for k in (1,-1):
    s=[]
    for x,r in ((.10,.115),(.20,.115),(.30,.10),(.46,.082),(.60,.072),(.72,.068)):
        a=np.linspace(0,2*np.pi,32,endpoint=False); s.append(np.stack([np.full(32,x*k),.066+r*np.cos(a),1.445-(.115-r)*-.15+r*np.sin(a)],1))
    parts.append(obj('s',*tube(s)))
def join_remesh(parts,name,vox,smooth=8):
    bpy.ops.object.select_all(action='DESELECT')
    for p in parts:
        bm=bmesh.new(); bm.from_mesh(p.data); bmesh.ops.recalc_face_normals(bm,faces=bm.faces); bm.to_mesh(p.data); bm.free()
    a=parts[0]; bpy.context.view_layer.objects.active=a
    for p in parts[1:]:
        m=a.modifiers.new('b','BOOLEAN'); m.operation='UNION'; m.object=p; m.solver='EXACT'; bpy.ops.object.modifier_apply(modifier='b'); bpy.data.objects.remove(p)
    a.name=name; a.data.remesh_voxel_size=vox; a.select_set(True); bpy.ops.object.voxel_remesh()
    m=a.modifiers.new('s','SMOOTH'); m.iterations=smooth; m.factor=.5; bpy.ops.object.modifier_apply(modifier='s')
    return a
def cut(o,test):
    bm=bmesh.new(); bm.from_mesh(o.data); bmesh.ops.delete(bm,geom=[f for f in bm.faces if test(f.calc_center_median())],context='FACES'); 
    bmesh.ops.delete(bm,geom=[v for v in bm.verts if not v.link_faces],context='VERTS'); bm.to_mesh(o.data); bm.free(); o.data.polygons.foreach_set('use_smooth',[True]*len(o.data.polygons)); o.data.update()
tunic=join_remesh(parts,'tunic',.0115)
rng=np.random.default_rng(3); ph=rng.uniform(0,6.28,6)
def hemz(p): a=math.atan2(p.y,p.x); return hem+.012*math.sin(3*a+ph[0])+.008*math.sin(11*a+ph[1])+.006*math.sin(23*a+ph[2])
cut(tunic,lambda p:p.z<hemz(p) or p.z>1.535 or abs(p.x)>.675)
# gugel: cape over the shoulders and a tall loose collar that falls into rolls
t=np.linspace(0,2*np.pi,64,endpoint=False)
def ell(rx,ry,cy,z,tilt=0): return np.stack([rx*np.cos(t),cy+ry*np.sin(t),z+tilt*np.sin(t)],1)
cape=[ell(.345,.225,.03,1.30),ell(.33,.215,.03,1.40),ell(.29,.19,.03,1.475),ell(.20,.15,.03,1.545),ell(.135,.125,.02,1.585),ell(.128,.132,.0,1.62),ell(.134,.145,-.005,1.67,.01),ell(.137,.152,.0,1.73,.02),ell(.137,.155,.01,1.78,.03)]
gug=join_remesh([obj('g',*tube(cape))],'gugel',.0085,4)
cut(gug,lambda p:p.z<1.325+.012*math.sin(5*math.atan2(p.y,p.x)+1)+.008*math.sin(13*math.atan2(p.y,p.x)) or p.z>1.755+.03*(p.y/.15))
print('verts',len(tunic.data.vertices),len(gug.data.vertices))
def copy_weights(o,smooth=0):
    tree=BVHTree.FromPolygons([tuple(p) for p in V],[tuple(q) for q in H['f']]); M=np.zeros((len(o.data.vertices),len(H['names'])))
    for v in o.data.vertices:
        p,n,i,d=tree.find_nearest(v.co); q=H['f'][i]; w=np.array([1/(1e-4+(Vector(V[j])-p).length) for j in q]); M[v.index]=(w[:,None]*W[list(q)]).sum(0)/w.sum()
    e=np.array([x.vertices[:] for x in o.data.edges])
    for _ in range(smooth):
        A=np.zeros_like(M); c=np.zeros(len(M)); np.add.at(A,e[:,0],M[e[:,1]]); np.add.at(A,e[:,1],M[e[:,0]]); np.add.at(c,e[:,0],1); np.add.at(c,e[:,1],1); M=.5*M+.5*A/c[:,None]
    return M/M.sum(1)[:,None]
WT=copy_weights(tunic,12); WG=copy_weights(gug,12)
co=np.array([v.co for v in tunic.data.vertices])
# skirt: no single leg pulls it at the middle
weights(tunic,H['names'],WT); weights(gug,H['names'],WG)
for o in (tunic,gug):
    o.shape_key_add(name='Basis')
belt=tunic.shape_key_add(name='belt'); g=tunic.vertex_groups.new(name='pin')
q=ring(1.0,.014,96); qa=np.arctan2(q[:,1]-q[:,1].mean(),q[:,0]); cy=q[:,1].mean()
for i,p in enumerate(co):
    d=abs(p[2]-1.0)
    if d<.016 and abs(p[0])<.35:
        a=math.atan2(p[1]-cy,p[0]); k=np.argmin(abs(np.angle(np.exp(1j*(qa-a))))); belt.data[i].co=(q[k,0],q[k,1],p[2]); g.add([i],1.0,'REPLACE')
    elif p[2]>1.525: g.add([i],.6,'REPLACE')
    elif abs(p[0])>.665: g.add([i],0.0,'REPLACE')
belt.value=0; belt.keyframe_insert('value',frame=1); belt.value=1; belt.keyframe_insert('value',frame=25)
rest_keys(arm,1); bpy.context.scene.frame_set(30); relax(arm,30)
for o in (body,):
    c=o.modifiers.new('col','COLLISION'); o.collision.thickness_outer=.004; o.collision.cloth_friction=12
for o,sh in ((tunic,-.085),):
    rig(o,arm); m=o.modifiers.new('cloth','CLOTH'); s=m.settings; s.quality=6; s.mass=.35; s.tension_stiffness=s.compression_stiffness=25; s.shear_stiffness=8; s.bending_stiffness=7
    s.tension_damping=s.compression_damping=8; s.air_damping=2; s.shrink_min=sh
    if o is tunic: s.vertex_group_mass='pin'
    c=m.collision_settings; c.distance_min=.004; c.use_self_collision=True; c.self_distance_min=.0035; c.collision_quality=2; m.point_cache.frame_end=FR
c=tunic.modifiers.new('col','COLLISION'); tunic.collision.thickness_outer=.004; tunic.collision.thickness_inner=.004; tunic.collision.cloth_friction=15
t0=time.time()
for f in range(1,FR+1):
    bpy.context.scene.frame_set(f)
    if f%10==0: print(f,round(time.time()-t0),flush=True)
np.savez('/tmp/film/tunic.npz',**{n+k:x for n,o,w in (('tunic',tunic,WT),) for k,x in (('_v',baked(o)),('_r',np.array([v.co for v in o.data.vertices])),('_w',w),('_f',np.array([list(p.vertices)+[-1]*(4-len(p.vertices)) for p in o.data.polygons])))})
np.savez('/tmp/film/pose.npz',body=baked(body),names=H['names'],mats=np.array([np.array(arm.pose.bones[n].matrix@arm.data.bones[n].matrix_local.inverted()) for n in H['names']]))
for o in (tunic,): 
    m=o.modifiers.new('ss','SUBSURF'); m.levels=m.render_levels=1
def mat(o,c):
    m=bpy.data.materials.new('m'); m.use_nodes=True; m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(*c,1); m.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value=.9; o.data.materials.append(m)
bpy.data.objects.remove(gug); [q.data.materials.clear() for q in (tunic,)]; mat(tunic,(.23,.2,.16)); mat(body,(.5,.36,.28))
render.shots('/tmp/film/t',[('f',(-.5,-3.2,1.2),(0,0,1.12),48,(700,900)),('b',(1.2,2.9,1.3),(0,0,1.12),48,(700,900)),('n',(-.3,-1.15,1.62),(0,0,1.5),45,(700,900))],world=.35,key=70)
