import bpy,sys; import render
bpy.ops.wm.open_mainfile(filepath='/tmp/film/all.blend')
m=bpy.data.materials.new('f'); m.use_nodes=True; t=m.node_tree; b=t.nodes['Principled BSDF']
def im(n,cs): i=t.nodes.new('ShaderNodeTexImage'); i.image=bpy.data.images.load(f'/tmp/film/tex_{n}.png'); i.image.colorspace_settings.name=cs; return i
a=im('albedo','sRGB'); o_=im('ao','Non-Color'); mx=t.nodes.new('ShaderNodeMix'); mx.data_type='RGBA'; mx.blend_type='MULTIPLY'; mx.inputs[0].default_value=.6; t.links.new(a.outputs[0],mx.inputs[6]); t.links.new(o_.outputs[0],mx.inputs[7]); t.links.new(mx.outputs[2],b.inputs['Base Color'])
t.links.new(a.outputs[1],b.inputs['Alpha']); r=im('rough','Non-Color'); t.links.new(r.outputs[0],b.inputs['Roughness']); n=im('normal','Non-Color'); nm=t.nodes.new('ShaderNodeNormalMap'); t.links.new(n.outputs[0],nm.inputs[1]); t.links.new(nm.outputs[0],b.inputs['Normal'])
for o in list(bpy.data.objects):
    if o.type!='MESH': continue
    if o['hi']: bpy.data.objects.remove(o); continue
    o.data.materials.clear(); o.data.materials.append(m); o.data.polygons.foreach_set('material_index',[0]*len(o.data.polygons))
S={'face':((-.17,-.62,1.685),(0,-.02,1.665),52,(900,900)),'side':((-.62,-.18,1.69),(0,.0,1.66),52,(900,900)),'bust':((.3,-1.25,1.55),(0,0,1.5),50,(900,900)),'full':((-.5,-3.3,1.05),(0,0,.93),50,(900,900)),'back':((.5,.9,1.75),(0,0,1.6),50,(900,900)),'eye':((-.05,-.36,1.68),(-.015,-.08,1.672),70,(900,900))}
render.shots('/tmp/film/v',[(k,*S[k]) for k in sys.argv[1].split(',')],samples=int(sys.argv[2]),world=.5,key=170)
