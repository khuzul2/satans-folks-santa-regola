import numpy as np,glob
from PIL import Image
S=4096; A=np.zeros((S,S,3),np.uint8); A[:]=(40,34,28); N=np.zeros((S,S,3),np.uint8); N[:]=(128,128,255); R=np.full((S,S),230,np.uint8); M=np.zeros((S,S,4),np.uint8); M[...,3]=128; O=np.full((S,S),255,np.uint8)
for f in sorted(glob.glob('/tmp/film/p_*.npz')):
    d=np.load(f); y,x=d['yy'],d['xx']; A[y,x]=d['col']*255+.5; N[y,x]=d['nor']*255+.5; R[y,x]=d['rough']*255; M[y,x]=np.clip(d['mask'],0,1)*255; O[y,x]=d['ao'].clip(0,1)*255
np.savez('/tmp/film/tex.npz',A=A,N=N,R=R,M=M,O=O)
Image.fromarray(A[::-1]).save('/tmp/film/tex_albedo.png'); Image.fromarray(N[::-1]).save('/tmp/film/tex_normal.png'); Image.fromarray(R[::-1]).save('/tmp/film/tex_rough.png'); Image.fromarray(O[::-1]).save('/tmp/film/tex_ao.png')
