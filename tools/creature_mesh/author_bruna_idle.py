"""Generate Bruna's optional actual breathing/ear morph animation in a new GLB.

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
    raise ValueError("Only supports the reviewed one-mesh Bruna stage.")
ob=obs[0]
if not ob.data.color_attributes or ob.data.shape_keys or ob.modifiers:
    raise ValueError("Expected the reviewed colour atlas layout.")
# Canonical imported GLB intermediate, before the independent game-facing wrapper.
head=[v.co.y for v in ob.data.vertices if v.co.z>1.46]
if not head or sum(head)/len(head)>-.40:
    raise ValueError("The input must be canonical authoring orientation (-Y forward).")

def smooth(t):
    t=min(1.,max(0.,t))
    return t*t*(3.-2.*t)

def ell(v,c,r):
    a=1.-sum(((v[i]-c[i])/r[i])**2 for i in range(3))
    return smooth(a)

def breath(v):
    x,y,z=v
    w=ell(v,(0.,.17,.933),(.392,.775,.49))*smooth((z-.52)/.31)
    envelope=1.-.49*smooth((z-1.11)/.34)
    # Opposite chest walls expand away from centre; spine barely rises.
    side=.018*math.tanh(x*8.6)*w*envelope
    forward=-.0038*w*smooth((.12-y)/.51)
    vertical=-.010*w*(1.-smooth((z-.72)/.65))
    return Vector((side,forward,vertical))

def throat(v):
    x,y,z=v
    w=ell(v,(0.,-.529,1.027),(.242,.372,.335))*smooth((z-.66)/.38)
    return Vector((x*.032*w,-.006*w,.004*w))

def ear(v, side):
    x,y,z=v
    w=ell(v,(side*.264,-.843,1.328),(.164,.134,.137))
    w*=smooth((x*side-.135)/.125)*(1.-smooth((z-1.395)/.069))
    pivot=Vector((side*.132,-.857,1.337))
    q=v-pivot
    angle=side*.095*w
    # Roll each shell around its own root and tuck it a few millimetres rearward.
    nx=q.x*math.cos(angle)+q.z*math.sin(angle)
    nz=-q.x*math.sin(angle)+q.z*math.cos(angle)
    return Vector((nx-q.x,.013*w,nz-q.z))

basis=ob.shape_key_add(name="Basis",from_mix=False)
morphs=[("Respiración costal",breath),("Respiración del cuello",throat),
        ("Oreja izquierda",lambda q:ear(q,-1.)),("Oreja derecha",lambda q:ear(q,1.))]
qc={}
for name,fn in morphs:
    key=ob.shape_key_add(name=name,from_mix=False)
    key.relative_key=basis
    metrics=[0,0.,0.,0.]
    for i,vert in enumerate(ob.data.vertices):
        q=vert.co
        delta=Vector((0.,0.,0.)) if q.z<.185 else fn(q)
        d=delta.length
        if d<.000015: continue
        key.data[i].co=q+delta
        metrics[0]+=1
        metrics[1]=max(metrics[1],d)
        if q.z<.185: metrics[2]=max(metrics[2],d)
        if q.z>1.47: metrics[3]=max(metrics[3],d)
    if metrics[0]<50: raise ValueError(f"No valid anatomical motion for {name}: {metrics}")
    print("MORPH",name,metrics,flush=True)
frames_play=[(1,0.,0.,0.,0.),(22,.69,.49,0.,0.),(46,.94,.86,.46,0.),
             (51,.92,.82,.59,0.),(56,.86,.76,0.,0.),(68,.50,.55,0.,0.),
             (87,.13,.18,0.,.12),(92,.05,.11,0.,.50),(98,0.,0.,0.,0.),
             (109,.18,.11,0.,0.),(127,.66,.54,0.,0.),(140,.72,.69,0.,0.),
             (156,.35,.30,0.,0.),(173,0.,0.,0.,0.)]
for k,*ws in frames_play:
    for m,w in zip(ob.data.shape_keys.key_blocks[1:],ws):
        m.value=w
        m.keyframe_insert(data_path="value",frame=k,group="Small anatomical idle")
keys=ob.data.shape_keys
keys.animation_data.action.name="breathing"
scene=bpy.context.scene
scene.render.fps=30
scene.frame_start=1
scene.frame_end=173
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
