## Maestra Ilia's body: port of mkMage(robeCol) (mundo.html 665-685). It returns the same rig as mkHero
## ({g, body, legL, legR, armL, armR, elm, cape, orb}) and is animated by the same animHero (updateNpc,
## mundo.html 1014-1015: animHero(npc.h,{hs:0,ground:true},t)), so this extends hero_model.gd and only
## replaces build(). animHero's gear block is guarded by `if(h.hero)`, which mkMage does not set: the hand
## orb stays visible (anim() re-shows it after the hero code hides it) and there is no gear.
## Materials are smooth (no flatShading in mkMage); capsules are Godot CapsuleMesh like the hero.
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
	var skin := _m(MM.hexc(0xe7bf97), 0.55)
	var robe := _m(rc, 0.65)
	var robe2 := _m(rc2, 0.7)
	var dark := _m(MM.hexc(0x2b2118), 0.8)
	var hair := _m(MM.hexc(0x1d1612), 0.45)
	elm = _m(Color.WHITE, 0.4)
	elm.emission_enabled = true
	elm.emission = Color.WHITE
	elm.emission_energy_multiplier = 1.6
	leg_l = _node("LegL", Vector3(-0.08, -0.08, 0), body)
	leg_r = _node("LegR", Vector3(0.08, -0.08, 0), body)
	for L in [leg_l, leg_r]:
		_add(MM.capsule(0.055, 0.28, 4, 8, false), dark, Vector3(0, -0.2, 0), L)
		_add(MM.box(0.1, 0.06, 0.17), dark, Vector3(0, -0.39, 0.03), L)
	var skirt := _add(MM.cyl(0.21, 0.27, 0.26, 16, false, 0.0, TAU, false), robe2, Vector3(0, -0.06, 0), body)
	skirt.name = "RobeSkirt"
	var torso := _add(MM.cyl(0.14, 0.2, 0.38, 16, false, 0.0, TAU, false), robe, Vector3(0, 0.2, 0), body)
	torso.name = "RobeTorso"
	var belt := _add(MM.torus(0.19, 0.032, 8, 24, TAU, false), elm, Vector3(0, 0.03, 0), body, Vector3(PI / 2, 0, 0))
	belt.name = "Belt"
	# cape: PlaneGeometry(.34,.55,1,4).translate(0,-.27,0), DoubleSide, colour rc*.65, at (0,.38,-.15)
	cape = _node("Cape", Vector3(0, 0.38, -0.15), body)
	var cm := _m(rc2, 0.8)
	cm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cmi := _add(MM.plane(0.34, 0.55, 1, 4, false), cm, Vector3(0, -0.27, 0), cape)
	cmi.name = "CapeCloth"
	arm_l = _node("ArmL", Vector3(-0.19, 0.34, 0), body)
	arm_r = _node("ArmR", Vector3(0.19, 0.34, 0), body)
	for a in [arm_l, arm_r]:
		_add(MM.capsule(0.048, 0.24, 4, 8, false), robe, Vector3(0, -0.15, 0), a)
	_add(MM.sphere(0.05, 12, 8, 0.0, TAU, 0.0, PI, false), skin, Vector3(0, -0.33, 0), arm_l)
	_add(MM.sphere(0.055, 12, 8, 0.0, TAU, 0.0, PI, false), skin, Vector3(0, -0.34, 0), arm_r)
	_add(MM.cyl(0.045, 0.05, 0.08, 8, false, 0.0, TAU, false), skin, Vector3(0, 0.43, 0), body)
	var head := _add(MM.sphere(0.14, 24, 16, 0.0, TAU, 0.0, PI, false), skin, Vector3(0, 0.56, 0), body)
	head.name = "Head"
	_add(MM.sphere(0.148, 24, 12, 0.0, TAU, 0.0, PI * 0.55, false), hair, Vector3(0, 0.575, -0.012), body, Vector3(-0.25, 0, 0))
	var bun := _add(MM.sphere(0.065, 12, 10, 0.0, TAU, 0.0, PI, false), hair, Vector3(0, 0.7, -0.1), body)
	bun.name = "HairBun"
	var circlet := _add(MM.torus(0.147, 0.02, 8, 28, TAU, false), elm, Vector3(0, 0.6, 0), body, Vector3(PI / 2 - 0.2, 0, 0))
	circlet.name = "Circlet"
	for ex in [-0.05, 0.05]:
		_add(MM.sphere(0.018, 8, 6, 0.0, TAU, 0.0, PI, false), hair, Vector3(ex, 0.57, 0.128), body)
	parts = MM.part_count(g)
	orb = MM.glow_sprite(Color.WHITE, 1.0, 1.0, Vector3(0, -0.36, 0.05), arm_r, "GlowOrb")
	orb.scale = Vector3.ONE * 0.35
	return g


## animHero without the `h.hero` gear block: the orb is never hidden (only its scale pulses).
func anim(s: Dictionary, t: float) -> void:
	super.anim(s, t)
	orb.visible = true
