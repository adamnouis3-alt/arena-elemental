# Fits the TRELLIS horse (a GLB made from a reference picture, ~/models/TRELLIS gen_multi.py) to the game's
# horse frame (scripts/game/horse_mesh.gd): head -Z, ground y 0, hooves on oath_horse.gd's FRONT_SOLE /
# HIND_SOLE; smooths the stallion's sheath into the belly; decimates; exports the GLB and its texture.
#   blender -b --factory-startup --python tools/blender/fit_horse.py -- horse_m1.glb horse_fit.glb 0.45
# then: ./godot-check --script res://tools/bake_horse_mesh.gd -- horse_fit.glb
# and the paint: blender -b --factory-startup --python tools/blender/horse_maps.py -- horse_m1.glb maps/
#       ./godot-check --script res://tools/dump_horse_paint.gd -- horse.json
#       ~/models/TRELLIS/.venv/bin/python tools/blender/horse_paint.py horse.json maps assets/caballo
import bpy, sys, numpy as np
argv = sys.argv[sys.argv.index("--")+1:]
src, out, ratio = argv[0], argv[1], float(argv[2])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
o=[o for o in bpy.data.objects if o.type=='MESH'][0]
me=o.data
co=np.array([v.co for v in me.vertices]); zmin=co[:,2].min()
SXY, SY, SZ = 2.6, 2.46, 2.296
for v in me.vertices:
    bx,by,bz=v.co
    X=-bx*SXY; Y=(bz-zmin)*SY; Z=(by-0.065)*SZ-0.03
    v.co=(X,-Z,Y)  # blender coords for godot (X,Y,Z)
# smooth the stallion's sheath into the belly line (horse frame: X=bx, Y=bz, Z=-by)
def ss(a,b,x):
    t=min(max((x-a)/(b-a),0.0),1.0); return t*t*(3-2*t)
for v in me.vertices:
    X,Y,Z=v.co.x,v.co.z,-v.co.y
    if Y<0.84 and Y>0.6:
        f=(1-ss(0.05,0.1,abs(X)))*ss(0.02,0.08,Z)*(1-ss(0.28,0.36,Z))
        if f>0: v.co.z=Y+(0.835-Y)*f
me.update()
# flip normals not needed: x mirrored AND z mirrored -> det(+)? X=-bx, Z(godot)=by => blender by'=-by ; two flips -> keeps handedness
bpy.context.view_layer.objects.active=o; o.select_set(True)
bpy.ops.object.shade_smooth()
m=o.modifiers.new("dec","DECIMATE"); m.ratio=ratio
bpy.ops.object.modifier_apply(modifier="dec")
print("TRIS", len(o.data.polygons), "VERTS", len(o.data.vertices))
img=[i for i in bpy.data.images if i.size[0]>0][0]
img.filepath_raw=out.replace(".glb","_tex.png"); img.file_format='PNG'; img.save()
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_animations=False)
