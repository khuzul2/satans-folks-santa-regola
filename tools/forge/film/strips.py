import numpy as np,sys; from nz import *
S=4096; d=np.load('tex.npz'); A,N,Rr,M,O=[d[k].copy() for k in 'ANRMO']

AL=np.full((S,S),255,np.uint8); rng=np.random.default_rng(5); S0=.895; ROW=.0244
def paintcard(u0,u1,v0,v1,ns,clumps,waves,amp,dens,tip,greyp,thick):
    X0,X1,Y0,Y1=[int(round(q*S)) for q in (u0,u1,v0,v1)]; W=X1-X0; H=Y1-Y0; x=np.arange(W)/(W-1); D=np.full((H,W),-1,np.float32); T=np.zeros((H,W,3),np.float32); Ht=np.zeros((H,W),np.float32); a=np.zeros((H,W),np.float32); yy=np.arange(H)[:,None]
    cc=(np.arange(clumps)+.5)/clumps+rng.normal(0,.05,clumps); cp=rng.uniform(0,6.28,(clumps,3)); cw=rng.uniform(*waves,clumps)
    for k in range(ns):
        c=rng.integers(clumps); r0=rng.uniform(.03,.97); o=rng.normal(0,.055); conv=.35+.65*np.clip(x*1.5,0,1)
        path=r0*(1-conv)+(cc[c]+o*(1+.9*x**2))*conv+amp*np.clip(x*2.2,0,1)*(np.sin(6.283*cw[c]*x+cp[c,0])*.8+.35*np.sin(6.283*cw[c]*2.1*x+cp[c,1]))+rng.normal(0,.012)*np.sin(6.283*rng.uniform(2,6)*x+rng.uniform(0,6.28)); L=rng.beta(5,1.6)*(1-tip)+tip; r1=rng.beta(1.2,4)*.16; path=.04+.92*np.clip(path,0,1)
        w=thick*rng.uniform(.6,1.25)*np.clip((L-x)/.18,0,1)**.6; d=abs(yy-path*H); w=w*np.clip((x-r1)/.05,0,1); cov=np.clip(w+.5-d,0,1)*(x<L)*(x>r1); z=rng.random(); m=(cov>.25)&(z>D); ton=rng.uniform(.78,1.2); g=rng.random()<greyp; base=np.array([.30,.275,.245]) if g else np.array([.205,.165,.132]); sh=(.55+.55*np.clip(1-d/(w+.6),0,1))*ton
        D[m]=z; T[m]=(base[None,None]*sh[...,None])[m]; Ht[m]=(z*.6+np.clip(1-d/(w+.6),0,1)*.5)[m]; a=np.maximum(a,cov)
    for _ in range(6):           # colour under the clear parts
        e=D<0; 
        if not e.any(): break
        for q in (1,-1): sh_=np.roll(T,q,0); dq=np.roll(D,q,0); m=(D<0)&(dq>=0); T[m]=sh_[m]; D[m]=0
    T[D<0]=[.10,.08,.066]; root=.38+.62*ss(0,.22,x); T*=root[None,:,None]
    gy=np.gradient(Ht,axis=0)*.45; n=np.stack([0*gy,-gy.clip(-1,1),np.ones_like(gy)],-1); n/=np.linalg.norm(n,axis=-1)[...,None]; s=np.s_[Y0:Y1,X0:X1]
    AL[s]=(a.clip(0,1)*255); A[s]=(T*255).clip(0,255); N[s]=(n*.5+.5)*255; Rr[s]=.70*255; O[s]=((.4+.6*ss(0,.25,x))[None,:]*(.6+.4*np.clip(D,0,1))*255); M[s]=[int(255*2.1/6),0,0,128]
y0_=int(.885*S); A[y0_:]=[28,23,19]; M[y0_:]=[51,0,0,128]; N[y0_:]=[128,128,255]; Rr[y0_:]=180; O[y0_:]=255
for k in range(6):
    r,c=k%3,k//3; paintcard(.002+c*.427,.002+c*.427+.423,S0+ROW*(r+1)+.0006,S0+ROW*(r+2)-.0006,[170,145,125,105,85,60][k],[5,4,5,3,4,3][k],(1.6,3.2),.085,1,[.45,.4,.35,.3,.25,.2][k],.13,.62)
    paintcard(.002+k*.1425,.002+k*.1425+.139,S0+.0006,S0+ROW-.0006,[105,92,82,72,58,44][k],[5,4,4,3,3,3][k],(1.0,2.6),.09,1,.25,.24,.68)
cu,cv,cr=.935,.945,.047; yy,xx=np.mgrid[int((cv-.05)*S):int((cv+.05)*S),int((cu-.06)*S):int((cu+.06)*S)]; dx=(xx/S-cu)/cr*1.6; dy=(yy/S-cv)/cr*1.6; r=np.hypot(dx,dy).astype(np.float32); an=np.arctan2(dy,dx); ri=.40; n0=r.size
P=np.stack([np.cos(an).ravel(),np.sin(an).ravel(),r.ravel()],1).astype(np.float32); fib=value(P,[14,14,2.2],1)*.6+value(P,[30,30,4],2)*.4; fib=fib.reshape(r.shape); P2=np.stack([dx.ravel(),dy.ravel(),0*dx.ravel()],1).astype(np.float32)
sc=np.array([.50,.45,.385])*(1-.28*ss(.45,1.1,r))[...,None]; ve=ss(.035,.0,abs(value(P2,[5,5,1],5)-.5)).reshape(r.shape)*ss(.5,.95,r); ve2=ss(.05,.0,abs(value(P2,[11,11,1],6)-.5)).reshape(r.shape)*ss(.45,.8,r); sc=sc*(1-(.55*ve+.3*ve2)[...,None]*np.array([.15,.75,.8])); pin=ss(.6,1.2,abs(dx)); sc=sc*(1-pin[...,None]*np.array([.05,.35,.4]))
ir=np.array([.285,.28,.265])*(.45+1.05*fib)[...,None]; ir=ir*(1-.0*r[...,None]); inner=np.exp(-((r-.17)/.05)**2); ir=ir*(1-inner[...,None]*.35)+np.array([.30,.21,.12])*(inner*.35*fib)[...,None]; limb=ss(.30,.40,r); ir=ir*(1-.75*limb)[...,None]
t=ss(ri+.02,ri-.015,r)[...,None]; ey=sc*(1-t)+ir*t; pu=ss(.135,.12,r+.008*(fib-.5))[...,None]; ey=ey*(1-pu)+.012*pu
s=np.s_[yy.min():yy.max()+1,xx.min():xx.max()+1]; A[s]=(ey*255).clip(0,255); N[s]=[128,128,255]; Rr[s]=38; M[s]=[0,0,0,128]; lid=(1-.75*ss(.05,.75,dy+0*dy)*ss(-.1,.5,dy)); O[s]=255*np.clip(1-.65*ss(.25,.85,dy),0,1)*np.clip(1-.35*ss(.6,1.2,abs(dx)),0,1)
np.savez('tex2.npz',AL=AL,A=A,N=N,R=Rr,M=M,O=O)
from PIL import Image
Image.fromarray(np.dstack([A,AL])[::-1]).save('tex_albedo.png',compress_level=1); Image.fromarray(N[::-1]).save('tex_normal.png',compress_level=1); Image.fromarray(Rr[::-1]).save('tex_rough.png',compress_level=1); Image.fromarray(O[::-1]).save('tex_ao.png',compress_level=1)
