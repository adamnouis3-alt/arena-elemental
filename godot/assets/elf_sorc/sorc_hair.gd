extends RefCounted
## Pone en marcha el pelo de la hechicera cargada: sombreado propio y física de huesos (SpringBoneSimulator3D).
## Uso: preload("sorc_hair.gd").setup(nodo_del_modelo)

const SHADER := preload("sorc_hair.gdshader")
## cadena, rigidez, freno, peso
const CHAINS := {"HairF": [2.60, 0.45, 0.45], "HairS": [0.60, 0.42, 1.25], "HairB": [0.55, 0.40, 1.25]}
const BONES_PER := {"HairF": 4, "HairS": 4, "HairB": 4}
## colisiones en el espacio del esqueleto (Y arriba, la hechicera mira a +Z): hueso, extremo a, extremo b, radio
const SHAPES := [
	["Chest", Vector3(0.065, 1.220, 0.015), Vector3(0.070, 1.440, 0.008), 0.100],
	["Chest", Vector3(-0.065, 1.220, 0.015), Vector3(-0.070, 1.440, 0.008), 0.100],
	["Shoulder.L", Vector3(0.025, 1.495, -0.020), Vector3(0.175, 1.490, -0.030), 0.096],
	["Shoulder.R", Vector3(-0.025, 1.495, -0.020), Vector3(-0.175, 1.490, -0.030), 0.096],
	["Chest", Vector3(0.070, 1.380, 0.065), Vector3(0.060, 1.470, 0.040), 0.062],
	["Chest", Vector3(-0.070, 1.380, 0.065), Vector3(-0.060, 1.470, 0.040), 0.062],
	["Head", Vector3(0.000, 1.695, 0.055), Vector3(0.000, 1.695, 0.055), 0.060],
	["Neck", Vector3(0.000, 1.550, -0.022), Vector3(0.000, 1.680, -0.006), 0.054],
	["Head", Vector3(0.000, 1.800, 0.006), Vector3(0.000, 1.800, 0.006), 0.088],
]

# los pelos no proyectan sombra: sobre la cara salían rayas duras
static func no_shadows(m: Node) -> void:
	for mi: MeshInstance3D in m.find_children("sorc_hair*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func setup(model: Node3D) -> SpringBoneSimulator3D:
	no_shadows(model)
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	_material(model)
	_drop_baked_tracks(model)
	var sim := SpringBoneSimulator3D.new()
	skel.add_child(sim)
	# con armadura el torso abulta más
	var pad := 0.0 if model.find_children("sorc_robe*", "MeshInstance3D", true, false).is_empty() else 0.022
	for s in SHAPES:
		var r: float = s[3] + (pad if s[0] == "Chest" or s[0].begins_with("Shoulder") else 0.0)
		_collider(sim, skel, s[0], s[1], s[2], r)
	var names := []
	for base in CHAINS:
		for side in ["L", "R"]:
			names.append([base, side])
	sim.set_setting_count(names.size())
	for i in names.size():
		var base: String = names[i][0]
		var n: int = BONES_PER[base]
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
	return sim

static func _bone(skel: Skeleton3D, base: String, k: int, side: String) -> int:
	# al importar, Godot puede cambiar el punto de "HairF1.L" por "_"
	for n in ["%s%d.%s" % [base, k, side], "%s%d_%s" % [base, k, side]]:
		var b := skel.find_bone(n)
		if b >= 0:
			return b
	push_error("falta el hueso %s%d %s" % [base, k, side])
	return 0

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

static func _material(model: Node3D) -> void:
	# la capa de raíces, del mismo tono que las tiras y sin brillo (si no, hace una raya blanca en la frente)
	for mi in model.find_children("sorc_scalp*", "MeshInstance3D", true, false):
		var s := ShaderMaterial.new()                      # misma luz que las tiras: sin raya oscura en la frente
		s.shader = load("res://assets/elf_sorc/sorc_hair.gdshader")
		s.set_shader_parameter("albedo_tex", (mi.mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture)
		s.set_shader_parameter("sheen", 0.0)
		s.set_shader_parameter("roots_end", 0.0)
		s.set_shader_parameter("breeze", 0.0)
		s.render_priority = -1
		mi.set_surface_override_material(0, s)
	for mi in model.find_children("sorc_hair*", "MeshInstance3D", true, false):
		var old := mi.mesh.surface_get_material(0) as BaseMaterial3D
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("albedo_tex", _sharp(old.albedo_texture))
		mi.set_surface_override_material(0, m)

static var _sharp_cache := {} # una copia por textura: con muchos elfos no se rehace en cada uno

static func _sharp(tex: Texture2D) -> Texture2D:
	if _sharp_cache.has(tex):
		return _sharp_cache[tex]
	var out := _sharp_build(tex)
	_sharp_cache[tex] = out
	return out

static func _sharp_build(tex: Texture2D) -> Texture2D:
	# el aspecto aprobado es sin mipmaps (mechones finos y brillantes); al importar el glb Godot los crea, así que se quitan
	var img := tex.get_image()
	if img == null or not img.has_mipmaps():
		return tex
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	return ImageTexture.create_from_image(img)

static func _drop_baked_tracks(model: Node3D) -> void:
	# los clips traen el pelo ya horneado (para visores sin física); aquí manda la física
	for ap in model.find_children("*", "AnimationPlayer", true, false):
		for name in ap.get_animation_list():
			var anim: Animation = ap.get_animation(name)
			for t in range(anim.get_track_count() - 1, -1, -1):
				var path := str(anim.track_get_path(t))
				if path.contains(":Hair"):
					anim.remove_track(t)
