## Player body: port of mkHero(lineCol) (mundo.html 617-664), wMesh(id) weapon/staff builder (583-609),
## setGear(h,arma,baculo,hand) (610-616) and animHero(h,s,t) (686-712).
##
## Usage: var h = HeroModel.new(); add_child(h.build("#a01828")); h.set_el("#ff6a2b");
##        h.set_gear(P.eq.arma, P.eq.baculo, P.hand); h.anim(s, t)
## where `s` is animHero's state object: {hs, ground, swim, fly, climb, cast, ride, atk, drawn, dead}.
## Duel poses (duel.gd, not in the reference), from optional keys: guard (bool: weapon raised across the
## body), kick (0..1 progress of a kick, absent/negative = none), stun (bool: reeling after a guard break).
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
	o.mesh = mesh
	o.material_override = m
	o.position = pos
	o.rotation = rot
	o.scale = scl
	p.add_child(o)
	return o


func build(line_col := "#a01828") -> Node3D:
	g = Node3D.new()
	g.name = "Hero"
	g.scale = Vector3.ONE * 1.35
	body = _node("Body", Vector3(0, 0.5, 0), g)
	var lc := Color(line_col)
	var lcl := lc.srgb_to_linear()
	var skin := _m(MM.hexc(0xdcb89c), 0.6)
	var blk := _m(MM.hexc(0x16141a), 0.75)
	var coat := _m(MM.hexc(0x1e1b24), 0.7)
	var grey := _m(MM.hexc(0x4a4652), 0.7)
	var leather := _m(MM.hexc(0x4a3020), 0.6)
	var brass := _m(MM.hexc(0x9a8a6a), 0.35, 0.8)
	var hair := _m(MM.hexc(0x0e0c12), 0.5)
	elm = _m(Color.WHITE, 0.3, 0.6)
	elm.emission_enabled = true
	elm.emission = Color.WHITE
	elm.emission_energy_multiplier = 1.6
	# piernas: pantalón, botas altas con correas y rodilleras
	leg_l = _node("LegL", Vector3(-0.075, -0.08, 0), body)
	leg_r = _node("LegR", Vector3(0.075, -0.08, 0), body)
	for L in [leg_l, leg_r]:
		_add(MM.capsule(0.058, 0.14, 4, 8, false), blk, Vector3(0, -0.1, 0), L)
		_add(MM.cyl(0.062, 0.056, 0.24, 10, false, 0.0, TAU, false), coat, Vector3(0, -0.29, 0), L)
		_add(MM.box(0.11, 0.055, 0.19), blk, Vector3(0, -0.415, 0.03), L)
		_add(MM.box(0.075, 0.08, 0.03), brass, Vector3(0, -0.17, 0.055), L, Vector3(-0.2, 0, 0))
		for y in [-0.24, -0.34]:
			_add(MM.torus(0.062, 0.009, 4, 12, TAU, false), leather, Vector3(0, y, 0), L, Vector3(PI / 2, 0, 0))
	# torso: abrigo negro de cuello alto, panel gris, cinturones con bolsas
	_add(MM.cyl(0.15, 0.18, 0.42, 16, false, 0.0, TAU, false), coat, Vector3(0, 0.16, 0), body)
	_add(MM.box(0.07, 0.36, 0.02), grey, Vector3(0.03, 0.16, 0.162), body)
	for y in [0.26, 0.1]:
		_add(MM.box(0.31, 0.022, 0.02), grey, Vector3(0, y, 0.155), body)
	var coat2 := coat.duplicate() as StandardMaterial3D
	coat2.cull_mode = BaseMaterial3D.CULL_DISABLED
	var tails := _add(MM.cyl(0.18, 0.25, 0.28, 16, true, 0.32, TAU - 0.64, false), coat2, Vector3(0, -0.12, 0), body)
	tails.name = "CoatTails"
	_add(MM.torus(0.172, 0.018, 5, 20, TAU, false), leather, Vector3(0, -0.01, 0), body, Vector3(PI / 2, 0, 0))
	_add(MM.torus(0.19, 0.014, 5, 20, TAU, false), leather, Vector3(0, -0.07, 0), body, Vector3(PI / 2 + 0.12, 0, 0))
	for xz in [[-0.15, 0.08], [0.15, 0.08], [-0.17, -0.05]]:
		_add(MM.box(0.06, 0.07, 0.04), leather, Vector3(xz[0], -0.04, xz[1]), body)
	_add(MM.box(0.04, 0.04, 0.01), brass, Vector3(0, -0.01, 0.18), body)
	# collar: `.material.side=DoubleSide` changes the shared blk material
	_add(MM.cyl(0.105, 0.1, 0.11, 14, true, 0.0, TAU, false), blk, Vector3(0, 0.43, 0), body)
	blk.cull_mode = BaseMaterial3D.CULL_DISABLED
	# capa corta sobre los hombros y broche (brilla con el color del elemento)
	_add(MM.sphere(0.25, 18, 10, 0.0, TAU, 0.0, PI * 0.45, false), coat, Vector3(0, 0.27, 0), body, Vector3.ZERO, Vector3(1, 0.85, 0.92))
	_add(MM.torus(0.03, 0.009, 6, 14, TAU, false), brass, Vector3(-0.06, 0.36, 0.17), body)
	var brooch := _add(MM.octa(0.022), elm, Vector3(-0.06, 0.36, 0.18), body)
	brooch.name = "Brooch"
	_add(MM.sphere(0.1, 10, 8, 0.0, TAU, 0.0, PI * 0.5, false), coat, Vector3(0, 0.4, -0.11), body, Vector3(-0.9, 0, 0))
	# capa larga rasgada: negra por fuera, forro de color por dentro y degradado rojizo abajo
	cape = _node("Cape", Vector3(0, 0.38, -0.15), body)
	var cm := _cape_mesh(lcl)
	var outer := StandardMaterial3D.new()
	outer.vertex_color_use_as_albedo = true
	outer.roughness = 0.85
	outer.cull_mode = BaseMaterial3D.CULL_FRONT # side: BackSide
	var co := _add(cm, outer, Vector3.ZERO, cape)
	co.name = "CapeOuter"
	var inner := _m(Color(lcl * 0.55).linear_to_srgb(), 0.8)
	var ci := _add(cm, inner, Vector3.ZERO, cape)
	ci.name = "CapeLining"
	ci.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# brazos: mangas, brazales y guantes sin dedos
	arm_l = _node("ArmL", Vector3(-0.2, 0.33, 0), body)
	arm_r = _node("ArmR", Vector3(0.2, 0.33, 0), body)
	for a in [arm_l, arm_r]:
		_add(MM.capsule(0.05, 0.18, 4, 8, false), coat, Vector3(0, -0.12, 0), a)
		_add(MM.cyl(0.056, 0.05, 0.11, 10, false, 0.0, TAU, false), blk, Vector3(0, -0.25, 0), a)
		_add(MM.torus(0.055, 0.008, 4, 10, TAU, false), leather, Vector3(0, -0.22, 0), a, Vector3(PI / 2, 0, 0))
		_add(MM.torus(0.052, 0.008, 4, 10, TAU, false), brass, Vector3(0, -0.28, 0), a, Vector3(PI / 2, 0, 0))
		_add(MM.sphere(0.048, 10, 8, 0.0, TAU, 0.0, PI, false), blk, Vector3(0, -0.33, 0), a)
	# cabeza: piel clara, ojos gris violeta, cejas serias y pelo negro despeinado
	_add(MM.cyl(0.045, 0.05, 0.08, 8, false, 0.0, TAU, false), skin, Vector3(0, 0.44, 0), body)
	var head := _add(MM.sphere(0.138, 24, 16, 0.0, TAU, 0.0, PI, false), skin, Vector3(0, 0.565, 0), body, Vector3.ZERO, Vector3(1, 1.05, 1))
	head.name = "Head"
	var eye := _m(MM.hexc(0x6a6290), 0.3)
	var pup := MM.basic_hex(0x14101c)
	var wht := MM.basic_hex(0xeeeaf4)
	for s in [-1, 1]:
		_add(MM.sphere(0.03, 10, 8, 0.0, TAU, 0.0, PI, false), wht, Vector3(s * 0.052, 0.562, 0.118), body, Vector3.ZERO, Vector3(1, 0.62, 0.42))
		_add(MM.sphere(0.022, 10, 8, 0.0, TAU, 0.0, PI, false), eye, Vector3(s * 0.052, 0.562, 0.126), body, Vector3.ZERO, Vector3(1, 0.85, 0.45))
		_add(MM.sphere(0.011, 6, 5, 0.0, TAU, 0.0, PI, false), pup, Vector3(s * 0.052, 0.562, 0.134), body)
		_add(MM.box(0.05, 0.009, 0.01), hair, Vector3(s * 0.05, 0.598, 0.128), body, Vector3(0, 0, s * 0.28))
	_add(MM.sphere(0.152, 20, 12, 0.0, TAU, 0.0, PI * 0.56, false), hair, Vector3(0, 0.585, -0.015), body, Vector3(-0.18, 0, 0))
	var hr := JS.mulberry(31)
	for i in 9:
		var x := -0.12 + i * 0.03
		var rx := 2.55 + hr.next() * 0.25
		var rz := x * 2.4 + (hr.next() - 0.5) * 0.35
		var l := 0.15 + hr.next() * 0.05
		_spike(hair, Vector3(x, 0.625 - absf(x) * 0.25, 0.122 - absf(x) * 0.12), rx, rz, l, 0.03)
	for s in [-1, 1]:
		for i in 3:
			_spike(hair, Vector3(s * 0.138, 0.6 - i * 0.05, 0.03 - i * 0.04), 0.2, s * (2.4 + hr.next() * 0.3), 0.12, 0.032)
	for i in 9:
		var a := (i / 8.0 - 0.5) * 2.4
		var y := 0.6 + hr.next() * 0.04
		var rx := -2 - hr.next() * 0.35
		var l := 0.14 + hr.next() * 0.05
		_spike(hair, Vector3(sin(a) * 0.12, y, -0.1 - cos(a) * 0.04), rx, -a * 0.5, l, 0.04)
	for i in 4:
		var rx := -0.9 + (hr.next() - 0.5) * 0.5
		var rz := (hr.next() - 0.5) * 0.9
		_spike(hair, Vector3(-0.05 + i * 0.033, 0.7, -0.02), rx, rz, 0.09, 0.03)
	parts = MM.part_count(g)
	orb = MM.glow_sprite(Color.WHITE, 1.0, 1.0, Vector3(0, -0.36, 0.05), arm_r, "GlowOrb")
	orb.scale = Vector3.ONE * 0.35
	return g


## spike(x,y,z,rx,rz,l=.13,r=.035): ConeGeometry(r,l,5) hair, rotation (rx,0,rz)
func _spike(hair: Material, p: Vector3, rx: float, rz: float, l: float, r: float) -> void:
	_add(MM.cone(r, l, 5, false, false), hair, p, body, Vector3(rx, 0, rz))


## PlaneGeometry(.52,1,6,10).translate(0,-.5,0) with the torn hem (mulberry(77)), curved back and
## the vertex-colour gradient; smooth normals (computeVertexNormals).
static func _cape_mesh(lc: Color) -> ArrayMesh:
	var d := MM.plane_data(0.52, 1.0, 6, 10)
	var v: PackedVector3Array = d[0]
	var idx: PackedInt32Array = d[2]
	var cc := PackedColorArray()
	var r0 := JS.mulberry(77)
	for i in v.size():
		var x := v[i].x
		var y := v[i].y - 0.5
		var k := -y
		var yy := y
		if k > 0.85:
			yy += (r0.next() * 0.22) * ((k - 0.85) / 0.15)
		var red := JS.smooth(0.45, 1, k) * 0.55
		v[i] = Vector3(x, yy, -x * x * 1.1 - k * 0.08)
		cc.append(Color(0.08 + lc.r * red, 0.07 + lc.g * red * 0.6, 0.09 + lc.b * red * 0.7))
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
		n[i] = n[i].normalized()
	return MM.commit(v, n, idx, false, cc)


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
	var dark := MM.std(MM.hexc(0x18161c), 0.6, 0.4)
	var gold := MM.std(MM.hexc(0xb8903c), 0.3, 0.9)
	var wrap := MM.std(MM.hexc(0x141016), 0.9, 0.0)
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
		var tip := _add(MM.octa(0.04), gem, Vector3(0, 0.86, 0), g)
		tip.name = "Tip"
		MM.glow_sprite(Color(glow) if glow != "" else Color.WHITE, 0.8, 0.35, Vector3(0, 0.86, 0), g)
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
			if bool(s.get("sprint", false)) and hs > 8:
				lean = 0.3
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
	if bool(s.get("sneak", false)) and not dead and ride == "" and not swim and not fly and A == null and not guard:
		# sneaking (npc_ai.gd perception, key N): crouched low, leaning in, short careful steps
		lean = maxf(lean, 0.42)
		by -= 0.13
		lL = lL * 0.55 - 0.45
		lR = lR * 0.55 - 0.15
		aL = minf(aL, -0.45)
		aR = minf(aR, -0.35)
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
		var key := "" if A == null else "%s%s" % [A.get("w", ""), A.get("side", 1)]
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
	body.rotation.y = twist + (twist_x if A == null and not guard else 0.0)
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
	var staff := hand == "baculo" and s_hand != null
	var drawn := not staff and (A != null or bool(s.get("drawn", false)) or guard or float(s.get("rip", 0.0)) > 0.0) and not dead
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
