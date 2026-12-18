"""Grade of every road in content_src/world/roads.json on the built height.r32 (max over 1 m and 6 m windows).
Run: python tools/world/road_grades.py"""
import sys
from pathlib import Path
WORLD = Path(__file__).resolve().parents[2] / "content_src" / "world"
sys.path.insert(0, str(WORLD))
import os
os.chdir(WORLD)
import numpy as np, json, sys
import height_base as hb
h=np.fromfile('out/height.r32','<f4').reshape(1025,1025).astype(float)
roads=json.load(open('roads.json'))['roads']
for r in roads:
    pts=hb.catmull(r['points'],1.0)
    hs=hb.sample_bilinear(h,pts[:,0],pts[:,1])
    d=np.hypot(np.diff(pts[:,0]),np.diff(pts[:,1]))
    g=np.abs(np.diff(hs))/d
    # grade over 6 m windows
    k=6; gw=np.abs(hs[k:]-hs[:-k])/ (np.cumsum(d)[k-1:]-np.concatenate([[0],np.cumsum(d)])[:len(hs)-k])
    print('%-16s len %5.0f max1m %.2f max6m %.2f  z-range h %.1f..%.1f'%(r['id'],d.sum(),g.max(),gw.max(),hs.min(),hs.max()))
