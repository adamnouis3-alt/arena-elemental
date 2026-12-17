"""Generate the ewe's optional actual breathing/ear morph animation in a new GLB.

Input is the canonical art-facing (-Y Blender) staged GLB. Use rotate_game_export.py for the game-facing wrapper.
No transforms are animated, no hoof vertices move, and all vertex coat channels stay.
"""
from pathlib import Path
import math
import sys
import bpy
from mathutils import Vector

src=Path(sys.argv[-2]).resolve(strict=True)
dst=Path(sys.argv[-1]).resolve()
if dst.exists() or dst.suffix != ".glb":
    raise ValueError("Choose a new game-review output path")
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(src))
obs=[o for o in bpy.context.scene.objects if o.type=="MESH"]
if len(obs)!=1 or len(obs[0].data.vertices)<2000:
    raise ValueError("Only supports the reviewed one-mesh ewe stage.")
ob=obs[0]
if not ob.data.color_attributes or ob.data.shape_keys or ob.modifiers:
    raise ValueError("Expected the reviewed colour atlas layout.")
# Canonical imported GLB intermediate, before the independent game-facing wrapper.
head=[v.co.y for v in ob.data.vertices if v.co.z>.84]
if not head or sum(head)/len(head)>-.26:
    raise ValueError("The input must be canonical authoring orientation (-Y forward).")

def smooth(t):
    t=min(1.,max(0.,t))
    return t*t*(3.-2.*t)

def ell(v,c,r):
    a=1.-sum(((v[i]-c[i])/r[i])**2 for i in range(3))
    return smooth(a)

def breath(v):
    x,y,z=v
    w=ell(v,(0.,.07,.563),(.273,.418,.269))*smooth((z-.32)/.19)
    envelope=1.-.52*smooth((z-.64)/.15)
    # Both flanks expand away from their centre; preserving the fleece peaks.
    side=.013*math.tanh(x*12.)*w*envelope
    forward=-.0025*w*smooth((.06-y)/.35)
    vertical=-.0062*w*(1.-smooth((z-.43)/.28))
    return Vector((side,forward,vertical))

def throat(v):
    x,y,z=v
    w=ell(v,(0.,-.336,.668),(.180,.205,.168))*smooth((z-.49)/.19)
    return Vector((x*.032*w,-.0034*w,.0019*w))

def ear(v, side):
    x,y,z=v
    w=ell(v,(side*.116,-.378,.781),(.102,.103,.119))
    w*=smooth((x*side-.055)/.073)*(1.-smooth((z-.825)/.051))
    pivot=Vector((side*.057,-.394,.822))
    q=v-pivot
    angle=side*.178*w
    nx=q.x*math.cos(angle)+q.z*math.sin(angle)
    nz=-q.x*math.sin(angle)+q.z*math.cos(angle)
    return Vector((nx-q.x,.012*w,nz-q.z))

basis=ob.shape_key_add(name="Basis",from_mix=False)
morphs=[("Respiración costal",breath),("Respiración del cuello",throat),
        ("Oreja izquierda",lambda q:ear(q,-1.)),("Oreja derecha",lambda q:ear(q,1.))]
# Hold the existing fleece silhouette extremities in a conservative envelope.
mins=[min(v.co[k] for v in ob.data.vertices) for k in range(3)]
maxs=[max(v.co[k] for v in ob.data.vertices) for k in range(3)]
qc={}
for name,fn in morphs:
    key=ob.shape_key_add(name=name,from_mix=False)
    key.relative_key=basis
    metrics=[0,0.,0.,0.]
    for i,vert in enumerate(ob.data.vertices):
        q=vert.co
        delta=Vector((0.,0.,0.)) if q.z<.210 else fn(q)
        for axis in range(3):
            distance=min(q[axis]-mins[axis],maxs[axis]-q[axis])
            delta[axis]*=smooth(distance/.021)
        d=delta.length
        if d<.000015: continue
        key.data[i].co=q+delta
        metrics[0]+=1
        metrics[1]=max(metrics[1],d)
        if q.z<.210: metrics[2]=max(metrics[2],d)
        if q.z>.866: metrics[3]=max(metrics[3],d)
    if metrics[0]<50: raise ValueError(f"No valid anatomical motion for {name}: {metrics}")
    print("MORPH",name,metrics,flush=True)
frames_play=[(1,0.,0.,0.,0.),(26,.68,.38,0.,0.),(42,.97,.72,0.,0.),
             (50,.90,.70,.30,0.),(56,.82,.62,.65,0.),(65,.49,.42,0.,0.),
             (82,.08,.08,0.,0.),(96,0.,0.,0.,0.),(113,.22,.21,0.,0.),
             (133,.76,.55,0.,0.),(147,.91,.69,0.,.20),(153,.79,.64,0.,.57),
             (161,.58,.41,0.,0.),(180,.18,.13,0.,0.),(196,0.,0.,0.,0.)]

for k,*ws in frames_play:
    for m,w in zip(ob.data.shape_keys.key_blocks[1:],ws):
        m.value=w
        m.keyframe_insert(data_path="value",frame=k,group="Small anatomical idle")
keys=ob.data.shape_keys
keys.animation_data.action.name="breathing"
scene=bpy.context.scene
scene.render.fps=30
scene.frame_start=1
scene.frame_end=196
scene.frame_set(1)
bpy.ops.object.select_all(action="DESELECT")
ob.select_set(True)
bpy.context.view_layer.objects.active=ob
# Local B-spline channels sampled into one cyclic glTF weight track.
bpy.ops.export_scene.gltf(filepath=str(dst),export_format="GLB",
    export_yup=True,use_selection=True,export_animations=True,
    export_animation_mode="ACTIONS",export_morph=True,export_morph_normal=True,
    export_morph_animation=True,export_vertex_color="ACTIVE",
    export_current_frame=False,export_force_sampling=True)
