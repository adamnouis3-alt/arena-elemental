extends RefCounted
# setup(model, shader): pone al pelo y a la barba del caballero el sombreador de tiras (borde suave, sin puntitos)
# y, si el modelo trae huesos Hair*, los mueve con física (SpringBoneSimulator3D, como el pelo del elfo).
## cadena, rigidez, freno, peso
const CHAINS := {"HairF": [1.20, 0.45, 1.8], "HairS": [0.30, 0.50, 2.6], "HairB": [0.28, 0.50, 2.6]}
## capa: cinco cadenas colgadas del pecho
const CAPE := [0.75, 0.55, 1.5]
const CAPE_SHAPES := [
	["Hips", Vector3(0.07, 0.96, -0.14), Vector3(0.09, 0.60, -0.17), 0.132],
	["Hips", Vector3(-0.07, 0.96, -0.14), Vector3(-0.09, 0.60, -0.17), 0.132],
	["Chest", Vector3(0.0, 1.10, -0.02), Vector3(0.0, 1.38, -0.03), 0.150],
	["Hips", Vector3(0.085, 0.93, -0.03), Vector3(-0.085, 0.93, -0.03), 0.135],
	["Thigh.L", Vector3(0.092, 0.90, -0.02), Vector3(0.122, 0.52, -0.01), 0.100],
	["Thigh.R", Vector3(-0.092, 0.90, -0.02), Vector3(-0.122, 0.52, -0.01), 0.100],
	["Shin.L", Vector3(0.122, 0.52, -0.01), Vector3(0.145, 0.14, -0.04), 0.085],
	["Shin.R", Vector3(-0.122, 0.52, -0.01), Vector3(-0.145, 0.14, -0.04), 0.085],
]
## colisiones en el espacio del esqueleto (Y arriba, mira a +Z): hueso, extremo a, extremo b, radio (armadura incluida)
const SHAPES := [
	["Chest", Vector3(0.065, 1.22, -0.045), Vector3(0.070, 1.42, -0.052), 0.128],
	["Chest", Vector3(-0.065, 1.22, -0.045), Vector3(-0.070, 1.42, -0.052), 0.128],
	["Shoulder.L", Vector3(0.025, 1.47, -0.062), Vector3(0.185, 1.46, -0.060), 0.100],
	["Shoulder.R", Vector3(-0.025, 1.47, -0.062), Vector3(-0.185, 1.46, -0.060), 0.100],
	["Chest", Vector3(0.075, 1.30, 0.030), Vector3(0.080, 1.45, 0.004), 0.085],
	["Chest", Vector3(-0.075, 1.30, 0.030), Vector3(-0.080, 1.45, 0.004), 0.085],
	["Head", Vector3(0.0, 1.690, 0.035), Vector3(0.0, 1.690, 0.035), 0.066],
	["Neck", Vector3(0.0, 1.55, -0.045), Vector3(0.0, 1.68, -0.030), 0.060],
	["Head", Vector3(0.0, 1.80, -0.015), Vector3(0.0, 1.80, -0.015), 0.092],
]

static func setup(model: Node3D, shader: Shader) -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var beard: bool = mi.name.begins_with("knight_beard")
		if not (beard or mi.name.begins_with("knight_hair")):
			continue
		var old: BaseMaterial3D = mi.mesh.surface_get_material(0)
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("albedo_tex", old.albedo_texture)
		m.set_shader_parameter("tint", Color(0.66, 0.68, 0.68) if beard else Color(0.48, 0.50, 0.50))
		m.set_shader_parameter("breeze", 0.0)
		m.set_shader_parameter("sheen", 0.05)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sway(model)

static func sway(model: Node3D) -> SpringBoneSimulator3D:
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty() or _bone(found[0], "HairS", 1, "L") < 0:
		return null
	var skel: Skeleton3D = found[0]
	_drop_baked_tracks(model)
	var sim := SpringBoneSimulator3D.new()
	skel.add_child(sim)
	for s in SHAPES + CAPE_SHAPES:
		_collider(sim, skel, s[0], s[1], s[2], s[3])
	var names := []
	for base in CHAINS:
		for side in ["L", "R"]:
			names.append([base, side])
	sim.set_setting_count(names.size())
	for i in names.size():
		var base: String = names[i][0]
		var n := 1
		while _bone(skel, base, n + 1, names[i][1]) >= 0:
			n += 1
		var first := _bone(skel, base, 1, names[i][1])
		var last := _bone(skel, base, n, names[i][1])
		sim.set_root_bone_name(i, skel.get_bone_name(first))
		sim.set_end_bone_name(i, skel.get_bone_name(last))
		sim.set_extend_end_bone(i, true)
		sim.set_end_bone_direction(i, SkeletonModifier3D.BONE_DIRECTION_FROM_PARENT)
		sim.set_end_bone_length(i, skel.get_bone_rest(last).origin.length())
		sim.set_stiffness(i, CHAINS[base][0])
		sim.set_drag(i, CHAINS[base][1])
		sim.set_gravity(i, CHAINS[base][2])
		sim.set_radius(i, 0.018)
		sim.set_enable_all_child_collisions(i, true)
	_cape(sim, skel, names.size())
	return sim

static func _cape(sim: SpringBoneSimulator3D, skel: Skeleton3D, at: int) -> void:
	var cols := []
	for c in "ABCDE":
		if skel.find_bone("Cape%s1" % c) >= 0:
			cols.append(c)
	sim.set_setting_count(at + cols.size())
	for k in cols.size():
		var i: int = at + k
		var last := skel.find_bone("Cape%s5" % cols[k])
		sim.set_root_bone_name(i, "Cape%s1" % cols[k])
		sim.set_end_bone_name(i, "Cape%s5" % cols[k])
		sim.set_extend_end_bone(i, true)
		sim.set_end_bone_direction(i, SkeletonModifier3D.BONE_DIRECTION_FROM_PARENT)
		sim.set_end_bone_length(i, skel.get_bone_rest(last).origin.length())
		sim.set_stiffness(i, CAPE[0])
		sim.set_drag(i, CAPE[1])
		sim.set_gravity(i, CAPE[2])
		sim.set_radius(i, 0.022)
		sim.set_enable_all_child_collisions(i, true)

static func _bone(skel: Skeleton3D, base: String, k: int, side: String) -> int:
	# al importar, Godot puede cambiar el punto de "HairF1.L" por "_"
	for n in ["%s%d.%s" % [base, k, side], "%s%d_%s" % [base, k, side]]:
		var b := skel.find_bone(n)
		if b >= 0:
			return b
	return -1

static func _collider(sim: SpringBoneSimulator3D, skel: Skeleton3D, bone: String, a: Vector3, b: Vector3, r: float) -> void:
	var idx := skel.find_bone(bone)
	if idx < 0:
		idx = skel.find_bone(bone.replace(".", "_"))
	if idx < 0:
		return
	var inv := skel.get_bone_global_rest(idx).affine_inverse()
	var la := inv * a
	var lb := inv * b
	var col: SpringBoneCollision3D
	if a.distance_to(b) < 0.001:
		var s := SpringBoneCollisionSphere3D.new()
		s.radius = r
		col = s
	else:
		var c := SpringBoneCollisionCapsule3D.new()
		c.radius = r
		c.height = la.distance_to(lb) + 2.0 * r
		col = c
	sim.add_child(col)
	col.bone_name = skel.get_bone_name(idx)
	col.position_offset = (la + lb) * 0.5
	if la.distance_to(lb) > 0.001:
		col.rotation_offset = Quaternion(Vector3.UP, (lb - la).normalized())

static func _drop_baked_tracks(model: Node3D) -> void:
	var capa := model.find_child("knight_cloak", true, false) != null
	# los clips traen el pelo ya horneado (para visores sin física); aquí manda la física
	for ap in model.find_children("*", "AnimationPlayer", true, false):
		for name in ap.get_animation_list():
			var anim: Animation = ap.get_animation(name)
			for t in range(anim.get_track_count() - 1, -1, -1):
				var path := str(anim.track_get_path(t))
				# con capa, el faldón trasero de la sobreveste queda debajo: se deja quieto para que no la atraviese
				if path.contains(":Hair") or path.contains(":Cape") or (capa and path.contains(":TabB")):
					anim.remove_track(t)
