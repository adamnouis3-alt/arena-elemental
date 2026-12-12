## Barba, bigote y cejas del enano (dwarf_rig.gd): material de pelo y física de huesos (SpringBoneSimulator3D).
## Las cadenas y los bultos del cuerpo con los que choca salen de ~/models/pipeline/.../dwarf_warrior/anim/beard_rig.json.
extends RefCounted

## cadena: huesos por cadena
const CHAINS := {"Beard_C": 3, "Beard_L": 3, "Beard_R": 3, "Braid0_": 4, "Braid1_": 4, "Braid2_": 4, "Braid3_": 4, "Moust_L": 2, "Moust_R": 2}
## [hueso, extremo a, extremo b, radio], en coordenadas de Blender
const COLLIDERS := [
	["Chest", [0.07, -0.0878, 0.8], [0.07, -0.0483, 0.97], 0.085],
	["Chest", [-0.07, -0.0879, 0.8], [-0.07, -0.0483, 0.97], 0.085],
	["Chest", [0, -0.0915, 0.84], [0, 0.0026, 1.0], 0.09],
	["Chest", [0.09, -0.029, 1.035], [-0.09, -0.029, 1.035], 0.05],
	["Spine", [0.07, -0.1012, 0.76], [-0.07, -0.1012, 0.76], 0.09],
	["Head", [0, -0.07, 1.175], [0, -0.07, 1.175], 0.085],
	["Neck", [0, 0.01, 1.06], [0, -0.02, 1.12], 0.075]]

## cadena: rigidez, freno, peso, radio
const FEEL := {
	"Beard_": [1.70, 0.45, 0.05, 0.022],
	"Braid": [1.20, 0.34, 0.08, 0.015],
	"Moust_": [3.00, 0.50, 0.02, 0.008],
}

static func setup(model: Node3D, shader: Shader) -> SpringBoneSimulator3D:
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	_materials(model, shader)
	var sim := SpringBoneSimulator3D.new()
	skel.add_child(sim)
	for c in COLLIDERS:
		_collider(sim, skel, c[0], _gd(c[1]), _gd(c[2]), c[3])
	var names: Array = CHAINS.keys()
	sim.set_setting_count(names.size())
	for i in names.size():
		var pre: String = names[i]
		var n := int(CHAINS[pre])
		var feel: Array = FEEL["Braid" if pre.begins_with("Braid") else ("Moust_" if pre.begins_with("Moust") else "Beard_")]
		var last := skel.find_bone(pre + str(n))
		sim.set_root_bone_name(i, pre + "1")
		sim.set_end_bone_name(i, pre + str(n))
		sim.set_extend_end_bone(i, true)
		sim.set_end_bone_direction(i, SkeletonModifier3D.BONE_DIRECTION_FROM_PARENT)
		sim.set_end_bone_length(i, skel.get_bone_rest(last).origin.length())
		sim.set_stiffness(i, feel[0])
		sim.set_drag(i, feel[1])
		sim.set_gravity(i, feel[2])
		sim.set_radius(i, feel[3])
		sim.set_enable_all_child_collisions(i, true)
	return sim

## de coordenadas de Blender (Z arriba) a las de Godot
static func _gd(p: Array) -> Vector3:
	return Vector3(p[0], p[2], -p[1])

static func _collider(sim: SpringBoneSimulator3D, skel: Skeleton3D, bone: String, a: Vector3, b: Vector3, r: float) -> void:
	var idx := skel.find_bone(bone)
	var inv := skel.get_bone_global_rest(idx).affine_inverse()
	var la := inv * a
	var lb := inv * b
	var col: SpringBoneCollision3D
	if la.distance_to(lb) < 0.001:
		var s := SpringBoneCollisionSphere3D.new()
		s.radius = r
		col = s
	else:
		var c := SpringBoneCollisionCapsule3D.new()
		c.radius = r
		c.height = la.distance_to(lb) + 2.0 * r
		col = c
	sim.add_child(col)
	col.bone_name = bone
	col.position_offset = (la + lb) * 0.5
	if la.distance_to(lb) > 0.001:
		col.rotation_offset = Quaternion(Vector3.UP, (lb - la).normalized())

static func _materials(model: Node3D, shader: Shader) -> void:
	for mi: MeshInstance3D in model.find_children("dwarf_beard_*", "MeshInstance3D", true, false):
		if mi.name.contains("cuffs"):
			continue
		var old := mi.mesh.surface_get_material(0) as BaseMaterial3D
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("albedo_tex", old.albedo_texture)
		m.set_shader_parameter("cut", 0.0 if mi.name.contains("solid") else 1.0)
		if mi.name.contains("brows"):
			m.set_shader_parameter("breeze", 0.0)
			m.set_shader_parameter("tint", Color(0.74, 0.68, 0.64))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_surface_override_material(0, m)
