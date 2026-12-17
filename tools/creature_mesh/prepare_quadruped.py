"""Reversible Blender triage for Hunyuan/photogrammetry creature meshes.

Example (Blender coordinates are +Z up; forward is after importer conversion):
  blender -b --python tools/creature_mesh/prepare_quadruped.py -- input.glb review/run-01 \
    --name "Lobo de la Ribera" --front=-Y --shoulder-height .74 --shoulder-source-z 1.22 \
    --floor-z 0.06 --review-triangle-budget 40000

First run without scale/ground options for an audit. Review components and choose
orientation and sole floor from reference. Nothing is deleted by default. Deliberately
reject unsupported objects/rigs rather than pretending to bind or retopologize them.
"""
from __future__ import annotations

import argparse
from collections import defaultdict
import hashlib
import json
import math
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector


def args():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("source", type=Path)
    p.add_argument("destination", type=Path)
    p.add_argument("--name", default="Quadruped sculpt review")
    # These are after the format importer performs its axis conversion.
    p.add_argument("--front", choices=["+X", "-X", "+Y", "-Y"], default="-Y")
    p.add_argument("--floor-z", type=float, help="Measured source sole height, before scale.")
    p.add_argument("--shoulder-height", type=float, help="Target metres from floor, not antlers.")
    p.add_argument("--shoulder-source-z", type=float, help="Measured source shoulder Z.")
    p.add_argument("--drop", action="append", default=[], metavar="mesh:C000",
                   help="Explicit component IDs taken from an earlier audit; none by default.")
    p.add_argument("--review-triangle-budget", type=int, default=40000)
    p.add_argument("--audit-only", action="store_true", help="Write just revision.json before deciding what to keep.")
    p.add_argument("--no-high-glb", action="store_true", help="Retain high detail in .blend only to save disk space.")
    p.add_argument("--repair-closed-normals", action="store_true",
                   help="Repair a closed surface only; preserves open strips/cards.")
    return p.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])


def source_import(src: Path):
    ext = src.suffix.lower()
    if ext in {".glb", ".gltf"}:
        bpy.ops.import_scene.gltf(filepath=str(src))
    elif ext == ".obj":
        bpy.ops.wm.obj_import(filepath=str(src), forward_axis="NEGATIVE_Z", up_axis="Y")
    elif ext == ".ply":
        bpy.ops.wm.ply_import(filepath=str(src))
    elif ext == ".stl":
        bpy.ops.wm.stl_import(filepath=str(src))
    else:
        raise ValueError(f"Unsupported source extension: {ext}")


def sha(path: Path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def vector(v):
    return [round(float(x), 6) for x in v]


def bounds(points):
    lo = Vector((float("inf"),) * 3)
    hi = Vector((-float("inf"),) * 3)
    n = 0
    for v in points:
        if not all(math.isfinite(x) for x in v):
            raise ValueError("Non-finite mesh coordinate")
        for a in range(3):
            lo[a] = min(lo[a], v[a])
            hi[a] = max(hi[a], v[a])
        n += 1
    if not n:
        raise ValueError("Empty vertex set")
    return lo, hi


def component_audit(ob):
    m = ob.data
    parent = list(range(len(m.vertices)))

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for a, b in (e.vertices for e in m.edges):
        ra, rb = find(a), find(b)
        if ra != rb:
            parent[max(ra, rb)] = min(ra, rb)
    groups = defaultdict(list)
    for i in range(len(parent)):
        groups[find(i)].append(i)
    order = sorted(groups, key=lambda g: (-len(groups[g]), groups[g][0]))
    area, face_count, tri_count = defaultdict(float), defaultdict(int), defaultdict(int)
    edge_face_count = defaultdict(int)
    for face in m.polygons:
        if len(face.vertices) == 0:
            continue
        key = find(face.vertices[0])
        area[key] += face.area
        face_count[key] += 1
        tri_count[key] += len(face.vertices) - 2
        for edge in face.edge_keys:
            edge_face_count[edge] += 1
    boundary, odd = defaultdict(int), defaultdict(int)
    for edge in m.edges:
        k = find(edge.vertices[0])
        count = edge_face_count.get(edge.key, 0)
        boundary[k] += int(count == 1)
        odd[k] += int(count == 0 or count > 2)
    if not order:
        raise ValueError(f"No connected vertices in {ob.name}")
    total_area = max(sum(area.values()), 1e-8)
    base_lo, base_hi = bounds(m.vertices[i].co for i in groups[order[0]])
    base_dx = max((base_hi-base_lo).length, 1e-6)
    report = []
    internal = {}
    for j, k in enumerate(order):
        cid = f"{ob.name}:C{j:04d}"
        internal[cid] = groups[k]
        lo, hi = bounds(m.vertices[i].co for i in groups[k])
        size = (hi - lo).length
        # A detached horn tip, dewclaw or ear can be tiny. These flags are advisory only.
        tiny = j > 0 and area[k] / total_area < .004 and size/base_dx < .11
        gap0 = max(max(base_lo[a] - hi[a], lo[a] - base_hi[a], 0.) for a in range(3))
        report.append({
            "id": cid, "vertices": len(groups[k]), "faces": face_count[k],
            "tris": tri_count[k], "area_share": round(area[k] / total_area, 7),
            "bounds": [vector(lo), vector(hi)], "gap_from_body_boxes": round(gap0, 6),
            "open_border_edges": boundary[k], "nonmanifold_or_loose_edges": odd[k],
            "candidate_only": ("tiny detached; review against horns, ears, claws and reference"
                               if tiny and gap0 > base_dx*.014 else None),
        })
    return report, internal, (base_lo, base_hi)


def remove_checked(ob, ids):
    if not ids:
        return
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.verts[i] for i in ids], context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()


def repair_closed_normals(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    # Only complete closed connected shells. Mixed datasets are left untouched by design.
    if all(e.is_manifold for e in bm.edges):
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.to_mesh(ob.data)
        ob.data.update()
        status = True
    else:
        status = False
    bm.free()
    return status


def json_write(path, data):
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def export_selected(path, obs):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in obs:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB",
                              use_selection=True, export_yup=True, export_animations=False)


def tris(ob):
    return sum(len(f.vertices) - 2 for f in ob.data.polygons)


def main():
    a = args()
    src = a.source.resolve(strict=True)
    dst = a.destination.resolve()
    if dst.exists():
        raise FileExistsError(f"Destination must be new: {dst}")
    expected_source = sha(src)
    if (a.shoulder_height is None) != (a.shoulder_source_z is None):
        raise ValueError("Supply both measured source Z and target shoulder height, or neither.")
    if a.review_triangle_budget < 5000:
        raise ValueError("The review mesh budget must be at least 5000 triangles.")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    source_import(src)
    world = list(bpy.context.scene.objects)
    if any(ob.type == "ARMATURE" for ob in world):
        raise ValueError("Rig present. Use a separate rig-aware pipeline, no stripping.")
    meshes = [ob for ob in world if ob.type == "MESH"]
    if not meshes:
        raise ValueError("Source has no meshes.")
    if any(ob.data.shape_keys or len(ob.modifiers) > 0 for ob in meshes):
        raise ValueError("Shape keys/modifiers found. Keep shape/rig work separate.")
    orientation = {"+X": -math.pi / 2., "-X": math.pi / 2., "+Y": math.pi, "-Y": 0.}
    heading = Matrix.Rotation(orientation[a.front], 4, "Z")
    audits = []
    locations = {}
    base = None
    original_world = {ob: ob.matrix_world.copy() for ob in meshes}
    for ob in meshes:
        xf = heading @ original_world[ob]
        ob.parent = None
        ob.matrix_world = Matrix.Identity(4)
        ob.data = ob.data.copy()  # never mutate the original datablock
        ob.data.transform(xf)
        n_before = len(ob.data.polygons)
        ob.data.validate(verbose=False, clean_customdata=False)
        ob.data.update()
        audit, ids, body = component_audit(ob)
        record = {"mesh": ob.name, "removed_invalid_faces": n_before - len(ob.data.polygons),
                  "components": audit, "material_slots": len(ob.material_slots)}
        audits.append(record)
        for k, idx in ids.items():
            locations[k] = (ob, idx)
        score = sum(d["tris"] for d in audit)
        if base is None or score > base[0]:
            base = score, body
    if any(d not in locations for d in a.drop):
        raise ValueError(f"Invalid confirmed deletion IDs: {sorted(set(a.drop) - set(locations))}")
    if any(d.endswith(":C0000") for d in a.drop):
        raise ValueError("Refusing to delete the primary shell of any object; hide it manually if reviewed.")
    remove_by = defaultdict(set)
    for cid in a.drop:
        ob, indices = locations[cid]
        remove_by[ob].update(indices)
    for ob in meshes:
        remove_checked(ob, sorted(remove_by[ob]))
    support = [c["bounds"][0][2] for audit in audits for c in audit["components"]
               if c["id"] not in a.drop and c["tris"] >= 32 and c["area_share"] >= .02]
    # An antlered head or torso often has more triangles than the legs. Include
    # substantial solid parts of every object, not just the largest triangle island.
    floor = min(support, default=base[1][0].z) if a.floor_z is None else a.floor_z
    scl = 1.
    if a.shoulder_height is not None:
        if a.shoulder_height <= .05 or a.shoulder_source_z - floor <= .0001:
            raise ValueError("Invalid shoulder/ground measurements")
        scl = a.shoulder_height / (a.shoulder_source_z - floor)
    normalize = Matrix.Scale(scl, 4) @ Matrix.Translation(Vector((0., 0., -floor)))
    review_dst = dst / "review"
    review_dst.mkdir(parents=True)
    normal_result = {}
    for ob in meshes:
        ob.data.transform(normalize)
        ob.data.update()
        if a.repair_closed_normals:
            normal_result[ob.name] = repair_closed_normals(ob)
        ob["prep_role"] = "sculpt-ready copy, not hand-sculpted or rigged"
    for ob in world:
        if ob.type != "MESH" and ob.name in bpy.data.objects:
            bpy.data.objects.remove(ob, do_unlink=True)
    clean_lo, clean_hi = bounds(v.co for ob in meshes for v in ob.data.vertices)
    metadata = {"source": str(src), "sha256_before": expected_source, "purpose": "offline art review",
                "blender_axis": "+Z up, -Y front", "gltf_axis": "+Y up, +Z front",
                "floor_source_z": round(floor, 6), "floor_type": "artist measured" if a.floor_z is not None else "automatic substantial-component minimum; inspect soles",
                "absolute_scale_metres": "measured shoulder" if a.shoulder_height is not None else "unverified source scale",
                "scale_applied": scl, "orientation_input_after_import": a.front,
                "dropped_explicit_components": sorted(set(a.drop)), "closed_normal_repair": normal_result,
                "meshes": audits, "clean": {"bounds": [vector(clean_lo), vector(clean_hi)],
                                           "vertices": sum(len(ob.data.vertices) for ob in meshes),
                                           "triangles": sum(tris(ob) for ob in meshes)}}
    if clean_hi.z <= 0. or (a.shoulder_height is not None and clean_lo.z < -.08):
        raise ValueError("Implausible floor/scale; inspect detached pieces and sole calibration.")
    if a.audit_only:
        metadata["sha256_after"] = sha(src)
        metadata["status"] = "audit only"
        json_write(dst / "revision.json", metadata)
        return
    bpy.context.scene.unit_settings.system = "METRIC"
    bpy.context.scene["review_only"] = True
    bpy.context.scene["asset_role"] = a.name
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=str(dst / "escultura-alta.blend"), compress=True)
    if not a.no_high_glb:
        export_selected(review_dst / "alta.glb", meshes)
    # Discard neither shapes nor UVs from high master. Decimation lives only in a separate preview.
    total = max(1, metadata["clean"]["triangles"])
    ratio = min(1., a.review_triangle_budget / total)
    lod_obs = []
    bpy.ops.object.select_all(action="DESELECT")
    for ob in meshes:
        low = ob.copy()
        low.data = ob.data.copy()
        bpy.context.scene.collection.objects.link(low)
        low.name = ob.name + "_reviewLOD"
        lod_obs.append(low)
        local_tris = tris(low)
        if ratio < 1. and local_tris > 900:
            low.select_set(True)
            bpy.context.view_layer.objects.active = low
            mod = low.modifiers.new("Non-destructive art review LOD", "DECIMATE")
            mod.ratio = max(.01, ratio)
            mod.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier=mod.name)
            low.select_set(False)
    export_selected(review_dst / "lod-preview.glb", lod_obs)
    lod_lo, lod_hi = bounds(v.co for ob in lod_obs for v in ob.data.vertices)
    lod_count = sum(tris(ob) for ob in lod_obs)
    reference = max((clean_hi-clean_lo).length, .001)
    drift = max((lod_lo-clean_lo).length, (lod_hi-clean_hi).length)/reference
    metadata["lod_preview"] = {"triangle_budget": a.review_triangle_budget, "triangles": lod_count,
                               "bounds": [vector(lod_lo), vector(lod_hi)], "extent_drift_share": drift,
                               "review_warning": ["bounds changed >3%" for _ in range(int(drift > .03))] +
                                                 ["triangle budget exceeded; topology/anatomy retained" for _ in range(int(lod_count > a.review_triangle_budget * 1.12))]}
    metadata["sha256_after"] = sha(src)
    if metadata["sha256_after"] != expected_source:
        raise RuntimeError("The source changed during processing; do not approve these artifacts.")
    metadata["status"] = "prepared only; inspect anatomy and sculpt, retopologize and rig later"
    json_write(dst / "revision.json", metadata)


if __name__ == "__main__":
    main()
