import bpy,math
from mathutils import Vector
def shots(pre,cams,samples=24,world=.25,key=60,warm=(1,.9,.8)):
    s=bpy.context.scene; s.render.engine='CYCLES'; s.cycles.samples=samples; s.cycles.use_denoising=True; s.cycles.max_bounces=3
    w=bpy.data.worlds.new('w'); s.world=w; w.use_nodes=True; w.node_tree.nodes['Background'].inputs[1].default_value=world
    for n,p,e,c,sz in (('k',(-1.6,-1.6,2.3),key,warm,.5),('r',(1.8,1.2,2.2),key*.5,(.7,.8,1),.6)):
        l=bpy.data.lights.new(n,'AREA'); l.energy=e; l.size=sz; l.color=c
        q=bpy.data.objects.new(n,l); q.location=p; q.rotation_euler=(Vector((0,0,1.5))-Vector(p)).to_track_quat('-Z','Y').to_euler(); bpy.context.collection.objects.link(q)
    c=bpy.data.cameras.new('c'); co=bpy.data.objects.new('c',c); bpy.context.collection.objects.link(co); s.camera=co; c.clip_start=.01
    s.view_settings.view_transform='Standard'
    for n,p,t,lens,res in cams:
        co.location=p; co.rotation_euler=(Vector(t)-Vector(p)).to_track_quat('-Z','Y').to_euler(); c.lens=lens
        s.render.resolution_x,s.render.resolution_y=res; s.render.filepath=f'{pre}_{n}.png'; bpy.ops.render.render(write_still=True)
