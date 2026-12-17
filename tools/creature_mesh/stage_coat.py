"""Paint anatomical PBR vertex colour on a sculpt copy; supply art-directed masks.

blender -b --python-exit-code 1 --python tools/creature_mesh/stage_coat.py -- \
    sculpt.blend animal.json /path/new-review-folder
Only accepts explicitly prepared .blend assets. Outputs the .blend plus a review GLB.
"""
from __future__ import annotations

import argparse
from array import array
import hashlib
import json
import math
from pathlib import Path
import sys
import bpy
from mathutils import Vector
from mathutils.noise import noise_vector, noise


def srgb(rgb):
    return tuple((v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4) for v in rgb)


def sigmoid(i):
    t = min(1., max(0., i))
    return t * t * (3.-2.*t)


def mix(a, b, t):
    return tuple(x * (1.-t)+y*t for x, y in zip(a,b))


def material(name, finish):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Roughness"].default_value = float(finish["rough"])
    b.inputs["Metallic"].default_value = 0.
    b.inputs["Specular IOR Level"].default_value = float(finish.get("specular",.24))
    b.inputs["IOR"].default_value = float(finish.get("ior",1.43))
    b.inputs["Coat Weight"].default_value = float(finish.get("coat",0.))
    b.inputs["Coat Roughness"].default_value = float(finish.get("coat_rough",.37))
    att = m.node_tree.nodes.new("ShaderNodeVertexColor")
    att.layer_name = "Coat"
    m.node_tree.links.new(att.outputs["Color"], b.inputs["Base Color"])
    # Preview-only optical microrelief for the high Blend. glTF exports the vertex
    # coat, roughness and material classes; it intentionally does not export nodes.
    tex = m.node_tree.nodes.new("ShaderNodeTexNoise")
    tex.inputs["Scale"].default_value = float(finish.get("grain",155.))
    tex.inputs["Roughness"].default_value = .59
    bump = m.node_tree.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = .23
    bump.inputs["Distance"].default_value = float(finish.get("grain_distance",.0035))
    m.node_tree.links.new(tex.outputs["Fac"],bump.inputs["Height"])
    m.node_tree.links.new(bump.outputs["Normal"],b.inputs["Normal"])
    return m


def layer(mask, pos, n):
    for axis, value in mask.get("location_floor", {}).items():
        if pos[int(axis)] < float(value): return 0.
    c=Vector(mask["center"]); r=Vector(mask["radius"])
    if min(r) <= .002: raise ValueError(f"Invalid anatomical mask radius {list(r)}")
    q = (pos-c)
    factor=math.sqrt(sum((q[i]/r[i])**2 for i in range(3)))
    strength = 1.-sigmoid((factor-float(mask.get("full",.37))) / (1.-float(mask.get("full",.37))))
    for axis, bound in mask.get("normal_floor", {}).items():
        strength*=sigmoid((n[int(axis)]-float(bound))/.23)
    return strength*float(mask.get("weight",1.))


def horn_mask_factor(torus,p):
    r0,r1=torus["radii"]
    a=(p.y-torus["center_yz"][0])/r0
    b=(p.z-torus["center_yz"][1])/r1
    radius=math.hypot(a,b)
    edge=sigmoid((radius-torus["from_ring"])/.20)*(1.-sigmoid((radius-torus["to_ring"])/.21))
    edge*=sigmoid((p.x*torus["side"]-torus["min_side"])/.034)
    angle=math.atan2(b,a)
    ridge=(.5+.5*math.cos(angle*torus["bands"] + .36*math.sin(angle*6.)))**3
    return edge,ridge

def hash_of(path):
    with path.open("rb") as f: return hashlib.file_digest(f,"sha256").hexdigest()


def apply_mesh(ob, finish_list, coat):
    m=ob.data
    m.materials.clear()
    for f in finish_list:
        m.materials.append(f)
    for i, att in enumerate(m.color_attributes):
        if att.name=="Coat": m.color_attributes.remove(att); break
    att=m.color_attributes.new(name="Coat",type="FLOAT_COLOR",domain="POINT")
    m.color_attributes.active_color=att
    m.color_attributes.render_color_index=0
    masks=coat["areas"]
    z0=float(coat.get("belly",.8))
    z1=float(coat.get("back",1.2))
    base_rgb=[srgb(tuple(coat[x])) for x in ["belly_rgb","side_rgb","back_rgb"]]
    class_weights=[]
    coords=array("f",[0.])*len(m.vertices)*3
    norms=coords[:]
    m.vertices.foreach_get("co",coords)
    m.vertices.foreach_get("normal",norms)
    paint=array("f")
    for j in range(len(m.vertices)):
        i=j*3
        p=Vector(coords[i:i+3])
        n=Vector(norms[i:i+3])
        nav=noise_vector(p*7.31)
        subtle=noise(Vector((p.x*39.7,p.y*16.1,p.z*43.2)))*.045
        clump=noise(p*19.1)*.059 + nav.x*.052
        z=(p.z-z0)/max(.12,z1-z0)
        low=sigmoid((.25-z)*1.58)*sigmoid((-.10-n.z)*1.10)
        high=sigmoid((z-.32)*1.69)*sigmoid((n.z+.16)*1.21)
        col=mix(base_rgb[1],base_rgb[0],low)
        col=mix(col,base_rgb[2],high)
        col=tuple(x*max(.60,1.+clump+subtle) for x in col)
        cls=0
        bs=.0
        for mask in masks:
            a=min(1.,layer(mask,p,n))
            if a<.0005: continue
            mark=srgb(mask["rgb"])
            ridge=0.
            if torus:=mask.get("toroidal"):
                deep,ridge=horn_mask_factor(torus,p)
                a*=deep
                ridge=torus["ridge"]*(ridge-.61)
            mark=tuple(x*(1.+float(mask.get("grain",.08))*noise(p*70.)+ridge) for x in mark)
            col=mix(col,mark,a)
            if int(mask.get("material",0))>0 and a>bs:
                cls=int(mask["material"])
                bs=a
        class_weights.append((cls,bs))
        paint.extend((*col,1.))
    att.data.foreach_set("color",paint)
    counts=[0 for _ in finish_list]
    indices=[]
    for f in m.polygons:
        scores=[0. for _ in finish_list]
        for i in f.vertices:
            idx,w=class_weights[i]
            scores[idx]+=w
        j=max(range(len(scores)),key=scores.__getitem__)
        k=j if scores[j]>=len(f.vertices)*.62 else 0
        indices.append(k)
        counts[k]+=1
    m.polygons.foreach_set("material_index", indices)
    m.polygons.foreach_set("use_smooth", [True]*len(indices))
    return counts


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("source",type=Path)
    p.add_argument("recipe",type=Path)
    p.add_argument("output",type=Path)
    a=p.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    src=a.source.resolve(strict=True)
    dst=a.output.resolve()
    if dst.exists(): raise ValueError("Output directory must be new.")
    source_hash=hash_of(src)
    cfg=json.loads(a.recipe.read_text())
    bpy.ops.wm.open_mainfile(filepath=str(src))
    scene=bpy.context.scene
    if not scene.get("review_only",False): raise ValueError("Preview scaffold only.")
    meshes=[o for o in scene.objects if o.type=="MESH"]
    if not meshes: raise ValueError("No mesh")
    dst.mkdir(parents=True)
    fins=[material(x["name"],x) for x in cfg["finishes"]]
    counts={o.name:apply_mesh(o,fins,cfg["coat"]) for o in meshes}
    scene["coat_role"]="Native vertex coat review; still no rig."
    bpy.ops.wm.save_as_mainfile(filepath=str(dst/"material-alta.blend"),compress=True)
    bpy.ops.object.select_all(action="DESELECT")
    lod=[]
    tri=lambda m:sum(len(f.vertices)-2 for f in m.polygons)
    htri=sum(tri(o.data) for o in meshes)
    target=cfg.get("target_triangles",55000)
    for ob in meshes:
        low=ob.copy(); low.data=ob.data.copy()
        bpy.context.scene.collection.objects.link(low)
        low.select_set(True)
        bpy.context.view_layer.objects.active=low
        if htri>target and tri(low.data)>1600:
            dec=low.modifiers.new("Game art review", "DECIMATE")
            dec.ratio=max(.03,target/htri)
            dec.use_collapse_triangulate=True
            bpy.ops.object.modifier_apply(modifier=dec.name)
        low.select_set(False)
        lod.append(low)
    for ob in lod: ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(dst/"animal-preview.glb"),export_format="GLB",
                              use_selection=True,export_yup=True,export_animations=False,export_vertex_color="ACTIVE")
    if hash_of(src)!=source_hash: raise RuntimeError("Prepared sculpt changed unexpectedly.")
    out={"status":"staged animated-world art only; static, not rigged",
         "source_sha256":source_hash,"fixture_recipe":str(a.recipe),
         "triangles_high":htri,"triangles_preview":sum(tri(o.data) for o in lod),"pbr_faces_high":counts,
         "bump_note":"Blender preview microrelief only; game GLB uses vertex albedo and physical roughness zones."}
    (dst/"material-qa.json").write_text(json.dumps(out,indent=2,ensure_ascii=False)+"\n")


if __name__=="__main__":
    main()
