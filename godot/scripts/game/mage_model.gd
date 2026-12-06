## Maestra Ilia's body: port of mkMage(robeCol) (mundo.html 665-685). It returns the same rig as mkHero
## ({g, body, legL, legR, armL, armR, elm, cape, orb}) and is animated by the same animHero (updateNpc,
## mundo.html 1014-1015: animHero(npc.h,{hs:0,ground:true},t)), so this extends hero_model.gd and only
## replaces build(). animHero's gear block is guarded by `if(h.hero)`, which mkMage does not set: the hand
## orb stays visible (anim() re-shows it after the hero code hides it) and there is no gear.
## Aspecto anime (no está en la referencia): cabeza grande con cara pintada (ojos ámbar, anime_face.gd), melena
## larga plateada lavanda con flequillo, moño y diadema; túnica con pechera crema, ribetes dorados, mangas
## acampanadas y bajo dorado; texturas procedurales de anime_tex.gd. Pivotes y nombres como mkMage.
extends "res://scripts/game/hero_model.gd"


func build(robe_col := "#7a3aa0") -> Node3D:
	g = Node3D.new()
	g.name = "Mage"
	g.scale = Vector3.ONE * 1.35
	body = _node("Body", Vector3(0, 0.5, 0), g)
	var rc := Color(robe_col)
	# rc.clone().multiplyScalar(.65): three.js scales the linear colour
	var rc2 := (rc.srgb_to_linear() * 0.65).linear_to_srgb()
	rc2.a = 1.0
	var skin_c := MM.hexc(0xf4cdb0)
	var skin := Tex.mat(skin_c, Tex.skin(), "sph", 0.55)
	var robe := Tex.mat(rc, Tex.cloth(6), "y", 0.65)
	var robe2 := Tex.mat(rc2, Tex.cloth(10), "y", 0.7)
	var inner := Tex.mat(MM.hexc(0xf3e8d2), Tex.cloth(3), "y", 0.7) # pechera crema
	var boot := Tex.mat(MM.hexc(0x6e4630), Tex.leather(), "y", 0.8)
	var gold_c := MM.hexc(0xe8b94a)
	var gold := Tex.mat(Color.WHITE, Tex.metal(gold_c), "y", 0.35, 0.5)
	var gold_t := Tex.mat(Color.WHITE, Tex.metal(gold_c), "z", 0.35, 0.5)
	var gold2 := Tex.mat(Color.WHITE, Tex.metal(gold_c), "y", 0.35, 0.5)
	gold2.cull_mode = BaseMaterial3D.CULL_DISABLED
	var hair_c := MM.hexc(0x9c86d2) # plateado lavanda
	var hair_cap := Tex.mat(Color.WHITE, Tex.hair(hair_c, true), "sph", 0.45)
	var hair_sph := Tex.mat(Color.WHITE, Tex.hair(hair_c, false), "sph", 0.45)
	var hair := Tex.mat(Color.WHITE, Tex.hair(hair_c, false), "y", 0.45)
	var hair_d := Tex.mat(Color.WHITE, Tex.hair(hair_c, false), "y", 0.45) # melena: doble cara
	hair_d.cull_mode = BaseMaterial3D.CULL_DISABLED
	elm = _m(Color.WHITE, 0.4)
	elm.emission_enabled = true
	elm.emission = Color.WHITE
	elm.emission_energy_multiplier = 1.6
	leg_l = _node("LegL", Vector3(-0.08, -0.08, 0), body)
	leg_r = _node("LegR", Vector3(0.08, -0.08, 0), body)
	for L in [leg_l, leg_r]:
		_add(MM.capsule(0.05, 0.28, 4, 8, false), boot, Vector3(0, -0.2, 0), L)
		_add(MM.box(0.095, 0.055, 0.17), boot, Vector3(0, -0.39, 0.03), L)
	var skirt := _add(MM.cyl(0.21, 0.27, 0.26, 16, false, 0.0, TAU, false), robe2, Vector3(0, -0.06, 0), body)
	skirt.name = "RobeSkirt"
	_add(MM.cyl(0.274, 0.274, 0.03, 16, true, 0.0, TAU, false), gold2, Vector3(0, -0.175, 0), body)
	var torso := _add(MM.cyl(0.14, 0.2, 0.38, 16, false, 0.0, TAU, false), robe, Vector3(0, 0.2, 0), body)
	torso.name = "RobeTorso"
	# pechera crema con ribetes dorados (inclinada como el tronco de la túnica)
	_add(MM.box(0.08, 0.34, 0.02), inner, Vector3(0, 0.21, 0.172), body, Vector3(-0.157, 0, 0))
	for s in [-1, 1]:
		_add(MM.box(0.014, 0.34, 0.024), gold, Vector3(s * 0.047, 0.21, 0.172), body, Vector3(-0.157, 0, 0))
	var belt := _add(MM.torus(0.19, 0.032, 8, 24, TAU, false), elm, Vector3(0, 0.03, 0), body, Vector3(PI / 2, 0, 0))
	belt.name = "Belt"
	_add(MM.cyl(0.09, 0.08, 0.08, 14, true, 0.0, TAU, false), gold2, Vector3(0, 0.42, 0), body)
	# cape: PlaneGeometry(.34,.55,1,4).translate(0,-.27,0), DoubleSide, colour rc*.65, at (0,.38,-.15)
	cape = _node("Cape", Vector3(0, 0.38, -0.15), body)
	var cm := _m(rc2, 0.8)
	cm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cmi := _add(MM.plane(0.34, 0.55, 1, 4, false), cm, Vector3(0, -0.27, 0), cape)
	cmi.name = "CapeCloth"
	# brazos: manga acampanada con puño dorado
	arm_l = _node("ArmL", Vector3(-0.19, 0.34, 0), body)
	arm_r = _node("ArmR", Vector3(0.19, 0.34, 0), body)
	for a in [arm_l, arm_r]:
		_add(MM.capsule(0.048, 0.2, 4, 8, false), robe, Vector3(0, -0.13, 0), a)
		_add(MM.cyl(0.052, 0.078, 0.1, 12, true, 0.0, TAU, false), robe2, Vector3(0, -0.25, 0), a)
		_add(MM.torus(0.077, 0.008, 4, 14, TAU, false), gold_t, Vector3(0, -0.3, 0), a, Vector3(PI / 2, 0, 0))
	_add(MM.sphere(0.05, 12, 8, 0.0, TAU, 0.0, PI, false), skin, Vector3(0, -0.33, 0), arm_l)
	_add(MM.sphere(0.055, 12, 8, 0.0, TAU, 0.0, PI, false), skin, Vector3(0, -0.34, 0), arm_r)
	_add(MM.cyl(0.04, 0.045, 0.08, 8, false, 0.0, TAU, false), skin, Vector3(0, 0.45, 0), body)
	var hr := 0.152
	var hc := Vector3(0, 0.575, 0.005)
	var hs := Vector3(0.95, 1.0, 0.96)
	var head := _add(MM.sphere(hr, 24, 16, 0.0, TAU, 0.0, PI, false), skin, hc, body, Vector3.ZERO, hs)
	head.name = "Head"
	Face.add(body, hc, hr, hs, MM.hexc(0xd88a24), hair_c.darkened(0.5), skin_c, true)
	# pelo: casquete con banda de brillo, melena larga por detrás, flequillo, mechones delante de las orejas
	_add(MM.sphere(0.162, 20, 12, 0.0, TAU, 0.0, PI * 0.52, false), hair_cap, Vector3(0, 0.59, -0.01), body, Vector3(-0.25, 0, 0), Vector3(0.97, 1, 1))
	_add(MM.sphere(0.15, 16, 10, 0.0, TAU, 0.0, PI, false), hair_sph, Vector3(0, 0.53, -0.055), body, Vector3.ZERO, Vector3(1.02, 1, 0.8))
	_add(MM.cyl(0.14, 0.2, 0.36, 14, true, 1.25, TAU - 2.5, false), hair_d, Vector3(0, 0.42, -0.02), body)
	for i in 7:
		var t := i / 6.0 - 0.5
		var x := t * 0.22
		var l := 0.09 + (0.02 if i % 2 == 1 else 0.0)
		var by := 0.68 - absf(t) * 0.04
		var z := 0.005 + 0.96 * sqrt(maxf(0.0, hr * hr - x * x - pow(by - l * 0.5 - hc.y, 2))) + 0.01
		_spike(hair, Vector3(x, by - l * 0.45, z), PI - 0.32, t * 0.8, l, 0.028, Vector3(1, 1, 0.5))
	for s in [-1, 1]:
		_spike(hair, Vector3(s * 0.13, 0.47, 0.07), PI - 0.06, s * 0.06, 0.3, 0.032, Vector3(1, 1, 0.6))
	var bun := _add(MM.sphere(0.065, 12, 10, 0.0, TAU, 0.0, PI, false), hair_sph, Vector3(0, 0.7, -0.1), body)
	bun.name = "HairBun"
	var circlet := _add(MM.torus(0.16, 0.014, 8, 28, TAU, false), elm, Vector3(0, 0.61, 0), body, Vector3(PI / 2 + 0.15, 0, 0))
	circlet.name = "Circlet"
	parts = MM.part_count(g)
	orb = MM.glow_sprite(Color.WHITE, 1.0, 1.0, Vector3(0, -0.36, 0.05), arm_r, "GlowOrb")
	orb.scale = Vector3.ONE * 0.35
	return g


## animHero without the `h.hero` gear block: the orb is never hidden (only its scale pulses).
func anim(s: Dictionary, t: float) -> void:
	super.anim(s, t)
	orb.visible = true
