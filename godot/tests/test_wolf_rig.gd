## Lobo nuevo (wolf_rig.gd, assets/lobo/lobo.glb): modelo, tamaño, clips por estado, muerte, pelajes. Headless.
extends RefCounted

const CreatureVisual := preload("res://scripts/game/creature_visual.gd")
const WolfRig := preload("res://scripts/game/wolf_rig.gd")
const DT := 1.0 / 30.0


func run(h) -> void:
	h.ok(WolfRig.available(), "lobo.glb present")
	var v = CreatureVisual.new()
	h.tree.root.add_child(v)
	v.setup("lobo")
	h.ok(v.has_meta("wolf_glb") and v.wolf and not v.wild, "lobo: skinned GLB wolf (not the jointed one)")
	h.ok(v.find_child("LoboGLB", false, false) != null, "model under the visual")
	h.eq(v.fur.size(), 0, "no shell fur / noise look (wolf_look.gd) on the new wolf")
	var s: Dictionary = v.get_meta("wolf_glb")
	var ap: AnimationPlayer = s.ap
	for c in ["idle", "walk", "trot", "run", "turn_left", "turn_right", "bite", "hit", "howl", "death"]:
		h.ok(ap.has_animation(c), "clip " + c)
	h.ok(v.mats.size() >= 1, "own materials for the hit flash")
	var fur := v.find_child("wolf_fur", true, false) as MeshInstance3D
	h.ok(fur != null and fur.visibility_range_end > 0.0, "fur tufts fade with distance")
	# tamaño: patas en el suelo, hocico hacia +z, largo como el lobo de antes
	var mn := Vector3(INF, INF, INF)
	var mx := -mn
	for mi in v.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).get_aabb()
		var xf: Transform3D = v.global_transform.affine_inverse() * (mi as MeshInstance3D).global_transform
		for i in 8:
			var p: Vector3 = xf * b.get_endpoint(i)
			mn = mn.min(p)
			mx = mx.max(p)
	h.ok(absf(mn.y) < 0.05, "paws at y≈0 (%.3f)" % mn.y)
	h.ok(mx.z - mn.z > 2.2 and mx.z - mn.z < 2.7, "length like the old wolf (%.2f)" % (mx.z - mn.z))
	# estados → clips
	var o := {"id": "w", "kind": "lobo", "hp": 50, "max": 55, "pose": 0, "wob": 0.0, "atk": 0.0, "flash": 0.0}
	var cur := func() -> String: return String(s.cur)
	for st in [[0.0, "idle"], [1.2, "walk"], [4.0, "trot"], [9.0, "run"]]:
		for i in 3:
			v.anim(o, st[0], 0.0, DT)
		h.eq(cur.call(), st[1], "%.1f m/s → %s" % [st[0], st[1]])
	v.anim(o, 9.0, 0.0, DT)
	h.ok(ap.speed_scale > 0.6 and ap.speed_scale < 1.6, "run playback follows the speed (%.2f)" % ap.speed_scale)
	o.atk = 1.1 # cooldown jumps back up: a bite landed
	v.anim(o, 0.0, 0.0, DT)
	h.eq(cur.call(), "bite", "attack → bite")
	h.ok(ap.current_animation_position < 0.33, "the bite starts before the snap (%.2f s)" % ap.current_animation_position)
	for i in 30:
		o.atk = maxf(0.0, float(o.atk) - DT)
		v.anim(o, 0.0, 0.0, DT)
	h.eq(cur.call(), "idle", "back to idle after the bite")
	o.flash = 1.0
	v.anim(o, 0.0, 0.0, DT)
	h.eq(cur.call(), "hit", "flash → hit")
	o.flash = 0.0
	for i in 20:
		v.anim(o, 0.0, 0.0, DT)
	o.pose = 4
	v.anim(o, 0.0, 0.0, DT)
	h.eq(cur.call(), "howl", "pose 4 → howl")
	o.pose = 0
	for i in 15:
		v.rotation.y += 0.05
		v.anim(o, 0.0, 0.0, DT)
	h.eq(cur.call(), "turn_left", "turning on the spot → turn_left")
	WolfRig.die(v)
	for i in 80:
		v.anim(o, 0.0, 0.0, DT)
	h.ok(cur.call() == "death" and ap.current_animation_position > 1.8 or not ap.is_playing(), "death plays out and stays down")
	v.set_flash(1.0, "#ff0000")
	h.ok((v.mats[0] as StandardMaterial3D).emission_enabled, "hit flash on the wolf's material")
	v.set_flash(0.0, "#ff0000")
	v.free()
	# pelajes: tinte por individuo, sin capa encima
	var tints := {}
	for i in 24:
		var w = CreatureVisual.new()
		h.tree.root.add_child(w)
		w.setup("lobo")
		w.anim({"id": "p%d" % i, "kind": "lobo", "hp": 1, "max": 1, "pose": 0, "wob": 0.0}, 0.0, 0.0, DT)
		tints[(w.mats[0] as StandardMaterial3D).albedo_color.to_html()] = true
		var over := false
		for mi in w.find_children("*", "MeshInstance3D", true, false):
			over = over or (mi as MeshInstance3D).material_overlay != null
		h.ok(not over, "no coat-pattern overlay (%d)" % i)
		w.free()
	h.ok(tints.size() >= 2, "coats differ between wolves (%d tints)" % tints.size())
	# el Lobo Alfa: el mismo lobo en su grupo 2.6×, con las runas de hielo
	var a = CreatureVisual.new()
	h.tree.root.add_child(a)
	a.setup("alfa")
	h.ok(a.has_meta("wolf_glb") and a.body != null and a.body.scale.is_equal_approx(Vector3.ONE * 2.6), "alfa: new wolf in the 2.6x body")
	h.eq(a.spines.size(), 5, "alfa: five ice spines")
	a.free()
	# montura: anim sin id ni golpe no falla
	var m = CreatureVisual.new()
	h.tree.root.add_child(m)
	m.setup("lobo")
	m.anim({"wob": 0.0, "pose": 0}, 12.0, 0.0, DT)
	m.air_pose()
	h.eq(String(m.get_meta("wolf_glb").cur), "run", "ridden wolf gallops")
	m.free()
	h.finished = true
