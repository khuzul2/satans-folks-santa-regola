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

C=np.load(sys.argv[2]); P=np.load('/tmp/film/pose.npz')
tv=C['tunic_v']; tf=[[x for x in q if x>=0] for q in C['tunic_f']]
B0=obj('b0',P['body'],H['f']); T0=obj('t0',tv,tf); bpy.data.objects.remove(body)
for o in (B0,T0):
    o.modifiers.new('c','COLLISION'); o.collision.thickness_outer=.005; o.collision.cloth_friction=14
t=np.linspace(0,2*np.pi,96,endpoint=False)
def ell(rx,ry,cy,z,tilt=0,sq=1.0): 
    c=np.sign(np.cos(t))*abs(np.cos(t))**sq; q=np.sign(np.sin(t))*abs(np.sin(t))**sq
    return np.stack([rx*c,cy+ry*q,z+tilt*np.sin(t)],1)
cape=[ell(.36,.27,.035,1.24),ell(.345,.25,.035,1.36),ell(.32,.225,.035,1.47),ell(.26,.19,.035,1.545),ell(.175,.15,.025,1.60),ell(.135,.133,.012,1.63),ell(.150,.150,.0,1.655),ell(.165,.170,-.005,1.69,.01),ell(.165,.175,.0,1.73,.02),ell(.155,.165,.005,1.765,.03),ell(.15,.16,.005,1.80,.03)]
gug=join_remesh([obj('g',*tube(cape))],'gugel',.0105,4)
cut(gug,lambda p:p.z<1.27+.010*math.sin(5*math.atan2(p.y,p.x)+1)+.006*math.sin(13*math.atan2(p.y,p.x)) or p.z>1.765+.035*(p.y/.15))
print('verts',len(gug.data.vertices))
r=np.array([v.co for v in gug.data.vertices])
m=gug.modifiers.new('cloth','CLOTH'); s=m.settings; s.quality=6; s.mass=.4; s.tension_stiffness=s.compression_stiffness=25; s.shear_stiffness=8; s.bending_stiffness=14; s.tension_damping=s.compression_damping=8; s.air_damping=2; s.shrink_min=-.008
c=m.collision_settings; c.distance_min=.005; c.use_self_collision=True; c.self_distance_min=.004; c.collision_quality=3; m.point_cache.frame_end=FR
t0=time.time()
for f in range(1,FR+1): bpy.context.scene.frame_set(f)
print('sim',time.time()-t0)
np.savez('/tmp/film/gugel.npz',gugel_v=baked(gug),gugel_f=np.array([list(p.vertices)+[-1]*(4-len(p.vertices)) for p in gug.data.polygons]))
m=gug.modifiers.new('ss','SUBSURF'); m.levels=m.render_levels=1
def mat(o,c):
    m=bpy.data.materials.new('m'); m.use_nodes=True; m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(*c,1); m.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value=.9; o.data.materials.append(m)

mat(T0,(.23,.2,.16)); mat(gug,(.14,.12,.1)); mat(B0,(.5,.36,.28))
render.shots('/tmp/film/g',[('f',(-.5,-3.2,1.2),(0,0,1.12),48,(700,900)),('b',(1.2,2.9,1.3),(0,0,1.12),48,(700,900)),('n',(-.3,-1.15,1.62),(0,0,1.5),45,(700,900))],world=.35,key=70)
