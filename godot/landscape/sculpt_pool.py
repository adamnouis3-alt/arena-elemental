"""One local, reproducible carve; neither the northern base nor the river is overwritten."""
from pathlib import Path
import json
import numpy as np
P=Path(__file__).resolve().parent/'data'
layout=json.loads((P/'layout.json').read_text())
x,z=map(np.asarray,(layout['x'],layout['z']))
X,Z=np.meshgrid(x,z)
base=np.fromfile(P/'terrain-norte.bin','<f4').reshape(z.size,x.size,4)
out=base.copy()
H=base[:,:,0].astype(np.float64)

def sm(a,b,f):
    f=np.clip((f-a)/(b-a),0,1)
    return f*f*(3-2*f)

cx,cz=-34.0,-324.0
level=98.45
px,pz=(X-cx)/10.25,(Z-cz)/10.5
theta=np.arctan2(pz,px)
r=np.hypot(px,pz)/(1.+.105*np.cos(theta*3+.4)+.065*np.sin(theta*5-.7))
# Concave bed under the impact and shallower gravel at the outlet.
inner=level-2.6+3.06*np.minimum(r,1.3)**1.72
rim=1.18*np.exp(-((r-1.10)/.32)**2)
wobble=.16*np.sin(X*.51+Z*.31)+.17*np.sin(Z*.43-X*.27)
profile=inner+rim+wobble
# Overflow notch at the downhill corner, following the original ravine.
notch=np.exp(-((X-(-31.0+.29*(Z+314)))/2.75)**2)*sm(-320,-313,Z)
profile-=notch*2.15*np.exp(-((r-1.02)/.32)**2)
blend=1-sm(1.11,2.1,r)
H=H*(1.-blend)+profile*blend
out[:,:,0]=H
# Mark the new wet pocket in the shared shoreline channel: forest scattering
# skips it, and the same mask puts shingle under the shallow water.
wet_mask=(1.-sm(.88,1.26,r))*sm(level+1.23,level+.12,H)
out[:,:,2]=np.maximum(base[:,:,2],wet_mask)
assert np.all(out[:,:,2][(H<level)&(r<1.10)]>.12)
modified=out[:,:,0]!=base[:,:,0]
assert 27 < np.count_nonzero(modified) < 280
assert not np.any(modified & (base[:,:,1]>.005)), 'trail must not change'
assert not np.any(modified & (Z>-295)), 'pool must remain local'
assert np.array_equal(out[:,:,0][Z>180],base[:,:,0][Z>180])
out.astype('<f4').tofile(P/'terrain-poza.bin')
# Clip wet triangles from the same authoritative heightfield. Extend 6 cm
# into dry triangles, hidden by terrain depth, so there is no border seam.
wet=[]
limit=level+.06
for j in range(len(z)-1):
    for i in range(len(x)-1):
        ids=[(j,i),(j,i+1),(j+1,i),(j+1,i+1)]
        if min(r[a,b] for a,b in ids)>1.16: continue
        coords=[(float(x[b]),float(z[a]),float(H[a,b])) for a,b in ids]
        for t in ((0,1,2),(1,3,2)):
            q=[]
            for n in range(3):
                a,b=coords[t[n-1]],coords[t[n]]
                a0,b0=a[2]<=limit,b[2]<=limit
                if a0!=b0:
                    f=(limit-a[2])/(b[2]-a[2]);q.append((a[0]+(b[0]-a[0])*f,a[1]+(b[1]-a[1])*f))
                if b0:q.append(b[:2])
            for n in range(1,len(q)-1):
                for v in (q[0],q[n],q[n+1]): wet.extend(v)
assert len(wet)>120
np.asarray(wet,dtype='<f4').tofile(P/'poza.bin')
(P/'poza.json').write_text(json.dumps({'water_level':level,'center':[cx,cz],'impact':[-35.8,-331.5],
  'modified_vertices':int(np.count_nonzero(modified)),'pool_triangles':len(wet)//6},separators=(',',':')))
print('POZA_SCULPT cells=',np.count_nonzero(modified),'triangles=',len(wet)//6,'delta=',round(float((out[:,:,0]-base[:,:,0]).min()),2),round(float((out[:,:,0]-base[:,:,0]).max()),2))
