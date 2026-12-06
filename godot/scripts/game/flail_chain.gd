## Cadena de mayal simulada (petición del usuario; jinetes de la sombra). Puramente estética: cada máquina la
## simula por su cuenta (en co-op el anfitrión no envía nada; el cliente la mueve con la mano de su modelo).
##
## Un nodo colocado en la punta del mango. Cada frame toma su posición global como ancla y mueve una cadena de
## LINKS eslabones con Verlet en espacio de mundo (gravedad, amortiguación, velocidad máxima por paso), en
## SUBSTEP subpasos con el ancla interpolada (los golpes rápidos no la rompen). Después de relajar las
## restricciones, una pasada "follow the leader" deja cada eslabón EXACTAMENTE a link_len del anterior: la cadena
## nunca se estira, se dobla, se queda atrás del mango y, al frenar el mango, la bola sigue y latiguea.
## La bola (head) lleva púas, brillo rojo oscuro y brasas que dejan estela cuando va rápida.
##
## Uso desde código: build(parent, opts) devuelve el nodo; simulate(anchor, dt) también sirve sin árbol (pruebas).
## dress_hero_flail(g): el mayal del jugador para hero_model.gd w_mesh (origen en la empuñadura, mango hacia +Y).
extends Node3D

const OK := preload("res://scripts/game/oath_kit.gd")

const SUBSTEP := 1.0 / 120.0
const ITERS := 4

var links := 5
var link_len := 0.17
var head_r := 0.13
var damping := 0.986
var gravity := 16.0
var max_step := 0.5 # m per substep (keeps a teleport from flinging it)
var glow := Color(0.85, 0.08, 0.1)
var floor_y := -INF
## sim state (world space): pts[0] is the anchor
var pts := PackedVector3Array()
var prev := PackedVector3Array()
var _anchor_prev := Vector3.ZERO
var _inited := false
var _speed := 0.0
# visuals
var _link_nodes: Array = []
var _head: Node3D = null
var _embers: CPUParticles3D = null
var visual_on := true


## A configured chain under `parent` (local position `at`). opts: links, len, head, glow (Color), embers (bool).
static func build(parent: Node3D, at: Vector3, opts: Dictionary = {}) -> Node3D:
	var c = load("res://scripts/game/flail_chain.gd").new()
	c.name = "FlailChain"
	c.links = int(opts.get("links", 5))
	c.link_len = float(opts.get("len", 0.17))
	c.head_r = float(opts.get("head", 0.13))
	c.glow = opts.get("glow", Color(0.85, 0.08, 0.1))
	c.position = at
	parent.add_child(c)
	c._make_visuals(bool(opts.get("embers", true)))
	return c


## Puts the chain hanging straight down from `anchor` at rest.
func reset(anchor: Vector3) -> void:
	pts.resize(links + 1)
	prev.resize(links + 1)
	for i in links + 1:
		pts[i] = anchor + Vector3.DOWN * link_len * i
		prev[i] = pts[i]
	_anchor_prev = anchor
	_inited = true


## One frame: the anchor moved to `anchor` over `dt` seconds.
func simulate(anchor: Vector3, dt: float) -> void:
	if not _inited or pts.size() != links + 1:
		reset(anchor)
	if dt <= 0.0:
		return
	if anchor.distance_to(_anchor_prev) > 6.0: # teleported (spawn, rebuild): start again
		reset(anchor)
	var n := clampi(int(ceil(dt / SUBSTEP)), 1, 8)
	var h := dt / n
	var g := Vector3.DOWN * gravity * h * h
	var a0 := _anchor_prev
	var sp := 0.0
	for s in n:
		var a := a0.lerp(anchor, float(s + 1) / n)
		for i in range(1, links + 1):
			var v := (pts[i] - prev[i]) * damping
			if v.length() > max_step:
				v = v.normalized() * max_step
			prev[i] = pts[i]
			pts[i] += v + g
			if pts[i].y < floor_y + head_r * 0.5:
				pts[i].y = floor_y + head_r * 0.5
		pts[0] = a
		prev[0] = a
		for _k in ITERS: # distance constraints (the anchor is pinned, the head is heavier)
			for i in range(1, links + 1):
				var d := pts[i] - pts[i - 1]
				var l := d.length()
				if l < 1e-6:
					continue
				var corr := d * ((l - link_len) / l)
				if i == 1:
					pts[i] -= corr
				else:
					var wb := 0.35 if i == links else 0.5
					pts[i - 1] += corr * (1.0 - wb)
					pts[i] -= corr * wb
		for i in range(1, links + 1): # follow the leader: exact link lengths
			var d2 := pts[i] - pts[i - 1]
			if d2.length() < 1e-6:
				d2 = Vector3.DOWN
			pts[i] = pts[i - 1] + d2.normalized() * link_len
		sp = maxf(sp, (pts[links] - prev[links]).length() / h)
	_anchor_prev = anchor
	_speed = sp


func tip() -> Vector3:
	return pts[links] if pts.size() == links + 1 else global_position


## Head speed (m/s) in the last frame.
func speed() -> float:
	return _speed


## Length of each link (all equal to link_len).
func link_lengths() -> Array:
	var out: Array = []
	for i in range(1, pts.size()):
		out.append(pts[i].distance_to(pts[i - 1]))
	return out


## How bent the chain is: the largest angle (rad) between two consecutive links.
func bend() -> float:
	var best := 0.0
	for i in range(2, pts.size()):
		var a := pts[i - 1] - pts[i - 2]
		var b := pts[i] - pts[i - 1]
		if a.length() > 1e-6 and b.length() > 1e-6:
			best = maxf(best, a.angle_to(b))
	return best


func _process(dt: float) -> void:
	if not is_inside_tree():
		return
	simulate(global_position, dt)
	if visual_on:
		_place_visuals()


# ---------------------------------------------------------------- visuals
func _make_visuals(embers: bool) -> void:
	var iron := OK.surface(Color(0.07, 0.065, 0.07), 0.45, 0.8)
	var link_mesh: Mesh = OK.shared("flail/link/%.3f" % link_len, func() -> Mesh:
		var t := TorusMesh.new()
		t.inner_radius = link_len * 0.22
		t.outer_radius = link_len * 0.42
		t.rings = 8
		t.ring_segments = 5
		return t)
	for i in links:
		var mi := MeshInstance3D.new()
		mi.name = "Link%d" % i
		mi.mesh = link_mesh
		mi.material_override = iron
		mi.top_level = true
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_link_nodes.append(mi)
	var hot := StandardMaterial3D.new()
	hot.albedo_color = Color(0.09, 0.05, 0.05)
	hot.metallic = 0.7
	hot.roughness = 0.4
	hot.emission_enabled = true
	hot.emission = glow
	hot.emission_energy_multiplier = 0.9
	_head = Node3D.new()
	_head.name = "FlailHead"
	_head.top_level = true
	add_child(_head)
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = head_r
	sm.height = head_r * 2.0
	sm.radial_segments = 10
	sm.rings = 6
	ball.mesh = sm
	ball.material_override = hot
	_head.add_child(ball)
	var spike := CylinderMesh.new()
	spike.top_radius = 0.0
	spike.bottom_radius = head_r * 0.28
	spike.height = head_r * 0.9
	spike.radial_segments = 4
	var iron2 := OK.surface(Color(0.1, 0.09, 0.09), 0.35, 0.85)
	var dirs := [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK,
		Vector3(1, 1, 1).normalized(), Vector3(-1, 1, -1).normalized(), Vector3(1, -1, -1).normalized(), Vector3(-1, -1, 1).normalized()]
	for d in dirs:
		var s := MeshInstance3D.new()
		s.mesh = spike
		s.material_override = iron2
		s.transform = Transform3D(OK.along(d), d * head_r * 1.15)
		_head.add_child(s)
	if embers:
		_embers = CPUParticles3D.new()
		_embers.name = "Embers"
		_embers.amount = 24
		_embers.lifetime = 0.45
		_embers.local_coords = false
		_embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		_embers.emission_sphere_radius = head_r
		_embers.gravity = Vector3(0, 1.5, 0)
		_embers.initial_velocity_min = 0.1
		_embers.initial_velocity_max = 0.6
		_embers.scale_amount_min = 0.5
		_embers.scale_amount_max = 1.0
		var q := QuadMesh.new()
		q.size = Vector2(0.07, 0.07)
		var em := StandardMaterial3D.new()
		em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		em.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		em.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		em.albedo_color = Color(glow.r * 1.6, glow.g * 1.6 + 0.05, glow.b * 1.6, 0.8)
		em.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		q.material = em
		_embers.mesh = q
		_embers.emitting = false
		_head.add_child(_embers)


func _place_visuals() -> void:
	if pts.size() != links + 1 or _head == null:
		return
	for i in _link_nodes.size():
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var bs := OK.along(b - a) if a.distance_to(b) > 1e-5 else Basis.IDENTITY
		if i % 2 == 1: # alternate links turn 90° about the chain
			bs = bs * Basis(Vector3.UP, PI * 0.5)
		(_link_nodes[i] as Node3D).global_transform = Transform3D(bs * Basis(Vector3.RIGHT, PI * 0.5), (a + b) * 0.5)
	var last := pts[links] - pts[links - 1]
	_head.global_transform = Transform3D(OK.along(last) if last.length() > 1e-5 else Basis.IDENTITY, pts[links] + last.normalized() * head_r * 0.6)
	if _embers != null:
		_embers.emitting = _speed > 4.0


# ---------------------------------------------------------------- the player's flail
## hero_model.gd w_mesh(id): grip at the origin, haft towards +Y, the chain hangs from the haft's top.
static func dress_hero_flail(g: Node3D) -> Node3D:
	var wood := OK.surface(Color(0.1, 0.06, 0.05), 0.8)
	var iron := OK.surface(Color(0.08, 0.075, 0.08), 0.4, 0.85)
	var grip := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.022
	c.bottom_radius = 0.026
	c.height = 0.5
	c.radial_segments = 8
	grip.mesh = c
	grip.material_override = wood
	grip.position = Vector3(0, 0.15, 0)
	grip.name = "Haft"
	g.add_child(grip)
	for y in [-0.08, 0.38]:
		var band := MeshInstance3D.new()
		var b := CylinderMesh.new()
		b.top_radius = 0.032
		b.bottom_radius = 0.032
		b.height = 0.05
		b.radial_segments = 8
		band.mesh = b
		band.material_override = iron
		band.position = Vector3(0, y, 0)
		g.add_child(band)
	build(g, Vector3(0, 0.42, 0), {"links": 5, "len": 0.13, "head": 0.1, "glow": Color(0.75, 0.06, 0.08)})
	g.set_meta("flail", true)
	return g
