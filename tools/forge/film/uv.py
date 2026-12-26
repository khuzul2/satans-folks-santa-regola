"""Stage B1: one atlas for all low parts (0..1 x 0..0.90; the strip above is for eyes and hair)."""
import bpy,sys,math,numpy as np,bmesh
bpy.ops.wm.open_mainfile(filepath='/tmp/film/geo.blend')
lo={o['part']:o for o in bpy.data.objects if o.type=='MESH' and o['hi']==0}
DENS={'tunic':1.0,'gugel':1.15,'wrap':.8,'shoe':.8,'belt':1.0,'tail':1.0}
def cyl_seams(bm,part):
    ia=[bm.verts.layers.float.get('init%d'%k) for k in range(3)] if part in('tunic','gugel') else None
    def c(f): 
        if ia: return np.mean([[v[a] for a in ia] for v in f.verts],0)
        return np.array(f.calc_center_median())
    lab={}
    for f in bm.faces:
        x,y,z=c(f)
        if part=='tunic':
            if abs(x)>.215 and z>1.2: lab[f]=('s',x>0)
            else: lab[f]=('b',y>.02)
        elif part=='gugel': lab[f]=('c',z>1.625)
        elif part[:4] in('wrap',) or part=='belt': lab[f]=0
        elif part[:4]=='shoe': lab[f]=0 if f.normal.z>-.7 else 1
        else: lab[f]=0
    for e in bm.edges:
        if len(e.link_faces)==2 and lab[e.link_faces[0]]!=lab[e.link_faces[1]]: e.seam=True
        # lengthwise slit of every tube
        if len(e.link_faces)==2 and lab[e.link_faces[0]]==lab[e.link_faces[1]]:
            a,b=[c(f) for f in e.link_faces]; l=lab[e.link_faces[0]]
            if part=='tunic' and l[0]=='s':
                if a[2]<1.445 and b[2]<1.445 and (a[1]-.066)*(b[1]-.066)<0: e.seam=True
            elif part in('gugel','belt') or part[:4]=='wrap':
                cx=0 if part in('gugel','belt') else math.copysign(.114,a[0])
                if a[1]>.05 and b[1]>.05 and (a[0]-cx)*(b[0]-cx)<0: e.seam=True
def area(o):
    me=o.data; me.calc_loop_triangles(); v=np.empty(len(me.vertices)*3); me.vertices.foreach_get('co',v); v=v.reshape(-1,3); u=np.empty(len(me.loops)*2); me.uv_layers[0].data.foreach_get('uv',u); u=u.reshape(-1,2)
    t=np.array([x.vertices[:] for x in me.loop_triangles]); l=np.array([x.loops[:] for x in me.loop_triangles]); p=np.array([x.polygon_index for x in me.loop_triangles])
    A=np.linalg.norm(np.cross(v[t[:,1]]-v[t[:,0]],v[t[:,2]]-v[t[:,0]]),axis=1)/2; q=u[l]; a_=q[:,1]-q[:,0]; b_=q[:,2]-q[:,0]; B=abs(a_[:,0]*b_[:,1]-a_[:,1]*b_[:,0])/2
    return A,B,p,l,v,u
for n,o in lo.items():
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active=o
    if n!='body':
        bm=bmesh.new(); bm.from_mesh(o.data); bm.normal_update(); cyl_seams(bm,n); bm.to_mesh(o.data); bm.free()
        while o.data.uv_layers: o.data.uv_layers.remove(o.data.uv_layers[0])
        o.data.uv_layers.new(name='uv')
        bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.unwrap(method='ANGLE_BASED',margin=.002); bpy.ops.object.mode_set(mode='OBJECT')
        A,B,p,l,v,u=area(o); k=math.sqrt(A.sum()/B.sum())*DENS[n.split('_')[0]]; o.data.uv_layers[0].data.foreach_set('uv',(u*k).ravel())
    else:
        o.data.uv_layers[0].name='uv'
        A,B,p,l,v,u=area(o)
        # islands by uv connectivity
        me=o.data; par=list(range(len(me.polygons)))
        def find(a):
            while par[a]!=a: par[a]=par[par[a]]; a=par[a]
            return a
        seen={}
        for q in me.polygons:
            for li in q.loop_indices:
                key=(me.loops[li].vertex_index,round(u[li,0],5),round(u[li,1],5))
                if key in seen: par[find(q.index)]=find(seen[key])
                else: seen[key]=q.index
        root=np.array([find(a) for a in range(len(par))]); pc=np.array([q.center[:] for q in me.polygons]); U=u.copy()
        for r in np.unique(root):
            s=root[p]==r; c=pc[root==r].mean(0); a3,b3=A[s].sum(),B[s].sum()
            covered=(c[2]<1.42 and abs(c[0])<.62)
            sm=pc[root==r]; kind='head' if c[2]>1.50 and abs(c[0])<.2 else 'hand' if abs(c[0])>.66 else 'hid' if c[2]>.6 else 'leg'
            d={'head':2.6,'hand':1.9,'hid':.22,'leg':.35}[kind]
            if a3>.01: print(kind,c.round(2),'area',round(a3,3))
            ls=np.unique(l[s]); U[ls]=u[ls]*d*math.sqrt(a3/max(b3,1e-12))
        me.uv_layers[0].data.foreach_set('uv',U.ravel())
bpy.ops.object.select_all(action='DESELECT')
for o in lo.values(): o.select_set(True)
bpy.context.view_layer.objects.active=lo['body']
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.select_all(action='SELECT')
bpy.ops.uv.pack_islands(udim_source='CLOSEST_UDIM',rotate=True,scale=True,margin_method='FRACTION',margin=.0016,shape_method='CONCAVE')
bpy.ops.object.mode_set(mode='OBJECT')
for o in lo.values():
    A,B,p,l,v,u=area(o); print(o['part'],'px/m at 4096:',round(4096*.9*math.sqrt(B.sum()/A.sum())),'uv',u.min().round(3),u.max().round(3)); u=u*.9; o.data.uv_layers[0].data.foreach_set('uv',u.ravel())
bpy.ops.wm.save_as_mainfile(filepath='/tmp/film/uv.blend')
import json
from PIL import Image,ImageDraw
im=Image.new('RGB',(1000,1000)); d=ImageDraw.Draw(im)
for k,o in enumerate(lo.values()):
    A,B,p,l,v,u=area(o)
    for t in u[l]: d.polygon([(x*1000,1000-y*1000) for x,y in t],outline=[(255,120,120),(120,255,120),(120,160,255),(255,255,0),(0,255,255)][k%5])
im.save('/tmp/film/uv.png')
