## Elfos con cuerpo de IA (assets/elf_ai, hechos con build_elf.py sobre los esqueletos de assets/elf):
## esqueleto y clips de la referencia, pesos válidos, pies en el suelo, malla de dos caras, y que el
## ataque (el clip más brusco) no estire la malla. Headless: el skinning se calcula aquí en CPU.
extends RefCounted

const CreatureVisual := preload("res://scripts/game/creature_visual.gd")
const CLIPS := ["idle", "walk", "jog", "sprint", "sword_idle", "sword_a", "sword_b", "sword_c", "sword_attack", "block", "hit", "death", "look", "talk", "fold"]

const MODELS := {
	"res://assets/elf_ai/elf_ai.gltf": "res://assets/elf/elf.gltf",
	"res://assets/elf_ai/elf_archer_ai.gltf": "res://assets/elf/elf_archer.gltf",
	"res://assets/elf_ai/delfo_ai.gltf": "res://assets/elf/elf.gltf",
	"res://assets/elf_ai/delfo_archer_ai.gltf": "res://assets/elf/elf_archer.gltf",
}


func run(h) -> void:
	for path in MODELS:
		var nm: String = path.get_file().get_basename()
		h.ok(ResourceLoader.exists(MODELS[path]), "%s: the old elf stays as the fallback" % nm)
		var ps := load(path) as PackedScene
		h.ok(ps != null, "%s loads" % nm)
		if ps == null:
			continue
		var root := ps.instantiate() as Node3D
		h.tree.root.add_child(root)
		var skel := root.find_child("Skeleton3D", true, false) as Skeleton3D
		var ap := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
		h.ok(skel != null and skel.get_bone_count() == 19, "%s: the 19-bone elf skeleton" % nm)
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
		h.ok(absf(bb.position.y) < 0.03 and bb.end.y > 1.8 and bb.end.y < 2.05, "%s: feet on the ground, elf height (%.2f..%.2f)" % [nm, bb.position.y, bb.end.y])
		h.eq(hide.mesh.get_surface_count(), 2, "%s: body + face projected from the reference (project_face.py)" % nm)
		var fmat := hide.mesh.surface_get_material(1) as BaseMaterial3D if hide.mesh.get_surface_count() > 1 else null
		h.ok(fmat != null and fmat.resource_name == "Elf_AI_Face" and fmat.albedo_texture != null and fmat.albedo_texture.get_width() >= 500, "%s: sharp face texture (%s)" % [nm, fmat.resource_name if fmat else "-"])
		var mat := hide.mesh.surface_get_material(0) as BaseMaterial3D
		h.ok(mat != null and mat.cull_mode == BaseMaterial3D.CULL_DISABLED, "%s: double-sided (TRELLIS shells are open)" % nm)
		var arr := hide.mesh.surface_get_arrays(0)
		var V: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var B: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var W: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var bad := 0
		for i in V.size():
			var s := W[i * 4] + W[i * 4 + 1] + W[i * 4 + 2] + W[i * 4 + 3]
			if absf(s - 1.0) > 0.01:
				bad += 1
		h.eq(bad, 0, "%s: weights sum to 1 on all %d vertices" % [nm, V.size()])
		# the attack pose, skinned on the CPU: nothing flies off (an arm weight on a coat would)
		ap.play("Attack")
		ap.seek(0.35, true)
		var bind := []
		for bi in hide.skin.get_bind_count():
			var bone := skel.find_bone(hide.skin.get_bind_name(bi)) if hide.skin.get_bind_name(bi) != "" else hide.skin.get_bind_bone(bi)
			bind.append(skel.get_bone_global_pose(bone) * hide.skin.get_bind_pose(bi))
		var far := 0.0
		for i in range(0, V.size(), 3):
			var p := Vector3.ZERO
			for j in 4:
				p += (bind[B[i * 4 + j]] * V[i]) * W[i * 4 + j]
			far = maxf(far, Vector2(p.x, p.z).length())
		h.ok(far < 0.8, "%s: attack pose stays within reach (%.2f m)" % [nm, far])
		root.free()
		var lib := load(path.get_basename() + "_clips.res") as AnimationLibrary
		h.ok(lib != null, "%s: baked UAL clips" % nm)
		if lib:
			for c in CLIPS:
				h.ok(lib.has_animation(c), "%s: clip %s" % [nm, c])
	_motion(h)
	_foes(h)
	_vrm(h)
	h.finished = true


## Elfos de VRoid (elf_vrm.gd), con el VRM del héroe en su lugar: modelo, clips del héroe, espada o arco.
func _vrm(h) -> void:
	var EV = load("res://scripts/game/elf_vrm.gd")
	h.eq(EV.path("elfo", "gue") if not ResourceLoader.exists("res://assets/elf_vrm/elfo.vrm") else "", "", "no elf VRM yet: the glTF elves stay")
	EV.override_path = "res://assets/heroe/heroe.vrm"
	for k in ["elfo_gue", "delfo_arq"]:
		var v = CreatureVisual.new()
		h.tree.root.add_child(v)
		v.setup(k)
		h.ok(v.find_child("ElfVRM", true, false) != null and v.rig, "%s: VRM body" % k)
		h.ok(v.has_meta("elf_ual") and v.anim_player.has_animation("ual/walk"), "%s: the hero's clips" % k)
		var o := {"id": "t", "kind": k, "hp": 10, "max": 10}
		v.anim(o, 1.4, 0.0, 0.05)
		h.eq(String(v.anim_player.current_animation), "ual/walk", "%s: walks" % k)
		if k.ends_with("_gue"):
			h.ok(v.sword != null and String(v.sword.get_parent().get("bone_name")) == "LeftHand", "%s: elven blade in the swinging hand" % k)
			o.atk = 10.0
			v.anim(o, 0.0, 0.0, 0.05)
			h.ok(String(v.anim_player.current_animation).begins_with("ual/sword"), "%s: swings (%s)" % [k, v.anim_player.current_animation])
		else:
			h.ok(v.find_child("Bow", true, false) != null, "%s: carries a bow" % k)
		var top := 0.0
		for mi in v.find_children("*", "MeshInstance3D", true, false):
			if mi.get_parent() is Skeleton3D:
				top = maxf(top, (mi as MeshInstance3D).get_aabb().end.y * (v.find_child("ElfVRM", true, false) as Node3D).scale.y)
		h.ok(top > 1.7 and top < 2.0, "%s: elf height (%.2f m)" % [k, top])
		v.free()
	EV.override_path = ""


## En el juego: el paso sigue a la velocidad, los tajos se alternan, el golpe recibido hace retroceder.
func _motion(h) -> void:
	for k in ["elfo_gue", "elfo_arq", "delfo_gue", "delfo_arq"]:
		var v = CreatureVisual.new()
		h.tree.root.add_child(v)
		v.setup(k)
		h.ok(v.has_meta("elf_ual"), "%s: AI elf drives the UAL clips" % k)
		var o := {"id": "t", "kind": k, "hp": 10, "max": 10}
		var cur := func() -> String: return String(v.anim_player.current_animation)
		for st in [[0.0, "ual/idle"], [1.4, "ual/walk"], [3.5, "ual/jog"], [6.5, "ual/sprint"]]:
			v.anim(o, st[0], 0.0, 0.05)
			h.eq(cur.call(), st[1], "%s: %.1f m/s → %s" % [k, st[0], st[1]])
		if k.ends_with("_gue"):
			var seen := {}
			for i in 3:
				o.atk = 10.0 + i * 5.0 # el enfriamiento salta: nuevo golpe
				v.anim(o, 0.0, 0.0, 0.05)
				seen[cur.call()] = true
				for j in 20:
					v.anim(o, 0.0, 0.0, 0.05)
			h.eq(seen.size(), 3, "%s: three different swings in a row" % k)
			o.flash = 1.0
			v.anim(o, 0.0, 0.0, 0.05)
			h.eq(cur.call(), "ual/hit", "%s: flinches when hit" % k)
			o.flash = 0.0
			for j in 20:
				v.anim(o, 0.0, 0.0, 0.05)
			h.eq(cur.call(), "ual/sword_idle", "%s: on guard after a fight" % k)
		v.free()


## Orcos y goblins: los mismos clips de combate (bake_elf_clips.gd -- models=...), tajos al atacar.
func _foes(h) -> void:
	for k in ["orco_gue", "orco_rey", "orco_jefe", "gob_gue", "gob_rey"]:
		var v = CreatureVisual.new()
		h.tree.root.add_child(v)
		v.setup(k)
		h.ok(v.has_meta("elf_ual") and v.anim_player.has_animation("ual/sword_a"), "%s: UAL fighting clips" % k)
		var o := {"id": "t", "kind": k, "hp": 10, "max": 10}
		v.anim(o, 1.4, 0.0, 0.05)
		h.eq(String(v.anim_player.current_animation), "ual/walk", "%s: walks" % k)
		o.atk = 10.0
		v.anim(o, 0.0, 0.0, 0.05)
		h.ok(String(v.anim_player.current_animation).begins_with("ual/sword"), "%s: swings (%s)" % [k, v.anim_player.current_animation])
		v.free()
