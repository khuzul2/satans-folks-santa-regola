import bpy,sys,time,numpy as np
S=int(sys.argv[1]); what=sys.argv[2]
bpy.ops.wm.open_mainfile(filepath='/tmp/film/uv.blend')
lo={o['part']:o for o in bpy.data.objects if o.type=='MESH' and o['hi']==0}; hi={o['part']:o for o in bpy.data.objects if o.type=='MESH' and o['hi']==1}
s=bpy.context.scene; s.render.engine='CYCLES'; s.cycles.use_denoising=False; s.cycles.samples={'normal':4,'pos':1,'id':1,'ao':40,'nrm':1}[what]
s.world=bpy.data.worlds.new('w')
img=bpy.data.images.new('b',S,S,float_buffer=True,alpha=True); img.colorspace_settings.name='Non-Color'; img.generated_color=(0,0,0,0)
KEY={n:k+1 for k,n in enumerate(sorted(lo))}
def mat(n):
    m=bpy.data.materials.new('m_'+n); m.use_nodes=True; t=m.node_tree; t.nodes.clear(); e=t.nodes.new('ShaderNodeEmission'); out=t.nodes.new('ShaderNodeOutputMaterial'); t.links.new(e.outputs[0],out.inputs[0])
    if what=='pos':
        g=t.nodes.new('ShaderNodeNewGeometry'); t.links.new(g.outputs['Position'],e.inputs[0])
    elif what=='nrm':
        g=t.nodes.new('ShaderNodeNewGeometry'); t.links.new(g.outputs['Normal'],e.inputs[0])
    elif what=='id': e.inputs[0].default_value=(KEY[n]/16,1,0,1)
    else:
        t.nodes.clear(); b=t.nodes.new('ShaderNodeBsdfDiffuse'); out=t.nodes.new('ShaderNodeOutputMaterial'); t.links.new(b.outputs[0],out.inputs[0])
    i=t.nodes.new('ShaderNodeTexImage'); i.image=img; t.nodes.active=i; i.select=True; return m
for n in lo:
    m=mat(n)
    for o in (lo[n],hi[n]): o.data.materials.clear(); o.data.materials.append(m); o.data.polygons.foreach_set('material_index',[0]*len(o.data.polygons))
    lo[n].modifiers.clear() if False else None
for o in lo.values(): o.hide_render=True
b=s.render.bake; b.margin=16 if S>2048 else 8; b.use_clear=False; b.margin_type='EXTEND'
if what in('pos','id','nrm'):
    for o in hi.values(): o.hide_render=True
for n,o in lo.items():
    t0=time.time(); bpy.ops.object.select_all(action='DESELECT'); o.hide_render=False
    if what in('normal','ao'):
        hi[n].select_set(True); o.select_set(True); bpy.context.view_layer.objects.active=o; ext=.006 if n in('body','belt','tail') or n[:4]=='shoe' else .012
        if n!='body' and what=='ao': pass
        bpy.ops.object.bake(type='NORMAL' if what=='normal' else 'AO',use_selected_to_active=True,cage_extrusion=ext,max_ray_distance=ext*2.2,margin=b.margin,use_clear=False)
    else:
        o.select_set(True); bpy.context.view_layer.objects.active=o; bpy.ops.object.bake(type='EMIT',margin=b.margin,use_clear=False)
    o.hide_render=True; print(what,n,round(time.time()-t0,1),flush=True)
a=np.empty(S*S*4,np.float32); img.pixels.foreach_get(a); a=a.reshape(S,S,4)
np.save(f'/tmp/film/b_{what}.npy',a[...,:3].astype(np.float16 if what!='pos' else np.float32)); 
if what=='id': print(KEY)
