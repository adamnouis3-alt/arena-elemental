"""Small crest relief across the two native TRELLIS ram horns; never fills curl."""
import math
from pathlib import Path
import sys
import bpy
p,q=map(Path,sys.argv[-2:])
if q.exists(): raise ValueError("New artist copy only")
bpy.ops.wm.open_mainfile(filepath=str(p))
if not bpy.context.scene.get("review_only"): raise ValueError("Staged copy only")
m=bpy.data.objects["geometry_0"].data
def smooth(v):
    x=min(1.,max(0.,v)); return x*x*(3.-2.*x)
writes=[]
for v in m.vertices:
    x,y,z=v.co
    if abs(x)<.126 or y>-.228 or y<-.593 or z<.64 or z>1.01:
        continue
    a=(y+.411)/.104; b=(z-.833)/.112
    angle=math.atan2(b,a)
    rad=math.hypot(a,b)
    w=smooth((abs(x)-.126)/.064)*smooth((rad-.50)/.25)*(1.-smooth((rad-1.6)/.28))
    w*=smooth((-.233-y)/.066)*smooth((z-.64)/.062)
    ridge=(.5+.5*math.cos(angle*20.+.36*math.sin(angle*6.)))**3
    displacement=w*.0018*(ridge-.39)
    if abs(displacement)<.00003: continue
    writes.append((v.index,v.co+v.normal*displacement,abs(displacement)))
if len(writes)<420: raise ValueError("Horn calibration failed")
for i,v,_ in writes: m.vertices[i].co=v
m.update()
print("RAM_HORN_RIDGES real vertices",len(writes),"max_m",max(w[2] for w in writes),flush=True)
bpy.ops.wm.save_as_mainfile(filepath=str(q),compress=True)
