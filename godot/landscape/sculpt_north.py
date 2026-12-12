"""Generate the optional northern terrain pass; never write the approved base grid."""
from pathlib import Path
import json
import numpy as np
P=Path(__file__).resolve().parent/'data'
layout=json.loads((P/'layout.json').read_text())
x=np.asarray(layout['x'],dtype=np.float64)
z=np.asarray(layout['z'],dtype=np.float64)
X,Z=np.meshgrid(x,z)
base=np.fromfile(P/'terrain.bin','<f4').reshape(z.size,x.size,4)
out=base.copy()
H=base[:,:,0].astype(np.float64)

def sm(a,b,f):
    f=np.clip((f-a)/(b-a),0,1)
    return f*f*(3-2*f)

def distance(points):
    d=np.full_like(X,1e9)
    for (a,b), (c,e) in zip(points,points[1:]):
        vx,vz=c-a,e-b
        t=np.clip(((X-a)*vx+(Z-b)*vz)/(vx*vx+vz*vz),0,1)
        d=np.minimum(d,(X-a-t*vx)**2+(Z-b-t*vz)**2)
    return np.sqrt(d)

# Recover the original natural landform before the old narrow road cut.
# Feather its grade broadly rather than painting strata over a road-cut wall.
route_dist2=np.full_like(H,1e9)
route_height=H.copy()
for points in layout['lanes'].values():
    for a,b in zip(points,points[1:]):
        vx,vz=b[0]-a[0],b[1]-a[1]
        q=np.clip(((X-a[0])*vx+(Z-a[1])*vz)/(vx*vx+vz*vz),0.,1.)
        d2=(X-a[0]-q*vx)**2+(Z-a[1]-q*vz)**2
        k=d2<route_dist2
        route_dist2[k]=d2[k]
        route_height[k]=a[2]+q[k]*(b[2]-a[2])
routes=np.sqrt(route_dist2)
noise=4.2*np.sin(X*.019+Z*.009)*np.cos(Z*.023-X*.007)+2.5*np.sin(Z*.038+X*.028)
native=(8.+noise+182.*np.exp(-((X+160.)/420.)**2-((Z+563.)/343.)**2)
    +53.*np.exp(-((X+365.)/340.)**2-((Z+649.)/96.)**2)
    +72.*np.exp(-((X+662.)/290.)**2-((Z+155.)/408.)**2)
    +119.*np.exp(-((X-641.)/314.)**2-((Z+386.)/375.)**2))
def blur(field,sigma=2.2):
    k=np.arange(-7,8)
    weights=np.exp(-.5*(k/sigma)**2)
    weights/=weights.sum()
    def one(row):
        return np.convolve(np.pad(row,(7,7),mode='edge'),weights,'valid')
    return np.apply_along_axis(one,0,np.apply_along_axis(one,1,field))
apron=1-sm(6.6,112.,routes)
wide=native+blur((route_height-native)*apron)
north=(1-sm(-226.,-124.,Z))*sm(-700.,-637.,Z)
lateral=sm(-700.,-527.,X)*(1-sm(408.,632.,X))
embankment=north*lateral*sm(7.6,23.,routes)
H_base=H*(1.-embankment)+wide*embankment
around_paths=sm(9.,53.,routes)
high=sm(33.,65.,H_base)
facing=around_paths*north*lateral*high

# Carve space between the forested spurs. Each axis is placed and curved by hand.
channels=[
    ([(-313,-630),(-335,-520),(-320,-425),(-285,-345),(-260,-263)], 24., 16.3),
    ([(-133,-632),(-120,-556),(-98,-472),(-64,-365),(-20,-264)], 31., 19.2),
    ([(89,-604),(65,-526),(86,-457),(120,-375),(160,-264)], 23., 14.6),
    ([(302,-557),(273,-485),(249,-417),(251,-329),(284,-237)], 18., 11.6),
]
deform=np.zeros_like(H)
ravine=np.zeros_like(H)
for ii,(points,width,strength) in enumerate(channels):
    d=distance(points)
    width_factor=1.+.14*np.sin(X*.022+Z*.019+ii)
    q=d/(width*width_factor)
    cut=np.exp(-q*q)
    shoulders=np.exp(-((q-1.42)/.53)**2)
    along=.74+.26*np.sin(Z*.014+ii*.71)**2
    deform+=(-strength*cut+strength*.32*shoulders)*along
    ravine=np.maximum(ravine,cut*.72+shoulders*.42)

# Resistant limestone ribs form three readable spurs and rougher crest profiles.
crag=np.zeros_like(H)
for cx,cz,sx,sz,lift,yaw in [(-245.,-540.,77.,121.,18.5,-.4),(-4.,-543.,62.,115.,22.0,.37),(177.,-468.,57.,96.,14.5,.20),(-399.,-393.,54.,93.,10.,-.45)]:
    xx,zz=X-cx,Z-cz
    u=np.cos(yaw)*xx-np.sin(yaw)*zz
    v=np.sin(yaw)*xx+np.cos(yaw)*zz
    mass=np.exp(-((u/sx)**2+(v/sz)**2))
    broken=1.+.25*np.sin(u*.081+np.sin(v*.034)*1.3)+.10*np.cos(v*.115+u*.049)
    deform+=lift*mass*broken
    crag=np.maximum(crag,mass*broken)

# Small hard ledges and incline-dependent scree relief, limited to exposed shoulders.
salt=np.sin(X*.085+.91*np.sin(Z*.092))*np.cos(Z*.064-X*.037)
ledges=np.sin((H+X*.066+Z*.051+1.6*salt)*.73)
terrace=1.55*np.tanh(ledges*2.15)*sm(.17,.74,crag)*(.70+.30*salt)
deform+=terrace+salt*1.35*sm(.13,.75,np.maximum(crag,ravine))
sculpt=H_base+np.clip(deform,-20.,24.)*facing
shift=sculpt-H
out[:,:,0]=sculpt.astype('<f4')
slope_z,slope_x=np.gradient(sculpt,z,x)
gradient=np.hypot(slope_x,slope_z)
exposure=facing*(.58*sm(.30,.87,crag)+.36*ravine+.56*sm(.31,.67,gradient))
geology=np.maximum(base[:,:,3]*.71,np.clip(exposure,0.,1.))*.80+base[:,:,3]*.20
geo_mix=sm(.02,.40,facing)
out[:,:,3]=base[:,:,3]*(1.-geo_mix)+geology*geo_mix
# Exact invariant: no terrain triangles at the old river, nor any trail bed vertices, move.
locked=(routes<=7.6) | (Z>=-124.)
assert np.array_equal(out[:,:,0][locked],base[:,:,0][locked])
assert np.array_equal(out[:,:,0][Z>180.],base[:,:,0][Z>180.])
assert np.all(np.isfinite(out))
assert np.count_nonzero(np.abs(shift)>2.)>3200
out.astype('<f4').tofile(P/'terrain-norte.bin')
window=(X>160.)&(X<350.)&(Z>-442.)&(Z<-382.)&(routes>8.)
base_dz,base_dx=np.gradient(H,z,x)
print('NORTH_OLD_CUT_P95 baseline=',round(float(np.percentile(np.hypot(base_dx,base_dz)[window],95)),2),
      'refined=',round(float(np.percentile(gradient[window],95)),2))
print('NORTH_SCULPT deformed_cells_gt2=',np.count_nonzero(np.abs(shift)>2.),
      'height_min_delta_m=',round(float(shift.min()),2),
      'height_max_delta_m=',round(float(shift.max()),2),
      'locked_height_vertices=',np.count_nonzero(locked))
