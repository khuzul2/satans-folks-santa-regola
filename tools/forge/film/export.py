import sys; sys.path.insert(0,__file__.rsplit('/',2)[0])
from scene import *
import bmesh,struct
ID='en_villager_film'; OUT=REPO+'/assets/forged/characters/'+ID
LIGHT='light' in sys.argv       # the lighter body that takes the exact cuts: same atlas, bones, segments and caps
SHARE={'body':.22,'tunic':.26,'gugel':.24,'extras':.20,'wrap_l':.3,'wrap_r':.3,'shoe_l':.35,'shoe_r':.35,'belt':.4,'tail':.5}
bpy.ops.wm.open_mainfile(filepath='/tmp/film/all.blend')
arm=next(o for o in bpy.data.objects if o.type=='ARMATURE'); lo={}
for o in list(bpy.data.objects):
    if o.type=='MESH':
        if o['hi']: bpy.data.objects.remove(o)
        else: lo[o['part']]=o
b=arm.data.bones; Z={'neck':1.532,'waist':b['spine_01'].head_local.z,'hip':0,'knee':b['calf_l'].head_local.z}; X={'sh':b['upperarm_l'].head_local.x+.025,'el':b['lowerarm_l'].head_local.x,'wr':b['hand_l'].head_local.x}
bv=[v.co for v in lo['body'].data.vertices]; crotch=min(v.z for v in bv if abs(v.x)<.012 and .6<v.z<1.0); Z['hip']=crotch-.05; print('crotch',crotch)
def seg(p):
    x,z=p.x,p.z; ax=abs(x); l=x>0
    if z>=Z['neck'] and ax<X['sh']: return 1
    if ax>=X['sh'] and z>Z['waist']+.1: return (3 if ax<X['el'] else 4 if ax<X['wr'] else 5)+(0 if l else 3)
    if z>=Z['waist']: return 0
    if z>=Z['hip']: return 2
    return (9 if z>=Z['knee'] else 10)+(0 if l else 2)
CUTS={(0,1),(0,3),(0,6),(3,4),(4,5),(6,7),(7,8),(0,2),(2,9),(2,11),(9,10),(11,12)}
for n,o in lo.items():
    if LIGHT:
        o.modifiers.clear(); bpy.context.view_layer.objects.active=o; m_=o.modifiers.new('d','DECIMATE'); m_.ratio=SHARE[n]; m_.use_collapse_triangulate=True; k_=len(o.data.polygons); bpy.ops.object.modifier_apply(modifier='d'); print('LIGHT',n,k_,len(o.data.polygons))
    bm=bmesh.new(); bm.from_mesh(o.data); custom=None
    uv0=bm.loops.layers.uv['uv'] if 'uv' in bm.loops.layers.uv else bm.loops.layers.uv[0]
    if n=='body':
        for c,nn in [((0,0,Z[k]),(0,0,1)) for k in Z]+[((s*X[k],0,0),(1,0,0)) for k in X for s in (1,-1)]:
            bmesh.ops.bisect_plane(bm,geom=list(bm.verts)+list(bm.edges)+list(bm.faces),plane_co=c,plane_no=nn,dist=1e-5)
        bmesh.ops.triangulate(bm,faces=bm.faces)
    uv2=bm.loops.layers.uv.new('UV2'); dv=bm.verts.layers.deform.active; S={}
    for f in bm.faces:
        s={'extras':1,'tail':2}.get(n)
        if s is None:
            s=seg(f.calc_center_median())
            if n=='gugel' and s==1: s=0
            if n=='belt': s=2
        S[f]=s
        for l in f.loops: l[uv2].uv=((s+.5)/16,1.0)
    if n=='body':
        pairs={}
        for e in bm.edges:
            if len(e.link_faces)==2:
                q=sorted((S[e.link_faces[0]],S[e.link_faces[1]]))
                if q[0]!=q[1]: pairs.setdefault(tuple(q),[]).append(e)
        print('pairs',set(pairs)==CUTS,set(pairs)^CUTS); uo={l.vert:l[uv0].uv.copy() for f in bm.faces for l in f.loops}; cen_={}
        for f in bm.faces: cen_.setdefault(S[f],[]).append(f.calc_center_median())
        cen_={k:sum(v,Vector())/len(v) for k,v in cen_.items()}
        for (a,c),es in sorted(pairs.items()):
            adj={}
            for e in es:
                for v,w in ((e.verts[0],e.verts[1]),(e.verts[1],e.verts[0])): adj.setdefault(v,[]).append(w)
            left=set(adj); loops=[]
            while left:
                v=left.pop(); r=[v]
                while True:
                    nx=[w for w in adj[r[-1]] if w in left]
                    if not nx: break
                    left.discard(nx[0]); r.append(nx[0])
                loops.append(r)
            loops.sort(key=len); ring=loops[-1]; print((a,c),[len(r) for r in loops],end=' ')
            for own,par in ((a,c),(c,a)):
                d=cen_[par]-cen_[own]; pd=Vector((0,0,math.copysign(1,d.z))) if (a,c) in {(0,1),(0,2),(2,9),(2,11),(9,10),(11,12)} else Vector((math.copysign(1,d.x),0,0)); ro=ring[::max(1,len(ring)//24)]; ct=sum((v.co for v in ro),Vector())/len(ro); ar=Vector()
                for i in range(len(ro)): ar+=(ro[i].co-ct).cross(ro[(i+1)%len(ro)].co-ct)
                if ar.dot(pd)<0: ro=ro[::-1]
                nv=[bm.verts.new(v.co) for v in ro]; cc=bm.verts.new(ct+pd*.008); acc={}
                for v,w in zip(ro,nv):
                    for g_,k in v[dv].items(): w[dv][g_]=k; acc[g_]=acc.get(g_,0)+k/len(ro)
                for g_,k in acc.items(): cc[dv][g_]=k
                for i in range(len(nv)):
                    f=bm.faces.new((nv[i],nv[(i+1)%len(nv)],cc)); f.smooth=False
                    for l in f.loops: l[uv0].uv=uo.get(ro[nv.index(l.vert)] if l.vert in nv else ro[0],(0,0)); l[uv2].uv=((own+.5)/16,1-(1+(par+.5)/16))
        print()
    if n!='extras': bmesh.ops.triangulate(bm,faces=bm.faces)
    if n=='extras':
        cn=[Vector(c.vector) for c in o.data.corner_normals]; vn={l.vertex_index:cn[l.index] for l in o.data.loops}
    bm.to_mesh(o.data); bm.free()
    if n=='extras': o.data.normals_split_custom_set_from_vertices([tuple(vn.get(i,Vector((0,0,1)))) for i in range(len(o.data.vertices))])
    o.data.materials.clear(); o.modifiers.clear()
    for k in ('init0','init1','init2'): 
        if k in o.data.attributes: o.data.attributes.remove(o.data.attributes[k])
bpy.ops.object.select_all(action='DESELECT')
for o in lo.values(): o.select_set(True); o.data.uv_layers[0].name='uv'
B=lo['body']; bpy.context.view_layer.objects.active=B; bpy.ops.object.join(); B.name='Body'; B.data.name=ID
for g_ in [g for g in B.vertex_groups if g.name not in b]: B.vertex_groups.remove(g_)
bpy.ops.object.vertex_group_limit_total(group_select_mode='ALL',limit=4); bpy.ops.object.vertex_group_normalize_all(lock_active=False)
m=bpy.data.materials.new('mat_'+ID+'_plain'); B.data.materials.append(m); B.data.polygons.foreach_set('material_index',[0]*len(B.data.polygons)); B.parent=arm; rig(B,arm); arm.name='Armature'
arm.animation_data_clear()
for pb in arm.pose.bones: pb.matrix_basis=Matrix()
import forge_common as fc
os_=__import__('os'); os_.makedirs(OUT,exist_ok=True); b['neck_01'].name='_neck_01'; from pathlib import Path
glb=Path(OUT)/(ID+('_light' if LIGHT else '')+'.glb'); fc.export_glb(glb); fc.rename_in_glb(glb,{'_neck_01':'neck_01'})
B.data.calc_loop_triangles(); print('TRIS',len(B.data.loop_triangles),'bytes',glb.stat().st_size,[l.name for l in B.data.uv_layers],len([v for v in B.data.vertices if not v.groups]))
