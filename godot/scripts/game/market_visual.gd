## Aspecto de los mercados neutrales de civs.gd (mundo.html «mercados»): fuente con cristal dorado, anillo de
## 12 postes con estandartes de las cuatro razas, 6 puestos (4 con mercader, el de oro y uno de barriles) y los
## mercaderes. Solo primitivas; no usa w.rnd. build(w) devuelve un Node3D listo para añadir a la escena.
extends Node3D

const T := preload("res://scripts/world/terrain.gd")
const Civs := preload("res://scripts/sim/civs.gd")
const D := preload("res://scripts/data/civ_data.gd")

## colores de los mercaderes por raza: piel, ropa, pelo
const LOOK := {"elfo": ["#f0d4b4", "#2e6a3a", "#f0d890"], "orco": ["#5d7a3a", "#4a3626", "#1a1410"],
	"enano": ["#e0a888", "#3a4a7a", "#a8582a"], "delfo": ["#5c4c6e", "#2a1e3a", "#eae6f4"]}

var _mats := {}


static func build(w) -> Node3D:
	var n = load("res://scripts/game/market_visual.gd").new()
	n.name = "Markets"
	for m in Civs.markets(w):
		n._market(m)
	return n


func _mat(c: String, emit := 0.0) -> StandardMaterial3D:
	var key := "%s|%f" % [c, emit]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c)
	m.roughness = 0.85
	if emit > 0:
		m.emission_enabled = true
		m.emission = Color(c)
		m.emission_energy_multiplier = emit
	_mats[key] = m
	return m


func _put(mesh: Mesh, mat: Material, x: float, y: float, z: float, ry := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = Vector3(x, y, z)
	mi.rotation.y = ry
	add_child(mi)
	return mi


func _box(sx: float, sy: float, sz: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(sx, sy, sz)
	return b


func _cyl(rt: float, rb: float, h: float, seg := 8) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = seg
	return c


func _market(m: Dictionary) -> void:
	var mx: float = m.x
	var mz: float = m.z
	var R: float = m.R
	var wood := _mat("#8a6a4a")
	var stone := _mat("#e8e4d8")
	# fuente central con cristal dorado
	var y := T.height(mx, mz)
	_put(_cyl(2.0, 2.2, 0.9, 16), stone, mx, y + 0.3, mz)
	_put(_cyl(1.95, 1.95, 0.05, 16), _mat("#3a8ac8", 0.4), mx, y + 0.72, mz)
	_put(_cyl(0.25, 0.35, 2.6), stone, mx, y + 1.3, mz)
	var cr := _put(SphereMesh.new(), _mat("#ffd24a", 3.0), mx, y + 3.0, mz)
	cr.scale = Vector3(0.45, 0.6, 0.45)
	var lt := OmniLight3D.new()
	lt.light_color = Color("#ffd890")
	lt.omni_range = 14
	lt.light_energy = 1.2
	lt.position = Vector3(mx, y + 3.2, mz)
	add_child(lt)
	# anillo de postes con estandartes
	var rcs: Array = D.RC.values()
	for k in 12:
		var a := k / 12.0 * TAU
		var x := mx + sin(a) * R
		var z := mz + cos(a) * R
		var yy := T.height(x, z)
		_put(_cyl(0.12, 0.15, 3.0, 6), wood, x, yy + 1.4, z)
		_put(_box(0.7, 1.4, 0.04), _mat(rcs[k % 4]), x, yy + 2.1, z, a + PI / 2)
		_put(SphereMesh.new(), _mat("#ffd890", 2.0), x, yy + 3.05, z).scale = Vector3(0.18, 0.18, 0.18)
	# puestos
	var races := ["elfo", "orco", "enano", "delfo", "", ""]
	for k in 6:
		var race: String = races[k]
		var a: float = k / 6.0 * 6.283 + 0.52
		var x := mx + sin(a) * 9
		var z := mz + cos(a) * 9
		var yy := T.height(x, z)
		for o in [[-1.5, -1.1], [1.5, -1.1], [-1.5, 1.1], [1.5, 1.1]]:
			var px: float = x + cos(a) * o[0] + sin(a) * o[1]
			var pz: float = z - sin(a) * o[0] + cos(a) * o[1]
			_put(_cyl(0.08, 0.08, 2.8, 5), wood, px, T.height(px, pz) + 1.3, pz)
		var roof: String = D.RC[race] if race != "" else ("#d8a830" if k == 4 else "#e8e0d0")
		_put(_box(3.6, 0.1, 2.8), _mat(roof), x, yy + 2.75, z, a)
		var cx := mx + sin(a) * 7.9
		var cz := mz + cos(a) * 7.9
		var cy := T.height(cx, cz)
		_put(_box(3.0, 1.0, 0.7), _mat("#6a4a2a"), cx, cy + 0.5, cz, a)
		var goods := ["#d8a830", "#9a6a3a", "#8a4ad8", "#e0365f"]
		for i in 4:
			_put(_box(0.35, 0.3, 0.35), _mat(goods[(i + k) % 4]), cx + cos(a) * (i - 1.5) * 0.65, cy + 1.15, cz - sin(a) * (i - 1.5) * 0.65, a)
		if race == "":
			for i in 3:
				var ba: float = a + (i - 1) * 0.25
				var bx := mx + sin(ba) * 10.5
				var bz := mz + cos(ba) * 10.5
				_put(_cyl(0.45, 0.45, 0.9, 10), wood, bx, T.height(bx, bz) + 0.45, bz)
	for v in m.mer:
		_merchant(v)


## Mercader: figura sencilla con los colores de su raza (las orejas puntiagudas para elfos, barba para enanos).
func _merchant(v: Dictionary) -> void:
	var L: Array = LOOK.get(v.race, LOOK.elfo)
	var g := Node3D.new()
	g.name = "mer_" + String(v.race)
	g.position = Vector3(v.x, v.y, v.z)
	g.rotation.y = v.ry
	add_child(g)
	var short: bool = v.race == "enano"
	var wide: float = 1.3 if v.race == "orco" or short else 1.0
	var hl: float = 0.5 if short else 0.9 # altura de las piernas
	var cloth := _mat(L[1])
	var skin := _mat(L[0])
	var body := MeshInstance3D.new()
	body.mesh = _cyl(0.28 * wide, 0.36 * wide, 0.75, 10)
	body.material_override = cloth
	body.position.y = hl + 0.37
	g.add_child(body)
	var robe := MeshInstance3D.new()
	robe.mesh = _cyl(0.36 * wide, 0.46 * wide, hl, 10)
	robe.material_override = cloth
	robe.position.y = hl / 2
	g.add_child(robe)
	var head := MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = 0.2
	hs.height = 0.42
	head.mesh = hs
	head.material_override = skin
	head.position.y = hl + 0.95
	g.add_child(head)
	var hair := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.21
	hm.height = 0.24
	hair.mesh = hm
	hair.material_override = _mat(L[2])
	hair.position = Vector3(0, hl + 1.06, -0.03)
	g.add_child(hair)
	if v.race == "elfo" or v.race == "delfo":
		for s in [-1, 1]:
			var ear := MeshInstance3D.new()
			ear.mesh = _box(0.04, 0.05, 0.16)
			ear.material_override = skin
			ear.position = Vector3(s * 0.2, hl + 1.0, -0.02)
			ear.rotation = Vector3(0.5, s * 0.9, 0)
			g.add_child(ear)
	if short:
		var beard := MeshInstance3D.new()
		beard.mesh = _box(0.3, 0.32, 0.12)
		beard.material_override = _mat(L[2])
		beard.position = Vector3(0, hl + 0.78, 0.17)
		g.add_child(beard)
	if v.race == "orco":
		for s in [-1, 1]:
			var tusk := MeshInstance3D.new()
			tusk.mesh = _cyl(0.0, 0.025, 0.1, 5)
			tusk.material_override = _mat("#e8e0c8")
			tusk.position = Vector3(s * 0.07, hl + 0.88, 0.18)
			g.add_child(tusk)
	for s in [-1, 1]:
		var arm := MeshInstance3D.new()
		arm.mesh = _cyl(0.07, 0.08, 0.6, 6)
		arm.material_override = cloth
		arm.position = Vector3(s * 0.38 * wide, hl + 0.45, 0.08)
		arm.rotation.x = -0.4
		g.add_child(arm)
