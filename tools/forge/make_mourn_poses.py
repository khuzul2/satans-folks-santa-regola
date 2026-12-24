"""Writes the mourners' pose files (LOOK-5) Mourn, Mourn_B and Mourn_C for pose_clips.py: the wrists are given as points before
the chest and the arm turns are solved on a forged villager. Mourn and Mourn_B are solved on a woman's body and fit all five
villagers; Mourn_C (hands joined before the chin) is solved on a man's and is for men only: on women the hands miss each other.

Run with Blender's Python: make_mourn_poses.py ROOT content_src/characters/poses en_villager_f Mourn,Mourn_B
                           make_mourn_poses.py ROOT content_src/characters/poses en_villager Mourn_C
"""
import bpy,sys,json,math
from mathutils import Matrix,Vector,Quaternion
ROOT=sys.argv[1]; OUT=sys.argv[2]; SRC=sys.argv[3]; WANT=sys.argv[4].split(',')
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=f'{ROOT}/assets/forged/characters/{SRC}/{SRC}.glb')
arm=[o for o in bpy.data.objects if o.type=='ARMATURE'][0]; B=arm.data.bones
R=lambda ax,d: Matrix.Rotation(math.radians(d),3,ax)
CH=['pelvis','spine_01','spine_02','spine_03','neck_01','Head']
def par(n):
    p=B[n].parent; return p.name if p else None
def build(spec):
    """spec: body {bone:(rx,ry,rz)}, arms {side:(shoulder->elbow offset target wrist pos in chest space, elbow hint, hand dir, palm normal)}"""
    d={}; tot={}
    def total(n):
        if n is None: return Matrix.Identity(3)
        if n in tot: return tot[n]
        m=Matrix.Identity(3)
        if n in spec['body']:
            x,y,z=spec['body'][n]; m=R('Z',z)@R('Y',y)@R('X',x); d[n]=m
        tot[n]=m@total(par(n)); return tot[n]
    off=Vector(spec.get('off',(0,0,0)))
    def pos(n):   # posed joint position
        p=B[n].parent
        if p is None: return B[n].head_local.copy()
        return pos(p.name)+total(p.name)@(B[n].head_local-B[p.name].head_local)+(off if n=='pelvis' else Vector())
    for s,(wrist,pole,hdir,hnorm) in spec['arms'].items():
        sg=1 if s=='l' else -1
        u,f,h='upperarm_'+s,'lowerarm_'+s,'hand_'+s
        S=pos(u); T3=total('spine_03'); base=pos('spine_03')
        W=base+Vector(wrist)      # wrist relative to chest joint, character axes
        a=(B[f].head_local-B[u].head_local).length; b=(B[h].head_local-B[f].head_local).length
        v=W-S; L=min(v.length,(a+b)*.995); v.normalize()
        ca=(a*a+L*L-b*b)/(2*a*L); P=Vector(pole); P=(P-v*P.dot(v)).normalized()
        E=S+v*(a*ca)+P*(a*math.sqrt(max(0,1-ca*ca))); W=S+v*L
        for n,tgt,rest in((u,E-S,B[f].head_local-B[u].head_local),(f,W-E,B[h].head_local-B[f].head_local)):
            # carry the parent's turn on, then the shortest turn to the target
            pt=total(par(n)); cur=pt@rest; q=cur.rotation_difference(tgt).to_matrix(); d[n]=q; tot[n]=q@pt
        pt=total(f); mid='middle_01_'+s; rest=(B[mid].head_local-B[h].head_local).normalized()
        idx=(B['index_01_'+s].head_local-B['pinky_01_'+s].head_local); rn=rest.cross(idx).normalized()*sg
        def frame(x,n): x=x.normalized(); n=(n-x*n.dot(x)).normalized(); return Matrix((x,n,x.cross(n))).transposed()
        t=frame(Vector(hdir),Vector(hnorm))@frame(rest,rn).transposed(); d[h]=t@pt.transposed(); tot[h]=t
        # split the twist: half of the hand's roll goes to the forearm is left out; the sleeve hides it
        for fn,c in spec.get('curl',{}).items():
            for k in('01','02','03'):
                n=f'{fn}_{k}_{s}'
                if n in B:
                    ax=(rest.cross(rn)).normalized(); d[n]=(tot[h]@Matrix.Rotation(math.radians(c),3,ax)@tot[h].transposed()); 
    return {n:[round(math.degrees(a),2) for a in m.to_euler('XYZ')] for n,m in d.items()}
def clip(name,L,keys):
    if name not in WANT: return
    json.dump({"clip":name,"length":L,"loop":True,"sym":False,"keys":[{"t":t,"pelvis_offset":list(k.get('off',(0,0,0))),"bones":build(k)} for t,k in keys]},open(f'{OUT}/{name}.json','w'),indent=1)
CURL={f:22 for f in('index','middle','ring','pinky')}
def A(b,sway): # hands folded low before the belly, the head deep
    return dict(body={'pelvis':(0,0,sway),'spine_01':(4+b,0,0),'spine_02':(6,0,0),'spine_03':(8+b,0,-sway),'neck_01':(24,0,0),'Head':(27+b,0,sway)},curl=CURL,
      arms={'l':((.03,-.215,-.31),(1,.5,-.2),(-.8,-.25,-.55),(0,1,-.3)),'r':((-.03,-.25,-.30),(-1,.5,-.2),(.8,-.2,-.55),(0,1,-.3))})
def Bp(b,sway): # one hand on the breast, the other holds its wrist's sleeve low; the head turned aside
    return dict(body={'spine_01':(3+b,sway,0),'spine_02':(5,0,0),'spine_03':(7+b,0,0),'neck_01':(20,0,8),'Head':(24+b,-7,10)},curl=CURL,
      arms={'l':((.05,-.17,-.28),(1,.5,-.3),(-.95,-.2,-.2),(0,1,0)),'r':((-.03,-.185,-.06),(-1,.1,-.7),(.93,.08,.3),(0,1,.1))})
def C(b,sway): # hands before the mouth, as in prayer
    return dict(body={'spine_01':(6+b,0,sway),'spine_02':(8,0,0),'spine_03':(8+b,0,0),'neck_01':(24,0,0),'Head':(28+b,0,0)},curl={k:8 for k in CURL},
      arms={'l':((.022,-.215,-.05),(1,.2,-1),(-.04,-.18,.97),(-1,0,0)),'r':((-.022,-.215,-.05),(-1,.2,-1),(.04,-.18,.97),(1,0,0))})
clip('Mourn',6.0,[(0,A(0,0)),(1.5,A(1.2,1)),(3,A(0,0)),(4.5,A(1.2,-1)),(6,A(0,0))])
clip('Mourn_B',7.0,[(0,Bp(0,0)),(1.75,Bp(1.2,.8)),(3.5,Bp(0,0)),(5.25,Bp(1.2,-.8)),(7,Bp(0,0))])
clip('Mourn_C',5.0,[(0,C(0,0)),(1.25,C(1.2,.6)),(2.5,C(0,0)),(3.75,C(1.2,-.6)),(5,C(0,0))])
