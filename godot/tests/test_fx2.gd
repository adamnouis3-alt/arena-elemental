## Second visual pass: Maestra Ilia (mkMage + updateNpc), fusion aura (fusAura), tree wind (addWind),
## renderer post chain (tone mapping / bloom / grade), melee hit bursts, fusProc burst + chainFx.
## Headless: structure and bookkeeping only. Shaders are not compiled here and nothing was seen on screen.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const FxRoot := preload("res://scripts/game/fx_root.gd")
const FxSky := preload("res://scripts/game/fx_sky.gd")
const WorldProps := preload("res://scripts/game/world_props.gd")
const MageModel := preload("res://scripts/game/mage_model.gd")
const HeroVisual := preload("res://scripts/game/hero_visual.gd")

const DT := 1.0 / 60.0


func frame(h, w, fx, tag: String) -> void:
	var s0: int = w.rnd.a
	fx.update(w, DT, w.events)
	if w.rnd.a != s0:
		h.ok(false, "fx.update drew from w.rnd (" + tag + ")")
	w.events.clear()


func run(h) -> void:
	var root := Node3D.new()
	h.tree.root.add_child(root)
	_test_mage(h)
	_test_npc(h, root)
	_test_wind(h, root)
	_test_post(h)
	var w = World.new()
	w.spawning = false
	w.P.adm.noai = true
	var fx = FxRoot.new()
	root.add_child(fx)
	fx.setup(null)
	_test_aura(h, w, fx, root)
	_test_hits(h, w, fx)
	root.free()
	h.finished = true


func _count_meshes(n: Node) -> int:
	var c := 1 if n is MeshInstance3D else 0
	for ch in n.get_children():
		c += _count_meshes(ch)
	return c


## mkMage anime: 38 piezas (piernas, túnica con ribetes, mangas acampanadas, cara, melena en mechones,
## moño y diadema) + el sprite del orbe.
func _test_mage(h) -> void:
	var m = MageModel.new()
	var g: Node3D = m.build("#7a3aa0")
	h.eq(m.parts, 38, "mkMage mesh count (without the orb)")
	h.eq(_count_meshes(g), 39, "mkMage meshes + orb sprite")
	h.near(g.scale.x, 1.35, 1e-6, "mage group scale 1.35")
	h.near(m.body.position.y, 0.5, 1e-6, "body y .5")
	h.ok(m.leg_l.position.is_equal_approx(Vector3(-0.08, -0.08, 0)) and m.leg_r.position.is_equal_approx(Vector3(0.08, -0.08, 0)), "legs at ±.08,-.08")
	h.ok(m.arm_l.position.is_equal_approx(Vector3(-0.19, 0.34, 0)) and m.arm_r.position.is_equal_approx(Vector3(0.19, 0.34, 0)), "arms at ±.19,.34")
	h.ok(m.cape.position.is_equal_approx(Vector3(0, 0.38, -0.15)), "cape pivot (0,.38,-.15)")
	for nm in ["RobeSkirt", "RobeTorso", "Belt", "CapeCloth", "Head", "HairBun", "Circlet", "GlowOrb"]:
		h.ok(g.find_child(nm, true, false) != null, "mage part " + nm)
	var torso := g.find_child("RobeTorso", true, false) as MeshInstance3D
	h.ok((torso.material_override as StandardMaterial3D).albedo_color.is_equal_approx(Color("#7a3aa0")), "robe colour #7a3aa0")
	var skirt := g.find_child("RobeSkirt", true, false) as MeshInstance3D
	var exp2 := (Color("#7a3aa0").srgb_to_linear() * 0.65).linear_to_srgb()
	var c2: Color = (skirt.material_override as StandardMaterial3D).albedo_color
	h.ok(Color(c2.r, c2.g, c2.b).is_equal_approx(Color(exp2.r, exp2.g, exp2.b)), "lower robe = robe x .65 (linear)")
	var belt := g.find_child("Belt", true, false) as MeshInstance3D
	var em := belt.material_override as StandardMaterial3D
	h.ok(em.emission_enabled and is_equal_approx(em.emission_energy_multiplier, 1.6), "elm emissive 1.6")
	h.ok(m.orb.get_parent() == m.arm_r and m.orb.position.is_equal_approx(Vector3(0, -0.36, 0.05)), "orb on the right arm")
	# idle animHero({hs:0,ground:true}): arms sway, orb stays visible (h.hero unset)
	m.anim({"hs": 0.0, "ground": true}, 0.0)
	var a0: float = m.arm_l.rotation.x
	h.near(a0, -0.08, 1e-6, "idle arm x at t=0: -.08+sin(0)*.05")
	m.anim({"hs": 0.0, "ground": true}, 0.7)
	h.near(m.arm_l.rotation.x, -0.08 + sin(0.7 * 2.2) * 0.05, 1e-6, "idle arm sway")
	h.near(m.body.position.y, 0.5 + sin(0.7 * 2.6) * 0.012, 1e-6, "idle breathing")
	h.ok(m.orb.visible, "mage orb visible")
	h.near(m.orb.scale.x, 0.3 + 0.05 * sin(0.7 * 6), 1e-6, "orb pulse .3+.05sin(6t)")
	h.near(m.cape.rotation.x, 0.25 + sin(0.7 * 9) * 0.08, 1e-6, "cape idle sway")
	g.free()


func _village_world():
	var w = World.new()
	w.village = {"x": 200.0, "z": 200.0, "h": 5.0, "fx": 205.0, "fz": 195.0, "nx": 203.0, "nz": 202.0}
	return w


func _test_npc(h, root: Node3D) -> void:
	var w = _village_world()
	var props = WorldProps.new()
	root.add_child(props)
	props._village(w)
	h.ok(props.village_built and props.npc != null, "village + Maestra Ilia built")
	h.ok(props.npc_model != null and props.npc_model.get_script() == MageModel, "Ilia uses mkMage (mage_model.gd)")
	h.ok(props.npc.find_child("Mage", true, false) != null, "mage rig under the NPC node")
	h.ok(props.npc.find_child("Hero", true, false) == null, "no tinted hero stand-in")
	h.ok(props.npc.position.is_equal_approx(Vector3(203, Terrain.height(203, 202), 202)), "NPC at (V.x+3, H, V.z+2)")
	var labels := []
	for c in props.npc.get_children():
		if c is Label3D:
			labels.append(c)
	h.eq(labels.size(), 2, "label + quest marker")
	h.ok(labels.size() == 2 and labels[0].text == "Maestra Ilia" and is_equal_approx(labels[0].position.y, 1.7 * 1.35), "label 'Maestra Ilia' at y 1.7 of the scaled group")
	h.ok(labels.size() == 2 and labels[1].text == "!" and labels[1].modulate.is_equal_approx(Color("#ffd84a")), "yellow '!' marker")
	# far player: no turn
	w.P.pos = Vector3(203, 5, 230)
	props.npc.rotation.y = 0.0
	props.animate(w, DT, 1.0)
	h.near(props.npc.rotation.y, 0.0, 1e-9, "no turn when the player is >= 10 m away")
	# near player (to the +x side): turns 8 % per frame toward atan2(dx,dz)
	w.P.pos = Vector3(208, 5, 202)
	var target := atan2(5.0, 0.0)
	props.animate(w, DT, 1.0)
	h.near(props.npc.rotation.y, target * 0.08, 1e-6, "first frame: rot += wrapA(target-rot)*.08")
	for i in 200:
		props.animate(w, DT, 1.0 + i * DT)
	h.near(props.npc.rotation.y, target, 1e-3, "NPC faces the player after a while")
	h.near(props.npc_model.arm_l.rotation.x, -0.08 + sin((1.0 + 199 * DT) * 2.2) * 0.05, 1e-6, "NPC idles with animHero")
	# marker: visible when no quest progress / done
	w.P.q = {"i": 0, "n": 2, "done": false}
	props.animate(w, DT, 5.0)
	h.ok(not props.npc_mark.visible, "marker hidden while the quest is in progress")
	w.P.q = {"i": 0, "n": 2, "done": true}
	props.animate(w, DT, 5.0)
	h.ok(props.npc_mark.visible, "marker shown when the quest is done")
	props.free()


func _test_wind(h, root: Node3D) -> void:
	var w = World.new()
	w.trees = [
		{"x": 10.0, "z": 10.0, "h": 3.0, "s": 1.0, "sy": 1.0, "rot": 0.3, "k": 0, "c": Color(0.2, 0.5, 0.2), "removed": false},
		{"x": 20.0, "z": 15.0, "h": 4.0, "s": 1.1, "sy": 1.0, "rot": 1.3, "k": 1, "c": Color(0.3, 0.6, 0.2), "removed": false}]
	var props = WorldProps.new()
	root.add_child(props)
	props._trees(w)
	for pair in [["pine", props.pine_mat, 0.035, 0.024, 0.85], ["round", props.round_mat, 0.05, 0.035, 0.8]]:
		var m = pair[1]
		h.ok(m is ShaderMaterial, "%s material is a ShaderMaterial" % pair[0])
		if not (m is ShaderMaterial):
			continue
		var code: String = (m as ShaderMaterial).shader.code
		h.ok(code.contains("uTime * 1.6 + ip.x * 0.21 + ip.y * 0.13") and code.contains("uTime * 1.2 + ip.y * 0.19"), "%s: addWind frequencies" % pair[0])
		h.ok(code.contains("COLOR.rgb"), "%s: albedo from the instance colour" % pair[0])
		h.near(float(m.get_shader_parameter("amt")), pair[2], 1e-9, "%s: amt" % pair[0])
		h.near(float(m.get_shader_parameter("amt_z")), pair[3], 1e-9, "%s: (amt*.7).toFixed(3)" % pair[0])
		h.near(float(m.get_shader_parameter("from_y")), 2.5, 1e-9, "%s: from 2.5" % pair[0])
		h.near(float(m.get_shader_parameter("rough")), pair[4], 1e-9, "%s: roughness" % pair[0])
	h.ok(props.trees_mm[1].use_colors and props.trees_mm[2].use_colors, "pine/round multimeshes carry instance colours")
	var mi: MultiMeshInstance3D = null
	for c in props.get_children():
		if c is MultiMeshInstance3D and c.multimesh == props.trees_mm[1]:
			mi = c
	h.ok(mi != null and mi.material_override == props.pine_mat, "pine instances use the wind material")
	props.animate(w, DT, 3.25)
	h.near(float(props.pine_mat.get_shader_parameter("uTime")), 3.25, 1e-9, "windU = time (pine)")
	h.near(float(props.round_mat.get_shader_parameter("uTime")), 3.25, 1e-9, "windU = time (round)")
	props.free()


func _test_post(h) -> void:
	var env := Environment.new()
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	FxSky.apply_post(env)
	h.eq(env.tonemap_mode, Environment.TONE_MAPPER_ACES, "ACESFilmicToneMapping")
	h.near(env.tonemap_exposure, 1.0, 1e-9, "toneMappingExposure 1")
	h.ok(env.glow_enabled, "bloom pass → glow on")
	h.near(env.glow_intensity, 0.45, 1e-6, "bloom strength .45")
	h.near(env.glow_hdr_threshold, 0.88, 1e-6, "bloom threshold .88")
	h.eq(env.glow_blend_mode, Environment.GLOW_BLEND_MODE_ADDITIVE, "bloom adds")
	h.ok(env.adjustment_enabled, "grade pass → adjustments")
	h.near(env.adjustment_saturation, 1.06, 1e-6, "grade saturation 1.06 (dry)")
	h.near(env.adjustment_contrast, 1.1, 1e-6, "grade contrast 1.1")
	h.ok(env.adjustment_color_correction != null, "grade tint ramp")
	# main-like owner: setup() applies it to main.env, update() follows uWet
	var sky = FxSky.new()
	var main_like := _MainLike.new()
	main_like.env = Environment.new()
	sky.setup(main_like)
	h.eq(main_like.env.tonemap_mode, Environment.TONE_MAPPER_ACES, "setup applies the post chain to main.env")
	sky.set_wet(1.0)
	h.near(main_like.env.adjustment_saturation, 1.06 - 0.35, 1e-6, "uWet 1 → saturation .71")
	sky.free()
	main_like.free()


class _MainLike extends Node:
	var env: Environment


func _test_aura(h, w, fx, root: Node3D) -> void:
	var hv = HeroVisual.new()
	root.add_child(hv)
	fx.hero_vis = hv
	var P = w.P
	P.hand = "arma"
	P.draw_t = 3.0
	hv.anim(P, 0.0, DT)
	frame(h, w, fx, "aura none")
	h.ok(fx.aura == null or not fx.aura.visible, "no aura without a fusion")
	P.fus = {"katana": {"e": "fuego", "r": 3, "lv": 3}}
	var e0: int = fx.stats.aura_emits
	for i in 120:
		hv.anim(P, i * DT, DT)
		frame(h, w, fx, "aura fuego")
	h.ok(fx.aura != null and fx.aura.visible, "aura visible with a fusion on the weapon in hand")
	h.ok(fx.aura != null and fx.aura.get_parent() == hv.model.w_hand, "aura on the hand weapon node")
	h.ok(fx.aura_color.is_equal_approx(Color(Ref.t("FEL").fuego.c)), "aura colour = FEL.fuego.c")
	var n: int = fx.stats.aura_emits - e0
	h.eq(n, 0, "sin chispas de la fusión en la mano (fx_root.gd _fus_aura, petición del usuario)")
	# sheathed weapon → hidden (if(!h.visible)return)
	P.set_meta("sheathed", true) # M: the weapon stays in hand until sheathed (hero_visual.held_drawn)
	P.draw_t = 0.0
	hv.anim(P, 3.0, DT)
	frame(h, w, fx, "aura sheathed")
	h.ok(not fx.aura.visible, "aura hidden when the weapon is on the back")
	# staff in hand with its own fusion, other element
	P.hand = "baculo"
	P.fus["aprendiz"] = {"e": "hielo", "r": 1, "lv": 1}
	hv.anim(P, 3.1, DT)
	frame(h, w, fx, "aura staff")
	h.ok(fx.aura.visible and fx.aura.get_parent() == hv.model.s_hand, "aura moves to the staff")
	h.ok(fx.aura_color.is_equal_approx(Color(Ref.t("FEL").hielo.c)), "aura colour = FEL.hielo.c")
	P.dead = 5.0
	frame(h, w, fx, "aura dead")
	h.ok(not fx.aura.visible, "no aura while dead")
	P.dead = 0.0
	P.fus = {}
	frame(h, w, fx, "aura cleared")
	h.ok(not fx.aura.visible, "aura hidden when the fusion is gone")
	P.hand = "arma"


func _test_hits(h, w, fx) -> void:
	var P = w.P
	P.pos = Vector3(0, Terrain.ground(0, 8), 8)
	var a: Dictionary = Mobs.mk_mob(w, "oso", 0.0, 9.6, null, {"lvl": 30, "rar": 0})
	var b: Dictionary = Mobs.mk_mob(w, "oso", 0.6, 10.0, null, {"lvl": 30, "rar": 0})
	a.hp = 1e6
	b.hp = 1e6
	w.events.clear()
	var s0: Dictionary = fx.stats.duplicate()
	# plain katana swing hitting both
	Combat.melee_hit(w, {"p": P.pos, "f": 0.0, "w": "katana", "big": false, "mu": 1.0, "sd": 1})
	var nf := 0
	for ev in w.events:
		if ev.k == "floater":
			nf += 1
	h.eq(nf, 2, "katana swing: 2 floaters (both bears hit)")
	frame(h, w, fx, "melee")
	h.eq(fx.stats.hit_bursts - s0.hit_bursts, 2, "one hit burst per hit floater")
	# spell / pet floaters (no slash before them) get no melee burst
	w.fx({"k": "floater", "p": a.pos, "n": 5.0, "e": "fuego"})
	frame(h, w, fx, "spell floater")
	h.eq(fx.stats.hit_bursts - s0.hit_bursts, 2, "no hit burst without a slash")
	# rayo fusion: fus_burst + chain events; fusProc floaters are not extra hit bursts
	var s1: Dictionary = fx.stats.duplicate()
	Combat.melee_hit(w, {"p": P.pos, "f": 0.0, "w": "katana", "big": false, "mu": 1.0, "sd": 1, "fe": "rayo", "fr": 3, "fl": 3})
	var kinds := {}
	for ev in w.events:
		kinds[ev.k] = kinds.get(ev.k, 0) + 1
	h.eq(int(kinds.get("fus_burst", 0)), 2, "fusProc emits one fus_burst per target")
	h.eq(int(kinds.get("chain", 0)), 2, "rayo chains to the other bear (each way)")
	frame(h, w, fx, "melee rayo")
	h.eq(fx.stats.hit_bursts - s1.hit_bursts, 2, "rayo: still one hit burst per target")
	h.eq(fx.stats.fus_bursts - s1.fus_bursts, 2, "fus_burst drawn per target")
	h.eq(fx.stats.chains - s1.chains, 2, "chainFx drawn per chain event")
	h.eq(fx.count_trans("chain"), 2, "chain bolts alive")
	var cn = null
	for e in fx.trans:
		if e.k == "chain":
			cn = e
	if cn != null:
		h.near(float(cn.dur), 0.18, 1e-9, "chain lives .18 s")
		var mc: Color = (cn.node.material_override as StandardMaterial3D).albedo_color
		var ec := Color(Ref.t("FEL").rayo.c)
		h.ok(Color(mc.r, mc.g, mc.b).is_equal_approx(Color(ec.r * 2.5, ec.g * 2.5, ec.b * 2.5)), "chain colour C(F.c)*2.5")
		h.ok((cn.node as MeshInstance3D).mesh.get_surface_count() == 1, "chain bolt mesh built")
	for i in 15:
		frame(h, w, fx, "chain fade")
	h.eq(fx.count_trans("chain"), 0, "chain bolts removed after .18 s")
	# hielo fusion: the extra cold hurt lands at the same spot → no extra burst
	var s2: Dictionary = fx.stats.duplicate()
	Combat.melee_hit(w, {"p": P.pos, "f": 0.0, "w": "katana", "big": false, "mu": 1.0, "sd": 1, "fe": "hielo", "fr": 1, "fl": 1})
	frame(h, w, fx, "melee hielo")
	h.eq(fx.stats.hit_bursts - s2.hit_bursts, 2, "hielo: one hit burst per target")
	h.eq(fx.stats.fus_bursts - s2.fus_bursts, 2, "hielo: fus_burst per target")
