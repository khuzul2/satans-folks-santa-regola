"""Seeded value noise and cells on points in space (numpy only), in threads for many points."""
from concurrent.futures import ThreadPoolExecutor

import numpy as np

CHUNK = 250000


def _threads(fn):
    def run(P, *a):
        if len(P) <= CHUNK:
            return fn(P, *a)
        with ThreadPoolExecutor(4) as pool:
            out = list(pool.map(lambda k: fn(P[k:k + CHUNK], *a), range(0, len(P), CHUNK)))
        return tuple(np.concatenate(x) for x in zip(*out)) if isinstance(out[0], tuple) else np.concatenate(out)
    return run


def _h(i,j,k,s):
    n=(i*374761393+j*668265263+k*2147483647+s*974634777).astype(np.uint32); n=(n^(n>>np.uint32(13)))*np.uint32(1274126177); return ((n^(n>>np.uint32(16)))&np.uint32(0xffffff)).astype(np.float32)/16777215.
@_threads
def value(P,f,s=0):
    """value noise 0..1, P (n,3) metres, f cells per metre (scalar or 3)"""
    q=P*np.asarray(f,np.float32); i=np.floor(q); t=(q-i).astype(np.float32); i=i.astype(np.int64); t=t*t*t*(t*(t*6-15)+10); r=0
    for a in (0,1):
        for b in (0,1):
            for c in (0,1):
                w=(t[:,0] if a else 1-t[:,0])*(t[:,1] if b else 1-t[:,1])*(t[:,2] if c else 1-t[:,2]); r=r+w*_h(i[:,0]+a,i[:,1]+b,i[:,2]+c,s)
    return r
def fbm(P,f,o=3,s=0,g=.5):
    r=0;a=1;t=0
    for k in range(o): r=r+a*value(P,np.asarray(f)*2.03**k,s+k*17); t+=a; a*=g
    return r/t
@_threads
def cells(P,f,s=0):
    """distance to the nearest of jittered points: F1, F2 in cell units"""
    q=P*np.asarray(f,np.float32); i=np.floor(q).astype(np.int64); F1=np.full(len(P),9.,np.float32); F2=F1.copy()
    for a in (-1,0,1):
        for b in (-1,0,1):
            for c in (-1,0,1):
                j=i+[a,b,c]; d=0
                for k in range(3): d=d+((j[:,k]+_h(j[:,0],j[:,1],j[:,2],s+k)-q[:,k])**2).astype(np.float32)
                n=d<F1; F2=np.where(n,F1,np.minimum(F2,d)); F1=np.where(n,d,F1)
    return np.sqrt(F1),np.sqrt(F2)
def ss(a,b,x): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
def lerp(a,b,t): return a+(b-a)*t
