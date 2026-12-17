## Aspecto de las armas según su rareza (scripts/data/weapon_tiers.gd), en estilo anime: cuanto más rara,
## más trabajada. hero_model.w_mesh llama a dress(g, id) al final; la Normal se queda como estaba.
##   Poco común: empuñadura verde, guarda de bronce, filo con un brillo verde suave.
##   Raro: hoja azul luminosa, guarda dorada, cordón con borla azul colgando del pomo.
##   Épico: hoja violeta que brilla con halo, flor de glicinia en la guarda, borla doble y pétalos que caen.
##   Legendario: hoja dorada, empuñadura blanca, guarda de oro con alas, colgante de estrella y chispas doradas.
##   Mítico: acero negro con grietas rojas, guarda de pinchos, cadena, halo rojo y brasas.
## Las piezas nuevas llevan meta deco (no cuentan como piezas del héroe) y los brillos no_toon/no_outline.
extends RefCounted

const MM := preload("res://scripts/game/mob_models.gd")
const WT := preload("res://scripts/data/weapon_tiers.gd")

## [y de la guarda, y del pomo, inicio de la hoja, largo de la hoja] en el espacio del arma (+y = punta)
const GEO := {
	"daga": [0.05, -0.07, 0.056, 0.28], "katana": [0.05, -0.19, 0.056, 0.72],
	"espada": [0.035, -0.15, 0.05, 0.7], "mandoble": [0.035, -0.25, 0.05, 1.02],
	"hacha": [0.5, -0.29, 0.47, 0.36], "lanza": [0.98, -0.36, 0.98, 0.26],
}
## colores por rareza: empuñadura, metal de la guarda, hoja (albedo), energía del brillo de la hoja
const WRAP := ["", "#1e4a2c", "#1a2a62", "#3a1a6e", "#ece4d0", "#2a0610"]
const METAL := ["", "#8a7448", "#d0a848", "#e0b858", "#ffd060", "#1a1216"]
const BLADE := ["", "#b8d8c0", "#8ab8ff", "#9a5ae8", "#ffe6a0", "#2a0a10"]
const GLOW_E := [0.0, 0.18, 0.9, 1.6, 1.3, 1.9]


## Arma modelada en Blender (assets/armas/<id>.glb, la genera tools/blender/armas.py) o null si no hay.
## Mallas lisas con texturas pintadas; aquí solo se añaden las partículas y el resplandor de la guarda.
static func model(id: String) -> Node3D:
	var p := "res://assets/armas/%s.glb" % id
	if not ResourceLoader.exists(p):
		return null
	var W: Dictionary = load("res://scripts/data/ref_data.gd").wpn(id)
	var t: String = String(W.get("t", ""))
	var g := Node3D.new()
	g.name = "W_" + id
	g.rotation_order = EULER_ORDER_XYZ
	g.set_meta("t", t)
	g.set_meta("glb", true)
	var m: Node3D = (load(p) as PackedScene).instantiate()
	m.name = "Modelo"
	g.add_child(m)
	_hang_tassel(m)
	var r := WT.tier(id)
	g.set_meta("tier", r)
	if r >= 2 and GEO.has(t):
		var G: Array = GEO[t]
		var col := Color(WT.COLORS[r])
		if r >= 3:
			_deco(MM.glow_sprite(col, 0.45, 0.2 + float(G[3]) * 0.2, Vector3(0, float(G[0]), 0), g, "GuardGlow"), true)
		_particles(g, r, col, Vector3(0, float(G[2]) + float(G[3]) * 0.5, 0), float(G[3]))
	return g


## Física de la borla (cordón, cuenta y borla de tools/blender/armas.py, desde Poco común): las tres piezas
## vienen sueltas con origen en el arma; se cuelgan de un pivote en lo alto del cordón (spring_chain.gd) para
## que se balanceen con los tajos, al correr y al girar.
static func _hang_tassel(m: Node3D) -> Node3D:
	var cord: MeshInstance3D = null
	var parts: Array = []
	for n in m.get_children():
		var s := String(n.name)
		if s.begins_with("Cordon") or s.begins_with("Cuenta") or s.begins_with("Borla"):
			parts.append(n)
			if s.begins_with("Cordon") and n is MeshInstance3D:
				cord = n
	if cord == null:
		return null
	var ab := cord.transform * cord.get_aabb()
	var top := Vector3(ab.position.x + ab.size.x * 0.1, ab.end.y, ab.get_center().z)
	return load("res://scripts/game/spring_chain.gd").hang(m, parts, top)


static func dress(g: Node3D, id: String) -> void:
	var r := WT.tier(id)
	if r <= 0 or WT.BOSS.has(id):
		return
	var t: String = String(g.get_meta("t", ""))
	if not GEO.has(t):
		return
	g.set_meta("tier", r)
	var col := Color(WT.COLORS[r])
	var G: Array = GEO[t]
	var gy: float = G[0]
	var py: float = G[1]
	var b0: float = G[2]
	var bl: float = G[3]
	_recolor(g, r, col)
	var metal := _std(Color(METAL[r]), 0.3, 0.9)
	if r == 4:
		_emit(metal, Color("#ffcf60"), 0.35)
	elif r == 5:
		_emit(metal, Color("#ff1030"), 0.25)
	var cm := _std(col, 0.6, 0.0)
	# Raro+: cordón y borla colgando del pomo
	if r >= 2:
		_tassel(g, Vector3(0.0, py, 0.0), cm, metal, r)
		if r >= 3:
			_tassel(g, Vector3(0.025, py + 0.02, 0.0), cm, metal, r, 0.75)
	# Épico: flor de glicinia (cinco pétalos) en la guarda
	if r == 3:
		var pet := _std(col.lightened(0.25), 0.5)
		_emit(pet, col, 0.6)
		for i in 5:
			var a := i / 5.0 * TAU
			_add(MM.sphere(0.022, 8, 6), pet, Vector3(sin(a) * 0.03, gy + cos(a) * 0.03, 0.012), g, Vector3(0, 0, -a), Vector3(0.7, 1.4, 0.35))
		_add(MM.sphere(0.012, 8, 6), metal, Vector3(0, gy, 0.018), g)
	# Legendario: guarda de oro con alas y estrella
	if r == 4:
		for s in [-1, 1]:
			for k in 3:
				_add(MM.cone(0.012, 0.07 - k * 0.015, 5), metal, Vector3(s * (0.04 + k * 0.012), gy + 0.015 + k * 0.012, 0), g, Vector3(0, 0, -s * (0.9 + k * 0.25)))
		_add(MM.octa(0.02), _glow_mat(Color("#fff0b0"), 1.0), Vector3(0, gy, 0.02), g)
		_add(MM.octa(0.014), metal, Vector3(0, py - 0.09, 0.0), g) # colgante de estrella
	# Mítico: guarda de pinchos negros y cadena
	if r == 5:
		for i in 8:
			var a := i / 8.0 * TAU
			_add(MM.cone(0.011, 0.07 + (i % 2) * 0.04, 4), metal, Vector3(sin(a) * 0.035, gy + cos(a) * 0.035, 0), g, Vector3(0, 0, -a))
		_add(MM.octa(0.016), _glow_mat(Color("#ff2040"), 1.0), Vector3(0, gy, 0.02), g)
		var chain := _std(Color("#3a3036"), 0.35, 0.9)
		for i in 6:
			_add(MM.torus(0.012, 0.0035, 4, 8), chain, Vector3(0.012, py - 0.015 - i * 0.02, 0), g, Vector3(0, (i % 2) * PI / 2, 0))
	# Épico+: halo alrededor de la hoja (brillo aditivo, como las armas de los anime de fantasía)
	if r >= 3:
		for b in g.find_children("Blade", "MeshInstance3D", true, false):
			var h := MeshInstance3D.new()
			h.name = "Aura"
			h.mesh = b.mesh
			h.material_override = _glow_mat(col, 0.28 if r < 5 else 0.36)
			h.position = b.position
			h.rotation = b.rotation
			h.scale = Vector3(1.35, 1.03, 2.6)
			_deco(h, true)
			g.add_child(h)
		_deco(MM.glow_sprite(col, 0.55, 0.22 + bl * 0.25, Vector3(0, gy, 0), g, "GuardGlow"), true)
	# Raro+: partículas a lo largo de la hoja (chispas, pétalos, polvo dorado o brasas)
	if r >= 2:
		_particles(g, r, col, Vector3(0, b0 + bl * 0.5, 0), bl)


## Empuñadura, guarda y hoja con los colores de la rareza (los materiales son propios de este arma).
static func _recolor(g: Node3D, r: int, col: Color) -> void:
	var seen := {}
	var blades := {}
	for mi in g.find_children("Blade", "MeshInstance3D", true, false):
		if mi.material_override != null:
			blades[mi.material_override] = true
	for mi in g.find_children("*", "MeshInstance3D", true, false):
		var m := mi.material_override as StandardMaterial3D
		if m == null or seen.has(m):
			continue
		seen[m] = true
		var a := m.albedo_color
		if blades.has(m):
			m.albedo_color = Color(BLADE[r])
			m.metallic = 0.75
			m.roughness = 0.2
			_emit(m, col, GLOW_E[r])
		elif _near(a, Color("#2c2a4a")): # empuñadura
			m.albedo_color = Color(WRAP[r])
		elif _near(a, Color("#b8903c")) or _near(a, Color("#6a6a74")): # guarda, pomo y anillas
			m.albedo_color = Color(METAL[r])
			if r == 5:
				_emit(m, Color("#ff1030"), 0.2)
		elif _near(a, Color("#5a3a28")) and r >= 4: # astil de madera: lacado
			m.albedo_color = Color(WRAP[r])


static func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.04


static func _std(c: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	return MM.std(c, rough, metal)


static func _emit(m: StandardMaterial3D, c: Color, e: float) -> void:
	if e <= 0.0:
		return
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = e


## Brillo aditivo sin sombreado (halo, gemas).
static func _glow_mat(c: Color, a: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	m.albedo_color = Color(c.r, c.g, c.b, a)
	return m


static func _deco(n: Node, glow := false) -> void:
	n.set_meta("deco", true)
	if glow:
		n.set_meta("no_toon", true)
		n.set_meta("no_outline", true)


static func _add(mesh: Mesh, m: Material, pos: Vector3, p: Node3D, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.rotation_order = EULER_ORDER_XYZ
	o.mesh = mesh
	o.material_override = m
	o.position = pos
	o.rotation = rot
	o.scale = scl
	_deco(o, m is StandardMaterial3D and (m as StandardMaterial3D).shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED)
	p.add_child(o)
	return o


## Cordón con cuentas y borla (cono) colgando del pomo.
static func _tassel(g: Node3D, at: Vector3, cm: Material, metal: Material, r: int, s := 1.0) -> void:
	var L := 0.1 * s
	_add(MM.cyl(0.003, 0.003, L, 4), cm, at + Vector3(0, -L / 2, 0), g)
	_add(MM.sphere(0.009, 6, 4), metal, at + Vector3(0, -L, 0), g)
	if r >= 4:
		_add(MM.sphere(0.007, 6, 4), metal, at + Vector3(0, -L * 0.45, 0), g)
	_add(MM.cyl(0.004, 0.018 * s, 0.06 * s, 8), cm, at + Vector3(0, -L - 0.035 * s, 0), g)


static func _particles(g: Node3D, r: int, col: Color, center: Vector3, bl: float) -> void:
	var p := CPUParticles3D.new()
	p.name = "Sparks"
	p.amount = [0, 0, 8, 14, 18, 24][r]
	p.lifetime = 1.4 if r == 3 else 0.9
	p.local_coords = false # se quedan atrás al mover el arma: estela
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.015, bl * 0.5, 0.015)
	p.position = center
	p.direction = Vector3(0, 1, 0)
	p.spread = 180.0
	p.initial_velocity_min = 0.02
	p.initial_velocity_max = 0.15
	p.gravity = Vector3(0, -0.25, 0) if r == 3 else Vector3(0, 0.35 if r == 5 else 0.1, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.05) if r == 3 else Vector2(0.035, 0.035)
	var m := _glow_mat(col.lightened(0.3 if r != 5 else 0.0), 0.9)
	m.albedo_texture = MM.glow_tex() # punto suave y redondo
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	q.material = m
	p.mesh = q
	var gr := Gradient.new()
	gr.set_color(0, Color(1, 1, 1, 1))
	gr.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = gr
	_deco(p, true)
	g.add_child(p)
