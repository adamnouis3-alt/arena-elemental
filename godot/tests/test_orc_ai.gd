## Orco pálido y goblins con cuerpo de IA (assets/orc_ai, assets/goblin_ai; tools/orc_ai/build_orc.py sobre los esqueletos de
## assets/orc): esqueleto y clips de la referencia, pesos válidos, pies en el suelo, malla de dos caras, el
## ataque no estira la malla, y el juego los elige para cada rol (con el orco viejo de reserva).
extends RefCounted

const CreatureVisual := preload("res://scripts/game/creature_visual.gd")

const MODELS := {
	"res://assets/goblin_ai/goblin_ai.gltf": ["res://assets/orc/orco.gltf", 1.8],
	"res://assets/goblin_ai/goblin_rey_ai.gltf": ["res://assets/orc/orco_jefe.gltf", 1.95],
	"res://assets/orc_ai/orc_pale_ai.gltf": ["res://assets/orc/orco_jefe.gltf", 2.05],
}


func run(h) -> void:
	for path in MODELS:
		var nm: String = path.get_file().get_basename()
		h.ok(ResourceLoader.exists(MODELS[path][0]), "%s: the old orc stays as the fallback" % nm)
		var ps := load(path) as PackedScene
		h.ok(ps != null, "%s loads" % nm)
		if ps == null:
			continue
		var root := ps.instantiate() as Node3D
		h.tree.root.add_child(root)
		var skel := root.find_child("Skeleton3D", true, false) as Skeleton3D
		var ap := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
		h.ok(skel != null and skel.get_bone_count() == 17, "%s: the 17-bone orc skeleton" % nm)
		h.ok(ap != null and ap.has_animation("Idle") and ap.has_animation("March") and ap.has_animation("Attack"), "%s: Idle, March, Attack" % nm)
		var hide: MeshInstance3D = null
		for c in skel.get_children():
			if c is MeshInstance3D and String(c.name).ends_with("_Hide"):
				hide = c
			h.ok(not String(c.name).ends_with("_Details"), "%s: the old details mesh is gone (%s)" % [nm, c.name])
		h.ok(hide != null and hide.mesh != null and hide.skin != null, "%s: skinned _Hide mesh" % nm)
		if hide == null or hide.mesh == null or hide.skin == null:
			root.free()
			continue
		var bb := hide.mesh.get_aabb()
		var tall: float = MODELS[path][1]
		h.ok(absf(bb.position.y) < 0.03 and absf(bb.end.y - tall) < 0.03, "%s: feet on the ground, %.2f m tall (%.2f..%.2f)" % [nm, tall, bb.position.y, bb.end.y])
		var mat := hide.mesh.surface_get_material(0) as BaseMaterial3D
		h.ok(mat != null and mat.resource_name == "Orc_AI" and mat.albedo_texture != null, "%s: textured Orc_AI material" % nm)
		h.ok(mat != null and mat.cull_mode == BaseMaterial3D.CULL_DISABLED, "%s: double-sided (TRELLIS shells are open)" % nm)
		var arr := hide.mesh.surface_get_arrays(0)
		var V: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var B: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var W: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var bad := 0
		for i in V.size():
			if absf(W[i * 4] + W[i * 4 + 1] + W[i * 4 + 2] + W[i * 4 + 3] - 1.0) > 0.01:
				bad += 1
		h.eq(bad, 0, "%s: weights sum to 1 on all %d vertices" % [nm, V.size()])
		# the attack pose, skinned on the CPU: the raised arm keeps its length (a forearm left on the chest
		# would stretch into a long sheet) and nothing flies off
		ap.play("Attack")
		ap.seek(0.35, true)
		var bind := []
		for bi in hide.skin.get_bind_count():
			var bone := skel.find_bone(hide.skin.get_bind_name(bi)) if hide.skin.get_bind_name(bi) != "" else hide.skin.get_bind_bone(bi)
			bind.append(skel.get_bone_global_pose(bone) * hide.skin.get_bind_pose(bi))
		var far := 0.0
		var stretched := 0
		var F: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var P := PackedVector3Array()
		P.resize(V.size())
		for i in V.size():
			var p := Vector3.ZERO
			for j in 4:
				p += (bind[B[i * 4 + j]] * V[i]) * W[i * 4 + j]
			P[i] = p
			far = maxf(far, Vector2(p.x, p.z).length())
		for t in range(0, F.size(), 3):
			for e in 3:
				var a := F[t + e]
				var b := F[t + (e + 1) % 3]
				if P[a].distance_to(P[b]) > 3.0 * V[a].distance_to(V[b]) + 0.04:
					stretched += 1
		h.ok(far < 1.0, "%s: attack pose stays within reach (%.2f m)" % [nm, far])
		h.ok(stretched < 60, "%s: no edge stretched 3x in the attack (%d)" % [nm, stretched])
		root.free()
	# the game picks them per role: only the orc warlord is AI; goblins all are
	h.eq(CreatureVisual.civ_model_path("orco", "exp"), "res://assets/orc/orco.gltf", "common orcs: their own model")
	h.eq(CreatureVisual.civ_model_path("orco", "gue"), "res://assets/orc/orco_jefe.gltf", "orc warriors: the big orc")
	h.eq(CreatureVisual.civ_model_path("orco", "rey"), "res://assets/orc_ai/orc_pale_ai.gltf", "orc warlord: pale AI body")
	for k in ["orco_rey", "gob_gue", "gob_arq", "gob_esc", "gob_rey"]:
		var v = CreatureVisual.new()
		h.tree.root.add_child(v)
		v.setup(k)
		h.ok(v.rig and v.anim_player != null, "%s: rigged with its clips" % k)
		var want := "res://assets/orc_ai/" if k.begins_with("orco") else "res://assets/goblin_ai/"
		h.ok(String(v.model_path).begins_with(want), "%s: AI model (%s)" % [k, v.model_path])
		if k.begins_with("gob"):
			var m := v.get_child(v.get_child_count() - 1) as Node3D
			h.ok(m.scale.x < 0.95, "%s: goblin size (%.2f)" % [k, m.scale.x])
		var o := {"id": "t", "kind": k, "hp": 10, "max": 10}
		v.anim(o, 3.0, 0.0, 0.05)
		h.ok(String(v.anim_player.current_animation) in ["ual/walk", "ual/jog"], "%s: walks when moving (%s)" % [k, v.anim_player.current_animation])
		v.free()
	h.finished = true
