"""Apply a bounded, artist-defined sculpt pass to a prepared Blender master.

blender -b --python-exit-code 1 --python tools/creature_mesh/sculpt_regions.py -- \
    prep/escultura-alta.blend strokes.json review/sculpt-v1.blend

JSON strokes each select one mesh by exact name and contain a measured ellipsoid:
{"strokes":[{"mesh":"Name","center":[.0,.2,.6],"radius":[.13,.14,.12],
             "strength":.20,"relax_steps":2,"inflate_m":.006}]}
The numbers above are syntax examples, not a recipe. A high-resolution Blender
copy is saved; original, UVs and vertex identities are preserved.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import sys
import math

import bpy
from mathutils import Vector


def digest(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def smooth_weights(v, center, radii):
    d = ((v.x - center.x) / radii.x) ** 2 + ((v.y - center.y) / radii.y) ** 2 + ((v.z - center.z) / radii.z) ** 2
    t = max(0., 1. - d)
    return t * t * (3. - 2. * t)


def stroke(mesh, spec):
    xyz = [v.co.copy() for v in mesh.vertices]
    r = Vector(spec["radius"])
    c = Vector(spec["center"])
    steps = int(spec.get("relax_steps", 0))
    power = float(spec.get("strength", .19))
    push = float(spec.get("inflate_m", 0.))
    directed=Vector(spec.get("direction_m",[0.,0.,0.]))
    if len(r) != 3 or len(c) != 3 or min(r) < .005 or max(r) > 2.:
        raise ValueError(f"Sculpt mask invalid: {spec}")
    if not all(math.isfinite(x) for x in (*r, *c, power, push)):
        raise ValueError("Non-finite artist stroke")
    if not 0 <= steps <= 8 or not 0. <= power <= .45 or abs(push) > .04 or directed.length > .04:
        raise ValueError(f"Stroke exceeds local limits: {spec}")
    active = {i: w for i, v in enumerate(xyz) if (w := smooth_weights(v, c, r)) > .0001}
    if not 14 <= len(active) <= max(32, len(xyz) * .32):
        raise ValueError(f"A stroke should cover a local cluster, found {len(active)} vertices.")
    neighbors = {i: [] for i in active}
    edge_users = {}
    for p in mesh.polygons:
        for edge in p.edge_keys:
            if edge[0] in active or edge[1] in active:
                edge_users[edge] = edge_users.get(edge, 0) + 1
    for edge in mesh.edges:
        i, j = edge.vertices
        # Boundary edges (including sharply split imported mouth/eyes) must not round.
        if edge_users.get(edge.key) != 2:
            if i in active:
                active[i] *= .14
            if j in active:
                active[j] *= .14
        if i in active:
            neighbors[i].append(j)
        if j in active:
            neighbors[j].append(i)

    cur = xyz.copy()
    for _ in range(steps):
        for gain in (power, -.89 * power):
            nxt = cur.copy()
            for i, w in active.items():
                if not neighbors[i]:
                    continue
                mean = sum((cur[j] for j in neighbors[i]), Vector((0., 0., 0.))) / len(neighbors[i])
                nxt[i] = cur[i] + (mean - cur[i]) * (gain * w)
            cur = nxt
    normals = {i: mesh.vertices[i].normal.copy() for i in active} if abs(push)>.00001 else {}
    for i, w in active.items():
        local = cur[i] + normals.get(i, Vector((0.,0.,0.))) * (push * w) + directed*w
        d = local - xyz[i]
        max_d = max(abs(push) * 1.35, min(r) * .22, directed.length)
        mesh.vertices[i].co = (xyz[i] + d.normalized() * max_d) if d.length > max_d else local
    mesh.update()
    errors = [(mesh.vertices[i].co - xyz[i]).length for i in active]
    return {"label": str(spec.get("label", spec["mesh"])), "affected": sum(x > .0005 for x in errors),
            "max_displacement_m": max(errors), "rms_displacement_m": math.sqrt(sum(x * x for x in errors) / len(errors))}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("strokes", type=Path)
    parser.add_argument("output", type=Path)
    a = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    src = a.source.resolve(strict=True)
    dst = a.output.resolve()
    if dst.exists() or dst.suffix.lower() != ".blend":
        raise ValueError("Choose a new .blend output path.")
    source_hash = digest(src)
    bpy.ops.wm.open_mainfile(filepath=str(src))
    if not bpy.context.scene.get("review_only", False):
        raise ValueError("Use only an isolated prepared preview file, not a production scene.")
    spec = json.loads(a.strokes.read_text())
    logs = []
    for item in spec["strokes"]:
        ob = bpy.data.objects.get(item["mesh"])
        if ob is None or ob.type != "MESH":
            raise ValueError(f"No mesh with exact name {item['mesh']}")
        logs.append(stroke(ob.data, item))
    bpy.context.scene["sculpt_patch_count"] = len(logs)
    bpy.ops.wm.save_as_mainfile(filepath=str(dst), compress=True)
    if digest(src) != source_hash:
        raise RuntimeError("Prepared source changed unexpectedly.")
    out = dst.with_suffix(".sculpt.json")
    out.write_text(json.dumps({"input_sha256": source_hash, "source": str(src),
                              "strokes": logs}, ensure_ascii=False, indent=2) + "\n")


if __name__ == "__main__":
    main()
