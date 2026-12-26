"""Stage C: eyes, lashes, brows, beard and hair as opaque geometry on the head; their strips of the atlas."""
import sys
from scene import *
import bmesh
from mathutils.bvhtree import BVHTree
from mathutils import noise
bpy.ops.wm.open_mainfile(filepath='/tmp/film/uv.blend')
lo={o['part']:o for o in bpy.data.objects if o.type=='MESH' and o['hi']==0}; LM=json.load(open('lm.json')); R=np.random.default_rng(11)
def tree(o): me=o.data; return BVHTree.FromPolygons([v.co[:] for v in me.vertices],[p.vertices[:] for p in me.polygons])
TB=tree(lo['body']); TG=tree(lo['gugel'])
V=[];F=[];UV=[];N=[];PART=[]     # verts, faces, uv per vert, normals per vert
def push(p,off,trees=(TB,TG)):
    for t in trees:
        c,n,i,d=t.find_nearest(p)
        if d>.05: continue
        s=(p-c).dot(n)
        if s<off: p=c+n*off if s<0 else p+(p-c).normalized()*(off-s) if d>1e-6 else c+n*off
    return p

S0=.895; ROW=.0244
def cell(kind,k):
    """atlas rectangle (u0,u1,v0,v1) of card type k"""
    if kind=='hair': r,c=k%3,k//3; return (.002+c*.427,.002+c*.427+.423,S0+ROW*(r+1)+.0006,S0+ROW*(r+2)-.0006)
    if kind=='beard': return (.002+k*.1425,.002+k*.1425+.139,S0+.0006,S0+ROW-.0006)
    return (.05,.80,.8885,.8915)
def card(pts,w,kind,k,part,outn,cols=3,arc=.25,rootw=.8,tipw=.9,flip=False):
    u0,u1,v0,v1=cell(kind,k); n=len(pts); a=len(V); side=None
    if flip: v0,v1=v1,v0
    for i,p in enumerate(pts):
        t=(pts[min(i+1,n-1)]-pts[max(i-1,0)]).normalized(); o=outn(i); s=t.cross(o)
        if s.length<1e-4: s=side or Vector((1,0,0))
        s.normalize(); side=s; f=i/(n-1); hw=w*.5*(rootw+(1-rootw)*min(1,f*3))*(1-(1-tipw)*f); o=s.cross(t).normalized()
        for c in range(cols):
            e=-1+2*c/(cols-1); V.append(p+s*e*hw+o*arc*w*(1-e*e)*.5); UV.append((u0+(u1-u0)*f,v0+(v1-v0)*(e+1)/2)); N.append((o+s*e*.55).normalized()); PART.append(part)
    b=len(F)
    for i in range(n-1):
        for c in range(cols-1): F.append((a+i*cols+c,a+(i+1)*cols+c,a+(i+1)*cols+c+1,a+i*cols+c+1))
    q=F[-1]; fn=(V[q[1]]-V[q[0]]).cross(V[q[3]]-V[q[0]])
    if fn.dot(N[q[0]])<0:
        for k_ in range(b,len(F)): F[k_]=F[k_][::-1]
def ribbon(pts,w,lane,part,outn,tipw=.1,rootw=1,u0=.3,u1=.6,back=False):
    card(pts,w,'solid',0,part,outn,cols=2,arc=0,rootw=rootw,tipw=tipw)
C=Vector((0,.012,1.69))
def headn(p): d=p-C; d.z*=.6; return d.normalized()
# ---- scalp locks
tris=lo['body'].data; pts=[]; 
def scalp(p):
    x,y,z=p; ax=abs(x)
    if ax>.082 and -.02<y<.05 and z<1.675: return False
    line=1.742-.25*max(y+.03,0)*0+0
    if y<-.03: return z>1.738-.10*max(ax-.035,0)*0+(-.02 if ax>.055 else 0)
    if y<.045: return z>1.690-.0*ax
    return z>1.60
areas=[]; polys=[p for p in tris.polygons if scalp(p.center)]; ar=np.array([p.area for p in polys]); ar/=ar.sum()
def sample(polys,ar,n,mind):
    out=[]; tries=0
    while len(out)<n and tries<n*30:
        tries+=1; p=polys[R.choice(len(ar),p=ar)]; vs=[tris.vertices[i].co for i in p.vertices[:3]]; a,b=R.random(2)
        if a+b>1: a,b=1-a,1-b
        q=vs[0]*(1-a-b)+vs[1]*a+vs[2]*b
        if all((q-o[0]).length>mind for o in out): out.append((q,p.normal.copy()))
    return out
part_x=.012
def strand(p,n,L,seg,off,curl,wl,ph,stiff,comb,trees=(TB,TG),lift=.55):
    d=(n*lift+comb*.8).normalized(); q=p+n*.001; out=[q]; st=L/seg; sub=3
    axis=Vector((0,0,1))
    for i in range(seg*sub):
        g=Vector((0,0,-1)); f=i/(seg*sub); d=(d*(1-stiff)+(g*.75+comb*.35*(1-f))*stiff).normalized(); q=q+d*st/sub; q=push(q,off*min(1,.25+f*4),trees)
        if (i+1)%sub==0: out.append(q.copy())
    for _ in range(2):           # no kinks where a strand meets the collar
        out=[out[0]]+[out[i]*.5+(out[i-1]+out[i+1])*.25 for i in range(1,seg)]+[out[-1]]
    # curls
    for i in range(1,len(out)):
        f=i/seg; t=(out[min(i+1,seg)]-out[i-1]).normalized(); o=headn(out[i]); s=t.cross(o).normalized(); a=ph+f*L/wl*2*math.pi; amp=curl*min(1,f*2.2); out[i]=out[i]+s*amp*math.cos(a)+o*amp*(.55+.55*math.sin(a))
    return out
def combdir(p):
    s=1 if p.x>part_x else -1
    if p.y<-.0: return Vector((s*1.0,.35,-.2)).normalized()
    if p.y<.05: return Vector((s*.8,.35,-.5)).normalized()
    return Vector((s*.25,.5,-.8)).normalized()

for layer,(num,mind,l0,l1,wd,off) in enumerate(((95,.0125,.15,.0,.034,(.003,.009)),(105,.011,.155,.02,.030,(.009,.018)),(70,.012,.13,.04,.020,(.012,.019)))):
    for p,n in sample(polys,ar,num,mind):
        top=max(0,min(1,(p.z-1.66)/.12)); L=(l0+.05*top)*R.uniform(.8,1.2); 
        s=strand(p,n,L,11,R.uniform(*off),R.uniform(.0015,.0045),R.uniform(.075,.12),R.uniform(0,6.28),.30,combdir(p),lift=.28); tw=R.normal(0,.35)
        card(s,wd*R.uniform(.75,1.2),'hair',R.integers(0,6),'hair',lambda i,s=s,tw=tw:(headn(s[i])+tw*i/11*headn(s[i]).cross(Vector((0,0,1)))).normalized(),flip=R.random()<.5)
# thin strands over the parting, so that no bare scalp shows from the front
fp=[p for p in polys if abs(p.center.x-part_x)<.022 and p.center.y<.02]; fa=np.array([p.area for p in fp]); fa/=fa.sum()
for p,n in sample(fp,fa,46,.005):
    s=strand(p,n,.15*R.uniform(.8,1.15),11,R.uniform(.002,.006),R.uniform(.001,.003),R.uniform(.075,.12),R.uniform(0,6.28),.30,combdir(p),lift=.1)
    card(s,.020*R.uniform(.7,1.2),'hair',R.integers(0,6),'hair',lambda i,s=s:headn(s[i]),flip=R.random()<.5)
nh=len(F)
# ---- beard
def beardzone(c):
    x,y,z=c; ax=abs(x)
    if y>.012 or z>1.665 or z<1.532: return 0
    lip=abs(z-1.5985)<.0065 and ax<.024 and y<-.085
    if lip: return 0
    if 1.604<z<1.619: return 3.2 if ax<.036 and y<-.075 else (1 if ax>.052 else .0)
    if z<=1.604: return 1.2 if (ax<.05 or z<1.595-.0*ax) else .8
    return .8 if ax>.060 and y>-.055+0*z else 0
bp=[p for p in tris.polygons if beardzone(p.center)>0]; ba=np.array([p.area*beardzone(p.center) for p in bp]); ba/=ba.sum()
def bcomb(p):
    ax=abs(p.x); s=1 if p.x>0 else -1
    if p.z>1.604 and p.y<-.07 and ax<.04: return Vector((s*(.25+ax*22),-.25,-.75)).normalized()
    return Vector((-s*.10,-.35 if p.y<-.05 else -.12,-1)).normalized()

for layer,(num,mind) in enumerate(((230,.0045),(260,.0036))):
    for p,n in sample(bp,ba,num,mind):
        ax=abs(p.x); mous=p.z>1.604 and p.y<-.07 and ax<.04; chin=math.exp(-(ax/.035)**2)*(p.y<-.04)
        L=(.030+.036*chin*(p.z<1.60))*R.uniform(.75,1.25) if not mous else R.uniform(.018,.028)
        if p.z>1.62: L*=.7
        c=bcomb(p); s=strand(p,n,L,4,R.uniform(.001,.004)+.004*layer*(not mous)+.0015*mous,R.uniform(.0008,.0022),R.uniform(.03,.05),R.uniform(0,6.28),.33,c,(TB,)); tw=R.normal(0,.4)
        card(s,(R.uniform(.011,.016) if not mous else R.uniform(.007,.010)),'beard',R.integers(0,6),'beard',lambda i,s=s,n=n,tw=tw:(n*.6+headn(s[i])*.6+tw*i/4*n.cross(Vector((0,0,1)))).normalized(),cols=2,arc=.0,rootw=1,flip=R.random()<.5)
nb=len(F)
# ---- brows
for s in (1,-1):
    for k in range(260):
        f=R.random()**.9; ax=.010+.041*f; z=1.6945+.0050*math.sin(min(f/.62,1)*math.pi/2)-.0085*max(0,f-.62)/.38+R.normal(0,.0021)*(1.15-.7*f)+(0.0018 if s<0 else 0); c,n,i,d=TB.ray_cast(Vector((s*ax,-.3,z)),Vector((0,1,0)))
        if c is None: continue
        L=R.uniform(.006,.011)*(1-.3*f); dr=Vector((s*(.35+.75*f),-.18,.95-1.25*f+R.normal(0,.22))).normalized(); q=[c+n*.0002]
        for j in range(2): dr=(dr-n*dr.dot(n)*.75+n*.12).normalized(); q.append(push(q[-1]+dr*L/2,.0008,(TB,)))
        ribbon(q,R.uniform(.00045,.0008),0,'brow',lambda i,n=n:n,tipw=.08,rootw=.5)
# ---- lashes
for s in 'lr':
    ec=np.array(LM['eye_'+s][:3])
    for up,key in ((1,'lashu_'),):
        q=np.array(LM[key+s]); xs=np.sort(q[:,0]); a,b=xs[2],xs[-3]; root=[];tip=[]
        for x0 in np.linspace(a,b,9):
            m=q[abs(q[:,0]-x0)<(b-a)/8]; i=m[:,1].argsort(); tip.append(m[i[:2]].mean(0)); root.append(m[i[-2:]].mean(0))
        root,tip=np.array(root),np.array(tip); pr=[np.polyfit(root[:,0],root[:,k],4) for k in (1,2)]; pt=[np.polyfit(tip[:,0]-ec[0],tip[:,k],3) for k in (1,2)]
        for x0 in np.linspace(a,b,46 if up>0 else 26)+R.normal(0,.0003,46 if up>0 else 26):
            r=Vector((x0,np.polyval(pr[0],x0),np.polyval(pr[1],x0))); r=Vector(r); fan=(x0-ec[0])/.015; L=(.0075 if up>0 else .0042)*R.uniform(.7,1.1); 
            d=Vector((fan*.45+R.normal(0,.1),-1,.12 if up>0 else -.45)).normalized(); q_=[r,r+d*L*.5,r+d*L*.9+Vector((0,0,up*L*.32))]
            ribbon(q_,.00042,2,'lash',lambda i,up=up:Vector((0,-.35,up)).normalized(),tipw=.15,rootw=1,u0=.3,u1=.6,back=True)
nl=len(F)
# ---- eyes
for s in 'lr':
    c=np.array(LM['eye_'+s][:3]); r=.01465; a=len(V); rows=[0,.16,.30,.40,.47,.56,.75,1.0,1.3,1.6]; nn=24; sg=1 if s=='l' else -1; yaw=(.035*sg if s=='l' else .02*sg); pitch=-.02
    Rm=Matrix.Rotation(yaw,3,'Z')@Matrix.Rotation(pitch,3,'X'); cu,cv,cr=.935,.945,.047
    for k,th in enumerate(rows):
        for j in range(nn if k else 1):
            ph=2*math.pi*j/nn; d=Vector((math.sin(th)*math.cos(ph),-math.cos(th),math.sin(th)*math.sin(ph))); bul=1+.045*max(0,1-(th/.47)**2); V.append(Vector(c)+Vector((0,.0004,0))+Rm@(d*r*bul)); N.append(Rm@d); e=th/1.6; UV.append((cu+cr*e*math.cos(ph)*(1 if 1 else 0),cv+cr*e*math.sin(ph))); PART.append('eye')
    idx=lambda k,j:a if k==0 else a+1+(k-1)*nn+j%nn
    for k in range(len(rows)-1):
        for j in range(nn):
            q=[idx(k,j),idx(k,j+1),idx(k+1,j+1),idx(k+1,j)]; q=[q[0],q[2],q[3]] if k==0 else q; fn=(V[q[1]]-V[q[0]]).cross(V[q[2]]-V[q[0]]); F.append(tuple(q) if fn.dot(N[q[-1]])>0 else tuple(q[::-1]))
o=obj('head_extras',[v[:] for v in V],F); u=o.data.uv_layers.new(name='uv'); li=np.empty(len(o.data.loops),int); o.data.loops.foreach_get('vertex_index',li); u.data.foreach_set('uv',np.array(UV)[li].ravel().astype(np.float32))
o.data.normals_split_custom_set_from_vertices([tuple(n) for n in N]); 
W=np.zeros((len(V),1)); W[:]=1; weights(o,['Head'],W); o['part']='extras'; o['hi']=0
tc=lambda a,b:sum(len(f)-2 for f in F[a:b]); print('tris hair',tc(0,nh),'beard',tc(nh,nb),'brow+lash',tc(nb,nl),'eyes',tc(nl,None))
bpy.ops.wm.save_as_mainfile(filepath='/tmp/film/all.blend')
