## Visual de las mazmorras (scripts/world/dungeons.gd, dungeon_sim.gd; petición del usuario): las entradas en
## la ladera (boca de cueva, pozo de mina, cueva con telarañas, fachada de cripta, escalinata de catacumbas),
## el tablón de encargos y los altares, siempre; el interior de una mazmorra solo mientras el jugador local
## está dentro o cerca (se construye al acercarse y se libera al alejarse).
## Interior: suelo, paredes y techo por celdas (malla por bloque de 4x4 celdas, piedra procedural triplanar por
## tema), escaleras con peldaños, antorchas con luz que parpadea (solo las cercanas encendidas: el renderizador
## Compatibility limita las luces), la salida con luz del día, cofres, la llave en su pedestal, la puerta sellada,
## trampas de pinchos y placas con rocas que caen, pilares y braseros en la sala del jefe, decoración por tema.
## mood(main): dentro, sin sol, luz ambiente mínima y niebla oscura del color del tema. Sin carteles flotantes.
extends Node3D

const Dg := preload("res://scripts/world/dungeons.gd")
const Sim := preload("res://scripts/sim/dungeon_sim.gd")
const T := preload("res://scripts/world/terrain.gd")
const JS := preload("res://scripts/core/jsmath.gd")

const BUILD_NEAR := 70.0
const FREE_FAR := 120.0
const LIGHT_NEAR := 30.0
const MAX_LIGHTS := 14

## Colores por tema: piedra, suelo, techo, fuego de las antorchas, niebla, acento.
const LOOK := {
	"cueva": {"wall": "#5d5850", "floor": "#4a453e", "ceil": "#3a3631", "fire": "#ffa24a", "fog": "#120e0b", "acc": "#6ae8d8", "amb": "#382c20"},
	"mina": {"wall": "#6a5a48", "floor": "#4e4234", "ceil": "#3e3328", "fire": "#ffc060", "fog": "#140f09", "acc": "#ff8a2a", "amb": "#3a2c1c"},
	"arana": {"wall": "#4a4a42", "floor": "#3a3a32", "ceil": "#2c2c26", "fire": "#d8e88a", "fog": "#0c100a", "acc": "#8aff5a", "amb": "#262e1e"},
	"cripta": {"wall": "#6c6e78", "floor": "#55565e", "ceil": "#3c3d44", "fire": "#ffb070", "fog": "#0b0c10", "acc": "#7affd0", "amb": "#2a2a34"},
	"ceniza": {"wall": "#5a4a44", "floor": "#3e3330", "ceil": "#2e2624", "fire": "#ff6a2a", "fog": "#140806", "acc": "#ff5a2a", "amb": "#381e16"},
}
var main = null
var w = null
var built := {} # dungeon i -> Node3D interior
var dyn := {} # dungeon i -> {door, chests:[], key, spikes:[], rocks:Node3D, ring, lights:[]}
var ents_root: Node3D
var _mats := {}
var _web_tex: Texture2D = null
var inside_i := -1
var stats := {"interiors": 0, "lights": 0, "torches": 0}


func _init() -> void:
	name = "DungeonVisual"


func setup(m) -> void:
	main = m
	w = m.world if m != null else null
	if w == null:
		return
	ents_root = Node3D.new()
	ents_root.name = "Entrances"
	add_child(ents_root)
	for D in Dg.list(w):
		ents_root.add_child(_entrance(D))
	var B: Dictionary = Sim.board(w)
	if not B.is_empty():
		ents_root.add_child(_board(B))
	for A in Sim.altars(w):
		ents_root.add_child(_altar(A))


## Para pruebas / capturas: construye ya el interior de D.
func force_build(D: Dictionary) -> Node3D:
	if not built.has(int(D.i)):
		_build_interior(D)
	return built[int(D.i)]


func _process(dt: float) -> void:
	if w == null or main == null:
		return
	if main.world != w:
		return
	var P = w.P
	var active_camera := get_viewport().get_camera_3d()
	var cam_p: Vector3 = active_camera.global_position if active_camera!=null else P.pos
	inside_i = -1
	for D in Dg.list(w):
		var i: int = D.i
		var c := Vector2(float(D.ox) + Dg.N * Dg.C * 0.5, float(D.oz) + Dg.N * Dg.C * 0.5)
		var d := Vector2(P.pos.x, P.pos.z).distance_to(c)
		var ins := Dg.inside(D, P.pos)
		if ins:
			inside_i = i
		if (ins or d < BUILD_NEAR) and not built.has(i):
			_build_interior(D)
		elif built.has(i) and not ins and d > FREE_FAR:
			built[i].queue_free()
			built.erase(i)
			dyn.erase(i)
		if built.has(i):
			built[i].visible = ins or Dg.inside(D, cam_p)
			if built[i].visible:
				_update_dyn(D, dt, cam_p)


## Dentro: sin sol, ambiente mínimo y niebla cercana del color del tema (llamado tras _update_sky de main.gd).
var _water = null


func mood(m) -> void:
	if w == null:
		return
	var D := Dg.at(w, w.P.pos)
	if _water == null: # main.gd's sea plane (y = 0): some halls sit below sea level and it showed through
		for c in m.get_children():
			if c is MeshInstance3D and (c as MeshInstance3D).mesh is PlaneMesh:
				_water = c
				break
	if _water != null and is_instance_valid(_water):
		_water.visible = D.is_empty()
	if D.is_empty():
		if m.env.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR:
			m.env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY # back outside: sky light again
		return
	var lk: Dictionary = LOOK[String(D.k)]
	m.sun.light_energy = 0.0
	m.sun.shadow_enabled = false
	m.env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR # no blue sky bounce underground
	m.env.ambient_light_color = Color(String(lk.amb))
	m.env.ambient_light_energy = 1.0
	if String(D.th.ent)=="roca_valle":
		m.env.ambient_light_color = Color("#7d7162")
		m.env.ambient_light_energy = .69
	m.env.fog_light_color = Color(String(lk.fog))
	m.env.fog_depth_begin = 3.0
	m.env.fog_depth_end = 34.0
	m.rain.emitting = false
	if "dust" in m and m.dust != null:
		m.dust.emitting = false


# ---------------- materiales ----------------
func _stone(key: String, col: String, scale: float = 0.22, rough: float = 0.92) -> StandardMaterial3D:
	var k := key + col
	if _mats.has(k):
		return _mats[k]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col)
	var nz := FastNoiseLite.new()
	nz.seed = hash(key) & 0xffff
	nz.noise_type = FastNoiseLite.TYPE_CELLULAR if key.begins_with("wall") else FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nz.frequency = 0.035
	nz.fractal_octaves = 4
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = nz
	tex.color_ramp = Gradient.new()
	tex.color_ramp.set_color(0, Color(0.55, 0.55, 0.55))
	tex.color_ramp.set_color(1, Color(1.15, 1.12, 1.08))
	m.albedo_texture = tex
	var nt := NoiseTexture2D.new()
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	nt.as_normal_map = true
	nt.bump_strength = 6.0
	nt.noise = nz
	m.normal_enabled = true
	m.normal_texture = nt
	m.normal_scale = 0.9
	m.roughness = rough
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	_mats[k] = m
	return m


func _mat(col: String, rough: float = 0.8, metal: float = 0.0, emit: String = "", emit_e: float = 1.0) -> StandardMaterial3D:
	var k := "%s|%.2f|%.2f|%s|%.2f" % [col, rough, metal, emit, emit_e]
	if _mats.has(k):
		return _mats[k]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col)
	m.roughness = rough
	m.metallic = metal
	if emit != "":
		m.emission_enabled = true
		m.emission = Color(emit)
		m.emission_energy_multiplier = emit_e
	_mats[k] = m
	return m


func _unshaded(col: Color, add: bool = false) -> StandardMaterial3D:
	var k := "u%s%s" % [col.to_html(), add]
	if _mats.has(k):
		return _mats[k]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	if col.a < 1.0 or add:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if add:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.albedo_texture = _halo_tex() # soft round glow, not a square
	_mats[k] = m
	return m


var _halo: GradientTexture2D = null


func _halo_tex() -> GradientTexture2D:
	if _halo == null:
		_halo = GradientTexture2D.new()
		_halo.width = 64
		_halo.height = 64
		_halo.fill = GradientTexture2D.FILL_RADIAL
		_halo.fill_from = Vector2(0.5, 0.5)
		_halo.fill_to = Vector2(0.5, 0.0)
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.35, Color(1, 1, 1, 0.35))
		_halo.gradient = g
	return _halo


func _web_mat() -> StandardMaterial3D:
	if _mats.has("web"):
		return _mats.web
	if _web_tex == null:
		var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
		img.fill(Color(1, 1, 1, 0))
		var c := Vector2(64, 64)
		for k in 12: # radios
			var a := k * TAU / 12.0 + 0.13
			for r in 64:
				var p := c + Vector2(cos(a), sin(a)) * r
				if p.x >= 0 and p.y >= 0 and p.x < 128 and p.y < 128:
					img.set_pixelv(Vector2i(p), Color(1, 1, 1, 0.85))
		for ring in range(8, 64, 7): # espiral
			for s in 360:
				var a := s * TAU / 360.0
				var rr := ring + sin(a * 12.0) * 1.5
				var p := c + Vector2(cos(a), sin(a)) * rr
				if p.x >= 0 and p.y >= 0 and p.x < 128 and p.y < 128:
					img.set_pixelv(Vector2i(p), Color(1, 1, 1, 0.6))
		_web_tex = ImageTexture.create_from_image(img)
	var m := StandardMaterial3D.new()
	m.albedo_texture = _web_tex
	m.albedo_color = Color(0.9, 0.92, 0.95, 0.75)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mats.web = m
	return m


# ---------------- primitivas ----------------
func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _cyl(parent: Node3D, r0: float, r1: float, h: float, pos: Vector3, mat: Material, seg: int = 10) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r0
	cm.bottom_radius = r1
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _ball(parent: Node3D, r: float, pos: Vector3, mat: Material, sc := Vector3.ONE, seg: int = 8) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2
	sm.radial_segments = seg
	sm.rings = maxi(3, seg / 2)
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	mi.scale = sc
	parent.add_child(mi)
	return mi


func _flame(parent: Node3D, pos: Vector3, col: String, s: float = 1.0) -> Node3D:
	var f := Node3D.new()
	f.position = pos
	parent.add_child(f)
	var c := Color(col)
	_ball(f, 0.11 * s, Vector3(0, 0.05 * s, 0), _unshaded(c.lightened(0.5)), Vector3(1, 1.6, 1), 6)
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.9, 1.1) * s
	q.mesh = qm
	q.material_override = _unshaded(Color(c.r, c.g, c.b, 0.35), true)
	q.position.y = 0.12 * s
	f.add_child(q)
	return f


func _light(parent: Node3D, pos: Vector3, col: String, rng: float, e: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = Color(col)
	l.omni_range = rng
	l.omni_attenuation = 1.3
	l.light_energy = e
	l.shadow_enabled = false
	l.position = pos
	l.set_meta("e0", e)
	parent.add_child(l)
	return l


## Antorcha en la pared: soporte, palo, llama, luz. n = normal de la pared (hacia dentro).
func _torch(parent: Node3D, p: Vector3, n: Vector2, col: String, lights: Array) -> void:
	var t := Node3D.new()
	t.position = p
	t.rotation.y = atan2(n.x, n.y)
	parent.add_child(t)
	_box(t, Vector3(0.12, 0.26, 0.1), Vector3(0, -0.05, -0.04), _mat("#2a2622", 0.5, 0.7))
	var stick := _cyl(t, 0.045, 0.035, 0.55, Vector3(0, 0.12, 0.16), _mat("#5a3a22", 0.9))
	stick.rotation.x = 0.45
	_cyl(t, 0.075, 0.055, 0.12, Vector3(0, 0.36, 0.27), _mat("#2a2420", 0.6, 0.6))
	_flame(t, Vector3(0, 0.46, 0.28), col)
	var l := _light(t, Vector3(0, 0.55, 0.7), col, 11.0, 2.0)
	lights.append(l)
	stats.torches += 1


# ---------------- entradas ----------------
func _entrance(D: Dictionary) -> Node3D:
	if String(D.th.ent)=="roca_valle":
		return preload("res://landscape/valley_mine_entrance.gd").build(D)
	var root := Node3D.new()
	root.name = "Entrada_%s" % D.k
	root.position = Vector3(float(D.ex), float(D.ey), float(D.ez))
	root.rotation.y = float(D.rot)
	var lk: Dictionary = LOOK[String(D.k)]
	var rock := _stone("wall_ent", "#6a655c", 0.35)
	var dark := _unshaded(Color(0.01, 0.008, 0.006))
	var kind := String(D.th.ent)
	# boca negra: dos planos oscuros hacia dentro (la "garganta" del pasadizo)
	var mouth := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(3.0, 3.3)
	mouth.mesh = qm
	mouth.material_override = dark
	mouth.position = Vector3(0, 1.55, -1.2)
	root.add_child(mouth)
	_box(root, Vector3(3.0, 0.1, 2.6), Vector3(0, 0.02, -0.9), _mat("#1a1612", 1.0))
	match kind:
		"cueva", "telarana":
			mouth.position.z = -0.05 # delante de la ladera: en cuestas fuertes el terreno tapaba la boca
			mouth.scale = Vector3(1.25, 1.0, 1.0)
			for k in 11: # arco de rocas
				var a := -PI * 0.5 + k * PI / 10.0
				var p := Vector3(sin(a) * 2.25, cos(a) * 2.35 + 0.6, -0.3 + absf(sin(a)) * 0.2)
				var s := 0.75 + fmod(k * 0.37, 0.4)
				var b := _ball(root, s, p, rock, Vector3(1.0, 1.25, 0.9), 7)
				b.rotation = Vector3(k * 0.7, k * 1.3, 0.2)
			_ball(root, 3.6, Vector3(0, 1.4, -5.0), rock, Vector3(1.3, 0.9, 1.0), 9) # la ladera encima (detrás de la boca)
			for k in 4: # estalactitas
				var st := _cyl(root, 0.18, 0.0, 0.8 + k * 0.15, Vector3(-1.1 + k * 0.75, 2.75 - k * 0.05, -0.35), rock, 6)
				st.rotation.x = PI
			if kind == "telarana":
				for k in 3:
					var web := MeshInstance3D.new()
					var wq := QuadMesh.new()
					wq.size = Vector2(1.6, 1.6)
					web.mesh = wq
					web.material_override = _web_mat()
					web.position = Vector3(-1.5 + k * 1.5, 2.1 - (k % 2) * 0.6, -0.1 + k * 0.05)
					web.rotation = Vector3(0.1, 0.3 * (k - 1), k * 0.6)
					root.add_child(web)
				for k in 5: # huesos
					_cyl(root, 0.05, 0.05, 0.5, Vector3(-2.0 + k * 0.9, 0.06, 1.2 + fmod(k * 0.7, 1.0)), _mat("#d8d0c0", 0.7)).rotation = Vector3(PI / 2, k * 1.1, 0)
				_ball(root, 0.35, Vector3(1.9, 0.3, 0.6), _mat("#e8e8de", 0.4, 0.0, "#c8ffb0", 0.25), Vector3(1, 1.3, 1), 8)
				_ball(root, 0.28, Vector3(2.3, 0.24, 1.0), _mat("#e8e8de", 0.4, 0.0, "#c8ffb0", 0.25), Vector3(1, 1.3, 1), 8)
		"mina":
			var wood := _mat("#6a4a2a", 0.9)
			for sd in [-1.0, 1.0]:
				_box(root, Vector3(0.32, 3.4, 0.32), Vector3(sd * 1.65, 1.6, 0.0), wood)
				var br := _box(root, Vector3(0.18, 1.3, 0.18), Vector3(sd * 1.25, 2.8, 0.05), wood)
				br.rotation.z = sd * 0.75
			_box(root, Vector3(4.0, 0.36, 0.4), Vector3(0, 3.35, 0.0), wood)
			_ball(root, 3.4, Vector3(0, 1.8, -4.8), rock, Vector3(1.4, 1.0, 1.0), 9)
			for sd in [-1.0, 1.0]:
				_ball(root, 1.1, Vector3(sd * 2.7, 0.9, -0.4), rock, Vector3(1, 1.3, 1), 7)
			var iron := _mat("#4a4440", 0.4, 0.8)
			for sd in [-0.55, 0.55]: # raíles
				_box(root, Vector3(0.07, 0.08, 5.0), Vector3(sd, 0.08, 1.3), iron)
			for k in 6:
				_box(root, Vector3(1.5, 0.06, 0.18), Vector3(0, 0.04, -0.6 + k * 0.75), wood)
			var cart := Node3D.new() # vagoneta
			cart.position = Vector3(2.6, 0.0, 2.4)
			cart.rotation.y = 0.4
			root.add_child(cart)
			_box(cart, Vector3(1.0, 0.6, 1.4), Vector3(0, 0.55, 0), _mat("#5a4030", 0.8))
			_box(cart, Vector3(0.9, 0.2, 1.3), Vector3(0, 0.82, 0), _mat("#3a3a40", 0.7, 0.3))
			for sx in [-0.5, 0.5]:
				for sz in [-0.45, 0.45]:
					_cyl(cart, 0.18, 0.18, 0.08, Vector3(sx, 0.2, sz), iron).rotation.z = PI / 2
			var lan := Node3D.new() # farol
			lan.position = Vector3(1.65, 2.6, 0.3)
			root.add_child(lan)
			_box(lan, Vector3(0.22, 0.3, 0.22), Vector3.ZERO, _mat("#2a2420", 0.5, 0.7))
			_ball(lan, 0.09, Vector3.ZERO, _unshaded(Color("#ffd080")))
			_light(lan, Vector3(0, 0, 0.4), String(lk.fire), 9.0, 1.2)
		"cripta":
			var st := _stone("wall_crypt", "#8a8c94", 0.4)
			_box(root, Vector3(5.6, 0.4, 2.0), Vector3(0, 0.2, 0.2), st) # escalón
			for sd in [-1.0, 1.0]:
				_cyl(root, 0.32, 0.36, 3.6, Vector3(sd * 2.0, 2.2, 0.4), st, 12)
				_box(root, Vector3(0.9, 0.3, 0.9), Vector3(sd * 2.0, 4.1, 0.4), st)
				_box(root, Vector3(1.2, 4.6, 2.6), Vector3(sd * 2.4, 2.3, -1.1), st)
			_box(root, Vector3(5.6, 0.5, 1.4), Vector3(0, 4.45, 0.0), st)
			var ped := _cyl(root, 1.9, 1.9, 5.8, Vector3(0, 4.7, 0.1), st, 3) # frontón
			ped.rotation = Vector3(0, 0, PI / 2)
			ped.scale = Vector3(0.55, 1.0, 0.28)
			_box(root, Vector3(4.2, 5.4, 2.6), Vector3(0, 2.7, -2.3), st)
			_ball(root, 3.6, Vector3(0, 2.0, -4.4), rock, Vector3(1.6, 1.1, 1.0), 9)
			for sd in [-1.0, 1.0]: # velas y lápidas
				_cyl(root, 0.06, 0.06, 0.4, Vector3(sd * 1.2, 0.6, 1.0), _mat("#e8e0c8", 0.6))
				_flame(root, Vector3(sd * 1.2, 0.85, 1.0), String(lk.fire), 0.5)
				var g := _box(root, Vector3(0.7, 1.0, 0.18), Vector3(sd * 4.2, 0.45, 2.5), st)
				g.rotation = Vector3(0.08 * sd, 0.2 * sd, 0.05)
			_light(root, Vector3(0, 1.3, 1.6), String(lk.fire), 8.0, 1.0)
		"catacumbas":
			var st := _stone("wall_cata", "#7a6a60", 0.4)
			for sd in [-1.0, 1.0]:
				_box(root, Vector3(0.8, 2.8, 3.0), Vector3(sd * 2.0, 1.2, -0.4), st)
				_box(root, Vector3(0.9, 0.3, 0.9), Vector3(sd * 2.0, 2.75, 0.9), st)
				var bz := _cyl(root, 0.35, 0.25, 0.5, Vector3(sd * 2.0, 3.15, 0.9), _mat("#3a2a20", 0.5, 0.6))
				_flame(bz, Vector3(0, 0.35, 0), String(lk.fire), 1.4)
				_light(root, Vector3(sd * 2.0, 3.9, 1.2), String(lk.fire), 9.0, 1.1)
			_box(root, Vector3(4.8, 0.7, 3.0), Vector3(0, 3.0, -0.4), st)
			_ball(root, 3.6, Vector3(0, 1.8, -3.6), rock, Vector3(1.4, 1.0, 1.0), 9)
			for k in 4: # calaveras en el dintel
				_ball(root, 0.16, Vector3(-1.05 + k * 0.7, 3.0, 1.12), _mat("#d8ccb8", 0.6), Vector3(1, 0.9, 1), 6)
			for k in 5: # escalones bajando
				_box(root, Vector3(2.8, 0.25, 0.6), Vector3(0, -0.1 - k * 0.22, 0.6 - k * 0.55), st)
			for k in 6:
				_ball(root, 0.5, Vector3(-3.0 + k * 1.2, 0.0, 2.0 + fmod(k * 0.9, 1.4)), _mat("#4a4440", 1.0), Vector3(1.4, 0.35, 1.2), 6)
	return root


func _board(B: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "TablonEncargos"
	root.position = Vector3(float(B.x), float(B.y), float(B.z))
	root.rotation.y = float(B.rot)
	var wood := _mat("#6a4a2a", 0.9)
	for sd in [-1.0, 1.0]:
		_box(root, Vector3(0.16, 2.4, 0.16), Vector3(sd * 0.9, 1.2, 0), wood)
	_box(root, Vector3(2.1, 1.2, 0.08), Vector3(0, 1.6, 0.02), _mat("#8a6a42", 0.9))
	_box(root, Vector3(2.3, 0.12, 0.3), Vector3(0, 2.3, 0.05), wood)
	for k in 5:
		var n := _box(root, Vector3(0.4, 0.5, 0.01), Vector3(-0.7 + k * 0.35, 1.55 + (k % 2) * 0.1, 0.075), _mat("#e8dcc0" if k != 2 else "#f0d080", 0.95))
		n.rotation.z = (k - 2) * 0.06
	return root


func _altar(A: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Altar_%s" % A.k
	root.position = Vector3(float(A.x), float(A.y), float(A.z))
	var st := _stone("wall_altar", "#8a8a86", 0.5)
	_cyl(root, 2.0, 2.2, 0.3, Vector3(0, 0.1, 0), st, 14)
	_cyl(root, 0.55, 0.7, 1.0, Vector3(0, 0.75, 0), st, 8)
	for k in 5:
		var a := k * TAU / 5.0
		var s := _box(root, Vector3(0.45, 1.6 + fmod(k * 0.37, 0.6), 0.3), Vector3(sin(a) * 2.6, 0.75, cos(a) * 2.6), st)
		s.rotation = Vector3(0.05, a, 0.04 * (k - 2))
	var c := String(A.c)
	var cr := _ball(root, 0.32, Vector3(0, 1.75, 0), _mat(c, 0.2, 0.0, c, 2.2), Vector3(0.8, 1.5, 0.8), 6)
	cr.name = "Cristal"
	_light(root, Vector3(0, 2.0, 0), c, 7.0, 1.0)
	return root


# ---------------- interior ----------------
## Añade un cuadrilátero con la cara hacia n (Godot: caras delanteras en sentido horario).
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	var cw := (b - a).cross(c - a).dot(n) < 0.0
	var vs := [a, b, c, a, c, d] if cw else [a, c, b, a, d, c]
	for v in vs:
		st.set_normal(n)
		st.add_vertex(v)


func _build_interior(D: Dictionary) -> void:
	var i: int = D.i
	var lk: Dictionary = LOOK[String(D.k)]
	var root := Node3D.new()
	root.name = "Interior_%s" % D.k
	add_child(root)
	built[i] = root
	stats.interiors += 1
	var m_floor := _stone("floor_" + String(D.k), String(lk.floor), 0.3)
	var m_wall := _stone("wall_" + String(D.k), String(lk.wall), 0.22)
	var m_ceil := _stone("ceil_" + String(D.k), String(lk.ceil), 0.18)
	var y0: float = D.y0
	var C := Dg.C
	var chunks := {}
	for cell in Dg.floor_cells(D):
		var key := Vector2i(cell.x / 4, cell.y / 4)
		if not chunks.has(key):
			var sts := [SurfaceTool.new(), SurfaceTool.new(), SurfaceTool.new()]
			for s in sts:
				s.begin(Mesh.PRIMITIVE_TRIANGLES)
			chunks[key] = sts
		var S: Array = chunks[key]
		_cell_geo(D, cell.x, cell.y, S[0], S[1], S[2])
	for key in chunks:
		var S: Array = chunks[key]
		var am := ArrayMesh.new()
		var mats := [m_floor, m_wall, m_ceil]
		for k in 3:
			var arr: Array = S[k].commit_to_arrays()
			if arr[Mesh.ARRAY_VERTEX] == null or (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
				continue
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			am.surface_set_material(am.get_surface_count() - 1, mats[k])
		var mi := MeshInstance3D.new()
		mi.mesh = am
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	var lights: Array = []
	var dd := {"lights": lights, "chests": [], "spikes": [], "plates": [], "rocks": null, "ring": null, "door": null, "key": null}
	dyn[i] = dd
	for t in D.torches:
		_torch(root, Vector3(float(t.x), float(t.y), float(t.z)), Vector2(float(t.nx), float(t.nz)), String(lk.fire), lights)
	_exit_stair(D, root, lights)
	_door(D, root, dd)
	_chests(D, root, dd)
	if D.has("key"):
		var k := Node3D.new()
		k.position = Vector3(float(D.key.x), float(D.key.y), float(D.key.z))
		root.add_child(k)
		_cyl(k, 0.45, 0.55, 1.0, Vector3(0, 0.5, 0), m_wall, 8)
		var key := Node3D.new()
		key.position.y = 1.35
		k.add_child(key)
		var gold := _mat("#e8c050", 0.3, 0.9, "#ffcc55", 0.6)
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.07
		tm.outer_radius = 0.14
		ring.mesh = tm
		ring.material_override = gold
		ring.rotation.x = PI / 2
		ring.position.y = 0.2
		key.add_child(ring)
		_box(key, Vector3(0.04, 0.42, 0.04), Vector3(0, -0.08, 0), gold)
		_box(key, Vector3(0.12, 0.04, 0.04), Vector3(0.06, -0.22, 0), gold)
		_light(k, Vector3(0, 1.6, 0), "#ffd070", 4.0, 0.8)
		dd.key = key
	_traps(D, root, dd)
	_boss_room(D, root, lights, lk)
	_deco(D, root, lk)
	var rocks := Node3D.new()
	rocks.name = "Rocas"
	root.add_child(rocks)
	dd.rocks = rocks
	var ring := MeshInstance3D.new()
	var rc := CylinderMesh.new()
	rc.top_radius = 5.0
	rc.bottom_radius = 5.0
	rc.height = 0.04
	rc.radial_segments = 32
	ring.mesh = rc
	ring.material_override = _unshaded(Color(1.0, 0.15, 0.08, 0.35))
	ring.visible = false
	root.add_child(ring)
	dd.ring = ring
	stats.lights = lights.size()


## Suelo (o peldaños), paredes y techo de una celda.
func _cell_geo(D: Dictionary, i: int, j: int, sf: SurfaceTool, sw: SurfaceTool, sc: SurfaceTool) -> void:
	var C := Dg.C
	var y0: float = D.y0
	var x0 := float(D.ox) + i * C
	var z0 := float(D.oz) + j * C
	var x1 := x0 + C
	var z1 := z0 + C
	var k := Dg.idx(i, j)
	var s = D.st.get(k)
	var top := Dg.ceil_y(D, i, j)
	if s == null:
		var y := y0 + float(D.h[k])
		_quad(sf, Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3.UP)
	else: # peldaños a lo largo del eje
		var ax: int = s[0]
		var h0: float = y0 + float(s[1])
		var h1: float = y0 + float(s[2])
		var n := 6
		for q in n:
			var f0 := float(q) / n
			var f1 := float(q + 1) / n
			var yy := lerpf(h0, h1, (q + 0.5) / n)
			var yprev := lerpf(h0, h1, (q - 0.5) / n) if q > 0 else h0
			if ax == 0:
				var a := x0 + f0 * C
				var b := x0 + f1 * C
				_quad(sf, Vector3(a, yy, z0), Vector3(b, yy, z0), Vector3(b, yy, z1), Vector3(a, yy, z1), Vector3.UP)
				if q > 0:
					_quad(sf, Vector3(a, yprev, z0), Vector3(a, yy, z0), Vector3(a, yy, z1), Vector3(a, yprev, z1), Vector3(-signf(h1 - h0), 0, 0))
			else:
				var a := z0 + f0 * C
				var b := z0 + f1 * C
				_quad(sf, Vector3(x0, yy, a), Vector3(x1, yy, a), Vector3(x1, yy, b), Vector3(x0, yy, b), Vector3.UP)
				if q > 0:
					_quad(sf, Vector3(x0, yprev, a), Vector3(x0, yy, a), Vector3(x1, yy, a), Vector3(x1, yprev, a), Vector3(0, 0, -signf(h1 - h0)))
	# techo
	_quad(sc, Vector3(x0, top, z0), Vector3(x1, top, z0), Vector3(x1, top, z1), Vector3(x0, top, z1), Vector3.DOWN)
	# paredes
	var cs: Array = [[Vector2(x1, z0), Vector2(x1, z1)], [Vector2(x0, z0), Vector2(x0, z1)], [Vector2(x0, z1), Vector2(x1, z1)], [Vector2(x0, z0), Vector2(x1, z0)]]
	for d in 4:
		var n3 := Vector3(-Dg.DI[d], 0, -Dg.DJ[d])
		var e: Array = cs[d]
		var ni: int = i + Dg.DI[d]
		var nj: int = j + Dg.DJ[d]
		var door := Dg.is_door_edge(D, i, j, d)
		var open: bool = door or Dg.passable(D, i, j, d) or (Dg.is_floor(D, ni, nj) and _passable_open(D, i, j, d))
		var ya := _floor_at_edge(D, i, j, e[0])
		var yb := _floor_at_edge(D, i, j, e[1])
		if not open:
			_quad(sw, Vector3(e[0].x, ya - 0.05, e[0].y), Vector3(e[1].x, yb - 0.05, e[1].y), Vector3(e[1].x, top, e[1].y), Vector3(e[0].x, top, e[0].y), n3)
			continue
		var ntop := Dg.ceil_y(D, ni, nj)
		if ntop < top - 0.05: # dintel sobre un paso a un techo más bajo
			_quad(sw, Vector3(e[0].x, ntop, e[0].y), Vector3(e[1].x, ntop, e[1].y), Vector3(e[1].x, top, e[1].y), Vector3(e[0].x, top, e[0].y), n3)


## Bordes que solo cierra la puerta: se dibujan abiertos (la puerta es un objeto aparte).
func _passable_open(D: Dictionary, i: int, j: int, d: int) -> bool:
	var was: bool = D.open
	D.open = true
	var ok := Dg.passable(D, i, j, d)
	D.open = was
	return ok


func _floor_at_edge(D: Dictionary, i: int, j: int, p: Vector2) -> float:
	var c := Dg.cell_center(D, i, j)
	var q := c.lerp(p, 0.999)
	return Dg.floor_y(D, q.x, q.y)


func _exit_stair(D: Dictionary, root: Node3D, lights: Array) -> void:
	var E: Dictionary = D.exit
	var n := Vector2(float(E.nx), float(E.nz))
	var base := Vector3(float(E.wx), float(E.y), float(E.wz))
	var t := Node3D.new()
	t.position = base
	t.rotation.y = atan2(n.x, n.y)
	root.add_child(t)
	var st := _stone("wall_" + String(D.k), String(LOOK[String(D.k)].wall), 0.22)
	for k in 6: # peldaños subiendo hacia la pared (local +z = dentro de la sala)
		var h := 0.42 * (6 - k)
		_box(t, Vector3(2.6, h, 0.45), Vector3(0, h * 0.5, 0.2 + k * 0.45), st)
	for sd in [-1.0, 1.0]:
		_box(t, Vector3(0.35, 3.6, 2.9), Vector3(sd * 1.48, 1.8, 1.4), st)
	var sky := MeshInstance3D.new() # luz del día al final
	var qm := QuadMesh.new()
	qm.size = Vector2(2.4, 2.0)
	sky.mesh = qm
	var dm := StandardMaterial3D.new() # resplandor que se apaga hacia abajo, no un cuadro blanco
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var gt := GradientTexture2D.new()
	gt.fill_from = Vector2(0.5, 0.0)
	gt.fill_to = Vector2(0.5, 1.0)
	var gg := Gradient.new()
	gg.set_color(0, Color("#f4ead2"))
	gg.set_color(1, Color("#2a2620"))
	gt.gradient = gg
	dm.albedo_texture = gt
	sky.material_override = dm
	sky.position = Vector3(0, 3.4, 0.02)
	t.add_child(sky)
	lights.append(_light(t, Vector3(0, 3.2, 1.4), "#ffe8c8", 9.0, 1.0))


func _door(D: Dictionary, root: Node3D, dd: Dictionary) -> void:
	var dr: Dictionary = D.door
	var t := Node3D.new()
	t.position = Vector3(float(dr.x), float(dr.y), float(dr.z))
	t.rotation.y = float(dr.rot)
	root.add_child(t)
	var st := _stone("wall_" + String(D.k), String(LOOK[String(D.k)].wall), 0.22)
	for sd in [-1.0, 1.0]:
		_box(t, Vector3(0.5, 3.4, 0.6), Vector3(sd * 1.85, 1.7, 0), st)
	_box(t, Vector3(4.2, 0.5, 0.7), Vector3(0, 3.3, 0), st)
	var leaf := Node3D.new()
	leaf.name = "Hoja"
	t.add_child(leaf)
	_box(leaf, Vector3(3.3, 3.1, 0.18), Vector3(0, 1.55, 0), _mat("#4a3020", 0.85))
	var iron := _mat("#2e2a28", 0.45, 0.85)
	for k in 3:
		_box(leaf, Vector3(3.35, 0.16, 0.24), Vector3(0, 0.5 + k * 1.05, 0), iron)
	for sd in [-1.0, 1.0]:
		_box(leaf, Vector3(0.36, 0.42, 0.3), Vector3(0, 1.5, sd * 0.12), _mat("#3a3630", 0.4, 0.9, String(LOOK[String(D.k)].acc), 0.9))
	dd.door = leaf


func _chests(D: Dictionary, root: Node3D, dd: Dictionary) -> void:
	for c in D.chests:
		var t := Node3D.new()
		t.position = Vector3(float(c.x), float(c.y), float(c.z))
		t.rotation.y = float(c.rot)
		root.add_child(t)
		var s := 1.25 if c.boss else 1.0
		t.scale = Vector3.ONE * s
		var wood := _mat("#5a3a1e" if not c.boss else "#3a2a3e", 0.8)
		var gold := _mat("#c8a040", 0.35, 0.85)
		_box(t, Vector3(1.1, 0.6, 0.7), Vector3(0, 0.3, 0), wood)
		_box(t, Vector3(1.14, 0.08, 0.74), Vector3(0, 0.5, 0), gold)
		var lid := Node3D.new()
		lid.position = Vector3(0, 0.6, -0.35)
		t.add_child(lid)
		_box(lid, Vector3(1.12, 0.26, 0.72), Vector3(0, 0.13, 0.35), wood)
		_box(lid, Vector3(0.16, 0.2, 0.06), Vector3(0, 0.0, 0.72), gold)
		var glow := _light(t, Vector3(0, 1.0, 0.4), "#c070ff" if c.boss else "#ffcc66", 3.0, 0.0)
		dd.chests.append({"lid": lid, "glow": glow, "boss": c.boss})


func _traps(D: Dictionary, root: Node3D, dd: Dictionary) -> void:
	var iron := _mat("#8a8680", 0.35, 0.8)
	for T2 in D.traps:
		var t := Node3D.new()
		t.position = Vector3(float(T2.x), float(T2.y), float(T2.z))
		root.add_child(t)
		if String(T2.k) == "pinchos":
			_box(t, Vector3(3.2, 0.06, 3.2), Vector3(0, 0.02, 0), _mat("#2a2624", 0.7, 0.4))
			var sp := Node3D.new()
			t.add_child(sp)
			for a in 5:
				for b in 5:
					_cyl(sp, 0.0, 0.09, 0.7, Vector3(-1.2 + a * 0.6, 0.35, -1.2 + b * 0.6), iron, 5)
			dd.spikes.append({"n": sp, "T": T2})
		else:
			var pl := _box(t, Vector3(1.6, 0.1, 1.6), Vector3(0, 0.04, 0), _stone("plate", "#7a746a", 0.5))
			_box(t, Vector3(0.9, 0.02, 0.9), Vector3(0, 0.1, 0), _mat("#3a3632", 0.9, 0.0, String(LOOK[String(D.k)].acc), 0.15))
			dd.plates.append({"n": pl, "T": T2})


func _boss_room(D: Dictionary, root: Node3D, lights: Array, lk: Dictionary) -> void:
	var R: Dictionary = D.rooms[1]
	var y: float = float(D.y0) + float(R.lvl)
	var st := _stone("wall_" + String(D.k), String(lk.wall), 0.22)
	for c in D.cols:
		if String(c.get("k", "")) != "pilar":
			continue
		_cyl(root, 0.6, 0.7, Dg.CEIL_BOSS, Vector3(float(c.x), y + Dg.CEIL_BOSS * 0.5, float(c.z)), st, 10)
		_box(root, Vector3(1.7, 0.4, 1.7), Vector3(float(c.x), y + 0.2, float(c.z)), st)
		_box(root, Vector3(1.6, 0.4, 1.6), Vector3(float(c.x), y + Dg.CEIL_BOSS - 0.2, float(c.z)), st)
	var cx: float = R.cx
	var cz: float = R.cz
	_cyl(root, 3.3, 3.3, 0.04, Vector3(cx, y + 0.02, cz), _mat("#4a1418" if String(D.k) != "cripta" else "#1a2a3a", 0.9), 24) # alfombra / emblema
	_cyl(root, 1.6, 1.6, 0.05, Vector3(cx, y + 0.03, cz), _mat("#2a0a0e", 0.6, 0.0, String(lk.acc), 0.3), 24)
	for sd in [-1.0, 1.0]: # braseros
		for sd2 in [-1.0, 1.0]:
			var p := Vector3(cx + sd * 3.6, y, cz + sd2 * 3.6)
			_cyl(root, 0.4, 0.22, 0.9, p + Vector3(0, 0.45, 0), _mat("#2a2420", 0.5, 0.7), 8)
			_flame(root, p + Vector3(0, 1.0, 0), String(lk.acc), 1.8)
			lights.append(_light(root, p + Vector3(0, 1.6, 0), String(lk.acc), 10.0, 1.3))


## Decoración por tema (estalagmitas, vigas, telarañas, sarcófagos, urnas…).
func _deco(D: Dictionary, root: Node3D, lk: Dictionary) -> void:
	var k := String(D.k)
	var rock := _stone("wall_" + k, String(lk.wall), 0.22)
	var bone := _mat("#d8d0c0", 0.7)
	var wood := _mat("#6a4a2a", 0.9)
	for e in D.deco:
		var p := Vector3(float(e.x), float(e.y), float(e.z))
		var s: float = e.s
		var t := Node3D.new()
		t.position = p
		t.rotation.y = float(e.rot)
		root.add_child(t)
		match k:
			"cueva":
				_cyl(t, 0.0, 0.35 * s, 1.4 * s, Vector3(0, 0.7 * s, 0), rock, 7)
				_cyl(t, 0.0, 0.22 * s, 0.8 * s, Vector3(0.5, 0.4 * s, 0.3), rock, 6)
				_ball(t, 0.4 * s, Vector3(-0.5, 0.15, -0.2), rock, Vector3(1.3, 0.6, 1), 6)
			"mina":
				if int(e.v) % 2 == 0:
					_box(t, Vector3(0.8, 0.8, 0.8) * s, Vector3(0, 0.4 * s, 0), wood)
					_box(t, Vector3(0.6, 0.6, 0.6) * s, Vector3(0.2, 1.1 * s, 0.1), wood).rotation.y = 0.4
				else:
					_cyl(t, 0.35, 0.35, 0.9, Vector3(0, 0.45, 0), _mat("#5a3a22", 0.9), 10)
					_ball(t, 0.3, Vector3(0.6, 0.2, 0.2), _mat("#3a3632", 0.6, 0.3, "#ff8a2a", 0.15), Vector3(1.4, 0.7, 1.2), 6)
			"arana":
				var web := MeshInstance3D.new()
				var wq := QuadMesh.new()
				wq.size = Vector2(2.2, 2.2) * s
				web.mesh = wq
				web.material_override = _web_mat()
				web.position = Vector3(0, 1.6, 0)
				web.rotation = Vector3(0.2, 0, float(e.rot))
				t.add_child(web)
				_ball(t, 0.3 * s, Vector3(0.4, 0.3, 0), _mat("#e8e8de", 0.4, 0.0, "#c8ffb0", 0.2), Vector3(1, 1.3, 1), 7)
				_cyl(t, 0.04, 0.04, 0.5, Vector3(-0.4, 0.05, 0.2), bone).rotation = Vector3(PI / 2, 0.5, 0)
			"cripta":
				if int(e.v) < 2:
					_box(t, Vector3(0.9, 0.7, 2.1), Vector3(0, 0.35, 0), rock)
					_box(t, Vector3(1.0, 0.15, 2.2), Vector3(0, 0.76, 0), _stone("wall_crypt2", "#8a8c94", 0.3))
				else:
					_ball(t, 0.15, Vector3(0, 0.12, 0), bone, Vector3(1, 0.9, 1.1), 6)
					for q in 3:
						_cyl(t, 0.035, 0.035, 0.45, Vector3(0.3 - q * 0.2, 0.04, 0.3), bone).rotation = Vector3(PI / 2, q * 0.8, 0)
					_cyl(t, 0.05, 0.05, 0.3, Vector3(-0.4, 0.15, -0.3), _mat("#e8e0c8", 0.6))
					_flame(t, Vector3(-0.4, 0.35, -0.3), String(lk.fire), 0.4)
			"ceniza":
				_cyl(t, 0.25 * s, 0.3 * s, 0.8 * s, Vector3(0, 0.4 * s, 0), _mat("#6a4a3a", 0.7), 10)
				_ball(t, 0.6 * s, Vector3(0.6, 0.0, 0.4), _mat("#3a3a38", 1.0), Vector3(1.5, 0.35, 1.2), 7)
				_ball(t, 0.13, Vector3(0.7, 0.18, 0.5), _mat("#d8ccb8", 0.6), Vector3(1, 0.9, 1.1), 6)
				_ball(t, 0.08, Vector3(0.3, 0.06, 0.8), _unshaded(Color("#ff5a1a")), Vector3.ONE, 5)
	if k == "mina": # vigas de entibado en los pasillos rectos
		var n := 0
		for cell in Dg.floor_cells(D):
			var c := Dg.idx(cell.x, cell.y)
			if int(D.cell[c]) != 2 or D.st.has(c) or (cell.x + cell.y) % 2 != 0:
				continue
			var ns := Dg.is_floor(D, cell.x, cell.y + 1) and Dg.is_floor(D, cell.x, cell.y - 1)
			var ew := Dg.is_floor(D, cell.x + 1, cell.y) and Dg.is_floor(D, cell.x - 1, cell.y)
			if ns == ew:
				continue
			var cc := Dg.cell_center(D, cell.x, cell.y)
			var y: float = float(D.y0) + float(D.h[c])
			var beam := Node3D.new()
			beam.position = Vector3(cc.x, y, cc.y)
			beam.rotation.y = 0.0 if ns else PI / 2
			root.add_child(beam)
			for sd in [-1.0, 1.0]:
				_box(beam, Vector3(0.25, Dg.CEIL_COR, 0.25), Vector3(sd * 1.8, Dg.CEIL_COR * 0.5, 0), wood)
			_box(beam, Vector3(3.9, 0.28, 0.3), Vector3(0, Dg.CEIL_COR - 0.15, 0), wood)
			n += 1


# ---------------- estado dinámico ----------------
func _update_dyn(D: Dictionary, dt: float, cam_p: Vector3) -> void:
	var dd: Dictionary = dyn.get(int(D.i), {})
	if dd.is_empty():
		return
	var S: Dictionary = Sim.st(w, int(D.i))
	var t: float = w.T
	if dd.door != null:
		var ty := 3.2 if S.door else 0.0
		dd.door.position.y = move_toward(dd.door.position.y, ty, dt * 1.6)
	for k in dd.chests.size():
		var c: Dictionary = dd.chests[k]
		var open: bool = S.ch.has(k)
		c.lid.rotation.x = move_toward(c.lid.rotation.x, -1.9 if open else 0.0, dt * 3.0)
		(c.glow as OmniLight3D).light_energy = 0.0 if open else (0.9 if not c.boss or S.boss else 0.5)
	if dd.key != null:
		dd.key.visible = not S.key
		dd.key.rotation.y = t * 1.5
		dd.key.position.y = 1.35 + sin(t * 2.0) * 0.06
	for e in dd.spikes:
		var up := Sim.spikes_up(w, e.T)
		e.n.position.y = move_toward(e.n.position.y, 0.0 if up else -0.72, dt * (9.0 if up else 2.5))
	# rocas que caen (estado de ejecución del jugador local)
	var R: Dictionary = Sim.rt(w, int(D.i))
	var rocks: Node3D = dd.rocks
	while rocks.get_child_count() < R.rocks.size() * 2:
		var b := _ball(rocks, 0.55, Vector3.ZERO, _stone("wall_" + String(D.k), String(LOOK[String(D.k)].wall), 0.4), Vector3(1, 0.85, 1), 7)
		var sh := _cyl(rocks, 1.0, 1.0, 0.03, Vector3.ZERO, _unshaded(Color(0, 0, 0, 0.55)), 16)
		b.set_meta("sh", sh)
		sh.set_meta("sh", true)
	var idx := 0
	for c in rocks.get_children():
		c.visible = false
	for rk in R.rocks:
		var b: MeshInstance3D = rocks.get_child(idx * 2)
		var sh: MeshInstance3D = rocks.get_child(idx * 2 + 1)
		idx += 1
		var f := clampf(1.0 - float(rk.t) / float(rk.t0), 0.0, 1.0)
		var c := Dg.cell_of(D, float(rk.x), float(rk.z))
		var top := Dg.ceil_y(D, c.x, c.y) - 0.5
		b.visible = true
		sh.visible = true
		b.position = Vector3(float(rk.x), lerpf(top, float(rk.y) + 0.45, f * f), float(rk.z))
		sh.position = Vector3(float(rk.x), float(rk.y) + 0.03, float(rk.z))
		sh.scale = Vector3.ONE * (0.6 + f * 0.6)
	# aviso del golpe del jefe (lo calcula el anfitrión)
	var ring: MeshInstance3D = dd.ring
	ring.visible = false
	for o in w.ents:
		if o.get("dboss", false) and int(o.get("dg", -1)) == int(D.i) and float(o.get("slam_t", 0.0)) > 0.0:
			ring.visible = true
			ring.position = o.pos + Vector3(0, 0.05, 0)
			var k := 1.0 - float(o.slam_t)
			ring.scale = Vector3(0.3 + k * 0.7, 1, 0.3 + k * 0.7)
	# antorchas: solo las cercanas encendidas, con parpadeo
	var near: Array = []
	for l in dd.lights:
		var d: float = (l as Node3D).global_position.distance_to(cam_p)
		near.append([d, l])
	near.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	for q in near.size():
		var l: OmniLight3D = near[q][1]
		var on: bool = q < MAX_LIGHTS and float(near[q][0]) < LIGHT_NEAR
		l.visible = on
		if on:
			var e0: float = float(l.get_meta("e0", 1.4))
			l.light_energy = e0 * (0.85 + 0.15 * sin(t * 11.0 + l.position.x * 3.0) * sin(t * 7.3 + l.position.z))
