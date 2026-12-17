"""Rebuild the original cave prop: python tools/sculpt_cave_cranium.py (numpy)."""
from pathlib import Path
import math
import numpy as np

STEP=.0055
AXES=[np.arange(lo, hi, STEP) for lo,hi in [(-.115,.116),(-.097,.157),(-.131,.135)]]
X,Y,Z=np.meshgrid(*AXES,indexing='ij')

def egg(x,y,z,rx,ry,rz):
    return (np.sqrt(((X-x)/rx)**2+((Y-y)/ry)**2+((Z-z)/rz)**2)-1)*min(rx,ry,rz)

def join(a,b,k=.009):
    u=np.maximum(0,k-np.abs(a-b))/k
    return np.minimum(a,b)-u*u*k*.25

f=egg(0,.068,-.024,.079,.081,.099)
f=join(f,egg(0,.069,.042,.071,.061,.061))
f=join(f,egg(0,.004,.064,.050,.042,.047),.012)
f=join(f,egg(0,-.020,.067,.039,.023,.049))
f=join(f,egg(0,-.026,.092,.032,.016,.028))
for s in [-1,1]:
    def e(x,y,z,rx,ry,rz): return egg(x*s,y,z,rx,ry,rz)
    f=join(f,e(.040,.050,.076,.034,.018,.028))
    f=join(f,e(.055,.014,.052,.025,.023,.051))
    f=join(f,e(.064,.013,.004,.013,.014,.053))
    f=join(f,e(.026,.013,.086,.016,.033,.020))
    f=np.maximum(f,-e(.035,.027,.093,.0285,.025,.066))
    f=np.maximum(f,-e(.043,.024,.103,.024,.028,.046))
    f=np.maximum(f,-e(.059,-.014,.016,.023,.018,.026))
    f=np.maximum(f,-e(.078,-.007,-.021,.009,.009,.015))
f=join(f,egg(0,.029,.093,.017,.024,.020),.005)
f=np.maximum(f,-egg(0,-.002,.109,.016,.023,.034))
f=np.maximum(f,-egg(0,-.014,.101,.019,.011,.029))
f+=.00125*np.sin(X*146+Z*83)*np.sin(Y*110-Z*120)+.00049*np.cos(X*390-Z*470)*np.sin(Y*431)
# Fractured left brow and small coronal erosion, not symmetrical.
f=np.maximum(f,-egg(-.054,.058,.094,.008,.007,.012))

corners=np.array([(0,0,0),(1,0,0),(1,1,0),(0,1,0),(0,0,1),(1,0,1),(1,1,1),(0,1,1)])
tetra=[(0,5,1,6),(0,1,2,6),(0,2,3,6),(0,3,7,6),(0,7,4,6),(0,4,5,6)]
size=f.shape
ids=np.arange(f.size).reshape(size)
flat=f.ravel()
grad=np.stack(np.gradient(f,STEP),axis=-1).reshape((-1,3))
base=np.array([v[0] for v in AXES])
vertices=[]
normals=[]
faces=[]
edge_cache={}

def edge(a,b):
    key=min(a,b),max(a,b)
    if key not in edge_cache:
        d=flat[a]/(flat[a]-flat[b])
        idxa=np.array(np.unravel_index(a,size))
        idxb=np.array(np.unravel_index(b,size))
        point=base+STEP*(idxa+d*(idxb-idxa))
        n=(1-d)*grad[a]+d*grad[b]
        edge_cache[key]=len(vertices)
        vertices.append(point)
        normals.append(n/np.linalg.norm(n))
    return edge_cache[key]

def tri(v):
    a,b,c=(vertices[x] for x in v)
    n=np.cross(b-a,c-a)
    if np.linalg.norm(n)<1e-10: return
    if np.dot(n,sum((normals[x] for x in v)))<0: v=(v[0],v[2],v[1])
    faces.append(v)

shape=np.array(size)-1
volume=[f[a:a+shape[0],b:b+shape[1],c:c+shape[2]] for a,b,c in corners]
cross=(np.min(volume,axis=0)<0)&(np.max(volume,axis=0)>0)
for i,j,k in np.argwhere(cross):
    q=ids[tuple((corners+[i,j,k]).T)]
    for t in tetra:
        inside=[q[x] for x in t if flat[q[x]]<0]
        outside=[q[x] for x in t if flat[q[x]]>=0]
        if len(inside)==1: tri(tuple(edge(inside[0],o) for o in outside))
        elif len(outside)==1: tri(tuple(edge(i,outside[0]) for i in inside))
        elif len(inside)==2:
            a,b,c,d=(edge(i,o) for i in inside for o in outside)
            tri((a,b,c)); tri((c,b,d))

out=Path(__file__).resolve().parents[1]/'landscape/assets/cave/cranium.obj'
with out.open('w') as stream:
    stream.write('# Original implicit bone sculpt; source: tools/sculpt_cave_cranium.py\no Cranium\n')
    for v in vertices: stream.write('v %.6f %.6f %.6f\n'%tuple(v))
    for v in normals: stream.write('vn %.6f %.6f %.6f\n'%tuple(v))
    for face in faces: stream.write('f '+' '.join(f'{v+1}//{v+1}' for v in face)+'\n')
print(f'{len(vertices)} vertices, {len(faces)} triangles')
