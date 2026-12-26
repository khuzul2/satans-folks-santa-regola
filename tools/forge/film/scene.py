import bpy,sys,json,numpy as np,math,glob
import shape
from mathutils import Matrix,Vector
REPO=__file__.rsplit('/',4)[0]
def lib(): return {k:(np.array(a),np.array(b)) for k,(a,b) in json.load(open('/tmp/film/lib.json')).items()}
def start():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=glob.glob(REPO+'/assets/library/**/*superhero-male-full-body_rigged.glb',recursive=True)[0])
    arm=next(o for o in bpy.data.objects if o.type=='ARMATURE')
    for o in list(bpy.data.objects):
        if o is not arm: bpy.data.objects.remove(o)
    return arm
def obj(name,v,f,smooth=True):
    me=bpy.data.meshes.new(name); me.from_pydata(np.asarray(v).tolist(),[],[list(map(int,q)) for q in f]); me.update()
    if smooth: me.polygons.foreach_set('use_smooth',[True]*len(me.polygons))
    o=bpy.data.objects.new(name,me); bpy.context.collection.objects.link(o); return o
def weights(o,names,M):
    for k,n in enumerate(names):
        g=o.vertex_groups.get(n) or o.vertex_groups.new(name=n)
        for i in np.nonzero(M[:,k]>1e-4)[0]: g.add([int(i)],float(M[i,k]),'REPLACE')
def rig(o,arm):
    m=o.modifiers.new('arm','ARMATURE'); m.object=arm
def human():
    rec=json.load(open('/tmp/film/rec.json')); v,vt,f,ft,g=shape.load_obj()
    o,names,M,B=shape.to_library(shape.morph(v,rec),lib(),rec)
    sel=[i for i,k in enumerate(g) if k=='body']
    return dict(v=o,names=names,M=M,B=B,f=[f[i] for i in sel],ft=[ft[i] for i in sel],vt=vt,morph=shape.morph(v,rec))
def relax(arm,frame,up=70,fwd=8,elbow=22):
    """arms hang, elbows a little bent; keyed at `frame`"""
    bpy.context.view_layer.objects.active=arm
    for s,k in (('l',1),('r',-1)):
        for n,rots in ((f'upperarm_{s}',[(up*k,'Y'),(-fwd,'X')]),(f'lowerarm_{s}',[(-elbow,'X')])):
            pb=arm.pose.bones[n]; bpy.context.view_layer.update()
            m=pb.matrix.copy(); h=m.to_translation(); R=Matrix()
            for a,ax in rots: R=Matrix.Rotation(math.radians(a),4,ax)@R
            pb.matrix=Matrix.Translation(h)@R@Matrix.Translation(-h)@m
            pb.keyframe_insert('rotation_quaternion',frame=frame); 
    bpy.context.view_layer.update()
def rest_keys(arm,frame):
    for pb in arm.pose.bones:
        pb.rotation_mode='QUATERNION'; pb.rotation_quaternion=(1,0,0,0); pb.keyframe_insert('rotation_quaternion',frame=frame)
def baked(o):
    dg=bpy.context.evaluated_depsgraph_get(); e=o.evaluated_get(dg); m=e.to_mesh(); v=np.empty(len(m.vertices)*3); m.vertices.foreach_get('co',v); e.to_mesh_clear(); return v.reshape(-1,3)
