"""Derived valley-exclusive PBR maps. Requires Pillow and NumPy.
Generate UV input with Godot --headless --path . --script tools/dump_bear_anatomy_uv.gd > /tmp/anatomy.txt
Then run python tools/paint_fauna_surfaces.py /tmp/anatomy.txt from this Godot project.
"""
from pathlib import Path
import sys
import numpy as np
from PIL import Image, ImageFilter

root=Path(__file__).resolve().parents[1]/'assets'
wolf=root/'lobo'
bear=root/'oso_nuevo'
a=np.asarray(Image.open(wolf/'lobo_wolf_coat.png').convert('RGB')).astype(np.float32)
h,w,_=a.shape
y,x=np.indices((h,w))
rough=np.full((h,w),222.,dtype=np.float32)+7*np.sin(x*.31+y*.14)
strip=(x>=910)&(x<=1017)
def layer(y0,y1,scale,roughness,min_v=0.,max_v=255.):
    mask=strip&(y>=y0)&(y<=y1)
    a[mask]=np.clip(a[mask]*np.asarray(scale),min_v,max_v)
    rough[mask]=roughness+4*np.sin(x[mask]*.47+y[mask]*.38)
layer(237,344,(.81,.80,.746),177)   # discard paper white
layer(345,456,(.82,.79,.73),185)    # dental ivory
layer(459,569,(.65,.66,.63),138)    # tongue, not bright pink
layer(570,682,(.82,.84,.83),119)    # gum and inner lips
layer(684,796,(.91,.91,.92),145)    # moist-dark lip
layer(799,907,(.83,.87,.91),112)    # leathery nose, no lacquer
layer(911,1018,(.67,.67,.67),90)    # amber iris, natural dark limbus
Image.fromarray(np.uint8(np.clip(a,0,255))).save(wolf/'valley_wolf_skin.jpg',quality=92,optimize=True)
Image.fromarray(np.uint8(np.clip(rough,0,255))).save(wolf/'valley_wolf_rough.png',optimize=True)

base=np.asarray(Image.open(bear/'oso_bear_palette.png').convert('RGB')).astype(np.float32)
r,g,b=base.transpose((2,0,1))
red=(r-g>13)&(g-b<12)&(r>40)
ivory=(r>151)&(g>145)
tongue=base.copy()
tongue[red]*=[.67,.69,.66]
tongue[ivory]*=[.80,.77,.71]
Image.fromarray(np.uint8(tongue)).save(bear/'valley_bear_mouth.png')
rr=np.full_like(r,150)
rr[red]=124
rr[ivory]=181
Image.fromarray(np.uint8(rr)).save(bear/'valley_bear_mouth_rough.png')

size=1024
nose=np.zeros((size,size),dtype=np.float32)
pads=nose.copy()
for line in Path(sys.argv[1]).read_text().splitlines():
    if not line.startswith('TRI '): continue
    pts=np.array([[float(v) for v in group.split(',')] for group in line[4:].split(';')])
    if not pts[:,2:].any(): continue
    A,B,C=pts[:,:2]*(size-1)
    xmin,ymin=np.maximum(0,np.floor(np.min([A,B,C],axis=0)).astype(int))
    xmax,ymax=np.minimum(size-1,np.ceil(np.max([A,B,C],axis=0)).astype(int))
    ab=B-A; ac=C-A
    det=ab[0]*ac[1]-ab[1]*ac[0]
    if abs(det)<.01 or xmin>xmax or ymin>ymax: continue
    Y,X=np.mgrid[ymin:ymax+1,xmin:xmax+1]
    dX=X-A[0]; dY=Y-A[1]
    v=(dX*ac[1]-dY*ac[0])/det
    w=(ab[0]*dY-ab[1]*dX)/det
    u=1-v-w
    m=(u>=-.05)&(v>=-.05)&(w>=-.05)
    for k,out in [(2,nose),(3,pads)]:
        strength=np.clip(u*pts[0,k]+v*pts[1,k]+w*pts[2,k],0.,1.)*m
        q=out[ymin:ymax+1,xmin:xmax+1]
        q[:]=np.maximum(q,strength)
def pad_uv(mask):
    return np.asarray(Image.fromarray(np.uint8(mask*255)).filter(ImageFilter.MaxFilter(7)).filter(ImageFilter.GaussianBlur(1.3)),dtype=np.float32)/255
nose=pad_uv(nose)
pads=pad_uv(pads)
src=np.asarray(Image.open(bear/'oso_bear_orm.jpg').convert('RGB').resize((size,size),Image.Resampling.LANCZOS)).astype(np.float32)
Y,X=np.indices((size,size))
base=src[:,:,1]
base=base*(1.-nose)+(95+10*np.sin(X*1.73+Y*.64))*nose
base=base*(1.-pads*.65)+182*pads*.65
Image.fromarray(np.uint8(np.clip(base,0,255))).save(bear/'valley_bear_skin_rough.png',optimize=True)
