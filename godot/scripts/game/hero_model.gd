## Player body: port of mkHero(lineCol) (mundo.html 617-664), wMesh(id) weapon/staff builder (583-609),
## setGear(h,arma,baculo,hand) (610-616) and animHero(h,s,t) (686-712).
##
## Usage: var h = HeroModel.new(); add_child(h.build("#a01828")); h.set_el("#ff6a2b");
##        h.set_gear(P.eq.arma, P.eq.baculo, P.hand); h.anim(s, t)
## where `s` is animHero's state object: {hs, ground, swim, fly, climb, cast, ride, atk, drawn, dead}.
## Duel poses (duel.gd / melee.gd, not in the reference), from optional keys: guard (bool: weapon raised across
## the body), kick (0..1 progress of a kick, absent/negative = none), stun (bool: reeling after a guard break, a
## hit or a parried swing), feint (1→0: a cancelled windup snapping back to the guard). Swings: atk.p is the
## pose progress melee.gd pose_p maps the windup / release / recovery onto, so long windups read clearly.
## Mobility / feel (player_sim.gd, not in the reference), all optional: roll (0..1 dodge-roll progress),
## mantle (0..1 ledge pull-up), slide (bool, slope slide), land (0..1 landing dip), hurt (0..1 hit
## reaction, decaying), turn (rad/s, banks into turns), sprint (bool, deeper lean), dead_t (s since death:
## animated fall), v2 (bool: breaststroke swim and attack follow-through; without it the reference values
## of animHero are kept exactly). Walk hip sway / shoulder counter-twist, head stabilisation and idle
## breathing ride on channels the reference leaves at rest (body roll, head pivot, arm z).
## Feel keys set by HeroVisual (v2 only): stride (gait phase accumulated from the distance walked, so the
## planted foot moves with the ground: no foot sliding; walk and run amplitudes blend with speed), vy
## (vertical speed in the air: knee drive while rising, legs reaching for the ground while falling),
## grd_t (s since the guard went up: fast raise, parry window held higher), blk / pry (0..1 decaying:
## block recoil, parry deflection), rip (0..1 riposte window: cocked to strike), kb (0..1 knockback lean).
##
## Geometry comes from mob_models.gd's three.js-exact builders with smooth normals (mkHero materials are
## not flat-shaded); ExtrudeGeometry blades and octahedra are faceted as in three.js. Capsules use
## Godot's CapsuleMesh. Sprites (orb, staff glow) are additive billboard quads with glowTex.
## Every node uses Euler order XYZ like three.js.
extends RefCounted

const MM := preload("res://scripts/game/mob_models.gd")
const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const FreerunPose := preload("res://scripts/game/freerun_pose.gd") # vault / climb / leap poses (freerun.gd)
const Face := preload("res://scripts/game/anime_face.gd")
const Tex := preload("res://scripts/game/anime_tex.gd")
const Toon := preload("res://scripts/game/toon_kit.gd")
const HeroVrm := preload("res://scripts/game/hero_vrm.gd")
const WeaponLook := preload("res://scripts/game/weapon_look.gd")
const HEAD_R := 0.158 # cabeza anime: más grande y redonda que la de mkHero (.138)
const CAPE_SCL := Vector3(0.9, 0.8, 1) # capa algo más estrecha y corta: se ven las botas y los faldones

var g: Node3D
var body: Node3D
var leg_l: Node3D
var leg_r: Node3D
var arm_l: Node3D
var arm_r: Node3D
var cape: Node3D
var orb: MeshInstance3D
var elm: StandardMaterial3D
var w_back: Node3D
var w_hand: Node3D
var w_hand_l: Node3D
var s_back: Node3D
var s_hand: Node3D
var gear_k := ""
var hand := "arma"
var wt := "puno"
var parts := 0 # meshes built by mkHero (without gear)
## Procedural extras (not in the reference): head pivot (head stabilisation / look), created lazily in
## anim() from the meshes above the neck, and the death-fall start time for callers without "dead_t".
var head_p: Node3D
## Gait (v2 stride): leg length in metres (hip to sole, x1.35 scale) used to turn speed into stride phase.
const STRIDE_L := 0.59
## Swings (v2): the upper body twists at most ~66° (TWIST_LIM); the rest of the reference's swing is carried
## by the arm across the body. The hips lead (HIP_SHARE of the twist, at once) and the shoulders follow
## with a short lag; the legs keep the hips' heading. Between combo hits the pose blends instead of
## snapping to idle; the cape is a damped spring (lags, overshoots a little, settles).
const TWIST_SOFT := 0.85
const TWIST_LIM := 1.15
const HIP_SHARE := 0.55
const SHOULDER_LAG := 0.035 # s
const BLEND_T := 0.22 # s of pose blending after an attack starts / ends
const BLEND_TAU := 0.05
const CAPE_K := 110.0
const CAPE_ZETA := 0.55
var _lt := -1.0 # t of the last anim() call
var _upper := 0.0 # shoulders' twist (lagging)
var _blend := 0.0
var _last_atk := ""
var _out := [] # last applied channels (pose blending)
var _cape := Vector4.ZERO # x angle, x velocity, yaw, yaw velocity
var _cape_on := false


## Twist limited to TWIST_LIM, soft past TWIST_SOFT.
static func limit_twist(tw: float) -> float:
	var a := absf(tw)
	if a <= TWIST_SOFT:
		return tw
	return signf(tw) * (TWIST_SOFT + (TWIST_LIM - TWIST_SOFT) * tanh((a - TWIST_SOFT) / (TWIST_LIM - TWIST_SOFT)))
var _spin_y := 0.0 # giro 360 de una acrobacia aérea (se suma tras dar forma al giro del torso)
var vrm = null # hero_vrm.gd: modelo VRoid del estilo anime (se monta en el primer anim dentro del árbol)
var vrm_char := "heroe" # personaje (hero_vrm.gd CHARS); main.gd pone el del ajuste «personaje» al jugador local
var _vrm_tried := false


static func _m(c: Color, r := 0.7, metal := 0.0) -> StandardMaterial3D:
	return MM.std(c, r, metal)


static func _node(nm: String, pos: Vector3, parent: Node3D) -> Node3D:
	var n := Node3D.new()
	n.name = nm
	n.rotation_order = EULER_ORDER_XYZ
	n.position = pos
	parent.add_child(n)
	return n


static func _add(mesh: Mesh, m: Material, pos: Vector3, p: Node3D, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.rotation_order = EULER_ORDER_XYZ
	if m is BaseMaterial3D and m.has_meta("uv"): # material con textura (anime_tex.gd): la malla necesita UV
		mesh = Tex.uv(mesh, String(m.get_meta("uv")))
	o.mesh = mesh
	o.material_override = m
	o.position = pos
	o.rotation = rot
	o.scale = scl
	p.add_child(o)
	return o


## Aspecto anime (no está en la referencia): cabeza grande y redonda con cara pintada (anime_face.gd), pelo
## castaño en mechones con flequillo, abrigo largo crema con ribetes dorados sobre túnica turquesa, esclavina y
## forro de la capa del color del jugador (line_col), botas y guantes de cuero. Pivotes, nombres y animaciones
## son los de mkHero.
func build(line_col := "#a01828") -> Node3D:
	g = Node3D.new()
	g.name = "Hero"
	g.scale = Vector3.ONE * 1.35
	body = _node("Body", Vector3(0, 0.5, 0), g)
	var lc := Color(line_col)
	var skin_c := MM.hexc(0xf2c9ab)
	# materiales con texturas procedurales (anime_tex.gd): tela con pliegues, cuero con costuras, metal con
	# reflejo pintado y pelo con degradado y banda de brillo
	var skin := Tex.mat(skin_c, Tex.skin(), "sph", 0.6)
	var coat := Tex.mat(MM.hexc(0xf0e4cc), Tex.cloth(6), "y") # abrigo crema
	var coat2 := Tex.mat(MM.hexc(0xf0e4cc), Tex.cloth(9), "y") # faldones: doble cara
	coat2.cull_mode = BaseMaterial3D.CULL_DISABLED
	var tunic := Tex.mat(MM.hexc(0x2a8496), Tex.cloth(4), "y", 0.65) # túnica turquesa
	var tunic2 := Tex.mat(MM.hexc(0x2a8496), Tex.cloth(4), "y", 0.65)
	tunic2.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pants := Tex.mat(MM.hexc(0x3c4a82), Tex.cloth(3), "y", 0.75)
	var leather := Tex.mat(MM.hexc(0x9a6038), Tex.leather(), "y", 0.6)
	var leather_t := Tex.mat(MM.hexc(0x9a6038), Tex.leather(), "z", 0.6)
	var boot := Tex.mat(MM.hexc(0x74482e), Tex.leather(), "y", 0.6)
	var gold_c := MM.hexc(0xe8b94a)
	var gold := Tex.mat(Color.WHITE, Tex.metal(gold_c), "y", 0.35, 0.5)
	var gold_t := Tex.mat(Color.WHITE, Tex.metal(gold_c), "z", 0.35, 0.5) # aros y bordes (toros)
	var gold2 := Tex.mat(Color.WHITE, Tex.metal(gold_c), "y", 0.35, 0.5)
	gold2.cull_mode = BaseMaterial3D.CULL_DISABLED
	var team := Tex.mat(lc, Tex.cloth(10), "sph") # esclavina del color del jugador
	var hair_c := MM.hexc(0x84482e)
	var hair_cap := Tex.mat(Color.WHITE, Tex.hair(hair_c, true), "sph", 0.5) # casquete con la banda de brillo
	var hair_back := Tex.mat(Color.WHITE, Tex.hair(hair_c, false), "sph", 0.5)
	var hair := Tex.mat(Color.WHITE, Tex.hair(hair_c, false), "y", 0.5)
	var hair2 := Tex.mat(Color.WHITE, Tex.hair(hair_c.lightened(0.12), false), "y", 0.5) # mechones con reflejo
	elm = _m(Color.WHITE, 0.3, 0.6)
	elm.emission_enabled = true
	elm.emission = Color.WHITE
	elm.emission_energy_multiplier = 1.6
	# piernas largas: pantalón, botas altas de cuero con vuelta y hebilla dorada
	leg_l = _node("LegL", Vector3(-0.075, -0.08, 0), body)
	leg_r = _node("LegR", Vector3(0.075, -0.08, 0), body)
	for L in [leg_l, leg_r]:
		_add(MM.capsule(0.05, 0.17, 4, 8, false), pants, Vector3(0, -0.09, 0), L)
		_add(MM.cyl(0.057, 0.047, 0.25, 10, false, 0.0, TAU, false), boot, Vector3(0, -0.3, 0), L)
		_add(MM.cyl(0.066, 0.06, 0.05, 10, false, 0.0, TAU, false), leather, Vector3(0, -0.185, 0), L)
		_add(MM.box(0.09, 0.05, 0.17), boot, Vector3(0, -0.418, 0.028), L)
		_add(MM.torus(0.053, 0.007, 4, 12, TAU, false), gold_t, Vector3(0, -0.31, 0), L, Vector3(PI / 2, 0, 0))
	# torso esbelto: abrigo abierto por delante sobre la túnica, ribetes dorados, cinturón con hebilla y bolsa
	_add(MM.cyl(0.128, 0.11, 0.4, 16, false, 0.0, TAU, false), coat, Vector3(0, 0.19, 0), body)
	_add(MM.box(0.08, 0.38, 0.02), tunic, Vector3(0, 0.19, 0.114), body)
	for s in [-1, 1]:
		_add(MM.box(0.014, 0.38, 0.024), gold, Vector3(s * 0.047, 0.19, 0.115), body)
	_add(MM.torus(0.118, 0.017, 5, 20, TAU, false), leather_t, Vector3(0, 0.03, 0), body, Vector3(PI / 2, 0, 0))
	_add(MM.box(0.046, 0.04, 0.014), gold, Vector3(0, 0.03, 0.134), body)
	_add(MM.box(0.055, 0.065, 0.04), leather, Vector3(0.12, -0.02, 0.05), body, Vector3(0, 0.5, 0))
	var tails := _add(MM.cyl(0.122, 0.235, 0.36, 16, true, 0.5, TAU - 1.0, false), coat2, Vector3(0, -0.17, 0), body)
	tails.name = "CoatTails"
	_add(MM.cyl(0.238, 0.238, 0.03, 16, true, 0.5, TAU - 1.0, false), gold2, Vector3(0, -0.336, 0), body)
	_add(MM.cyl(0.082, 0.074, 0.09, 14, true, 0.0, TAU, false), tunic2, Vector3(0, 0.43, 0), body)
	# esclavina corta sobre los hombros con borde dorado y broche (brilla con el color del elemento)
	_add(MM.sphere(0.19, 18, 10, 0.0, TAU, 0.0, PI * 0.42, false), team, Vector3(0, 0.31, 0), body, Vector3.ZERO, Vector3(1.08, 0.7, 0.95))
	_add(MM.torus(0.184, 0.009, 5, 24, TAU, false), gold_t, Vector3(0, 0.343, 0), body, Vector3(PI / 2, 0, 0), Vector3(1.08, 0.95, 1))
	_add(MM.torus(0.026, 0.008, 6, 14, TAU, false), gold_t, Vector3(0, 0.36, 0.172), body)
	var brooch := _add(MM.octa(0.028), elm, Vector3(0, 0.36, 0.18), body)
	brooch.name = "Brooch"
	# capa larga rasgada: azul con pliegues, ribete y cenefa dorada bordada; forro del color del jugador
	cape = _node("Cape", Vector3(0, 0.38, -0.15), body)
	var outer := StandardMaterial3D.new()
	outer.vertex_color_use_as_albedo = true
	outer.albedo_texture = Tex.cape(MM.hexc(0x4a6cc4), MM.hexc(0x2c4592), gold_c)
	outer.roughness = 0.85
	var lining := _m(lc.lightened(0.1), 0.8)
	lining.albedo_texture = Tex.cloth(5) # la capa ya trae UV propias (no lleva meta "uv")
	var co := _add(_cape_mesh(true), outer, Vector3.ZERO, cape)
	co.name = "CapeOuter"
	co.set_meta("no_outline", true)
	co.scale = CAPE_SCL
	var ci := _add(_cape_mesh(false), lining, Vector3.ZERO, cape)
	ci.name = "CapeLining"
	ci.set_meta("no_outline", true)
	ci.scale = CAPE_SCL
	ci.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# brazos: hombro abullonado, manga crema, puño vuelto turquesa con aro dorado y guante de cuero
	arm_l = _node("ArmL", Vector3(-0.2, 0.33, 0), body)
	arm_r = _node("ArmR", Vector3(0.2, 0.33, 0), body)
	for a in [arm_l, arm_r]:
		_add(MM.sphere(0.06, 12, 8, 0.0, TAU, 0.0, PI, false), coat, Vector3(0, -0.015, 0), a)
		_add(MM.capsule(0.043, 0.17, 4, 8, false), coat, Vector3(0, -0.13, 0), a)
		_add(MM.cyl(0.056, 0.05, 0.06, 10, false, 0.0, TAU, false), tunic, Vector3(0, -0.235, 0), a)
		_add(MM.torus(0.054, 0.007, 4, 12, TAU, false), gold_t, Vector3(0, -0.208, 0), a, Vector3(PI / 2, 0, 0))
		_add(MM.sphere(0.045, 10, 8, 0.0, TAU, 0.0, PI, false), boot, Vector3(0, -0.31, 0), a, Vector3.ZERO, Vector3(0.95, 1.1, 1))
	# cabeza grande y redonda con cara anime (ojos turquesa)
	_add(MM.cyl(0.036, 0.042, 0.08, 8, false, 0.0, TAU, false), skin, Vector3(0, 0.45, 0), body)
	var hc := Vector3(0, 0.585, 0.005)
	var hs := Vector3(0.95, 1.0, 0.96)
	var head := _add(MM.sphere(HEAD_R, 24, 16, 0.0, TAU, 0.0, PI, false), skin, hc, body, Vector3.ZERO, hs)
	head.name = "Head"
	Face.add(body, hc, HEAD_R, hs, MM.hexc(0x1fa89c), hair_c.darkened(0.45), skin_c)
	# pelo: casquete, volumen de la nuca, flequillo en mechones, mechones laterales y de atrás, y un mechón rebelde
	_add(MM.sphere(0.168, 20, 12, 0.0, TAU, 0.0, PI * 0.52, false), hair_cap, Vector3(0, 0.6, -0.01), body, Vector3(-0.25, 0, 0), Vector3(0.97, 1, 1))
	_add(MM.sphere(0.155, 16, 10, 0.0, TAU, 0.0, PI, false), hair_back, Vector3(0, 0.53, -0.06), body, Vector3.ZERO, Vector3(1.02, 1, 0.8))
	var hr := JS.mulberry(31)
	for i in 9:
		var t := i / 8.0 - 0.5
		var x := t * 0.24
		var l := 0.095 + (0.02 if i % 2 == 1 else 0.0) + (0.012 if i == 4 else 0.0)
		var by := 0.695 - absf(t) * 0.04
		var z := 0.005 + 0.96 * sqrt(maxf(0.0, HEAD_R * HEAD_R - x * x - (by - l * 0.5 - hc.y) * (by - l * 0.5 - hc.y))) + 0.01
		_spike(hair2 if i % 2 == 1 else hair, Vector3(x, by - l * 0.45, z), PI - 0.32, t * 0.7 + (hr.next() - 0.5) * 0.15, l, 0.027, Vector3(1, 1, 0.5))
	for s in [-1, 1]:
		_spike(hair, Vector3(s * 0.138, 0.55, 0.065), PI - 0.08, s * 0.1, 0.2, 0.034, Vector3(1, 1, 0.6))
		_spike(hair2, Vector3(s * 0.15, 0.54, -0.01), PI - 0.02, s * 0.16, 0.22, 0.038, Vector3(1, 1, 0.6))
	for i in 7:
		var a := (i / 6.0 - 0.5) * 2.4
		var l := 0.15 + hr.next() * 0.05
		_spike(hair if i % 2 == 0 else hair2, Vector3(sin(a) * 0.13, 0.6 + hr.next() * 0.04, -0.07 - cos(a) * 0.08), -2.3 - hr.next() * 0.3, -a * 0.5, l, 0.042)
	for i in 3:
		_spike(hair, Vector3(-0.05 + i * 0.05, 0.73, -0.04), -0.7 + (hr.next() - 0.5) * 0.4, (i - 1) * 0.5, 0.1, 0.035)
	_spike(hair2, Vector3(0.012, 0.775, 0.03), 0.5, -0.45, 0.11, 0.013)
	parts = MM.part_count(g)
	orb = MM.glow_sprite(Color.WHITE, 1.0, 1.0, Vector3(0, -0.36, 0.05), arm_r, "GlowOrb")
	orb.scale = Vector3.ONE * 0.35
	return g


## Mechón de pelo: ConeGeometry(r,l,5) con rotación (rx,0,rz); scl aplasta el mechón como una hoja.
func _spike(hair: Material, p: Vector3, rx: float, rz: float, l: float, r: float, scl := Vector3.ONE) -> void:
	_add(MM.cone(r, l, 5, false, false), hair, p, body, Vector3(rx, 0, rz), scl)


## PlaneGeometry(.52,1,6,10).translate(0,-.5,0) con el bajo rasgado (mulberry(77)) y curvada hacia atrás.
## UV del plano (u a lo ancho, v de arriba abajo) para la textura de la capa (anime_tex.gd) y colores por
## vértice casi blancos que oscurecen un poco el bajo (oclusión suave).
## flip: caras y normales invertidas (la cara de fuera, sin depender de CULL_FRONT, que el toon no respeta).
static func _cape_mesh(flip: bool) -> ArrayMesh:
	var d := MM.plane_data(0.52, 1.0, 6, 10)
	var v: PackedVector3Array = d[0]
	var idx: PackedInt32Array = (d[2] as PackedInt32Array).duplicate()
	var cc := PackedColorArray()
	var r0 := JS.mulberry(77)
	var uvs := PackedVector2Array()
	for i in v.size():
		var x := v[i].x
		var y := v[i].y - 0.5
		var k := -y
		var yy := y
		if k > 0.85:
			yy += (r0.next() * 0.22) * ((k - 0.85) / 0.15)
		v[i] = Vector3(x, yy, -x * x * 1.1 - k * 0.08)
		var sh := 1.0 - 0.12 * JS.smooth(0.3, 1.0, k) - 0.08 * x * x / 0.0676
		cc.append(Color(sh, sh, sh))
		uvs.append(Vector2(float(i % 7) / 6.0, floorf(i / 7.0) / 10.0))
	var n := PackedVector3Array()
	n.resize(v.size())
	for i in range(0, idx.size(), 3):
		var a := v[idx[i]]
		var b := v[idx[i + 1]]
		var c := v[idx[i + 2]]
		var fn := (c - b).cross(a - b)
		for k in 3:
			n[idx[i + k]] += fn
	for i in n.size():
		n[i] = n[i].normalized() * (-1.0 if flip else 1.0)
	if flip:
		for i in range(0, idx.size(), 3):
			var t := idx[i + 1]
			idx[i + 1] = idx[i + 2]
			idx[i + 2] = t
	var arr := MM.commit(v, n, idx, false, cc).surface_get_arrays(0)
	arr[Mesh.ARRAY_TEX_UV] = uvs
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## setEl: elm colour/emissive and the hand orb follow the element colour.
func set_el(c: String) -> void:
	var col := Color(c)
	elm.albedo_color = col
	elm.emission = col
	var om := orb.material_override as StandardMaterial3D
	om.albedo_color = Color(col.r, col.g, col.b, om.albedo_color.a)


# ----------------------------------------------------------------------------------------- weapons

## wMesh(id): grip at the origin, blade towards +y.
static func w_mesh(id: String) -> Node3D:
	# Anime style: the Blender weapon of each rarity (assets/armas/<id>.glb, tools/blender/armas.py).
	# Classic style keeps the clean Oathless models below.
	if Toon.active():
		var glb := WeaponLook.model(id)
		if glb != null:
			return glb
	var wp: Dictionary = Ref.t("WPN")
	var sf: Dictionary = Ref.t("STF")
	var W: Dictionary = wp.get(id, {})
	var S: Dictionary = sf.get(id, {})
	var t: String = W.get("t", "baculo") if not W.is_empty() else "baculo"
	var glow: String = W.get("glow", "") if W.get("glow", "") != "" else S.get("glow", "")
	var wglow: bool = not W.is_empty() and W.get("glow", "") != ""
	var g := Node3D.new()
	g.name = "W_" + id
	g.rotation_order = EULER_ORDER_XYZ
	g.set_meta("t", t)
	if t == "arco": # the bow (ranged_models.gd, from Oathless; projectiles.gd)
		return load("res://scripts/game/ranged_models.gd").dress_hero_bow(g)
	if int(W.get("flail", 0)) == 1: # mayal sombrío: haft + simulated chain (flail_chain.gd, shadow_kinds.gd)
		return load("res://scripts/game/flail_chain.gd").dress_hero_flail(g)
	if t == "elfica": # espadas élficas (elf_gear_models.gd)
		return load("res://scripts/game/elf_gear_models.gd").dress_blade(g, id)
	# Oathless weapon models (oath_weapons.gd) for the WPN weapons; this builder stays as the fallback
	var ow: Node3D = load("res://scripts/game/oath_weapons.gd").build_for(id) if not W.is_empty() else null
	if ow != null:
		g.set_meta("oath", ow.get_meta("oath"))
		for c in ow.get_children():
			ow.remove_child(c)
			g.add_child(c)
		ow.free()
		return g
	var steel := MM.std(MM.hexc(0x3a3640 if wglow else 0xc8ccd6), 0.25, 0.9)
	if wglow:
		steel.emission_enabled = true
		steel.emission = Color(glow)
		steel.emission_energy_multiplier = 0.55
	var dark := MM.std(MM.hexc(0x5a3a28), 0.6, 0.2) # astil de madera
	var gold := MM.std(MM.hexc(0xb8903c), 0.3, 0.9)
	var wrap := MM.std(MM.hexc(0x2c2a4a), 0.9, 0.0) # empuñadura índigo
	var gem := MM.basic_lin(Color(glow if glow != "" else "#5a8aff").srgb_to_linear() * 2.2)
	if t == "katana" or t == "daga":
		var dg := t == "daga"
		var L := 0.28 if dg else 0.72
		var hl := 0.1 if dg else 0.22
		_add(MM.cyl(0.017, 0.017, hl, 8, false, 0.0, TAU, false), wrap, Vector3(0, -hl / 2 + 0.04, 0), g)
		var ring := MM.std(MM.hexc(0x6a6a74), 0.4, 0.6)
		for i in (2 if dg else 5):
			_add(MM.torus(0.018, 0.004, 4, 8, TAU, false), ring, Vector3(0, -hl + 0.06 + i * hl / 5, 0), g, Vector3(PI / 2, 0, 0))
		var gr := 0.026 if dg else 0.042
		_add(MM.cyl(gr, gr, 0.012, 10, false, 0.0, TAU, false), gold, Vector3(0, 0.05, 0), g)
		var sh: Array = [[-0.014, 0], [0.018, 0], [0.03, 0.14, 0.006, L], [-0.004, 0.14, -0.014, 0]] if dg else \
			[[-0.012, 0], [0.016, 0], [0.026, 0.4, -0.012, L], [0, 0.4, -0.012, 0]]
		_blade(g, "blade_" + t, sh, 0.006, steel, Vector3(0, 0.056, 0))
		_edge(g, wglow, gem, L * 0.8, 0.08, 0.004)
		if wglow:
			_add(MM.box(0.06, 0.006, 0.02), MM.std(MM.hexc(0x8a1018), 0.8, 0.0), Vector3(0, -0.06, 0), g)
	elif t == "espada" or t == "mandoble":
		var big := t == "mandoble"
		var L := 1.02 if big else 0.7
		var w := 0.06 if big else 0.034
		var hl := 0.26 if big else 0.16
		_add(MM.cyl(0.018, 0.02, hl, 8, false, 0.0, TAU, false), wrap, Vector3(0, -hl / 2 + 0.02, 0), g)
		_add(MM.sphere(0.035 if big else 0.026, 8, 6, 0.0, TAU, 0.0, PI, false), gold, Vector3(0, -hl + 0.01, 0), g)
		_add(MM.box(0.32 if big else 0.2, 0.03, 0.045), gold, Vector3(0, 0.035, 0), g)
		for s in [-1, 1]:
			_add(MM.cone(0.018, 0.08, 5, false, false), gold, Vector3(s * (0.17 if big else 0.11), 0.06, 0), g, Vector3(0, 0, -s * 0.7))
		_add(MM.octa(0.022), gem, Vector3(0, 0.04, 0.026), g)
		_blade(g, "blade_" + t, [[-w, 0], [w, 0], [w * 0.9, L * 0.72], [w * 1.25, L * 0.8], [0, L], [-w * 1.25, L * 0.8], [-w * 0.9, L * 0.72]],
			0.01, steel, Vector3(0, 0.05, 0))
		_edge(g, wglow, gem, L * 0.85, 0.06, 0.01 if big else 0.005)
	elif t == "hacha":
		_add(MM.cyl(0.017, 0.02, 1, 7, false, 0.0, TAU, false), dark, Vector3(0, 0.25, 0), g)
		_add(MM.cone(0.02, 0.09, 5, false, false), gold, Vector3(0, -0.29, 0), g, Vector3(PI, 0, 0))
		for s in [-1, 1]:
			_blade(g, "axe%d" % s, [[0, -0.07], [s * 0.22, -0.16, s * 0.26, 0], [s * 0.22, 0.16, 0, 0.07]], 0.012, steel, Vector3(0, 0.62, 0))
		_add(MM.cone(0.025, 0.14, 5, false, false), steel, Vector3(0, 0.76, 0), g)
		_add(MM.octa(0.03), gem, Vector3(0, 0.62, 0.02), g)
		_edge(g, wglow, gem, 0.3, 0.5, 0.008)
	elif t == "lanza":
		_add(MM.cyl(0.014, 0.016, 1.35, 7, false, 0.0, TAU, false), dark, Vector3(0, 0.3, 0), g)
		_blade(g, "spear", [[-0.035, 0], [0.035, 0], [0, 0.26]], 0.012, steel, Vector3(0, 0.98, 0))
		_add(MM.box(0.13, 0.02, 0.03), gold, Vector3(0, 0.98, 0), g)
		_add(MM.octa(0.022), gem, Vector3(0, 0.99, 0.02), g)
		var rbm := MM.std(MM.hexc(0x9a1020), 0.8)
		rbm.cull_mode = BaseMaterial3D.CULL_DISABLED
		_add(MM.plane(0.04, 0.32, 1, 1, false), rbm, Vector3(0.03, 0.82, 0), g, Vector3(0, 0, 0.15))
	else:
		_add(MM.cyl(0.014, 0.018, 1.15, 7, false, 0.0, TAU, false), dark, Vector3(0, 0.2, 0), g)
		for i in 4:
			_add(MM.torus(0.019, 0.005, 4, 8, TAU, false), gold, Vector3(0, -0.2 + i * 0.25, 0), g, Vector3(PI / 2, 0, 0))
		_add(MM.torus(0.075, 0.008, 6, 20, TAU, false), gold, Vector3(0, 0.86, 0), g)
		if id == "astral" or id == "cetro":
			for i in 8:
				var a := i / 8.0 * 6.283
				_add(MM.cone(0.01, 0.05, 4, false, false), gold, Vector3(sin(a) * 0.09, 0.86 + cos(a) * 0.09, 0), g, Vector3(0, 0, -a))
		elif id == "baculo_glicinia": # épico (grimoire.gd): racimos de flores de cristal colgando del aro
			var petal := MM.std(Color("#c890ff"), 0.4, 0.1)
			petal.emission_enabled = true
			petal.emission = Color("#b866ff")
			petal.emission_energy_multiplier = 0.6
			for i in 6:
				var a := i / 6.0 * TAU
				for j in 3:
					_add(MM.octa(0.018 - j * 0.004), petal, Vector3(sin(a) * 0.08, 0.84 - j * 0.045 + cos(a) * 0.02, cos(a) * 0.03), g)
		elif id == "baculo_abismo": # mítico: cuernos de hueso negro y brasas rojas
			var bone := MM.std(Color("#1a1014"), 0.5, 0.3)
			for sd in [-1, 1]:
				_add(MM.cone(0.022, 0.26, 6, false, false), bone, Vector3(sd * 0.09, 0.95, 0), g, Vector3(0, 0, -sd * 0.55))
				_add(MM.cone(0.016, 0.16, 6, false, false), bone, Vector3(sd * 0.06, 0.74, 0), g, Vector3(0, 0, sd * 2.4))
			MM.glow_sprite(Color("#ff3248"), 1.2, 0.5, Vector3(0, 0.86, 0), g)
		var tip := _add(MM.octa(0.04), gem, Vector3(0, 0.86, 0), g)
		tip.name = "Tip"
		MM.glow_sprite(Color(glow) if glow != "" else Color.WHITE, 0.8, 0.35, Vector3(0, 0.86, 0), g)
	WeaponLook.dress(g, id) # armas por rareza: colores, adornos y brillos (weapon_look.gd)
	return g


static func _blade(g: Node3D, key: String, pts: Array, d: float, m: Material, pos: Vector3) -> void:
	var mi := _add(MM.extrude("ex_%s_%s" % [key, str(pts)], MM.shape_points(pts), d), m, pos, g)
	mi.name = "Blade"


## edge(len,y0,w): glowing edge strip, only for weapons with glow
static func _edge(g: Node3D, wglow: bool, gem: Material, ln: float, y0: float, w: float) -> void:
	if wglow:
		var mi := _add(MM.box(w, ln, 0.012), gem, Vector3(0, y0 + ln / 2, 0), g)
		mi.name = "Edge"


func _free_gear(n: Node3D) -> void:
	if n:
		n.get_parent().remove_child(n)
		n.free()


## setGear(h,arma,baculo,hand)
func set_gear(arma, baculo, hnd: String) -> void:
	var a: String = arma if arma != null else ""
	var b: String = baculo if baculo != null else ""
	var k := a + "|" + b + "|" + hnd
	if gear_k == k:
		return
	gear_k = k
	for n in [w_back, s_back, w_hand, w_hand_l, s_hand]:
		_free_gear(n)
	w_back = null
	s_back = null
	w_hand = null
	w_hand_l = null
	s_hand = null
	var wp: Dictionary = Ref.t("WPN")
	var sf: Dictionary = Ref.t("STF")
	var W: Dictionary = wp.get(a, {})
	if not W.is_empty():
		w_back = w_mesh(a)
		w_back.name = "WBack"
		w_back.position = Vector3(0.15, 0.47, -0.22)
		w_back.rotation = Vector3(0, 0, 2.62)
		body.add_child(w_back)
		w_hand = w_mesh(a)
		w_hand.name = "WHand"
		w_hand.position = Vector3(0, -0.34, 0.02)
		arm_r.add_child(w_hand)
		if W.t == "daga":
			w_hand_l = w_mesh(a)
			w_hand_l.name = "WHandL"
			w_hand_l.position = Vector3(0, -0.33, 0.02)
			arm_l.add_child(w_hand_l)
			w_back.position = Vector3(0.08, 0.05, -0.2)
			w_back.rotation = Vector3(0, 0, 1.9)
	if b != "" and sf.has(b):
		s_back = w_mesh(b)
		s_back.name = "SBack"
		s_back.position = Vector3(0.16, -0.12, -0.25)
		s_back.rotation = Vector3(0, 0, 0.5)
		body.add_child(s_back)
		s_hand = w_mesh(b)
		s_hand.name = "SHand"
		s_hand.position = Vector3(0, -0.34, 0.06)
		s_hand.rotation.x = -0.12
		arm_r.add_child(s_hand)
	hand = hnd
	wt = String(W.t) if not W.is_empty() else "puno"
	_vrm_back_gear()


## Núcleos engarzados en el báculo (grimoire.gd): una gema de su color por núcleo, en corona bajo la punta.
var cores_k := ""
func set_cores(cores: Array) -> void:
	var k := str(cores) + "|" + str(s_hand.get_instance_id() if s_hand != null else 0)
	if k == cores_k:
		return
	cores_k = k
	var Magic = load("res://scripts/data/magic_data.gd")
	for st in [s_hand, s_back]:
		if st == null:
			continue
		var old: Node = (st as Node3D).get_node_or_null("Cores")
		if old != null:
			st.remove_child(old)
			old.free()
		var ring := Node3D.new()
		ring.name = "Cores"
		st.add_child(ring)
		for i in cores.size():
			var a := i / float(maxi(1, cores.size())) * TAU
			var c := Color(Magic.color(String(cores[i])))
			var gem := _add(MM.octa(0.022), MM.basic_lin(c.srgb_to_linear() * 2.0), Vector3(sin(a) * 0.05, 0.74, cos(a) * 0.05), ring)
			gem.name = "Core_" + String(cores[i])


## Con el VRM el pivote del cuerpo sube a la cadera: las armas de la espalda bajan lo mismo.
func _vrm_back_gear() -> void:
	if vrm == null:
		return
	for n in [w_back, s_back]:
		if n != null and not n.has_meta("vrm_y"):
			n.set_meta("vrm_y", true)
			n.position.y -= vrm.hip_g - 0.5


# ------------------------------------------------------------------------------------------ animHero

static func _E(a: float, b: float, x: float) -> float:
	return JS.lerp_js(a, b, x * x * (3 - 2 * x))


## Leg swing amplitude for a horizontal speed: short steps when slow, the walk's .7 from 3 m/s, blending
## into a long running stride (1.0) between 6 and 9 m/s.
static func stride_amp(hs: float) -> float:
	return lerpf(0.7, 1.0, JS.smooth(6.0, 9.0, hs)) * lerpf(0.6, 1.0, JS.smooth(0.6, 3.0, hs))


## Stride phase rate (rad/s) at which the planted foot moves back at exactly the ground speed at
## mid-stance (foot speed STRIDE_L * amp * w = hs).
static func stride_rate(hs: float) -> float:
	return hs / (STRIDE_L * stride_amp(hs))


static func _seg(p: float, a: float, b: float) -> float:
	return clampf((p - a) / (b - a), 0, 1)


func anim(s: Dictionary, t: float) -> void:
	var hs: float = float(s.get("hs", 0.0))
	var ground: bool = s.get("ground", false)
	var swim: bool = s.get("swim", false)
	var fly: bool = s.get("fly", false)
	var climb: bool = s.get("climb", false)
	var cast: bool = s.get("cast", false)
	var dead: bool = s.get("dead", false)
	var ride: String = str(s.get("ride", "")) if s.get("ride") != null else ""
	var v2: bool = bool(s.get("v2", false))
	var roll_k: float = float(s.get("roll", -1.0)) if s.get("roll") != null else -1.0
	var mantle_k: float = float(s.get("mantle", -1.0)) if s.get("mantle") != null else -1.0
	var sliding: bool = bool(s.get("slide", false)) and ground and ride == ""
	var land: float = clampf(float(s.get("land", 0.0)), 0.0, 1.0) if ground and ride == "" and not swim else 0.0
	var hurt: float = clampf(float(s.get("hurt", 0.0)), 0.0, 1.0)
	var turn: float = float(s.get("turn", 0.0))
	var ph := t * (16.0 if hs > 7 else 11.0)
	var gait_v2 := v2 and s.get("stride") != null and ride == ""
	var run_k := 1.0 if hs > 7 else 0.0 # walk → run blend
	if gait_v2:
		ph = float(s.get("stride"))
		run_k = JS.smooth(6.0, 9.0, hs)
	# extra channels (left at rest by the reference)
	var roll_z := 0.0 # body roll: hip sway, banking
	var sway_x := 0.0
	var twist_x := 0.0 # shoulder counter-twist while walking
	var arm_zx := 0.0 # arms out (breathing, running)
	var head_r := Vector3.ZERO
	var leg_zx := 0.0 # extra leg spread (swim kick, slide)
	var lift_l := 0.0 # hip hike of the swinging leg (v2 gait: the swing foot clears the ground)
	var lift_r := 0.0
	var idle := hs <= 0.6 and ground and not swim and not fly and ride == "" and not climb
	# oso: the GLB bear is wider than the reference's sphere bear (creature_visual.gd BEAR_RIDE.spread)
	var leg_spread := 0.77 if ride == "lobo" else (0.88 if ride == "jabali" else (1.0 if ride == "oso" else 0.0))
	if ride == "jabali_acorazado": # armoured war boar: astride the saddle, over the flank plates (boar_kinds.gd MOUNT.spread)
		leg_spread = float(Ref.mount(ride).get("spread", 0.62))
	var lL := 0.0
	var lR := 0.0
	var aL := -0.08 + sin(t * 2.2) * 0.05
	var aR := aL
	var by := 0.5 + sin(t * 2.6) * 0.012
	var lean := 0.0
	if hs > 0.6 and ground:
		var amp := 0.95 if hs > 7 else 0.7
		if gait_v2:
			amp = stride_amp(hs)
		lL = sin(ph) * amp
		lR = -lL
		aL = -sin(ph) * 0.6
		aR = -aL
		by = 0.5 + absf(sin(ph)) * 0.04
		lean = 0.2 if hs > 7 else 0.08
		if gait_v2:
			# arms swing with the stride; walking the body dips as the legs spread (sole stays on the
			# ground), running it rises into the flight phase
			aL = -sin(ph) * minf(0.85, 0.6 * amp / 0.7)
			aR = -aL
			var walk_y := 0.5 + 0.012 - 0.6 * 0.44 * (1.0 - cos(lL))
			var run_y := 0.5 + absf(sin(ph)) * 0.045
			by = lerpf(walk_y, run_y, run_k)
			lean = lerpf(0.08, 0.2, run_k)
			var lift := lerpf(0.05, 0.08, run_k) * minf(1.0, hs / 2.0)
			lift_l = lift * pow(maxf(0.0, -cos(ph)), 1.5) # left foot swings forward while cos(ph) < 0
			lift_r = lift * pow(maxf(0.0, cos(ph)), 1.5)
		if ride == "":
			var wk := minf(1.0, hs / 5.0)
			roll_z = sin(ph) * 0.05 * wk # weight over the stance leg
			sway_x = sin(ph) * 0.012 * wk
			twist_x = -sin(ph) * lerpf(0.08, 0.13, run_k) # shoulders counter the hips
			arm_zx = lerpf(0.04, 0.1, run_k)
			if bool(s.get("sprint", false)) and hs > 8: # sprint / free-run: deeper lean, harder arm pump
				lean = 0.3 + 0.08 * JS.smooth(9.5, 11.5, hs)
				aL *= 1.2
				aR = -aL
				arm_zx = 0.14
	if idle:
		var br := sin(t * 2.6) # same phase as the reference's idle bob
		arm_zx = 0.05 + 0.025 * br
		head_r = Vector3(-0.035 * br, sin(t * 0.37) * 0.16 + sin(t * 0.91) * 0.05, 0.0) # breath + slow look-around
	if not ride.is_empty() or fly:
		roll_z = 0.0
	if ground and ride == "" and not swim:
		roll_z += clampf(-turn * 0.035, -0.22, 0.22) * minf(1.0, hs / 6.0) # bank into turns
	if not ground and not swim and not fly:
		lL = -0.7
		lR = 0.35
		aL = -0.9
		aR = -0.5
		if v2 and s.get("vy") != null and ride == "":
			# jump arc: drive the knee and arm up while rising, float at the apex, reach down for the ground
			var k := clampf(float(s.get("vy")) / 7.0, -1.0, 1.0)
			var up := maxf(0.0, k)
			var dn := maxf(0.0, -k)
			lL = -0.7 - 0.5 * up + 0.42 * dn
			lR = 0.35 - 0.2 * up - 0.38 * dn
			aL = -0.9 - 0.55 * up + 0.25 * dn
			aR = -0.5 + 0.15 * up - 0.4 * dn
			arm_zx = 0.1 + 0.5 * dn
			leg_zx = 0.07 * dn
			lean = 0.1 * up - 0.1 * dn
			head_r.x = 0.15 * dn
	if swim:
		lL = sin(t * 6) * 0.5
		lR = -lL
		aL = -2.6 + sin(t * 3) * 0.6
		aR = -2.6 - sin(t * 3) * 0.6
		lean = 1.2
		if v2 and hs > 0.5: # breaststroke: reach, sweep out and back, recover; frog kick after the pull
			var c := fmod(t * 1.5, 1.0)
			var sweep := JS.smooth(0.25, 0.6, c) * (1.0 - JS.smooth(0.68, 1.0, c))
			var kick := JS.smooth(0.5, 0.72, c) * (1.0 - JS.smooth(0.78, 1.0, c))
			aL = -3.0 + 1.35 * sweep
			aR = aL
			arm_zx = 0.12 + 1.1 * sweep
			lL = 0.1 - 0.9 * kick
			lR = lL
			leg_zx = 0.4 * kick
			lean = 1.25 - 0.12 * sweep
			by = 0.5 + 0.03 * sweep
		elif v2: # treading water: upright, sculling arms, slow kick
			lean = 0.3
			aL = -1.5 + sin(t * 3.0) * 0.25
			aR = -1.5 - sin(t * 3.0) * 0.25
			arm_zx = 0.9 + sin(t * 3.0) * 0.3
			lL = sin(t * 4.0) * 0.4
			lR = -lL
			by = 0.5 + sin(t * 3.0) * 0.02
		head_r.x = -lean * 0.55 # keep looking ahead
	if climb:
		aL = -2.8 + sin(t * 8) * 0.4
		aR = -2.8 - sin(t * 8) * 0.4
		lL = sin(t * 8) * 0.5
		lR = -lL
		lean = -0.15
	if fly:
		var f := minf(1, hs / 14)
		lean = 0.15 + f * 1.15
		lL = 0.12 + sin(t * 3) * 0.08
		lR = 0.22 - sin(t * 3) * 0.08
		aL = 0.3 + f * 0.5
		aR = 0.3 + f * 0.5
		by = 0.5 + sin(t * 2) * 0.03
	if ride != "":
		lL = -1.03 if leg_spread else -1.25
		lR = lL
		if ride == "jabali_acorazado": # war boar: thighs down over the flanks, not knees up (boar_kinds.gd MOUNT.thigh)
			lL = float(Ref.mount(ride).get("thigh", lL))
			lR = lL
		aL = -0.5
		aR = -0.5
		lean = 0.12
		by = 0.5 + sin(t * (16.0 if hs > 8 else 10.0)) * minf(0.04, hs * 0.004)
	if cast:
		aR = -1.5
		aL = -1.1
	if dead:
		lean = -1.45
		by = 0.18
		lL = 0
		lR = 0
		aL = -0.3
		aR = -0.3
		head_r = Vector3.ZERO
		roll_z = 0.0
		twist_x = 0.0
		arm_zx = 0.0
		if s.get("dead_t") != null: # animated fall: knees buckle, topple back, small bounce
			var k := clampf(float(s.get("dead_t")) / 0.8, 0.0, 1.0)
			var buck := JS.smooth(0.0, 0.3, k)
			var fall := JS.smooth(0.15, 0.85, k)
			fall *= fall
			var bounce := sin(clampf((k - 0.82) / 0.18, 0.0, 1.0) * PI) * 0.07
			lean = -1.45 * fall + bounce
			by = JS.lerp_js(0.5, 0.4, buck) + (0.18 - 0.4) * fall
			lL = -0.7 * sin(k * PI)
			lR = -0.35 * sin(k * PI)
			aL = -0.3 - 1.4 * sin(k * PI)
			aR = -0.3 - 1.0 * sin(k * PI)
			arm_zx = 0.5 * sin(k * PI)
			head_r.x = 0.35 * sin(k * PI)
	var aRz := 0.0
	var aLz := 0.0
	var twist := 0.0
	var bz := 0.0
	var hx := 1.9
	var hxL := 1.9
	var A = s.get("atk")
	if A != null and not dead:
		var p := clampf(float(A.get("p", 0.0)), 0, 1)
		var sd: float = float(A.get("side", 1))
		if sd == 0:
			sd = 1
		var big: bool = A.get("big", false)
		var ty: String = A.get("w", "puno")
		var st: String = String(A.get("st", "")) # strike style (combat.gd STYLES, not in the reference)
		hx = 2.3
		if st == "ov": # overhead: weapon raised high, then chopped straight down
			var w := _seg(p, 0, 0.45)
			var s2 := _seg(p, 0.45, 0.7)
			aR = _E(-0.2, -3.0, w) + _E(0, 2.6, s2)
			aRz = -0.15
			if ty == "mandoble" or ty == "hacha":
				aL = aR
				aLz = 0.5
			lean = -0.12 * w + 0.5 * s2
			twist = 0.1 * w
			lL = -0.4 * s2
		elif st == "pk": # stab: drawn back, then thrust forward
			var w := _seg(p, 0, 0.35)
			var s2 := _seg(p, 0.35, 0.55)
			var r := _seg(p, 0.7, 1)
			var k := (w * 0.4 + s2) * (1 - r)
			aR = -1.2 - 0.4 * s2
			aRz = -0.1
			twist = 0.45 * (1 - s2) * (1 - r)
			bz = -0.08 * w + 0.3 * s2 * (1 - r)
			lean = 0.3 * k
			hx = PI
			lL = -0.5 * k
			lR = 0.4 * k
		elif ty == "puno":
			var k := sin(p * PI)
			aR = -1.5 * k
			lean = 0.15 * k
			twist = -0.4 * k
			hx = 1.9
		elif ty == "daga":
			var n := 4.0 if big else 2.0
			var q := fmod(p * n, 1.0)
			var hand_i := int(floor(p * n)) % 2
			var k := sin(q * PI)
			if hand_i:
				aL = -1.55 * k - 0.2
				aLz = 0.25 * k
			else:
				aR = -1.55 * k - 0.2
				aRz = -0.25 * k
			twist = (0.35 if hand_i else -0.35) * k
			lean = 0.18
			hx = 1.6
			hxL = 1.6
		elif ty == "elfica": # espadas élficas (elf_gear_models.gd): arcos fluidos · potente: estocada con zancada
			var ep: Dictionary = load("res://scripts/game/elf_gear_models.gd").swing_pose(p, sd, big)
			aR = ep.aR; aRz = ep.aRz; aL = ep.aL; aLz = ep.aLz; twist = ep.tw; lean = ep.lean; lL = ep.lL; lR = ep.lR; bz = ep.bz; hx = ep.hx
		elif ty == "katana":
			var w := _seg(p, 0, 0.3)
			var s2 := _seg(p, 0.3, 0.62)
			aR = -1.45
			aRz = -0.2
			twist = sd * (_E(0, 1.3, w) - _E(0, 2.9, s2))
			lean = 0.12 + 0.1 * s2
			hx = 2.1
			if big:
				lean = 0.3
				lL = -0.6
				lR = 0.5
		elif ty == "espada":
			if big:
				var k := _seg(p, 0.1, 0.85)
				twist = -k * PI * 2
				aR = -1.5
				aRz = -0.9
				lean = 0.1
			else:
				var w := _seg(p, 0, 0.35)
				var s2 := _seg(p, 0.35, 0.65)
				aR = _E(-0.2, -2.9, w) + _E(0, 2.6, s2)
				aRz = sd * (_E(0, -0.5, w) + _E(0, 1, s2))
				twist = sd * (0.4 * w - 0.8 * s2)
				lean = 0.25 * s2
		elif ty == "lanza":
			var w := _seg(p, 0, 0.35)
			var s2 := _seg(p, 0.35, 0.55)
			var r := _seg(p, 0.7, 1)
			var k := (w * 0.4 + s2) * (1 - r)
			aR = -1.1 - 0.5 * s2
			aL = -1.2 - 0.3 * s2
			aLz = 0.35
			twist = 0.5 * (1 - s2) * (1 - r)
			bz = -0.08 * w + 0.3 * s2 * (1 - r)
			lean = 0.3 * k
			hx = PI
			lL = -0.5 * k
			lR = 0.4 * k
		elif ty == "hacha":
			if big:
				var k := _seg(p, 0.05, 0.9)
				twist = -k * PI * 4
				aR = -1.55
				aRz = -1.3
				aL = -1.4
				aLz = 0.6
				lean = 0.08
			else:
				var w := _seg(p, 0, 0.42)
				var s2 := _seg(p, 0.42, 0.7)
				aR = -1.5
				aRz = -0.5
				aL = -1.3
				aLz = 0.5
				twist = _E(0, 1.6, w) - _E(0, 3.4, s2)
				lean = 0.1 + 0.15 * s2
			hx = 2.5
		elif ty == "mandoble":
			var w := _seg(p, 0, 0.5 if big else 0.45)
			var s2 := _seg(p, 0.5 if big else 0.45, 0.65 if big else 0.68)
			aR = _E(-0.2, -3.05, w) + _E(0, 2.7, s2)
			aL = aR
			aRz = -0.2
			aLz = 0.55
			lean = -0.15 * w + (0.7 if big else 0.45) * s2
			twist = 0.2 * w - 0.1 * s2
			hx = 2.5
			if big and s2 > 0:
				lL = -0.7
				lR = 0.6
	if A != null and not dead and v2:
		# follow-through (feel): the swing carries on past the hit, the body settles; feet planted
		var p2 := clampf(float(A.get("p", 0.0)), 0, 1)
		# anticipation: coil down and back in the wind-up, then snap forward into the strike
		var wu := sin(clampf(p2 / 0.35, 0.0, 1.0) * PI * 0.5) * (1.0 - JS.smooth(0.3, 0.45, p2))
		var snap := sin(clampf((p2 - 0.35) / 0.25, 0.0, 1.0) * PI)
		by -= 0.03 * wu
		lean += -0.07 * wu + 0.07 * snap
		head_r.x += 0.1 * wu
		var ft := sin(clampf((p2 - 0.55) / 0.45, 0.0, 1.0) * PI)
		var sd2: float = float(A.get("side", 1))
		lean += 0.1 * ft
		aR += 0.3 * ft
		twist -= 0.12 * ft * (sd2 if sd2 != 0 else 1.0)
		bz += 0.035 * ft
		if hs < 0.6 and ground:
			var env := sin(p2 * PI)
			lL += -0.28 * env
			lR += 0.22 * env
	# ---- duel poses (duel.gd) ----
	var guard: bool = bool(s.get("guard", false)) and A == null and not dead
	var kick_p: float = float(s.get("kick", -1.0)) if s.get("kick") != null else -1.0
	var pre := [aR, aRz, aL, aLz, twist, lean, lL, lR]
	if guard:
		# weapon hand raised in front of the chest, blade across the body; off hand braced
		aR = -1.35
		aRz = 0.75
		aL = -1.0
		aLz = -0.45
		twist = 0.3
		lean = 0.06
		lL = -0.25
		lR = 0.2
		hx = 1.15
		hxL = 1.15
		if v2 and s.get("grd_t") != null:
			# the guard snaps up in ~.1 s; during the parry window the blade is held higher and forward
			var gt := float(s.get("grd_t"))
			var raise := JS.smooth(0.0, 0.1, gt)
			var par := 1.0 - JS.smooth(0.05, 0.4, gt)
			aR = lerpf(pre[0], aR, raise) - 0.25 * par * raise
			aRz = lerpf(pre[1], aRz, raise) + 0.1 * par
			aL = lerpf(pre[2], aL, raise)
			aLz = lerpf(pre[3], aLz, raise)
			twist = lerpf(pre[4], twist, raise) + 0.12 * par
			lean = lerpf(pre[5], lean, raise) + 0.08 * par
			lL = lerpf(pre[6], lL, raise) - 0.12 * par
			lR = lerpf(pre[7], lR, raise)
	elif kick_p >= 0 and A == null and not dead:
		# front kick: right leg snaps forward and up, body leans back, arms out for balance
		var k := sin(clampf(kick_p, 0, 1) * PI)
		lR = -1.55 * k
		lL = 0.15 * k
		lean = -0.3 * k
		aL = -0.7 * k
		aR = -0.35 * k
		aLz = 0.3 * k
		aRz = -0.3 * k
	elif float(s.get("feint", -1.0)) >= 0.0 and A == null and not dead:
		# feint (melee.gd, Q): the drawn-back blade is pulled in short and snapped back to the guard
		var fk := clampf(float(s.get("feint")), 0.0, 1.0)
		var jerk := sin(fk * PI)
		aR = lerpf(-1.3, -2.4, fk * fk) + 0.25 * jerk
		aRz = lerpf(0.55, -0.3, fk)
		aL = -0.9
		aLz = -0.35
		twist = 0.25 - 0.3 * jerk
		lean = -0.08 * jerk
		lL = -0.25
		lR = 0.25 * jerk
		hx = 1.4
	elif bool(s.get("stun", false)) and A == null and not dead:
		# reeling: slumped, arms low, swaying
		lean = -0.22
		by = 0.46
		aL = 0.15
		aR = 0.15
		twist = sin(t * 6.0) * 0.15
		if v2: # stagger: stumbling steps, swaying, arms hanging loose, head lolling
			lL = sin(t * 7.0) * 0.35 - 0.12
			lR = -sin(t * 7.0) * 0.35 + 0.05
			roll_z = sin(t * 3.5) * 0.1
			arm_zx = 0.22
			head_r = Vector3(0.22, sin(t * 2.3) * 0.2, 0.0)
	elif v2 and A == null and not dead and float(s.get("rip", 0.0)) > 0.0:
		# riposte window after a parry: cocked low and forward, ready to punish
		var rk := JS.smooth(0.0, 0.3, float(s.get("rip")))
		aR = lerpf(aR, -1.05, rk)
		aRz = lerpf(aRz, -0.35, rk)
		twist = lerpf(twist, 0.4, rk)
		lean = lerpf(lean, 0.2, rk)
		by -= 0.03 * rk
		lL = lerpf(lL, -0.35, rk)
		lR = lerpf(lR, 0.25, rk)
		hx = 2.0
	if bool(s.get("sneak", false)) and not dead and ride == "" and not swim and not fly and A == null and not guard and ground:
		# crouch / sneak (Shift, npc_ai.gd perception): low silhouette, leaning in, crouched split stance;
		# walking, short careful steps around it with the arms low and forward
		var cw := minf(1.0, hs / 2.0)
		var cp := sin(ph)
		lean = maxf(lean, 0.45)
		by = 0.35 + absf(cp) * 0.02 * cw
		lL = lerpf(-0.85, -0.3 + cp * 0.6, cw)
		lR = lerpf(0.4, -0.3 - cp * 0.6, cw)
		aL = -0.55 - cp * 0.25 * cw
		aR = -0.45 + cp * 0.25 * cw
		arm_zx = 0.12
		roll_z = cp * 0.04 * cw
		twist_x = 0.0
	if A != null or guard or kick_p >= 0:
		arm_zx = 0.0 # attack / duel poses keep their exact arm angles
	if v2 and not dead:
		var blk: float = clampf(float(s.get("blk", 0.0)), 0.0, 1.0)
		var pry: float = clampf(float(s.get("pry", 0.0)), 0.0, 1.0)
		if blk > 0.0: # a blow stopped on the guard: arms driven back, body rocks back, back foot braces
			var bk := blk * blk
			aR += 0.35 * bk
			aL += 0.25 * bk
			lean -= 0.2 * bk
			by -= 0.03 * bk
			twist -= 0.15 * bk
			lR += 0.2 * bk
			head_r.x -= 0.12 * bk
		if pry > 0.0: # parry: the blade sweeps the blow aside, quick and sharp
			var pk := sin(pry * PI * 0.5)
			aR -= 0.45 * pk
			aRz += 0.35 * pk
			twist += 0.3 * pk
			lean += 0.06 * pk
		var kb: float = clampf(float(s.get("kb", 0.0)), 0.0, 1.0)
		if kb > 0.0 and ride == "" and not swim: # knocked back: torso thrown back, arms flung forward
			lean -= 0.35 * kb
			aL -= 0.7 * kb
			aR -= 0.5 * kb
			arm_zx += 0.35 * kb
			lL -= 0.35 * kb
			lR += 0.25 * kb
			head_r.x += 0.2 * kb
	if not dead and ride == "":
		if land > 0.0: # landing dip: knees give, body sinks and tips forward, arms down
			by -= 0.13 * land
			lean += 0.22 * land
			lL -= 0.45 * land
			lR -= 0.3 * land
			aL += 0.25 * land
			aR += 0.25 * land
			head_r.x -= 0.15 * land
		if sliding: # surfing down the slope: side-on, low, arms out for balance
			twist = 0.85
			twist_x = 0.0
			lean = -0.12
			by = 0.4
			lL = -0.55
			lR = 0.35
			aL = -0.5
			aR = -0.25
			aLz = 0.95
			aRz = -0.95
			leg_zx = 0.15
			roll_z = 0.08
			head_r = Vector3(0.1, -0.7, 0)
		if hurt > 0.0 and roll_k < 0: # hit reaction: snap back, arms flinch, head whips
			var hk := hurt * hurt * (3.0 - 2.0 * hurt)
			lean -= 0.32 * hk
			by -= 0.03 * hk
			twist += 0.18 * hk
			aL -= 0.55 * hk
			aR -= 0.25 * hk
			aLz += 0.35 * hk
			head_r.x -= 0.3 * hk
			roll_z += 0.08 * hk
		if mantle_k >= 0.0: # pull-up: hands on the edge, chest over, knee up, step through
			var mk := clampf(mantle_k, 0.0, 1.0)
			var pull := JS.smooth(0.05, 0.55, mk)
			aL = -2.9 + 1.7 * pull
			aR = aL
			aLz = 0.25
			aRz = -0.25
			lean = 0.25 + 0.35 * JS.smooth(0.25, 0.65, mk) - 0.6 * JS.smooth(0.75, 1.0, mk)
			lL = JS.lerp_js(0.15, -1.55, JS.smooth(0.35, 0.7, mk)) * (1.0 - JS.smooth(0.8, 1.0, mk))
			lR = JS.lerp_js(0.1, -0.7, JS.smooth(0.5, 0.85, mk)) * (1.0 - JS.smooth(0.85, 1.0, mk))
			by = 0.5
			twist = 0.0
			twist_x = 0.0
			roll_z = 0.0
			head_r = Vector3(-0.25 * (1.0 - pull), 0, 0)
		if roll_k >= 0.0: # dodge roll: tuck and turn a full somersault around the chest
			var rk := clampf(roll_k, 0.0, 1.0)
			var tuck := sin(rk * PI)
			var th := TAU * JS.smooth(0.05, 0.9, rk)
			lL = -0.1 - 1.55 * tuck
			lR = lL + 0.15 * tuck
			aL = -0.2 - 1.3 * tuck
			aR = aL
			aLz = 0.35 * tuck
			aRz = -0.35 * tuck
			twist = 0.0
			twist_x = 0.0
			roll_z = 0.0
			arm_zx = 0.0
			lean = th
			var cy := 0.75 - 0.36 * tuck
			by = cy - 0.25 * cos(th)
			bz = -0.25 * sin(th)
			head_r = Vector3(0.7 * tuck, 0, 0)
		var adk: float = float(s.get("adash", -1.0)) if s.get("adash") != null else -1.0
		if adk >= 0.0 and ride == "" and roll_k < 0.0: # dash (player_sim.gd): cuerpo lanzado hacia delante, sobrio
			# 2026-12-10: menos «anime» (inclinación y brazos atrás moderados); hero_visual.gd suma algo de inclinación
			# al nodo y el asentamiento al terminar
			var e := JS.smooth(0.0, 0.22, adk) * (1.0 - JS.smooth(0.7, 1.0, adk)) # entra y se suelta sin saltos
			var air_d: bool = s.get("adash_air", false)
			lean = lerpf(lean, 0.7 if air_d else 0.32, e)
			aL = lerpf(aL, 0.6, e)
			aR = lerpf(aR, 0.75, e)
			aLz = lerpf(aLz, 0.18, e)
			aRz = lerpf(aRz, -0.18, e)
			lL = lerpf(lL, -0.35 if air_d else -0.75, e) # zancada larga y baja, no una patada
			lR = lerpf(lR, 0.55 if air_d else 0.45, e)
			by = lerpf(by, 0.5 if air_d else 0.43, e)
			twist = lerpf(twist, 0.0, e)
			twist_x = lerpf(twist_x, 0.0, e)
			roll_z = lerpf(roll_z, 0.0, e)
			arm_zx = lerpf(arm_zx, 0.0, e)
			head_r = head_r.lerp(Vector3(-0.15, 0, 0), e)
		var trick: String = str(s.get("trick", "")) if s.get("trick") != null else ""
		if trick != "" and not ground and ride == "" and roll_k < 0.0 and adk < 0.0 and A == null:
			var tk: float = clampf(float(s.get("trick_k", 0.0)), 0.0, 1.0)
			var e := JS.smooth(0.0, 0.14, tk) * (1.0 - JS.smooth(0.84, 1.0, tk)) # entra y sale de la pose sin saltos
			var th := TAU * JS.smooth(0.1, 0.86, tk) # giro completo: arranca con anticipación y frena antes de caer
			var tuck := sin(tk * PI)
			match trick:
				"voltereta": # voltereta hacia delante, recogido, alrededor del pecho
					lean = th
					by = 0.68 - 0.22 * cos(th)
					bz = -0.22 * sin(th)
					lL = lerpf(lL, -1.5, e * tuck)
					lR = lerpf(lR, -1.35, e * tuck)
					aL = lerpf(aL, -1.1, e * tuck)
					aR = lerpf(aR, -1.1, e * tuck)
					head_r = Vector3(0.6 * tuck, 0, 0)
				"giro_lateral": # rueda lateral en el aire con las piernas abiertas
					var sd := -1.0 if float(s.get("turn", 0.0)) < 0.0 else 1.0 # hacia el lado al que gira
					roll_z = sd * th
					sway_x = sd * 0.18 * sin(th)
					by = 0.62 - 0.14 * cos(th)
					leg_zx = 0.55 * e
					arm_zx = 0.9 * e
					lL = lerpf(lL, -0.3, e)
					lR = lerpf(lR, 0.2, e)
				"giro360": # tornillo vertical: brazos pegados, piernas juntas, un poco recogido
					_spin_y = th
					aLz = lerpf(aLz, -0.15, e)
					aRz = lerpf(aRz, 0.15, e)
					aL = lerpf(aL, -0.6, e)
					aR = lerpf(aR, -0.6, e)
					lL = lerpf(lL, -0.55, e * tuck)
					lR = lerpf(lR, -0.15, e * tuck)
					lean = lerpf(lean, 0.15, e)
				"combate": # postura de combate en el aire: arma arriba, brazo guía delante, piernas en tijera
					aR = lerpf(aR, -2.5, e)
					aRz = lerpf(aRz, -0.35, e)
					aL = lerpf(aL, -1.3, e)
					aLz = lerpf(aLz, 0.45, e)
					lL = lerpf(lL, -1.1, e)
					lR = lerpf(lR, 0.75, e)
					lean = lerpf(lean, 0.25, e)
					twist = lerpf(twist, 0.45, e)
					head_r = head_r.lerp(Vector3(0.0, -0.3, 0), e)
				"estela": # impulso aéreo con estela: lanzado en horizontal, brazos atrás
					lean = lerpf(lean, 1.15, e)
					aL = lerpf(aL, 1.1, e)
					aR = lerpf(aR, 1.1, e)
					aLz = lerpf(aLz, 0.4, e)
					aRz = lerpf(aRz, -0.4, e)
					lL = lerpf(lL, 0.2, e)
					lR = lerpf(lR, 0.55, e)
					head_r = head_r.lerp(Vector3(-0.45, 0, 0), e)
		# caída libre larga: brazos abiertos, piernas sueltas, la ropa ondea (sin acrobacia ni dash)
		var vy_f: float = float(s.get("vy", 0.0)) if s.get("vy") != null else 0.0
		if bool(s.get("ffall", false)) and roll_k < 0.0 and ride == "" and vy_f < -9.0: # hero_visual.gd decide cuándo
			var fk := JS.smooth(9.0, 18.0, -vy_f)
			var fl := sin(t * 13.0) * 0.06 * fk
			aL = lerpf(aL, -0.5 + fl, fk)
			aR = lerpf(aR, -0.5 - fl, fk)
			aLz = lerpf(aLz, 1.15, fk)
			aRz = lerpf(aRz, -1.15, fk)
			lL = lerpf(lL, -0.45 - fl, fk)
			lR = lerpf(lR, 0.25 + fl, fk)
			lean = lerpf(lean, 0.3, fk)
		if FreerunPose.wants(s): # free-run vault / climb / gap leap (freerun_pose.gd)
			var fc := {"lL": lL, "lR": lR, "aL": aL, "aR": aR, "aLz": aLz, "aRz": aRz, "lean": lean, "by": by, "bz": bz,
				"twist": twist, "twist_x": twist_x, "roll_z": roll_z, "arm_zx": arm_zx, "leg_zx": leg_zx, "head_r": head_r}
			FreerunPose.move(s, t, fc)
			lL = fc.lL; lR = fc.lR; aL = fc.aL; aR = fc.aR; aLz = fc.aLz; aRz = fc.aRz; lean = fc.lean; by = fc.by; bz = fc.bz
			twist = fc.twist; twist_x = fc.twist_x; roll_z = fc.roll_z; arm_zx = fc.arm_zx; leg_zx = fc.leg_zx; head_r = fc.head_r
	# ---- swing shaping, combo blending (v2) ----
	var dts := t - _lt if _lt >= 0.0 else 0.0
	_lt = t
	var live := v2 and dts > 0.0 and dts < 0.2 # a running animation (not a one-off pose)
	var hip_tw := 0.0
	var upper := twist
	if v2 and not dead:
		var spin := false
		var two_hand := false
		if A != null:
			var ty2 := String(A.get("w", ""))
			spin = bool(A.get("big", false)) and (ty2 == "espada" or ty2 == "hacha") # whirlwinds spin the whole body
			two_hand = ty2 == "hacha" or ty2 == "mandoble" or ty2 == "lanza"
		if not spin:
			var lim := limit_twist(twist)
			var extra := twist - lim # carried by the sword arm sweeping across the body
			aRz += 0.8 * extra
			if two_hand:
				aLz += 0.8 * extra
			twist = lim
			hip_tw = HIP_SHARE * twist
			upper = twist
			if live:
				_upper = lerpf(_upper, twist, 1.0 - exp(-dts / SHOULDER_LAG))
				upper = clampf(_upper, -TWIST_LIM, TWIST_LIM)
			else:
				_upper = twist
			head_r.y -= 0.35 * upper if A != null else 0.0 # eyes stay on the target
		else:
			_upper = twist
			hip_tw = twist
		# combo flow: blend into / out of each swing instead of snapping
		var key := "" if A == null else "%s%s%s%s" % [A.get("w", ""), A.get("side", 1), A.get("st", ""), A.get("n", "")] # a morph or the next combo swing blends
		if key != _last_atk:
			_last_atk = key
			_blend = BLEND_T
		var ch := [aL, aR, aLz, aRz, lean, by, lL, lR, upper, hx, bz]
		if live and _blend > 0.0 and _out.size() == ch.size() and not spin and roll_k < 0 and mantle_k < 0:
			_blend -= dts
			var kb2 := 1.0 - exp(-dts / BLEND_TAU)
			for i in ch.size():
				ch[i] = lerpf(_out[i], ch[i], kb2)
			aL = ch[0]; aR = ch[1]; aLz = ch[2]; aRz = ch[3]; lean = ch[4]; by = ch[5]; lL = ch[6]; lR = ch[7]
			upper = ch[8]; hx = ch[9]; bz = ch[10]
			_upper = upper
			if A == null and not guard:
				hip_tw = HIP_SHARE * upper
		elif not live:
			_blend = 0.0
		_out = [aL, aR, aLz, aRz, lean, by, lL, lR, upper, hx, bz]
		twist = upper
	leg_l.rotation.x = lL
	leg_r.rotation.x = lR
	arm_l.rotation.x = aL
	arm_r.rotation.x = aR
	arm_r.rotation.z = aRz - arm_zx
	arm_l.rotation.z = aLz + arm_zx
	body.position.y = by
	body.rotation.x = lean
	body.rotation.y = twist + (twist_x if A == null and not guard else 0.0) + _spin_y
	_spin_y = 0.0
	body.rotation.z = roll_z
	body.position.x = sway_x
	body.position.z = bz
	leg_l.rotation.z = -leg_spread - leg_zx
	leg_l.position.y = -0.08 + (lift_l if gait_v2 and not dead and roll_k < 0 and mantle_k < 0 and not sliding else 0.0)
	leg_r.position.y = -0.08 + (lift_r if gait_v2 and not dead and roll_k < 0 and mantle_k < 0 and not sliding else 0.0)
	leg_r.rotation.z = leg_spread + leg_zx
	# the hips lead: legs keep the hips' heading while the shoulders turn further (v2 swings)
	var leg_y := (hip_tw - twist) if v2 and not dead and absf(twist) <= TWIST_LIM + 1e-6 else 0.0
	leg_l.rotation.y = leg_y
	leg_r.rotation.y = leg_y
	_ensure_head()
	if head_p:
		# head stabilisation: the head keeps level against the lean, roll and counter-twist
		var hl := lean if absf(lean) < 1.6 and roll_k < 0 and not dead else 0.0
		var hdx := -hl * 0.4 if hl > 0 and not swim else 0.0
		head_p.rotation = Vector3(hdx + head_r.x, head_r.y - (twist_x if A == null else 0.0) * 0.7, head_r.z - roll_z * 0.8)
	cape.rotation.x = 0.25 + minf(1, hs / 9) * 0.9 + sin(t * 9) * 0.08 + (0.4 if fly else 0.0) + (0.15 if A != null else 0.0)
	var staff := hand == "baculo" and s_hand != null and not bool(s.get("sheath", false)) # Z: a la espalda (sheath.gd)
	var drawn :=not staff and (A != null or bool(s.get("drawn", false)) or guard or float(s.get("rip", 0.0)) > 0.0) and not dead
	if w_back:
		w_back.visible = not drawn
	if w_hand:
		w_hand.visible = drawn
		w_hand.rotation.x = hx
	if w_hand_l:
		w_hand_l.visible = drawn
		w_hand_l.rotation.x = hxL
	if s_back:
		s_back.visible = not staff
	if s_hand:
		s_hand.visible = staff
	orb.visible = staff
	if staff:
		orb.position = Vector3(0, 0.51, -0.04)
	orb.scale = Vector3.ONE * (0.7 if cast else 0.3 + 0.05 * sin(t * 6))
	if roll_k >= 0.0 and not dead: # the cape wraps the tucked body instead of flapping through the somersault
		cape.rotation.x = 0.35
	elif sliding:
		cape.rotation.x = 1.0 + sin(t * 14) * 0.1
	if v2 and not dead:
		# cape: damped spring towards the pose's angle; it trails the shoulders' turn and settles
		var tx := cape.rotation.x
		var yaw_now := body.rotation.y
		if not live or not _cape_on:
			_cape = Vector4(tx, 0.0, yaw_now, 0.0)
			_cape_on = true
		else:
			var c := 2.0 * CAPE_ZETA * sqrt(CAPE_K)
			var n := int(ceil(dts / 0.008))
			var h := dts / n
			for i in n:
				_cape.y += (CAPE_K * (tx - _cape.x) - c * _cape.y) * h
				_cape.x += _cape.y * h
				_cape.w += (CAPE_K * 0.6 * (yaw_now - _cape.z) - c * 0.8 * _cape.w) * h
				_cape.z += _cape.w * h
		cape.rotation.x = clampf(_cape.x, 0.0, 1.6)
		cape.rotation.y = clampf(_cape.z - yaw_now, -0.6, 0.6)
	else:
		cape.rotation.y = 0.0
		_cape_on = false
	# envainar / desenvainar (sheath.gd): la mano sube al hombro a por el arma y vuelve
	var shk := float(s.get("sheath_k", -1.0))
	if shk >= 0.0 and not dead and A == null:
		arm_r.rotation = arm_r.rotation.lerp(Vector3(-2.7, 0.0, 0.45), sin(clampf(shk, 0.0, 1.0) * PI))
	# estilo anime: el modelo VRoid (hero_vrm.gd) copia la pose de los pivotes
	if vrm != null and vrm.ch != vrm_char and HeroVrm.valid(vrm_char): # otro personaje elegido en el menú
		vrm.detach()
		vrm = null
		_vrm_tried = false
		gear_k = "" # las armas se rehacen (la espalda baja según la cadera del VRM nuevo)
	if vrm == null and not _vrm_tried and g.is_inside_tree():
		_vrm_tried = true
		if Toon.active() and HeroVrm.available():
			vrm = HeroVrm.new(vrm_char)
			vrm_char = vrm.ch
			vrm.attach(self)
			_vrm_back_gear()
	if vrm != null:
		vrm.pose(self, s, t)



## First-person view (main.gd, V): the body stays drawn so the player sees their own arms and weapon
## swing (the same poses as third person), but everything at eye height that would fill the screen is
## hidden: head, face, hair, helmet (head pivot), collar, neck and cape. Hidden parts still cast shadows.
var first_person := false
func set_first_person(on: bool) -> void:
	if on == first_person or body == null:
		return
	first_person = on
	_ensure_head()
	var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if on else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var hide: Array = [head_p, cape, leg_l, leg_r] # legs: the viewmodel is lifted (main.gd FP_RAISE)
	for c in body.get_children():
		if c is MeshInstance3D and ((c as MeshInstance3D).position.y >= 0.38 or (c as MeshInstance3D).position.y < -0.05):
			hide.append(c) # collar, neck, back of the shoulder cape; coat tails and lower belt
	for n in hide:
		_shadow_only(n, mode, on)


func _shadow_only(n: Node, mode: int, on: bool) -> void:
	if n is GeometryInstance3D:
		var gi := n as GeometryInstance3D
		if n.name == "CapeLining" and not on:
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			gi.cast_shadow = mode
	for c in n.get_children():
		_shadow_only(c, mode, on)


## Moves the meshes above the neck (head, face, hair, and anything already worn there) under a
## "HeadPivot" node at the neck so the head can turn and stay level (head stabilisation). Lazy, once.
func _ensure_head() -> void:
	if head_p != null or body == null:
		return
	head_p = Node3D.new()
	head_p.name = "HeadPivot"
	head_p.rotation_order = EULER_ORDER_XYZ
	head_p.position = Vector3(0, 0.47, 0)
	body.add_child(head_p)
	for c in body.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).position.y >= 0.47 and c != orb:
			var mi := c as MeshInstance3D
			body.remove_child(mi)
			head_p.add_child(mi)
			mi.position -= head_p.position
