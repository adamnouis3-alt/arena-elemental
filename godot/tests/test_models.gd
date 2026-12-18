## Procedural creature models (mob_models.gd, mobMesh mundo.html 782-907 + golem 729-745), their animation
## through creature_visual.gd (animEnt 1999-2018 / animLegs 933-936), and the hero (hero_model.gd:
## mkHero 617-664, wMesh 583-609, setGear 610-616, animHero 686-712).
## Headless: checks part counts, pivots, sizes and animated values against the reference numbers;
## it cannot judge how anything looks on screen.
extends RefCounted

const MM := preload("res://scripts/game/mob_models.gd")
const CreatureVisual := preload("res://scripts/game/creature_visual.gd")
const HeroModel := preload("res://scripts/game/hero_model.gd")
const HeroVisual := preload("res://scripts/game/hero_visual.gd")
const World := preload("res://scripts/sim/world.gd")
const Ref := preload("res://scripts/data/ref_data.gd")

## kind -> [geometry parts, legs, glow sprites] counted by hand from mobMesh (lvl 1 goblins)
const EXPECT := {
	"golem": [9, 0, 0], "lobo": [13, 4, 0], "jabali": [12, 4, 0], "espectro": [6, 2, 1], "titan": [17, 2, 1],
	"alfa": [18, 4, 1], "ciervo": [19, 4, 0], "oso": [13, 4, 0], "arana": [23, 8, 0], "escorpion": [20, 6, 0],
	"wyvern": [22, 2, 1], "gob_gue": [39, 2, 0], "gob_exp": [36, 2, 0], "gob_arq": [37, 2, 0], "gob_cha": [43, 2, 1],
	"gob_esc": [41, 2, 0], "gob_rey": [52, 2, 0],
}
const PIVOTS := {
	"golem": ["aL", "aR", "core", "golem_mat"], "lobo": ["tail"], "alfa": ["tail", "body"], "titan": ["aL", "aR", "core", "body"],
	"escorpion": ["tail", "pL", "pR"], "wyvern": ["wL", "wR", "body"], "espectro": ["cl"],
	"gob_gue": ["aL", "aR", "torso", "head"], "gob_arq": ["aL", "aR", "torso", "head", "bow"],
}


func _glows(n: Node) -> int:
	var c := 0
	for mi in n.find_children("Glow*", "MeshInstance3D", true, false):
		c += 1
	return c


func _ent(extra := {}) -> Dictionary:
	var o := {"wob": 0.0, "pose": 0, "lvl": 1, "col": "#3a9bff", "sw": 0.0, "aim": false, "atk": 0.0, "slow": 0.0, "flash": 0.0}
	o.merge(extra, true)
	return o


func run(h) -> void:
	# these checks count the reference meshes; the Oathless weapons are tested in test_oath_models.gd
	var OW = load("res://scripts/game/oath_weapons.gd")
	OW.enabled = false
	models(h)
	sizes(h)
	creature_anim(h)
	boar_colour(h)
	hero(h)
	OW.enabled = true
	h.finished = true


## wildlifeMesh: the fur colour is in the GLB's COLOR_0; the boar was drawn white without it.
func boar_colour(h) -> void:
	var cv = CreatureVisual.new()
	cv.setup("jabali")
	h.ok(cv.wild, "jabali uses the wildlife GLB")
	var n := 0
	for m in cv.mats:
		if m is StandardMaterial3D and (m as StandardMaterial3D).vertex_color_use_as_albedo:
			n += 1
	h.ok(cv.mats.size() > 0 and n == cv.mats.size(), "jabali materials use vertex colours as albedo (%d/%d)" % [n, cv.mats.size()])
	cv.free()


func models(h) -> void:
	var kinds: Array = Ref.t("KINDS")
	h.eq(kinds.size(), 17 + 2 + 24 + 1 + 1 + load("res://scripts/data/oath_kinds.gd").ORDER.size() + load("res://scripts/data/boar_kinds.gd").ORDER.size() + load("res://scripts/data/shadow_kinds.gd").ORDER.size() + load("res://scripts/data/wolf_kinds.gd").ORDER.size() + load("res://scripts/data/wyvern_kinds.gd").ORDER.size() + load("res://scripts/data/fox_kinds.gd").ORDER.size() + load("res://scripts/data/knight_kinds.gd").ORDER.size() + load("res://scripts/data/men_kinds.gd").ORDER.filter(func(k): return not load("res://scripts/data/knight_kinds.gd").ORDER.has(k)).size(), "KINDS: reference 17 + orco, orco_jefe + 24 civ kinds + caballero_espectral + oath kinds")
	for k in kinds:
		if not EXPECT.has(k):
			continue # kinds appended after the reference's 17 (orco, orco_jefe) are checked by tests/test_orcs.gd
		var m: Node3D = MM.build(k)
		var e: Array = EXPECT[k]
		h.eq(MM.part_count(m), int(e[0]), "%s: mesh parts" % k)
		h.eq((m.get_meta("legs") as Array).size(), int(e[1]), "%s: leg pivots" % k)
		h.eq(_glows(m), int(e[2]), "%s: glow sprites" % k)
		# espectro: mobMesh builds it with its own `cl` material only, so its mats list is empty
		h.eq((m.get_meta("mats") as Array).size() > 0, k != "espectro", "%s: flash materials" % k)
		var ex: Dictionary = m.get_meta("extra")
		for p in PIVOTS.get(k, []):
			h.ok(ex.get(p) != null, "%s: extra.%s" % [k, p])
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh == null or mi.mesh.get_surface_count() == 0:
				h.ok(false, "%s: empty mesh on %s" % [k, mi.name])
				break
		m.free()
	# level-dependent goblins: veteran warrior (lvl >= 15) and assassin explorer
	var vet := MM.build("gob_gue", {"lvl": 15})
	h.eq(MM.part_count(vet), 46, "gob_gue lvl 15 (veteran): spikes + helmet + big blade")
	vet.free()
	var ase := MM.build("gob_exp", {"lvl": 15})
	h.eq(MM.part_count(ase), 37, "gob_exp lvl 15 (asesino): mask")
	h.ok((ase.get_meta("extra") as Dictionary).get("ghost", false), "asesino is a ghost")
	var all_t := true
	for mt in ase.get_meta("mats"):
		all_t = all_t and (mt as StandardMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
	h.ok(all_t, "asesino materials transparent")
	ase.free()


func _first_box(n: Node, size: Vector3) -> MeshInstance3D:
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh is BoxMesh and (mi.mesh as BoxMesh).size.is_equal_approx(size):
			return mi
	return null


func sizes(h) -> void:
	var g := MM.build("golem", {"col": "#ff6a2b"})
	var bodyb := _first_box(g, Vector3(1.15, 1.25, 0.78))
	h.ok(bodyb != null and bodyb.position.is_equal_approx(Vector3(0, 1.45, 0)), "golem body BoxGeometry(1.15,1.25,.78) at y 1.45")
	var ex: Dictionary = g.get_meta("extra")
	h.ok((ex.aL as Node3D).position.is_equal_approx(Vector3(-0.78, 1.95, 0)), "golem left arm pivot (-.78,1.95,0)")
	h.ok((ex.core as Node3D).position.is_equal_approx(Vector3(0, 1.5, 0.42)), "golem core (0,1.5,.42)")
	var core_aabb: AABB = (ex.core as MeshInstance3D).mesh.get_aabb()
	h.near(core_aabb.size.y, 0.44, 1e-5, "golem core Octahedron(.22)")
	var cm := (ex.core as MeshInstance3D).material_override as StandardMaterial3D
	var want := (Color("#ff6a2b").srgb_to_linear() * 2.5)
	h.near(cm.albedo_color.srgb_to_linear().r, want.r, 1e-3, "golem core = EL colour ×2.5 (linear)")
	g.free()
	var t := MM.build("titan")
	h.near((t.get_meta("extra").body as Node3D).scale.x, 3.1, 1e-6, "titan body scale 3.1")
	t.free()
	var w := MM.build("wyvern")
	var wex: Dictionary = w.get_meta("extra")
	h.near((wex.body as Node3D).scale.x, 2.2, 1e-6, "wyvern body scale 2.2")
	h.ok((wex.wR as Node3D).position.is_equal_approx(Vector3(0.35, 1.35, 0.25)), "wyvern right wing pivot")
	var wing: MeshInstance3D = (wex.wR as Node3D).get_child(0)
	var wa := wing.mesh.get_aabb()
	h.near(wa.size.x, 3.2, 1e-5, "wing membrane spans 3.2 in x")
	h.near(wa.size.y, 0.0, 1e-5, "wing membrane flat after rotateX(-PI/2)")
	h.near(wa.size.z, 1.6, 1e-5, "wing membrane depth 1.6 (y .5..-1.1 → z)")
	w.free()
	var c := MM.build("ciervo")
	var legs: Array = c.get_meta("legs")
	h.ok((legs[0] as Node3D).position.is_equal_approx(Vector3(-0.16, 0.95, -0.4)), "ciervo leg 0 hip (-.16,.95,-.4)")
	var lm: MeshInstance3D = (legs[0] as Node3D).get_child(0)
	h.near(lm.position.y, -0.475, 1e-6, "ciervo leg capsule hangs h/2")
	h.near((lm.mesh as Mesh).get_aabb().size.y, 0.95 - 0.1 + 2 * 0.055, 1e-4, "ciervo leg Capsule(.055, .85) height")
	c.free()
	var gb := MM.build("gob_gue")
	var gex: Dictionary = gb.get_meta("extra")
	h.near((gex.torso as Node3D).rotation.x, 0.25, 1e-6, "goblin torso leans .25")
	h.ok((gex.head as Node3D).position.is_equal_approx(Vector3(0, 0.68, 0.06)), "goblin head (0,.68,.06)")
	h.eq((gex.torso as Node3D).rotation_order, EULER_ORDER_XYZ, "Euler order XYZ like three.js")
	gb.free()
	# three.js cone/cylinder layout: first rim vertex at (0, -h/2, r) (theta 0 → +z)
	var cone: Mesh = MM.cone(0.5, 2.0, 4, true, false)
	var v: PackedVector3Array = cone.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	h.ok(v[5].is_equal_approx(Vector3(0, -1, 0.5)), "ConeGeometry rim vertex 0 at +z")
	# torus in the XY plane like three.js
	var ta: AABB = MM.torus(1.0, 0.1, 4, 12).get_aabb()
	h.near(ta.size.z, 0.2, 1e-5, "TorusGeometry lies in XY (depth 2·tube)")
	h.near(ta.size.x, 2.2, 1e-5, "TorusGeometry width 2(R+tube)")


func creature_anim(h) -> void:
	# the deer GLB (assets/ciervo-deer.glb) with the wildlife pivots
	var dg = CreatureVisual.new()
	dg.setup("ciervo")
	h.ok(dg.wild and dg.legs.size() == 4 and dg.head != null and dg.jaw != null, "ciervo: deer GLB bound (4 legs, head, jaw)")
	dg.free()
	# generic animLegs gait (the reference's procedural ciervo)
	CreatureVisual.deer_glb = false
	var cv = CreatureVisual.new()
	cv.setup("ciervo")
	CreatureVisual.deer_glb = true
	h.ok(not cv.wild and cv.legs.size() == 4, "ciervo: procedural model bound (4 legs)")
	h.ok(cv.find_child("Head", true, false) != null, "ciervo head part")
	var o := _ent({"wob": 1.0})
	cv.anim(o, 5.0, 2.0, 1.0 / 60)
	var amp := minf(0.9, 5.0 * 0.15)
	h.near(cv.legs[0].rotation.x, sin(2.0 * 14 + 1.0) * amp, 1e-6, "ciervo leg 0 = sin(t*14+wob)*amp")
	h.near(cv.legs[1].rotation.x, sin(2.0 * 14 + 1.0 + PI) * amp, 1e-6, "ciervo leg 1 opposite phase")
	cv.anim(o, 1.0, 2.0, 1.0 / 60)
	h.near(cv.legs[0].rotation.x, sin(2.0 * 7 + 1.0) * 0.15, 1e-6, "slow gait uses t*7")
	cv.set_flash(0.5, "#ff0000")
	var m0 := cv.mats[0] as StandardMaterial3D
	h.ok(m0.emission_enabled and m0.emission.r > 1.9, "hit flash on procedural materials")
	cv.free()
	# goblin warrior swing and idle head (the procedural goblin: the AI body has no such pivots, test_orc_ai.gd)
	CreatureVisual.goblin_ai = false
	var gb = CreatureVisual.new()
	gb.setup("gob_gue")
	var ex: Dictionary = gb.get_meta("mm_extra")
	var go := _ent({"sw": 1.0})
	gb.anim(go, 0.0, 1.0, 1.0 / 60)
	h.near((ex.aR as Node3D).rotation.x, -2.6 * 0.4, 1e-6, "goblin swing: right arm lerps to -2.6 (×.4)")
	h.near(gb.torso.rotation.x, 0.25, 1e-6, "torso .25 while sw > .55")
	h.near(gb.head.rotation.y, sin(1.0 * 0.8) * 0.35, 1e-6, "idle head turn")
	go.sw = 0.3
	gb.anim(go, 0.0, 1.0, 1.0 / 60)
	h.near(gb.torso.rotation.x, 0.55, 1e-6, "torso leans .55 during the strike")
	h.eq(MM.part_count(gb), 39, "gob_gue lvl 1 keeps the plain model")
	gb.free()
	var vet = CreatureVisual.new()
	vet.setup("gob_gue")
	vet.anim(_ent({"lvl": 20}), 0.0, 1.0, 1.0 / 60)
	h.eq(MM.part_count(vet), 46, "gob_gue lvl 20 rebuilt as veteran on first anim")
	h.ok(vet.legs.size() == 2 and vet.torso != null, "veteran pivots rebound")
	vet.free()
	# archer aim
	var arq = CreatureVisual.new()
	arq.setup("gob_arq")
	arq.anim(_ent({"aim": true}), 0.0, 1.0, 1.0 / 60)
	var aex: Dictionary = arq.get_meta("mm_extra")
	h.near((aex.aL as Node3D).rotation.x, -1.45 * 0.25, 1e-6, "archer aims: left arm → -1.45")
	h.near((aex.aR as Node3D).rotation.z, 0.75 * 0.3, 1e-6, "archer draws: right arm z → .75")
	arq.free()
	# asesino ghost fades without a player nearby
	var gh = CreatureVisual.new()
	gh.setup("gob_exp")
	gh.anim(_ent({"lvl": 16}), 0.0, 1.0, 1.0 / 60)
	h.near((gh.mats[0] as StandardMaterial3D).albedo_color.a, 1.0 + (0.22 - 1.0) * 0.1, 1e-5, "asesino opacity lerps to .22")
	gh.free()
	CreatureVisual.goblin_ai = true
	# golem: element colour, core bob, slow tint, arms
	var gl = CreatureVisual.new()
	gl.setup("golem")
	gl.anim(_ent({"col": "#ffe14a", "wob": 0.5, "slow": 1.0}), 0.0, 3.0, 1.0 / 60)
	var gex: Dictionary = gl.get_meta("mm_extra")
	h.eq(str(gl.get_meta("mm_opt").col), "#ffe14a", "golem rebuilt with its element colour")
	h.near((gex.core as Node3D).position.y, 1.5 + sin(3.0 * 2 + 0.5) * 0.05, 1e-6, "golem core bobs")
	h.near((gex.core as Node3D).rotation.y, 3.0 * 2 + 0.5, 1e-6, "golem core spins")
	h.near((gex.aL as Node3D).rotation.x, sin(3.0 * 1.3 + 0.5) * 0.08, 1e-6, "golem arm sway")
	h.ok((gex.golem_mat as StandardMaterial3D).albedo_color.is_equal_approx(Color.hex(0x9ccbd8ff)), "slowed golem tinted 0x9ccbd8")
	gl.free()
	# titan slam pose
	var ti = CreatureVisual.new()
	ti.setup("titan")
	ti.anim(_ent({"pose": 1}), 2.0, 1.0, 1.0 / 60)
	var tex: Dictionary = ti.get_meta("mm_extra")
	h.near((tex.aL as Node3D).rotation.x, -2.7 * 0.15, 1e-6, "titan raises arms (pose)")
	h.near(ti.legs[1].rotation.x, sin(1.0 * 5 + PI) * minf(0.45, 2.0 * 0.12), 1e-6, "titan legs t*5")
	h.near((tex.core as Node3D).rotation.y, 2.0, 1e-6, "titan core spins t*2")
	ti.free()
	# Alas del wyvern alternativo.
	var wy = CreatureVisual.new()
	CreatureVisual.DragonRig.off = true
	wy.setup("wyvern")
	CreatureVisual.DragonRig.off = false
	h.ok(wy.wyvern != null, "wyvern con modelo esquelético")
	if wy.wyvern:
		for state in [[0, 0.0, "Idle"], [0, 5.0, "Wingbeat"], [1, 0.0, "Roar"], [2, 0.0, "Wingbeat"]]:
			wy.anim(_ent({"pose": state[0]}), state[1], 0.0, 1.0 / 60)
			h.eq(str(wy.wyvern.player.assigned_animation), state[2], "animación del wyvern en " + str(state))
		h.ok(wy.wyvern.rotation.x > 0.0, "el jefe inclina el cuerpo en picado")
	wy.free()
	# El modelo alternativo conserva las articulaciones de la versión original.
	wy = CreatureVisual.new()
	wy.kind = "wyvern"
	wy._build_placeholder(Ref.mob("wyvern"))
	wy.anim(_ent({"wob": 0.3}), 4.0, 1.0, 1.0 / 60)
	var wex: Dictionary = wy.get_meta("mm_extra")
	h.near((wex.wL as Node3D).rotation.z, sin(5.0 + 0.3) * 0.75, 1e-6, "wyvern flap sin(t*5+wob)*.75")
	h.near((wex.wR as Node3D).rotation.z, -sin(5.0 + 0.3) * 0.75, 1e-6, "right wing mirrored")
	h.near(wy.body.position.y, sin(5.0 + 0.3) * 0.15, 1e-6, "wyvern body bob")
	h.near(wy.legs[0].rotation.x, 0.9, 1e-6, "wyvern legs tucked .9")
	wy.anim(_ent({"pose": 2}), 4.0, 1.0, 1.0 / 60)
	h.near((wex.wL as Node3D).rotation.z, 0.15 - 0.9, 1e-6, "wyvern dive folds wings")
	wy.free()
	# espectro arms float, cloth glows on hit
	var es = CreatureVisual.new()
	es.setup("espectro")
	es.anim(_ent({"flash": 0.5}), 0.0, 2.0, 1.0 / 60)
	h.near(es.legs[1].rotation.x, -0.4 + sin(2.0 * 3 + 1) * 0.25, 1e-6, "espectro arm i=1 -.4+sin(t*3+i)*.25")
	var cl: StandardMaterial3D = es.get_meta("mm_extra").cl
	h.near(cl.emission_energy_multiplier, 0.8 + 0.5 * 8, 1e-6, "espectro cloth emissive .8+flash*8")
	es.free()
	# scorpion sting raised while attacking
	var sc = CreatureVisual.new()
	sc.setup("escorpion")
	sc.anim(_ent({"atk": 1.2}), 0.0, 1.0, 1.0 / 60)
	h.near(sc.tail.rotation.x, 0.6 * 0.25, 1e-6, "scorpion tail raises when atk > cd-.35")
	h.near(sc.tail.rotation.y, sin(8.0) * 0.4, 1e-6, "scorpion tail sway (animLegs)")
	sc.free()
	# Araña procedural de reserva: ocho patas animadas en fases alternas.
	var spider_rig := preload("res://scripts/game/spider_rig.gd")
	spider_rig.off = true
	var ar := CreatureVisual.new()
	ar.setup("arana")
	spider_rig.off = false
	ar.anim(_ent(), 5.0, 0.3, 1.0 / 60)
	var moved := 0
	for l in ar.legs:
		if absf(l.rotation.x) > 0.01:
			moved += 1
	h.eq(moved, 8, "spider: all 8 legs animate")
	ar.free()
	# mount use (oso) with the reduced dict main.gd passes
	var os = CreatureVisual.new()
	os.setup("oso")
	os.anim({"wob": 0.0, "pose": 0}, 6.0, 1.0, 1.0 / 60)
	os.air_pose()
	h.near(os.legs[0].rotation.x, 0.6, 1e-6, "oso mount air pose")
	os.free()


func hero(h) -> void:
	var hm = HeroModel.new()
	var g: Node3D = hm.build("#a01828")
	h.eq(hm.parts, 65, "héroe anime: 65 piezas (cara, pelo en mechones, abrigo con ribetes)")
	h.near(g.scale.x, 1.35, 1e-6, "hero scale 1.35")
	h.near(hm.body.position.y, 0.5, 1e-6, "body y .5")
	h.ok(hm.arm_r.position.is_equal_approx(Vector3(0.2, 0.33, 0)) and hm.leg_l.position.is_equal_approx(Vector3(-0.075, -0.08, 0)), "arm/leg pivots")
	var cape_mi: MeshInstance3D = hm.cape.get_node("CapeOuter")
	var ca: Array = cape_mi.mesh.surface_get_arrays(0)
	h.eq((ca[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), 77, "cape PlaneGeometry(.52,1,6,10) = 77 vertices")
	h.eq((ca[Mesh.ARRAY_COLOR] as PackedColorArray).size(), 77, "cape vertex colours")
	var cmin := 0.0
	for p in ca[Mesh.ARRAY_VERTEX]:
		cmin = minf(cmin, p.y)
	h.ok(cmin > -1.0 and cmin < -0.78, "torn hem raised by mulberry(77) (min y %.3f)" % cmin)
	# weapons for every WPN id
	var wexp := {"katana": 8, "daga": 5, "espada": 7, "lanza": 5, "hacha": 6, "mandoble": 7, "carmesi": 10, "escarcha": 7, "vacio": 8, "puno": 7, "arco": 8} # arco: ranged_models.gd bow (grip, 4 limbs, 2 strings, arrow)
	var wp: Dictionary = Ref.t("WPN")
	for id in wp:
		hm.set_gear(id, null, "arma")
		h.ok(hm.w_back != null and hm.w_hand != null, "%s: back + hand weapon" % id)
		if hm.w_hand.get_meta("glb", false): # armas por rareza modeladas en Blender (test_weapon_tiers.gd)
			h.ok(hm.w_hand.find_child("Blade", true, false) != null, "%s: modelo con hoja" % id)
		elif wexp.has(id): # base weapons: exact part counts; added weapons (dungeon trophies, elven blades): just built
			h.eq(MM.part_count(hm.w_hand), int(wexp[id]), "%s: weapon parts" % id)
		else:
			h.ok(MM.part_count(hm.w_hand) > 0, "%s: weapon built" % id)
		h.eq(str(hm.w_hand.get_meta("t")), str(wp[id].t), "%s: weapon type" % id)
		h.eq(hm.w_hand_l != null, wp[id].t == "daga", "%s: off-hand dagger only for daga" % id)
		h.eq(hm.wt, str(wp[id].t), "%s: h.wt" % id)
	hm.set_gear("carmesi", null, "arma") # katana de las piezas de wMesh (la katana normal es ya un modelo de Blender)
	var blade: MeshInstance3D = hm.w_hand.get_node("Blade")
	var ba: AABB = blade.mesh.get_aabb()
	h.near(ba.size.y, 0.72, 0.01, "katana blade length .72")
	h.near(ba.size.z, 0.006 * 1.8, 1e-4, "katana blade thickness (depth .006 + bevel .4·2)")
	hm.set_gear("katana", null, "arma")
	var gb: MeshInstance3D = hm.w_hand.find_child("Blade", true, false)
	h.near(gb.mesh.get_aabb().size.y, 0.72, 0.02, "katana de Blender: hoja de .72 como la de wMesh")
	h.ok(hm.w_back.position.is_equal_approx(Vector3(0.15, 0.47, -0.22)), "katana on the back at (.15,.47,-.22)")
	hm.set_gear("daga", null, "arma")
	h.ok(hm.w_back.position.is_equal_approx(Vector3(0.08, 0.05, -0.2)), "daggers sheathed at the hip")
	# staffs for every STF id
	var sf: Dictionary = Ref.t("STF")
	for id in sf:
		hm.set_gear(null, id, "baculo")
		h.ok(hm.s_back != null and hm.s_hand != null and hm.w_back == null, "%s: staff on back + hand" % id)
		h.eq(MM.part_count(hm.s_hand), {"astral": 15, "cetro": 15, "baculo_glicinia": 25, "baculo_abismo": 12}.get(id, 7), "%s: staff parts" % id) # flores / cuernos (grimoire.gd)
		h.eq(_glows(hm.s_hand), 1, "%s: staff tip glow" % id)
	# animHero
	hm.set_gear("katana", "aprendiz", "arma")
	hm.anim({"hs": 5.0, "ground": true}, 2.0)
	h.near(hm.leg_l.rotation.x, sin(2.0 * 11) * 0.7, 1e-6, "walk: legL = sin(t*11)*.7")
	h.near(hm.arm_l.rotation.x, -sin(2.0 * 11) * 0.6, 1e-6, "walk: armL swings")
	h.near(hm.body.rotation.x, 0.08, 1e-6, "walk lean .08")
	hm.anim({"hs": 9.0, "ground": true}, 2.0)
	h.near(hm.leg_l.rotation.x, sin(2.0 * 16) * 0.95, 1e-6, "run: legL = sin(t*16)*.95")
	h.near(hm.body.rotation.x, 0.2, 1e-6, "run lean .2")
	hm.anim({"hs": 3.0, "ground": false}, 2.0)
	h.near(hm.leg_l.rotation.x, -0.7, 1e-6, "jump: legL -.7")
	h.near(hm.arm_l.rotation.x, -0.9, 1e-6, "jump: armL -.9")
	hm.anim({"hs": 14.0, "fly": true}, 2.0)
	h.near(hm.body.rotation.x, 1.3, 1e-6, "fly: lean .15+1.15")
	h.near(hm.cape.rotation.x, 0.25 + 0.9 + sin(18.0) * 0.08 + 0.4, 1e-6, "fly: cape lifts")
	hm.anim({"hs": 2.0, "swim": true}, 2.0)
	h.near(hm.body.rotation.x, 1.2, 1e-6, "swim lean 1.2")
	h.near(hm.arm_l.rotation.x, -2.6 + sin(6.0) * 0.6, 1e-6, "swim arm stroke")
	hm.anim({"hs": 0.0, "ground": true, "climb": true}, 2.0)
	h.near(hm.body.rotation.x, -0.15, 1e-6, "climb lean -.15")
	hm.anim({"hs": 4.0, "ground": true, "ride": "lobo"}, 2.0)
	h.near(hm.leg_l.rotation.x, -1.03, 1e-6, "ride lobo: legs -1.03")
	h.near(hm.leg_l.rotation.z, -0.77, 1e-6, "ride lobo: legs spread .77")
	hm.anim({"hs": 4.0, "ground": true, "ride": "ciervo"}, 2.0)
	h.near(hm.leg_l.rotation.x, -1.25, 1e-6, "ride ciervo: legs -1.25, no spread")
	hm.anim({"hs": 0.0, "ground": true, "cast": true}, 2.0)
	h.near(hm.arm_r.rotation.x, -1.5, 1e-6, "cast: right arm -1.5")
	h.near(hm.orb.scale.x, 0.7, 1e-6, "cast: orb .7")
	hm.anim({"hs": 0.0, "ground": true, "dead": true}, 2.0)
	h.near(hm.body.rotation.x, -1.45, 1e-6, "dead: lean -1.45")
	h.near(hm.body.position.y, 0.18, 1e-6, "dead: body y .18")
	# attacks
	hm.anim({"hs": 0.0, "ground": true, "atk": {"w": "katana", "p": 0.5, "side": 1, "big": false}}, 2.0)
	var w := 1.0
	var s2 := (0.5 - 0.3) / 0.32
	var E := func(a: float, b: float, x: float) -> float: return a + (b - a) * x * x * (3 - 2 * x)
	h.near(hm.body.rotation.y, E.call(0.0, 1.3, w) - E.call(0.0, 2.9, s2), 1e-6, "katana swing twist")
	h.near(hm.arm_r.rotation.z, -0.2, 1e-6, "katana arm z -.2")
	h.ok(hm.w_hand.visible and not hm.w_back.visible, "attack draws the weapon")
	h.near(hm.w_hand.rotation.x, 2.1, 1e-6, "katana hand angle 2.1")
	hm.anim({"hs": 0.0, "ground": true, "atk": {"w": "puno", "p": 0.5, "side": -1, "big": false}}, 2.0)
	h.near(hm.arm_r.rotation.x, -1.5, 1e-6, "punch: arm -1.5 at p .5")
	hm.anim({"hs": 0.0, "ground": true, "atk": {"w": "lanza", "p": 0.5, "side": 1, "big": false}}, 2.0)
	h.near(hm.body.position.z, -0.08 + 0.3 * 0.75, 1e-6, "spear lunge body z")
	h.near(hm.w_hand.rotation.x, PI, 1e-6, "spear held at PI")
	hm.anim({"hs": 0.0, "ground": true, "atk": {"w": "hacha", "p": 0.5, "side": 1, "big": true}}, 2.0)
	h.near(hm.body.rotation.y, -((0.5 - 0.05) / 0.85) * PI * 4, 1e-6, "axe whirlwind twist")
	hm.anim({"hs": 0.0, "ground": true, "atk": {"w": "mandoble", "p": 0.6, "side": 1, "big": true}}, 2.0)
	h.near(hm.leg_l.rotation.x, -0.7, 1e-6, "greatsword slam stance")
	hm.anim({"hs": 0.0, "ground": true, "atk": {"w": "daga", "p": 0.25, "side": 1, "big": false}}, 2.0)
	h.near(hm.arm_r.rotation.x, -1.55 - 0.2, 1e-6, "dagger right stab at p .25")
	hm.anim({"hs": 0.0, "ground": true, "atk": {"w": "espada", "p": 0.5, "side": 1, "big": true}}, 2.0)
	h.near(hm.arm_r.rotation.z, -0.9, 1e-6, "sword spin arm z -.9")
	hm.anim({"hs": 0.0, "ground": true}, 2.0)
	h.ok(not hm.w_hand.visible and hm.w_back.visible, "sheathed when idle")
	hm.anim({"hs": 0.0, "ground": true, "drawn": true}, 2.0)
	h.ok(hm.w_hand.visible, "drawn after attacking (drawT)")
	hm.set_gear("katana", "aprendiz", "baculo")
	hm.anim({"hs": 0.0, "ground": true, "drawn": true}, 2.0)
	h.ok(hm.s_hand.visible and not hm.s_back.visible and hm.orb.visible, "staff in hand: orb shown")
	h.ok(not hm.w_hand.visible and hm.w_back.visible, "katana stays on the back with the staff")
	h.ok(hm.orb.position.is_equal_approx(Vector3(0, 0.51, -0.04)), "orb at the staff tip")
	g.free()
	# HeroVisual from the sim player
	var w2 = World.new()
	var hv = HeroVisual.new()
	w2.P.el = 1
	w2.P.hs = 5.0
	hv.anim(w2.P, 2.0, 1.0 / 60)
	var elm: StandardMaterial3D = hv.model.elm
	h.ok(elm.albedo_color.is_equal_approx(Color(load("res://scripts/data/magic_data.gd").EL.rayo.c)), "setEl: brooch takes the element colour (P.el 1 = rayo)")
	h.ok(hv.model.w_back != null and hv.model.s_back != null, "default gear: katana + aprendiz")
	h.near(hv.legs[0].rotation.x, sin(2.0 * 11) * 0.7, 1e-6, "HeroVisual walks from P.hs")
	w2.P.dead = 2.0
	hv.anim(w2.P, 2.0, 1.0 / 60)
	h.near(hv.model.body.rotation.x, -1.45, 1e-6, "HeroVisual dead pose")
	hv.free()
