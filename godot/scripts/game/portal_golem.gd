## Gólem del portal (plantas.gd): coloso de piedra arrodillado en el centro del santuario, que sostiene entre
## las manos una esfera de luz (la planta a la que lleva), como el titán que sostiene la torre de plantas.
## Solo vista: no se mueve ni tiene simulación; su colisión y el [E] están en plantas.gd.
extends Node3D

const Plantas := preload("res://scripts/world/plantas.gd")

const STONE := Color("#5c5762")
const STONE_D := Color("#45414c")
const MOSS := Color("#5b7048")
const GLOW := Color(0.45, 0.85, 1.0)

var _orb: MeshInstance3D
var _ring: Node3D
var _eyes: Array = []
var _runes: Array = []
var _t := 0.0


static func build(w) -> Node3D:
	var g = load("res://scripts/game/portal_golem.gd").new()
	var G: Dictionary = Plantas.golem(w)
	if G.is_empty():
		return g
	g.name = "GolemPortal"
	g.position = Vector3(float(G.x), float(G.y), float(G.z))
	g.rotation.y = 0.0 # mira hacia +Z, donde aparece el jugador
	g._make(int(G.to) > Plantas.cur())
	return g


func _mat(c: Color, rough := 0.95) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _glow(c: Color, e := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = e
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _box(s: Vector3, p: Vector3, m: Material, r := Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = s
	mi.mesh = bm
	mi.position = p
	mi.rotation = r
	mi.material_override = m
	(parent if parent else self).add_child(mi)
	return mi


func _ball(rad: float, p: Vector3, m: Material, sc := Vector3.ONE, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = rad
	sm.height = rad * 2
	sm.radial_segments = 16
	sm.rings = 8
	mi.mesh = sm
	mi.position = p
	mi.scale = sc
	mi.material_override = m
	(parent if parent else self).add_child(mi)
	return mi


## De pie, piernas abiertas, sosteniendo la esfera sobre la cabeza con las dos manos (como el titán de abajo).
## Medidas en metros desde la losa: piernas 0,5-3, cadera 3-3,7, torso 3,7-6, cabeza 6-7, manos a 8,4, esfera a 9,3.
const ORB_Y := 9.3


func _make(up: bool) -> void:
	var st := _mat(STONE)
	var sd := _mat(STONE_D)
	var mo := _mat(MOSS)
	var gl := _glow(GLOW, 2.2)
	# losa rúnica
	var ped := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 2.6
	cm.bottom_radius = 2.9
	cm.height = 0.5
	cm.radial_segments = 10
	ped.mesh = cm
	ped.position.y = 0.25
	ped.material_override = sd
	add_child(ped)
	for s in [-1.0, 1.0]:
		_box(Vector3(1.2, 0.5, 1.6), Vector3(0.85 * s, 0.75, 0.15), sd) # pie
		_box(Vector3(1.0, 1.4, 1.0), Vector3(0.85 * s, 1.65, 0.0), st) # espinilla
		_box(Vector3(0.7, 0.25, 0.7), Vector3(0.85 * s, 2.4, 0.1), mo) # rodilla con musgo
		_box(Vector3(1.1, 1.0, 1.1), Vector3(0.8 * s, 2.95, 0.0), st) # muslo
	_box(Vector3(2.5, 0.75, 1.4), Vector3(0, 3.6, 0), sd) # cadera
	_box(Vector3(2.0, 0.35, 1.45), Vector3(0, 4.1, 0), mo) # faja de musgo
	var torso := _box(Vector3(2.9, 1.9, 1.7), Vector3(0, 5.15, 0), st) # pecho
	_ball(0.34, Vector3(0, 0.1, 0.86), gl, Vector3(1, 1, 0.45), torso) # núcleo rúnico
	for i in 3: # grietas de luz bajando del núcleo
		_box(Vector3(0.08, 0.5, 0.05), Vector3((i - 1) * 0.3, -0.45 - abs(i - 1) * 0.1, 0.86), gl, Vector3(0, 0, (i - 1) * 0.5), torso)
	var head := _box(Vector3(1.05, 0.95, 1.05), Vector3(0, 6.6, 0.05), st, Vector3(-0.25, 0, 0)) # mira hacia arriba, a la esfera
	_box(Vector3(1.2, 0.22, 1.15), Vector3(0, 0.45, -0.05), sd, Vector3.ZERO, head)
	for s in [-1.0, 1.0]:
		_eyes.append(_box(Vector3(0.24, 0.1, 0.05), Vector3(0.24 * s, 0.08, 0.53), gl, Vector3.ZERO, head))
		_box(Vector3(1.2, 1.0, 1.3), Vector3(1.75 * s, 5.85, 0), sd) # hombro
		_box(Vector3(0.9, 0.2, 1.0), Vector3(1.75 * s, 6.42, 0), mo) # musgo
		_box(Vector3(0.85, 1.5, 0.85), Vector3(1.7 * s, 7.0, 0), st, Vector3(0, 0, -0.18 * s)) # brazo, hacia arriba
		_box(Vector3(0.8, 1.3, 0.8), Vector3(1.3 * s, 8.2, 0), st, Vector3(0, 0, -0.45 * s)) # antebrazo, hacia dentro
		_box(Vector3(0.75, 0.55, 0.9), Vector3(0.85 * s, 8.85, 0), sd, Vector3(0, 0, -0.7 * s)) # mano bajo la esfera
	# esfera de la planta de destino (azul: subir · ámbar: bajar)
	var oc := GLOW if up else Color(1.0, 0.72, 0.4)
	_orb = _ball(0.95, Vector3(0, ORB_Y, 0), _glow(oc, 3.0))
	var halo := Sprite3D.new()
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	var gr := Gradient.new()
	gr.set_color(0, Color(oc, 0.8))
	gr.set_color(1, Color(oc, 0.0))
	gt.gradient = gr
	halo.texture = gt
	halo.pixel_size = 0.05
	halo.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	halo.shaded = false
	halo.transparent = true
	halo.position = _orb.position
	add_child(halo)
	# anillo de runas que gira despacio en el suelo
	_ring = Node3D.new()
	_ring.position.y = 0.55
	add_child(_ring)
	var rm := _glow(Color(GLOW, 0.8), 1.6)
	for i in 12:
		var a := i / 12.0 * TAU
		_runes.append(_box(Vector3(0.5, 0.06, 0.18), Vector3(sin(a) * 3.4, 0, cos(a) * 3.4), rm, Vector3(0, a, 0), _ring))
	var lt := OmniLight3D.new()
	lt.light_color = oc
	lt.light_energy = 1.6
	lt.omni_range = 12.0
	lt.position = _orb.position
	add_child(lt)


func _process(dt: float) -> void:
	_t += dt
	if _ring:
		_ring.rotation.y = _t * 0.25
	if _orb:
		_orb.position.y = ORB_Y + sin(_t * 1.3) * 0.12
		_orb.rotation.y = _t * 0.6
	var k := 0.75 + 0.25 * sin(_t * 2.0)
	for e in _eyes:
		(e.material_override as StandardMaterial3D).emission_energy_multiplier = 2.2 * k