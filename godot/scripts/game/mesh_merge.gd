## Static mesh merging (performance). Joins many small MeshInstance3D pieces that never move (camp huts, posts,
## skulls, planks…) into one MeshInstance3D per material and shadow setting, so a camp is drawn with a few draw
## calls instead of hundreds. The look does not change: every vertex keeps its place, normal, UV and material.
## Left alone: nodes in `keep` (and their children), billboards, skinned meshes, multi-surface meshes with their
## own surface materials, pieces without a material_override, and anything that is not a plain MeshInstance3D.
extends RefCounted

const MIN_GROUP := 2 # a material with a single piece stays as it is


## Merges the static pieces among `nodes` (direct children of `root`, and their sub-trees) into new children of
## root. Returns how many pieces were merged away.
static func merge(root: Node3D, nodes: Array, keep: Array = []) -> int:
	var groups := {} # key -> {mat, shadow, items: [[mesh, xf]], nodes: []}
	var keep_ids := {}
	for k in keep:
		if k is Node:
			keep_ids[(k as Node).get_instance_id()] = true
	for n in nodes:
		if not (n is Node3D) or keep_ids.has((n as Node).get_instance_id()):
			continue
		var cands: Array = [n] if n is MeshInstance3D else []
		cands.append_array((n as Node).find_children("*", "MeshInstance3D", true, false))
		for mi0 in cands:
			var mi := mi0 as MeshInstance3D
			if not _mergeable(mi, root, keep_ids):
				continue
			var mat: Material = mi.material_override
			var key := "%d|%d" % [mat.get_instance_id(), mi.cast_shadow]
			if not groups.has(key):
				groups[key] = {"mat": mat, "shadow": mi.cast_shadow, "items": [], "nodes": []}
			groups[key].items.append([mi.mesh, _rel_xf(mi, root)])
			groups[key].nodes.append(mi)
	var gone := 0
	for key in groups:
		var g: Dictionary = groups[key]
		if g.items.size() < MIN_GROUP:
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for it in g.items:
			st.append_from(it[0], 0, it[1])
		var am := st.commit()
		var out := MeshInstance3D.new()
		out.name = "Merged"
		out.mesh = am
		out.material_override = g.mat
		out.cast_shadow = g.shadow
		root.add_child(out)
		for mi in g.nodes:
			mi.visible = false
			mi.set_meta("merged", true)
		gone += g.items.size()
	# free the merged pieces, then any group node left with no children (skull groups)
	for n in nodes:
		if is_instance_valid(n):
			_free_merged(n)
	return gone


static func _mergeable(mi: MeshInstance3D, root: Node3D, keep_ids: Dictionary) -> bool:
	if mi.mesh == null or mi.material_override == null or not mi.visible:
		return false
	if mi.get_class() != "MeshInstance3D" or mi.get_script() != null or mi.skin != null:
		return false
	if mi.mesh.get_surface_count() != 1:
		return false
	if mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES:
		return false # PrimitiveMesh (box, cylinder, sphere…) is always triangles
	var m := mi.material_override
	return material_ok(m) and _keep_free(mi, root, keep_ids)


## A material whose look does not depend on the object's own space or transform: no billboard, no local
## triplanar mapping; of the custom shaders only the toon one (toon_kit.gd) without triplanar (its outline pass
## reads the model scale, which the baked vertices already carry).
static func material_ok(m: Material) -> bool:
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		if b.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED:
			return false
		if (b.uv1_triplanar and not b.uv1_world_triplanar) or (b.uv2_triplanar and not b.uv2_world_triplanar):
			return false
	elif m is ShaderMaterial:
		var sm := m as ShaderMaterial
		if sm.shader == null or not sm.shader.code.contains("varying vec3 tri_pos;"):
			return false # other custom shaders may read MODEL_MATRIX / NODE_POSITION
		if sm.get_shader_parameter("triplanar") == true and sm.get_shader_parameter("use_tex") == true:
			return false
	else:
		return false
	if m.next_pass != null and not (m.next_pass is ShaderMaterial and (m.next_pass as ShaderMaterial).shader != null \
			and (m.next_pass as ShaderMaterial).shader.code.contains("cull_front")):
		return false # only the toon outline is allowed as a second pass
	return true


static func _keep_free(mi: MeshInstance3D, root: Node3D, keep_ids: Dictionary) -> bool:
	# a kept node above it keeps it too
	var p: Node = mi
	while p != null and p != root:
		if keep_ids.has(p.get_instance_id()):
			return false
		p = p.get_parent()
	return p == root


static func _rel_xf(n: Node3D, root: Node3D) -> Transform3D:
	var xf := n.transform
	var p := n.get_parent()
	while p != null and p != root:
		if p is Node3D:
			xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf


static func _free_merged(n: Node) -> void:
	for c in n.get_children():
		_free_merged(c)
	if n.has_meta("merged") and n.get_child_count() == 0:
		n.get_parent().remove_child(n)
		n.free()
	elif n is Node3D and n.get_class() == "Node3D" and n.get_child_count() == 0 and n.get_script() == null and n.get_parent() != null:
		n.get_parent().remove_child(n)
		n.free()
