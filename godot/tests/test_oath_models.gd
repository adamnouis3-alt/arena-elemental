## Oathless port (user request): weapon models (oath_weapons.gd) for the player and NPCs with the old meshes as
## fallback, the human townsfolk and guards of the Salón de la Colina (oath_skins.gd, town_folk.gd) and the
## wild horse (oath_horse.gd, horses.gd): kinds appended at the END of KINDS, models build, herds on the
## grassland, flee, taming and riding.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const OW := preload("res://scripts/game/oath_weapons.gd")
const OS_ := preload("res://scripts/game/oath_skins.gd")
const OH := preload("res://scripts/game/oath_horse.gd")
const OKinds := preload("res://scripts/data/oath_kinds.gd")
const HM := preload("res://scripts/game/hero_model.gd")
const MM := preload("res://scripts/game/mob_models.gd")
const HMESH := preload("res://scripts/game/horse_mesh.gd")
const HAIR := preload("res://scripts/game/horse_hair.gd")
const CV := preload("res://scripts/game/creature_visual.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Pets := preload("res://scripts/sim/pets.gd")
const TF := preload("res://scripts/sim/town_folk.gd")
const Horses := preload("res://scripts/sim/horses.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const CivsGen := preload("res://scripts/world/civs_gen.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const DT := 1.0 / 60.0
## KINDS before the Oathless port (network indices): must never move
const OLD_KINDS := ["golem", "lobo", "jabali", "espectro", "titan", "alfa", "ciervo", "oso", "arana", "escorpion", "wyvern",
	"gob_gue", "gob_exp", "gob_arq", "gob_cha", "gob_esc", "gob_rey", "orco", "orco_jefe", "orco_gue", "orco_exp", "orco_arq",
	"orco_cha", "orco_esc", "orco_rey", "elfo_gue", "elfo_exp", "elfo_arq", "elfo_cha", "elfo_esc", "elfo_rey", "delfo_gue",
	"delfo_exp", "delfo_arq", "delfo_cha", "delfo_esc", "delfo_rey", "enano_gue", "enano_exp", "enano_arq", "enano_cha",
	"enano_esc", "enano_rey", "caballero_espectral"]


func run(h) -> void:
	_kinds(h)
	_weapons(h)
	_npc_weapons(h)
	_humans(h)
	_town(h)
	_horse_model(h)
	_herds(h)
	_flee(h)
	_tame_ride(h)
	h.finished = true


func _kinds(h) -> void:
	var K: Array = Ref.t("KINDS")
	var same := true
	for i in OLD_KINDS.size():
		if i >= K.size() or K[i] != OLD_KINDS[i]:
			same = false
	h.ok(same, "old KINDS keep their indices")
	var first: int = K.find(OKinds.ORDER[0])
	h.ok(first >= OLD_KINDS.size(), "Oathless kinds after the old ones (%d)" % first)
	for i in OKinds.ORDER.size():
		h.eq(K.find(OKinds.ORDER[i]), first + i, "%s appended in order" % OKinds.ORDER[i])
	h.ok(first + OKinds.ORDER.size() <= K.size(), "Oathless kinds appended at the end (later kinds only after them)")
	h.eq(String(Ref.mob("guardia_colina").n), "Guardia de la colina", "Spanish name of the guard")
	h.eq(String(Ref.mob("aldeano_colina").n), "Aldeano de la colina", "Spanish name of the villager")
	h.eq(String(Ref.mob("caballo").n), "Caballo", "Spanish name of the horse")
	h.ok(not Ref.tame("caballo").is_empty(), "the horse is tamable")
	var fastest := true
	for k in Ref.t("MOUNT"):
		if k != "caballo" and (float(Ref.mount(k).spd) >= float(Ref.mount("caballo").spd) or float(Ref.mount(k).run) >= float(Ref.mount("caballo").run)):
			fastest = false
	h.ok(fastest, "the horse is the fastest mount")


func _aabb(n: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var xf := n.global_transform.affine_inverse() * m.global_transform if n.is_inside_tree() else _rel(n, m)
		var b := xf * m.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


func _rel(root: Node3D, n: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var c: Node = n
	while c != null and c != root:
		xf = (c as Node3D).transform * xf
		c = c.get_parent()
	return xf


func _weapons(h) -> void:
	var wp: Dictionary = Ref.t("WPN")
	for id in wp:
		var t: String = wp[id].t
		var g := HM.w_mesh(id)
		if int(wp[id].get("flail", 0)) == 1: # the shadow flail keeps its own chain model (flail_chain.gd)
			h.ok(g.has_meta("flail") and not g.has_meta("oath"), "%s: own flail model" % id)
			g.free()
			continue
		if not OW.BY_TYPE.has(t): # fists, bows... keep their own builders
			h.ok(not g.has_meta("oath"), "%s: no Oathless model" % id)
			g.free()
			continue
		var mm := OW.model_for(id)
		h.ok(not mm.is_empty(), "%s maps to an Oathless model" % id)
		h.ok(g.has_meta("oath") and g.get_meta("oath") == mm[0], "%s → %s" % [id, mm[0] if not mm.is_empty() else "?"])
		var blade := g.get_node_or_null("Blade") as MeshInstance3D
		h.ok(blade != null and blade.mesh.get_surface_count() >= 2, "%s: one mesh with several materials" % id)
		if blade == null:
			g.free()
			continue
		var bb := blade.mesh.get_aabb()
		h.ok(bb.position.y < 0.0 and bb.end.y > 0.2, "%s: grip at the origin, pointing +Y" % id)
		var len_ok := {"daga": [0.3, 0.5], "katana": [0.75, 1.0], "espada": [0.72, 0.95], "mandoble": [1.05, 1.35],
			"hacha": [0.6, 0.85], "lanza": [1.1, 1.4]}
		var r: Array = len_ok[t]
		h.ok(bb.end.y > r[0] and bb.end.y < r[1], "%s: tip at a sane height (%.2f)" % [id, bb.end.y])
		h.ok(bb.size.x < 0.6 and bb.size.z < 0.2, "%s: sane width / thickness (%.2f, %.2f)" % [id, bb.size.x, bb.size.z])
		if String(wp[id].get("glow", "")) != "":
			var glows := false
			for i in blade.mesh.get_surface_count():
				var m := blade.mesh.surface_get_material(i) as StandardMaterial3D
				if m and m.emission_enabled and m.emission.is_equal_approx(Color(wp[id].glow)):
					glows = true
			h.ok(glows, "%s keeps its %s glow" % [id, wp[id].glow])
		g.free()
	# fallback: the old builder
	OW.enabled = false
	var old := HM.w_mesh("katana")
	h.ok(not old.has_meta("oath") and MM.part_count(old) > 3, "OathWeapons off: the old katana mesh")
	old.free()
	OW.enabled = true
	h.ok(OW.build("Unknown thing", 1.0) == null, "unknown model → null (caller keeps its mesh)")
	for m in OW.MODELS:
		var n := OW.build(m, 0.8)
		h.ok(n != null and (n.get_child(0) as MeshInstance3D).mesh.get_surface_count() > 0, "model %s builds" % m)
		n.free()
	# hero gear swap still works
	var hm = HM.new()
	var root: Node3D = hm.build()
	hm.set_gear("hacha", null, "arma")
	h.ok(hm.w_hand != null and hm.w_hand.has_meta("oath") and hm.w_back.has_meta("oath"), "hero holds and carries the Oathless axe")
	hm.set_gear("daga", null, "arma")
	h.ok(hm.w_hand_l != null and hm.w_hand_l.has_meta("oath"), "twin daggers in both hands")
	root.free()


func _has_oath(n: Node) -> bool:
	for c in n.find_children("Oath_*", "Node3D", true, false):
		return true
	return false


func _npc_weapons(h) -> void:
	for k in ["elfo_gue", "enano_gue", "enano_esc", "orco_rey", "gob_gue", "caballero_espectral", "orco"]:
		var m := MM.build(k, {"lvl": 1})
		h.ok(_has_oath(m), "%s carries an Oathless weapon" % k)
		m.free()
	OW.enabled = false
	var m2 := MM.build("elfo_gue", {"lvl": 1})
	h.ok(not _has_oath(m2) and m2.find_child("Blade", true, false) != null, "fallback: the old NPC blade")
	m2.free()
	OW.enabled = true


func _humans(h) -> void:
	for k in OS_.LOOKS:
		h.ok(not Ref.mob(k).is_empty(), "%s is a MOB kind" % k)
		var m := MM.build(k, {"lvl": 30})
		var ex: Dictionary = m.get_meta("extra")
		h.eq((m.get_meta("legs") as Array).size(), 2, "%s: two legs" % k)
		h.ok(ex.has("aR") and ex.has("aL") and ex.has("torso") and ex.has("head") and ex.has("role"), "%s: civBody pivots" % k)
		h.ok(MM.part_count(m) >= 15, "%s: dressed (%d parts)" % [k, MM.part_count(m)])
		h.ok((m.get_meta("mats") as Array).size() >= 6, "%s: own flash materials" % k)
		var wpn := m.find_child("Oath_Spear", true, false)
		var has_spear := wpn != null
		if wpn:
			wpn.get_parent().remove_child(wpn)
			wpn.free()
		var bb := _aabb(m)
		h.ok(bb.end.y > 1.65 and bb.end.y < 2.1 and bb.position.y > -0.05, "%s: human height (%.2f)" % [k, bb.end.y])
		if k == "guardia_colina":
			h.ok(m.find_child("Shield", true, false) != null and has_spear, "guard: spear and round shield")
		m.free()
		var v = CV.new()
		v.setup(k)
		var o := {"id": "t1", "kind": k, "lvl": 30, "wob": 0.0, "pose": 0, "sw": 0.0, "pos": Vector3.ZERO}
		var aR: Node3D = (v.get_meta("mm_extra") as Dictionary).aR
		var r0 := aR.rotation.x
		for i in 20:
			v.anim(o, 2.0, i * 0.1, 0.1)
		h.ok(v.legs.size() == 2 and absf(v.legs[0].rotation.x) > 0.01, "%s: legs swing when walking" % k)
		o.sw = 0.5
		for i in 10:
			v.anim(o, 0.0, 3.0 + i * 0.1, 0.1)
		h.ok(aR.rotation.x < r0 - 1.0, "%s: the arm swings up to strike" % k)
		v.free()


func _town(h) -> void:
	for k in TF.KINDS:
		h.ok(OS_.is_human(k) and Ref.mob(k).get("human", "") == "folk", "townsfolk %s is a human villager" % k)
	var w = World.new(World.WORLD_SEED, true)
	CivsGen.generate(w)
	Landmarks.place(w)
	var L: Dictionary = Landmarks.town(w)
	if L.is_empty():
		h.ok(false, "town placed")
		return
	var posts: Array = TF.guard_posts(L)
	h.eq(posts.size(), TF.GUARD_POSTS.size(), "guard posts on the town floor")
	w.spawning = true
	var hall: Vector2 = L.hall
	w.P.pos = Vector3(hall.x, Landmarks.walk_floor(L, hall.x, hall.y), hall.y)
	var folk: Array = TF.fill(w, L)
	h.ok(folk.size() == TF.COUNT and folk.all(func(o): return OS_.is_human(o.kind)), "the town spawns human townsfolk")
	var guards: Array = TF.fill_guards(w, L)
	h.eq(guards.size(), posts.size(), "one guard per post")
	h.eq(TF.fill_guards(w, L).size(), 0, "posts already manned")
	h.ok(guards.all(func(o): return o.kind == (TF.KNIGHT_KIND if int(o.hill_guard) == TF.KNIGHT_POST else TF.GUARD_KIND) and not o.get("folk", false)), "guards are guardia_colina (and the knight captain), not folk")
	# a guard pushed off its post walks back; nobody attacks the player
	var g0: Dictionary = guards[0]
	g0.pos += Vector3(3.0, 0, 0)
	g0.pos.y = w.ground_at(g0.pos.x, g0.pos.z, g0.pos.y + 0.5)
	var php: float = w.P.hp
	for i in 900:
		TF.guard_tick(w, L, DT)
		Mobs.update_mobs(w, DT, i * DT)
	h.eq(float(w.P.hp), php, "guards and townsfolk leave the player alone")
	var p0: Vector2 = posts[0][0]
	h.ok(Vector2(g0.pos.x, g0.pos.z).distance_to(p0) < 2.0, "the guard walked back to its post (%.1f m)" % Vector2(g0.pos.x, g0.pos.z).distance_to(p0))
	# attacked, it fights back
	Combat.hurt(w, g0, 10.0)
	h.ok(float(g0.angry) > 0 and float(g0.hp) < float(g0.max), "a hurt guard is angry")


## The AI-made hide (horse_mesh.gd): worn by default, fitted to the frame, every vertex on the bones with
## normalised weights, the mane and the tail on their swinging bones, coats recoloured from one mesh.
## Rearing, neighing, lying down and getting up (oath_horse.gd Gait), on a horse of its own.
func _horse_moves(h) -> void:
	var holder := Node3D.new()
	var g = OH.Gait.new()
	g.build(holder, "bay")
	var dt := 1.0 / 30.0
	for i in 10:
		g.pose(0.0, dt)
	var head0: Vector3 = g.skel.get_bone_pose(OH.HEAD).origin
	var hoof0: Vector3 = g.skel.get_bone_pose(OH.LEG0 + 4).origin
	g.act_rear()
	for i in 30:
		g.pose(0.0, dt)
	var head1: Vector3 = g.skel.get_bone_pose(OH.HEAD).origin
	var hoof1: Vector3 = g.skel.get_bone_pose(OH.LEG0 + 4).origin
	h.ok(g.rear > 0.9 and head1.y > head0.y + 0.5, "horse: rears up (head %.2f -> %.2f m)" % [head0.y, head1.y])
	h.ok(hoof1.y > hoof0.y + 0.4, "horse: forelegs off the ground while reared")
	for i in 90:
		g.pose(0.0, dt)
	h.ok(g.rear == 0.0, "horse: comes back down")
	g.act_neigh()
	var top := 0.0
	for i in 20:
		g.pose(0.0, dt)
		top = maxf(top, g.skel.get_bone_pose(OH.HEAD).origin.y)
	h.ok(top > head0.y + 0.03, "horse: flings its head up to neigh (%.2f -> %.2f, neigh %.2f)" % [head0.y, top, g.neigh])
	g.lying = true
	for i in 120:
		g.pose(0.0, dt)
	var trunk_down: float = g.skel.get_bone_pose(OH.TRUNK).origin.y
	h.ok(g.lie == 1.0 and trunk_down < OH.TRUNK_AT.y - 0.4, "horse: lies down (trunk at %.2f m)" % trunk_down)
	g.lying = false
	for i in 8:
		g.pose(0.0, dt)
	var fore: float = g.skel.get_bone_pose(OH.FORE).origin.y
	var hind: float = g.skel.get_bone_pose(OH.HIND).origin.y
	h.ok(fore > hind, "horse: getting up, the front rises first")
	for i in 90:
		g.pose(0.0, dt)
	h.ok(g.lie == 0.0 and absf(g.skel.get_bone_pose(OH.TRUNK).origin.y - OH.TRUNK_AT.y) < 0.05, "horse: back on its feet")
	holder.free()


func _ai_horse(h, g) -> void:
	h.ok(HMESH.available(), "AI horse: baked hide present (%s)" % HMESH.BODY)
	if not HMESH.available():
		return
	h.ok(g.ai and g.poll == HMESH.POLL and g.reach == HMESH.REACH, "AI horse: the gait uses its pivots and reach")
	var bb: AABB = g.body.mesh.get_aabb()
	h.ok(absf(bb.position.y) < 0.02, "AI horse: hooves on the ground (%.3f)" % bb.position.y)
	h.ok(bb.size.y > 1.8 and bb.size.y < 2.1 and bb.size.z > 2.0 and bb.size.z < 2.8,
			"AI horse: horse-sized (%.2f tall, %.2f long)" % [bb.size.y, bb.size.z])
	h.ok(bb.size.x > 0.5, "AI horse: barrel %.2f m wide" % bb.size.x)
	var a: Array = g.body.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	h.ok(verts.size() > 5000 and verts.size() < 15000, "AI horse: %d vertices (game budget)" % verts.size())
	var bad := 0
	var on := {}
	for i in verts.size():
		var sum := 0.0
		for k in 4:
			sum += weights[i * 4 + k]
			if weights[i * 4 + k] > 0.3:
				on[bones[i * 4 + k]] = on.get(bones[i * 4 + k], 0) + 1
		if absf(sum - 1.0) > 0.01:
			bad += 1
	h.eq(bad, 0, "AI horse: every vertex's weights sum to 1")
	_horse_surface_quality(h, g.body.mesh)
	# la cola del caballo nuevo es pelo (horse_hair.gd la ata a TAIL1..3); en el cuerpo solo hace falta TAIL1
	for b in [OH.MANE1, OH.MANE2, OH.TAIL1, OH.HEAD, OH.EAR_L, OH.EAR_R]:
		h.ok(on.get(b, 0) > 10, "AI horse: bone %s carries the hide (%d vertices)" % [OH.BONE_NAMES[b], on.get(b, 0)])
	for leg in 4:
		h.ok(on.get(OH.LEG0 + 5 * leg + 3, 0) > 30, "AI horse: leg %d's lower bones carry it" % leg)
	h.ok(on.get(OH.FORELOCK, 0) > 30, "AI horse: the hair at the poll rides its own forelock bone (%d vertices)" % on.get(OH.FORELOCK, 0))
	_horse_moves(h)
	# coats: one mesh, recoloured
	var bay: Vector2 = (HMESH.coat_mesh("bay").surface_get_arrays(0)[Mesh.ARRAY_TEX_UV] as PackedVector2Array)[0]
	var grey: Vector2 = (HMESH.coat_mesh("grey").surface_get_arrays(0)[Mesh.ARRAY_TEX_UV] as PackedVector2Array)[0]
	h.ok(not bay.is_equal_approx(grey), "AI horse: coats repaint the same mesh (each its tile of the painted atlas)")
	h.ok(HMESH.coat_mesh("bay").surface_get_material(0) == HMESH.coat_mesh("grey").surface_get_material(0), "AI horse: every coat shares one material")
	h.ok(HMESH.coat_mesh("bay") == HMESH.coat_mesh("bay"), "AI horse: coat meshes are shared")
	# the hair moves: at a gallop the mane sways and the tail streams out behind, not under the belly
	var g2 = OH.Gait.new()
	var holder := Node3D.new()
	g2.build(holder, "black")
	for i in 40:
		g2.pose(11.0, 0.016)
	var tail_end: Vector3 = g2.skel.get_bone_global_pose(OH.TAIL3) * g2.skel.get_bone_rest(OH.TAIL3).affine_inverse() * HMESH.TAIL_END
	h.ok(tail_end.z > HMESH.TAIL_END.z + 0.3 and tail_end.y > HMESH.TAIL_END.y + 0.3,
			"AI horse: the tail streams out behind at a gallop (%s)" % tail_end)
	var mane: Transform3D = g2.skel.get_bone_global_pose(OH.MANE2) * g2.skel.get_bone_rest(OH.MANE2).affine_inverse()
	var neck: Transform3D = g2.skel.get_bone_global_pose(OH.NECK2) * g2.skel.get_bone_rest(OH.NECK2).affine_inverse()
	h.ok(not mane.is_equal_approx(neck), "AI horse: the mane swings apart from the neck")
	holder.free()
	# the procedural hide stays available (the shadow steed and a missing asset use it)
	var g3 = OH.Gait.new()
	g3.ai = false
	var holder3 := Node3D.new()
	g3.build(holder3, "bay")
	h.ok(not g3.ai and g3.poll == OH.POLL and g3.body.mesh == OH.body_mesh("bay"), "procedural hide when ai = false")
	holder3.free()


## La piel debe sombrear suave y los mechones de la crin no pueden meterse en el cuello.
func _horse_surface_quality(h, mesh: ArrayMesh) -> void:
	var a: Array = mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var tags: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var weld := HMESH._weld(v)
	var faces: Array[Dictionary] = []
	var edges := {}
	for t in range(0, idx.size(), 3):
		var ids := [idx[t], idx[t + 1], idx[t + 2]]
		var normal := (normals[ids[0]] + normals[ids[1]] + normals[ids[2]]).normalized()
		var hoof := true
		for i in ids:
			hoof = hoof and tags[i].g > 0.5 and v[i].y < 0.17
		var f := faces.size()
		faces.append({"n": normal, "hoof": hoof})
		for e in 3:
			var x: int = weld[ids[e]]
			var y: int = weld[ids[(e + 1) % 3]]
			var key := Vector2i(mini(x, y), maxi(x, y))
			if not edges.has(key):
				edges[key] = []
			edges[key].append(f)
	var sharp := 0
	var max_angle := 0.0
	for adjacent: Array in edges.values():
		if adjacent.size() != 2 or faces[adjacent[0]].hoof or faces[adjacent[1]].hoof:
			continue
		var angle: float = faces[adjacent[0]].n.angle_to(faces[adjacent[1]].n)
		max_angle = maxf(max_angle, angle)
		if angle > deg_to_rad(55.0):
			sharp += 1
	h.eq(sharp, 0, "AI horse: sin aristas de piel de más de 55° fuera de los cascos (%.1f° máx.)" % rad_to_deg(max_angle))
	var hair_surface := -1
	for i in mesh.get_surface_count():
		if mesh.surface_get_material(i) == HAIR.material():
			hair_surface = i
	h.ok(hair_surface >= 0, "AI horse: superficie de crines presente")
	if hair_surface < 0:
		return
	var hair_arrays: Array = mesh.surface_get_arrays(hair_surface)
	var hv: PackedVector3Array = hair_arrays[Mesh.ARRAY_VERTEX]
	var huv: PackedVector2Array = hair_arrays[Mesh.ARRAY_TEX_UV]
	var hide := HAIR.Hide.new(a)
	var inside := 0
	for i in hv.size():
		var p := hv[i]
		if p.z < -0.3 or p.z > -1.03 or absf(p.x) < 0.025:
			continue
		var side := signf(p.x)
		var skin := hide.ray(Vector3(side * 0.6, p.y, p.z), Vector3(-side, 0.0, 0.0))
		if skin != Vector3.INF and p.x * side < skin.x * side - 0.01:
			inside += 1
	h.eq(inside, 0, "AI horse: ningún vértice de crin queda bajo la piel del cuello (%d; uv %s)" % [inside, huv.size()])


func _horse_model(h) -> void:
	var m := MM.build("caballo", {"coat": "grey"})
	var ex: Dictionary = m.get_meta("extra")
	var g = ex.get("horse")
	h.ok(g != null and g.skel.get_bone_count() == OH.BONE_COUNT, "horse: skeleton with %d bones" % OH.BONE_COUNT)
	h.ok(g.body.mesh.get_surface_count() >= 1 and g.body.skin != null, "horse: skinned body")
	h.ok(not g.tack.visible, "wild horse: no saddle")
	# war-horse build (2026-12-06): a broad barrel, the saddle widened to match, the seat where riders sit
	var pb: AABB = OH.body_mesh("grey").get_aabb()
	h.ok(pb.size.x >= 0.68, "procedural war horse: broad barrel (%.2f m)" % pb.size.x)
	h.ok(pb.position.y < 0.02, "procedural war horse: hooves reach the ground (%.3f)" % pb.position.y)
	var tb: AABB = g.tack.mesh.get_aabb()
	h.ok(tb.size.x > pb.size.x * 0.95, "saddle and stirrups fit outside the wider barrel")
	h.eq(OH.SEAT, Vector3(0.0, 1.48, 0.0), "seat height unchanged (riders sit as before)")
	_ai_horse(h, g)
	var leg: int = OH.LEG0 + 4 # front-left hoof bone
	g.pose(0.0, 0.1)
	var rest: Vector3 = g.skel.get_bone_pose(leg).origin
	var moved := 0.0
	for i in 30:
		g.pose(5.0, 1.0 / 30.0)
		moved = maxf(moved, g.skel.get_bone_pose(leg).origin.distance_to(rest))
	h.ok(moved > 0.1, "horse legs move when trotting (%.2f)" % moved)
	h.eq(g.gait, "trot", "5 m/s is a trot")
	g.pose(14.0, 0.05)
	h.eq(g.gait, "gallop", "14 m/s is a gallop")
	g.pose(1.0, 0.05)
	h.eq(g.gait, "walk", "1 m/s is a walk")
	m.free()
	h.eq(OH.coat_for("e42"), OH.coat_for("e42"), "coat is deterministic per id")
	var seen := {}
	for i in 60:
		seen[OH.coat_for("e%d" % i)] = true
	h.ok(seen.size() >= 4, "coats vary between horses (%d)" % seen.size())
	var v = CV.new()
	v.setup("caballo")
	v.anim({"id": "e7", "tame": true, "wob": 0.0, "pose": 0}, 0.0, 1.0, 0.1)
	var vg = (v.get_meta("mm_extra") as Dictionary).horse
	h.eq(vg.coat, OH.coat_for("e7"), "visual takes the coat of its entity")
	h.ok(vg.tack.visible, "tamed horse: saddle and bridle")
	v.free()


func _world_at_grass() -> Object:
	var w = World.new()
	w.spawning = false
	w.day_t = 0.3
	for i in 400:
		var a := i * 0.7
		var r := 80.0 + i * 0.6
		var x := sin(a) * r
		var z := cos(a) * r
		if Horses.grazing_ground(w, x, z):
			w.P.pos = Vector3(x, Terrain.ground(x, z), z)
			return w
	return w


func _herds(h) -> void:
	var w = _world_at_grass()
	var made := 0
	var sizes_ok := true
	var on_grass := true
	for n in 60:
		var herd: Array = Horses.try_herd(w, n)
		if herd.is_empty():
			continue
		made += 1
		sizes_ok = sizes_ok and herd.size() >= Horses.HERD_MIN and herd.size() <= Horses.HERD_MAX
		on_grass = on_grass and Terrain.biome(herd[0].pos.x, herd[0].pos.z) == "pradera"
		for o in herd:
			Mobs.remove_ent(w, o)
	h.ok(made > 3, "herds spawn on the grassland (%d)" % made)
	h.ok(sizes_ok, "herds of %d-%d horses" % [Horses.HERD_MIN, Horses.HERD_MAX])
	h.ok(on_grass, "herds graze on pradera")
	var bad := 0
	var checked := 0
	for i in 3000:
		var x := -900.0 + (i * 37) % 1800
		var z := -900.0 + (i * 61) % 1800
		if Terrain.biome(x, z) != "pradera":
			checked += 1
			if Horses.grazing_ground(w, x, z):
				bad += 1
	h.ok(checked > 0 and bad == 0, "never on desert / tundra (%d checked)" % checked)


func _flee(h) -> void:
	var o := {"angry": 0.0}
	var q := {"pos": Vector3.ZERO}
	h.ok(not Horses.spooked(o, q, 12.0, 0.1), "first sight: calm")
	h.ok(not Horses.spooked(o, q, 11.6, 0.1), "walking up slowly: calm")
	h.ok(Horses.spooked(o, q, 10.4, 0.1), "running at it: spooked")
	h.ok(Horses.spooked(o, q, 10.4, 0.1), "stays spooked for a while")
	o = {"angry": 3.0}
	h.ok(Horses.spooked(o, q, 30.0, 0.1), "hurt: flees")
	# in the sim: a hurt horse runs away from the player
	var w = _world_at_grass()
	var P = w.P
	var hz: Dictionary = Mobs.mk_mob(w, "caballo", P.pos.x + 6.0, P.pos.z, null, {"lvl": 1, "rar": 0})
	hz.angry = 10.0
	var php: float = P.hp
	var d0 := JS.hypot(hz.pos.x - P.pos.x, hz.pos.z - P.pos.z)
	for i in 120:
		Mobs.update_mobs(w, DT, i * DT)
	var d1 := JS.hypot(hz.pos.x - P.pos.x, hz.pos.z - P.pos.z)
	h.ok(d1 > d0 + 8.0, "a hurt horse bolts (%.1f → %.1f m)" % [d0, d1])
	h.eq(float(P.hp), php, "and never attacks")


func _tame_ride(h) -> void:
	var w = _world_at_grass()
	var P = w.P
	var hz: Dictionary = Mobs.mk_mob(w, "caballo", P.pos.x + 2.0, P.pos.z, null, {"lvl": 1, "rar": 0})
	h.ok(Pets.find_tame_target(w) == hz, "a calm horse at full health can be tamed")
	P.inv.bayas = 3
	w.interact()
	h.ok(hz.tame, "horse tamed with 3 bayas")
	h.eq(int(P.inv.bayas), 0, "berries eaten")
	hz.pos = P.pos + Vector3(1.0, 0, 0)
	var spot: Vector3 = hz.pos
	w.mount_press()
	h.ok(P.mount == null and P.has_meta("mnt"), "getting on takes a moment (walk to the stirrup, climb)")
	var top: float = P.pos.y
	var still := true
	var facing := 1.0
	for i in 300:
		if not P.has_meta("mnt"):
			break
		w.sim(1.0 / 60.0)
		top = maxf(top, P.pos.y)
		still = still and hz.pos.distance_to(spot) < 0.01
		if P.has_meta("mnt") and float(P.get_meta("mnt").pk) > 0.05 and float(P.get_meta("mnt").pk) < 0.3:
			var to_h := Vector2(hz.pos.x - P.pos.x, hz.pos.z - P.pos.z).normalized()
			facing = minf(facing, to_h.dot(Vector2(sin(P.face), cos(P.face))))
	h.ok(top > spot.y + 0.8, "the rider climbs up to the saddle (%.2f m)" % (top - spot.y))
	h.ok(still, "the horse stands still while you get on")
	h.ok(facing > 0.7, "you face the horse's flank to climb on (%.2f)" % facing)
	h.ok(P.mount != null and P.mount.kind == "caballo", "riding the horse")
	w.input.fw = 1.0
	w.input.run = true
	var acc := 0.0
	for i in 180:
		w.sim(DT)
		if i >= 120:
			acc += P.hs
	w.input.fw = 0.0
	w.input.run = false
	var spd := acc / 60.0
	h.near(spd, float(Ref.mount("caballo").run), 1.0, "galloping at MOUNT.caballo.run (%.1f)" % spd)
	h.ok(spd > float(Ref.mount("ciervo").run), "faster than the deer, the fastest mount before")


## Getting on / off takes a moment now (pets.gd mount_tick): step the world until it is done.
func _settle_mount(w) -> void:
	for i in 300:
		if not w.P.has_meta("mnt"):
			return
		w.sim(1.0 / 60.0)
