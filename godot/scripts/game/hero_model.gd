## Player body: port of mkHero(lineCol) (mundo.html 617-664), wMesh(id) weapon/staff builder (583-609),
## setGear(h,arma,baculo,hand) (610-616) and animHero(h,s,t) (686-712).
##
## Usage: var h = HeroModel.new(); add_child(h.build("#a01828")); h.set_el("#ff6a2b");
##        h.set_gear(P.eq.arma, P.eq.baculo, P.hand); h.anim(s, t)
## where `s` is animHero's state object: {hs, ground, swim, fly, climb, cast, ride, atk, drawn, dead}.
## Duel poses (duel.gd, not in the reference), from optional keys: guard (bool: weapon raised across the
## body), kick (0..1 progress of a kick, absent/negative = none), stun (bool: reeling after a guard break).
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
	var ph := t * (16.0 if hs > 7 else 11.0)
	# oso: the GLB bear is wider than the reference's sphere bear (creature_visual.gd BEAR_RIDE.spread)
	var leg_spread := 0.77 if ride == "lobo" else (0.88 if ride == "jabali" else (1.0 if ride == "oso" else 0.0))
	var lL := 0.0
	var lR := 0.0
	var aL := -0.08 + sin(t * 2.2) * 0.05
	var aR := aL
	var by := 0.5 + sin(t * 2.6) * 0.012
	var lean := 0.0
	if hs > 0.6 and ground:
		var amp := 0.95 if hs > 7 else 0.7
		lL = sin(ph) * amp
		lR = -lL
		aL = -sin(ph) * 0.6
		aR = -aL
		by = 0.5 + absf(sin(ph)) * 0.04
		lean = 0.2 if hs > 7 else 0.08
	if not ground and not swim and not fly:
		lL = -0.7
		lR = 0.35
		aL = -0.9
		aR = -0.5
	if swim:
		lL = sin(t * 6) * 0.5
		lR = -lL
		aL = -2.6 + sin(t * 3) * 0.6
		aR = -2.6 - sin(t * 3) * 0.6
		lean = 1.2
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
	# ---- duel poses (duel.gd) ----
	var guard: bool = bool(s.get("guard", false)) and A == null and not dead
	var kick_p: float = float(s.get("kick", -1.0)) if s.get("kick") != null else -1.0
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
	leg_l.rotation.x = lL
	leg_r.rotation.x = lR
	arm_l.rotation.x = aL
	arm_r.rotation.x = aR
	arm_r.rotation.z = aRz
	arm_l.rotation.z = aLz
	body.position.y = by
	body.rotation.x = lean
	body.rotation.y = twist
	body.position.z = bz
	leg_l.rotation.z = -leg_spread
	leg_r.rotation.z = leg_spread
	cape.rotation.x = 0.25 + minf(1, hs / 9) * 0.9 + sin(t * 9) * 0.08 + (0.4 if fly else 0.0) + (0.15 if A != null else 0.0)
	var staff := hand == "baculo" and s_hand != null
	var drawn := not staff and (A != null or bool(s.get("drawn", false)) or guard) and not dead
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
