import numpy as np,sys,json; from nz import *
part=sys.argv[1]; KEY={'belt':1,'body':2,'gugel':3,'shoe_l':4,'shoe_r':5,'tail':6,'tunic':7,'wrap_l':8,'wrap_r':9}
want=[KEY[p] for p in part.split(',')]; S=4096
I=np.load('b_id.npy',mmap_mode='r'); idm=np.rint(np.asarray(I[...,0],np.float32)*16).astype(np.int8); sel=np.isin(idm,want)&(I[...,1]>.5)
ys,xs=np.nonzero(sel); y0,y1,x0,x1=ys.min(),ys.max()+1,xs.min(),xs.max()+1
POS=np.load('b_pos.npy',mmap_mode='r')[y0:y1,x0:x1].astype(np.float32); s=sel[y0:y1,x0:x1]; P=POS[s]; N=np.load('b_nrm.npy',mmap_mode='r')[y0:y1,x0:x1].astype(np.float32)[s]
ao=np.load('b_ao.npy').astype(np.float32)[...,0]; ao=np.repeat(np.repeat(ao,2,0),2,1)[y0:y1,x0:x1][s]; n=len(P); LM=json.load(open('lm.json'))
ID=idm[y0:y1,x0:x1][s]; yy,xx=np.nonzero(s); yy=(yy+y0).astype(np.float32); xx=(xx+x0).astype(np.float32)
x,y,z=P.T; col=np.zeros((n,3),np.float32); h=np.zeros(n,np.float32); rough=np.full(n,.9,np.float32); mask=np.zeros((n,4),np.float32); mask[:,3]=.5
rgb=lambda c:np.array([int(c[i:i+2],16) for i in (1,3,5)],np.float32)/255
def mixc(c,m): 
    global col; col=col+(rgb(c) if isinstance(c,str) else c-0)*m[:,None]-col*m[:,None]
def mul(m): 
    global col; col=col*(m[:,None] if m.ndim==1 else m)
big=fbm(P,9,3,5); mid=fbm(P,42,3,9); fine=fbm(P,300,2,11)
if part=='body':
    head=(z>1.45)&(abs(x)<.2); hand=abs(x)>.6; 
    base=lerp(rgb('#6d5344'),rgb('#7d6250'),big[:,None]); col=base*(.86+.28*mid)[:,None]
    ex,ey,ez=LM['eye_l'][:3]; nx,ny,nzz=LM['nose']; ax=abs(x); zm=1.5985
    g=lambda cx,cy,cz,r:np.exp(-(((ax-cx)**2+(y-cy)**2+(z-cz)**2)/r**2))
    front=ss(.02,-.05,y)
    red=np.clip(1.0*g(0,ny,nzz,.018)+.7*g(.042,-.075,1.632,.024)+.6*g(.085,.01,1.65,.03)+.35*g(0,-.1,1.565,.02),0,1)*(.55+.9*mid)
    mul(1+red[:,None]*np.array([.09,-.07,-.09],np.float32))
    sock=np.clip(.95*g(.026,-.10,1.660,.015)+.7*g(.016,-.10,1.678,.011),0,1); mul(1-sock[:,None]*np.array([.33,.42,.36],np.float32))
    cav=g(.05,-.07,1.60,.022); mul(1-.22*cav)
    spots=ss(.66,.86,value(P,330,3))*ss(.45,.7,big)*(head|hand); mul(1-.20*spots[:,None]*np.array([.6,1,1.1],np.float32))
    # pores and creases
    F1,F2=cells(P,np.array([760.,760.,760.]),2); pore=ss(.42,.05,F1); por=pore*(head)*(.45+.9*g(0,ny,nzz,.035)+.5*g(.04,-.08,1.63,.025))
    F1b,F2b=cells(P,np.array([420.,420.,420.]),6); net=ss(.12,.0,F2b-F1b)     # fine net of lines
    h-=.00009*por; h-=.00005*net*(head*.7+hand*1.6); h+=.00012*(fine-.5)*(head|hand)
    wr=np.zeros(n,np.float32)
    fz=np.clip(ss(1.695,1.71,z)*ss(1.765,1.735,z)*front*ss(.062,.045,ax),0,1); q=(z+.0045*np.cos(x*42)+.004*(value(P,45,31)-.5))/.0105; wr+=fz*np.clip(1-abs(q-np.floor(q)-.5)*2/.26,0,1)*(.5+.9*value(P,[60,60,10],8))
    an=np.arctan2(z-1.672,ax-.047); rr=np.hypot(z-1.672,ax-.047); cf=ss(.002,.008,rr)*ss(.034,.014,rr)*ss(.040,.05,ax)*ss(.05,-.02,y); q=an*3.3+.5*value(P,70,3); wr+=cf*np.clip(1-abs(q-np.floor(q)-.5)*2/.25,0,1)*.38
    ub=ss(1.640,1.648,z)*ss(1.662,1.655,z)*ss(.009,.016,ax)*ss(.046,.038,ax)*front; q=(z-.35*(ax-.026)**2*30)/.0046+.4*value(P,60,14); wr+=ub*np.clip(1-abs(q-np.floor(q)-.5)*2/.3,0,1)*.6
    gl=np.exp(-((ax-.007-.0015*np.sin(z*300))/.0011)**2)*ss(1.682,1.688,z)*ss(1.712,1.70,z)*front; wr+=.45*gl
    nk=ss(1.56,1.545,z)*head*ss(.03,-.03,y); q=(z+.006*np.sin(x*30)+.004*value(P,40,2))/.013; wr+=nk*np.clip(1-abs(q-np.floor(q)-.5)*2/.16,0,1)*.7
    kn=np.zeros(n,np.float32)
    if hand.any():
        q=(ax+.002*value(P,120,2))/.0032; kn=hand*ss(.80,.83,ax)*ss(.4,.7,N[:,2])*np.clip(1-abs(q-np.floor(q)-.5)*2/.35,0,1); L=json.load(open('lib.json')); near=np.zeros(n,np.float32); nail=near.copy()
        for f in ('index','middle','ring','pinky'):
            for k in (1,2,3): p=np.array(L[f'{f}_0{k}_l'][0]); near+=np.exp(-(((ax-p[0])/.007)**2+((y-p[1])/.012)**2))
            p=np.array(L[f'{f}_04_leaf_l'][0]); 
        wr+=kn*np.clip(near,0,1)*1.2; mul(1+np.clip(near,0,1)[:,None]*hand[:,None]*np.array([.03,-.08,-.08],np.float32))
        vein=ss(.05,.0,abs(value(P,[22,55,30],41)-.5))*hand*ss(.83,.79,ax)*ss(.72,.76,ax)*ss(.3,.7,N[:,2]); h+=.0005*vein; mul(1-vein[:,None]*np.array([.12,.04,.0],np.float32))
        tip=ax>.90
    wr=wr*(.25+1.1*ss(.3,.7,value(P,[95,95,95],61))); h-=.00050*np.clip(wr,0,1.3); mul(1-.17*np.clip(wr,0,1))
    # lips
    lip=np.exp(-((z-zm)/.0065)**2)*ss(.027,.018,ax)*ss(-.085,-.098,y); LIP=lip
    mixc('#6a4338',lip*.75); q=x*520+2*value(P,90,3); h-=.00018*lip*np.clip(1-abs(q-np.floor(q)-.5)*2/.4,0,1)
    seam=np.exp(-((z-zm-.0012*np.cos(x*90))/.0011)**2)*ss(.029,.024,ax)*ss(-.085,-.098,y); mul(1-.7*seam)
    # beard shadow and scalp under the hair
    jaw=ss(1.612,1.598,z)*ss(1.535,1.55,z)*ss(.055,.02,y); mo=ss(1.619,1.612,z)*ss(1.600,1.604,z)*ss(.034,.026,ax)*front; ck=ss(.052,.062,ax)*ss(1.66,1.62,z)*ss(1.535,1.55,z)*ss(.03,.01,y)
    bd=np.clip(jaw+mo+ck,0,1)*(1-lip); bd=bd*(.75+.4*mid); st=ss(.55,.75,value(P,900,21)); mixc('#2b211a',np.clip(bd*(.72+.25*st),0,.93)); h+=.00016*bd*st
    hairline=ss(1.742,1.752,z+.010*(value(P,50,3)-.5)+.25*np.maximum(y+.03,0)+.10*np.maximum(ax-.035,0)); hairline=np.maximum(hairline,ss(.045,.06,y)*ss(1.58,1.6,z)*ss(.0,.02,.088-ax*0-.0)); hairline*=head; ear=g(.085,.018,1.655,.032); hairline*=1-ss(.3,.6,ear)
    mixc('#1d1612',hairline*.92)
    col[head|hand]*=.86
    # dirt: soot smears, ground into creases, sweat runs
    di=ss(.50,.74,fbm(P,24,4,77))*.5+ss(.55,.75,fbm(P,95,3,78))*.35; di=di*(.75*head+1.0*hand)+.5*ss(.75,.35,ao)*(head|hand); di=np.clip(di*1.2,0,.85)
    dc=rgb('#2a2019'); col[hand]=lerp(col[hand],col[hand].mean(1)[:,None]*np.array([1.16,.98,.86],np.float32),.6); col=lerp(col,dc[None],(di*.62)[:,None])
    if hand.any():
        L=json.load(open('lib.json'))
        for f in ('index','middle','ring','pinky'):
            a=np.array(L[f'{f}_04_leaf_l'][0]); d=np.hypot((ax-a[0]-.004)/.0085,(y-a[1])/.0055); m=ss(1.05,.85,d)*(N[:,2]>.35)*hand; rim=np.exp(-((d-1)/.12)**2)*(N[:,2]>.2)*hand
            mixc('#7a6552',m*.7); mixc('#120d0a',np.clip(rim*.8+m*ss(.35,.9,(ax-a[0]-.004)/.0085)*.8,0,.9)); h-=.0003*rim; rough=np.where(m>.5,.55,rough)
    mul(.62+.38*ss(.05,.75,ao))
    rough=np.where(head|hand,.60+.16*mid-.10*g(0,ny,nzz,.03)-.07*fz+.18*di,.9); rough=np.where(lip>.4,.52,rough)
    skin=((head|hand)&(z>1.45)|hand).astype(np.float32); mask[:,1]=skin*(1-np.clip(hairline+bd*.55,0,1)); mask[:,0]=.2*np.clip(hairline+bd*.55,0,1)
    hid=~(head|hand); col[hid]=(rgb('#2b2722')*(.8+.4*mid[hid,None])); mask[hid,0]=.45; mask[hid,3]=.4; h[hid]*=0
elif part in('tunic','gugel','wrap_l,wrap_r'):
    c0,c1,step={'tunic':('#4c4333','#5d5241',1.0),'gugel':('#312a22','#3e352b',.62)}.get(part,('#4f4636','#615744',.70))
    col=lerp(rgb(c0),rgb(c1),(.6*big+.4*mid)[:,None])
    # coarse 2/1 twill along the cloth, uneven threads, felted nap
    p=4.4 if part!='gugel' else 5.2; uu=xx+1.5*(value(P,60,1)-.5)*2; vv=yy+1.5*(value(P,60,2)-.5)*2
    tw=.5+.5*np.sin(2*np.pi*(uu+vv)/p); wf=.5+.5*np.sin(2*np.pi*vv/(p*.62)); th=value(np.stack([uu*.02,vv*.9,0*uu],1),1,5)*.5+value(np.stack([uu*.9,vv*.02,0*uu],1),1,6)*.5
    felt=ss(.35,.7,fbm(P,30,3,12)); amp=1-.65*felt
    weave=(tw*.6+wf*.4)*amp+.5*(1-amp); fib=fbm(P,[1500,1500,1500],2,31)
    h+=.00022*weave+.00020*(th-.5)+.00022*(fib-.5)+.0006*(mid-.5)
    mul((.74+.30*weave)*(.80+.40*th)*(.84+.32*fib))
    slub=ss(.80,.9,value(np.stack([uu*.03,vv*.35,0*uu],1),1,9)); mul(1+.22*slub); h+=.00025*slub
    pill=ss(.82,.92,value(P,640,44))*ss(.4,.7,big); h+=.0005*pill; mul(1+.05*pill)
    # folds hold dirt, ridges are rubbed pale
    mul(.50+.55*ss(.15,.9,ao)); ridge=ss(.88,1.0,ao)*fbm(P,60,2,3); mul(1+.22*ridge)
    st=ss(.42,.75,fbm(P,11,5,60,.62)); mul(1-.26*st)
    grease=ss(.58,.75,fbm(P,17,3,90)); mul(1-.14*grease)
    if part=='tunic':
        zz=z; mud=ss(.80,.50,zz+.22*(fbm(P,14,4,70)-.5)); spl=ss(.72,.78,value(P,75,71))*ss(1.0,.6,zz)+ss(.80,.84,value(P,160,72))*ss(1.05,.65,zz)
        mixc('#2f271d',np.clip(mud*.72,0,1)); mixc('#4a4131',np.clip(spl*.5,0,.6)); h+=.0005*mud*fbm(P,120,3,73)+.0007*np.clip(spl,0,1); 
        sw=np.exp(-(((abs(x)-.19)/.07)**2+((z-1.33)/.09)**2)); mul(1-.28*sw)
        cuf=ss(.60,.665,abs(x))*(z>1.2); mul(1-.40*cuf*(.6+.6*mid))
        # patches, sewn on by hand
        for (cx,cz,sy,w,hh,a,tone) in ((.085,.70,-1,.040,.050,.15,'#6a5d47'),(-.07,1.16,-1,.030,.034,-.2,'#3a3328'),(-.52,None,0,.034,.030,.1,'#6a5d47'),(-.06,.84,1,.05,.04,.1,'#39322a')):
            if cz is None: a_,b_=x-cx,y-.02; ok=(N[:,2]>0)
            else: a_,b_=x-cx,z-cz; ok=(y*sy>0)&(abs(x)<.35)
            ca,sa=np.cos(a),np.sin(a); u=a_*ca+b_*sa; v=-a_*sa+b_*ca; wob=.004*(value(P,45,7)-.5); d=np.maximum(abs(u)-w,abs(v)-hh)+wob; m=ss(.0008,-.0008,d)*ok
            l0=weave*.3+.8; mixc(rgb(tone)*(.75+.5*mid[:,None])*l0[:,None],m*.85); h+=.0010*m; e=np.exp(-((d)/.0011)**2)*ok; mul(1-.55*e)
            t=np.where(abs(u)/w>abs(v)/hh,v,u); q=t/.0075; stit=np.exp(-((d+.0028)/.0024)**2)*ok*(abs(q-np.floor(q)-.5)<.13); mixc('#8a7c62',stit*.8); h+=.0005*stit
        hz=ss(.535,.505,z)
    elif part=='gugel':
        rain=ss(.45,.7,fbm(P,[20,20,6],3,20)); mul(1-.12*rain); lint=ss(.86,.93,value(P,620,55)); mixc('#5a5144',lint*.22)
    else:
        mixc('#2f271d',np.clip(ss(.30,.09,z+.12*(fbm(P,20,3,70)-.5))*.8,0,1)); spl=ss(.72,.78,value(P,75,71)); mixc('#463c2d',spl*.4); h+=.0006*spl
    rough=.93+.06*(fib-.5)-.10*grease
    lum=(col**2.2*[.04,.56,.40]).sum(1).mean(); gain=.135*step/lum; mask[:,0]=np.clip(gain/6,0,1); mask[:,3]=np.clip(.5*(.55+.5*ss(.1,.9,ao))*(.86+.28*weave),0,1); print(part,'gain',round(float(gain),2))
else:
    leather=~np.isin(ID,[0]); col=lerp(rgb('#1f1712'),rgb('#32261c'),(.5*big+.5*mid)[:,None]); F1,F2=cells(P,np.array([260.,260.,260.]),3); crack=ss(.10,.0,F2-F1); F1b,F2b=cells(P,np.array([900.,900.,900.]),4)
    h-=.00030*crack*ss(.4,.7,mid); h+=.00008*F1b; mul(1-.45*crack*ss(.4,.7,mid)); mul(.85+.3*fine)
    scuff=ss(.55,.75,fbm(P,[55,90,55],4,8)); mixc('#5a4836',scuff*.42); rough=.62+.22*scuff+.1*crack; mask[:,2]=.95
    sh=np.isin(ID,[4,5]); mud=ss(.075,.02,z+.05*(fbm(P,35,4,70)-.5))*sh; mixc('#2e271e',mud*.85); h+=.0007*mud*fbm(P,140,3,73); rough=np.where(sh,rough+.2*mud,rough); mask[sh,2]=0; mask[sh,0]=.3
    seam=np.exp(-((z-.034-.004*np.sin(y*30))/.0014)**2)*sh; h-=.0008*seam; mul(1-.6*seam)
    mul(.5+.5*ss(.1,.8,ao))
# relief
H_=np.zeros(s.shape,np.float32); H_[s]=h; 
def gr(a,ax_): 
    d=np.roll(a,-1,ax_)-np.roll(a,1,ax_); ok=np.roll(s,-1,ax_)&np.roll(s,1,ax_); return np.where(ok if a.ndim==2 else ok[...,None],d,0)
Px=np.linalg.norm(gr(POS,1),axis=-1)[s]; Py=np.linalg.norm(gr(POS,0),axis=-1)[s]; sx=gr(H_,1)[s]/np.maximum(Px,2e-4); sy=gr(H_,0)[s]/np.maximum(Py,2e-4)
B=np.load('b_normal.npy',mmap_mode='r')[y0:y1,x0:x1].astype(np.float32)[s]*2-1; bad=(B[:,2]<.35); B[bad]=[0,0,1]
B[:,0]-=np.clip(sx,-1.2,1.2)*B[:,2]; B[:,1]-=np.clip(sy,-1.2,1.2)*B[:,2]; B/=np.linalg.norm(B,axis=1)[:,None]
np.savez('p_%s.npz'%part.replace(',','_'),yy=yy.astype(np.int32),xx=xx.astype(np.int32),col=col.clip(0,1),nor=(B*.5+.5).astype(np.float32),rough=rough.clip(0,1).astype(np.float32),mask=mask,ao=ao.astype(np.float32)); print(part,n,col.mean(0),abs(sx).mean())
