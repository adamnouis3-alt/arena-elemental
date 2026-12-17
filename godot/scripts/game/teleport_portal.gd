## Teletransporte entre plantas (plantas.gd): arco de piedra con un disco de luz que gira, runas en el suelo y un haz
## hacia arriba, en el centro de cada planta (planta 1: junto al monumento de la plaza). Solo vista: el [E], la colisión
## y el viaje están en plantas.gd. Azul: sube a la planta siguiente · ámbar: baja (desde la última, a la 1).
extends Node3D

const Plantas := preload("res://scripts/world/plantas.gd")

const STONE := Color("#6b6672")
const STONE_D := Color("#4a4652")
const GOLD := Color("#d8b25a")

const SWIRL := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
uniform vec3 col = vec3(0.45, 0.85, 1.0);
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float arms = 0.5 + 0.5 * sin(a * 4.0 + r * 9.0 - TIME * 2.5);
	float rings = 0.5 + 0.5 * sin(r * 18.0 - TIME * 3.0);
	float edge = smoothstep(1.0, 0.82, r);
	float core = smoothstep(0.5, 0.0, r);
	float v = (arms * 0.55 + rings * 0.25 + core * 0.9) * edge;
	ALBEDO = col * (0.35 + v * 1.6);
	ALPHA = clamp(v * 0.9 + 0.12, 0.0, 1.0) * edge;
}
"""
const BEAM := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
uniform vec3 col = vec3(0.45, 0.85, 1.0);
void fragment() {
	float h = 1.0 - UV.y;
	float flow = 0.5 + 0.5 * sin(UV.y * 25.0 + TIME * 3.0);
	ALBEDO = col * (0.6 + flow * 0.8);
	ALPHA = pow(h, 1.6) * 0.28 * (0.6 + flow * 0.4);
}
"""

var _disc: MeshInstance3D
var _ring: Node3D
var _sparks: CPUParticles3D
var _t := 0.0


static func build(w) -> Node3D:
	var g = load("res://scripts/game/teleport_portal.gd").new()
	var G: Dictionary = Plantas.golem(w)
	if G.is_empty():
		return g
	g.name = "TeleportPortal"
	g.position = Vector3(float(G.x), float(G.y), float(G.z))
	g._make(int(G.to) > Plantas.cur())
	return g


func _mat(c: Color, rough := 0.9, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _glow(c: Color, e := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = e
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _box(s: Vector3, p: Vector3, m: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = s
	mi.mesh = bm
	mi.position = p
	mi.material_override = m
	(parent if parent else self).add_child(mi)
	return mi


func _make(up: bool) -> void:
	var oc := Color(0.45, 0.85, 1.0) if up else Color(1.0, 0.72, 0.4)
	var st := _mat(STONE)
	var sd := _mat(STONE_D)
	var gold := _mat(GOLD, 0.35, 0.8)
	# losa redonda de piedra con borde dorado
	var cm := CylinderMesh.new()
	cm.top_radius = 3.6
	cm.bottom_radius = 3.9
	cm.height = 0.4
	cm.radial_segments = 24
	var ped := MeshInstance3D.new()
	ped.mesh = cm
	ped.position.y = 0.2
	ped.material_override = sd
	add_child(ped)
	var tm := TorusMesh.new()
	tm.inner_radius = 3.45
	tm.outer_radius = 3.65
	tm.rings = 24
	tm.ring_segments = 6
	var rim := MeshInstance3D.new()
	rim.mesh = tm
	rim.position.y = 0.42
	rim.material_override = gold
	add_child(rim)
	# arco: dos pilares con capitel y un dintel curvado
	for s in [-1.0, 1.0]:
		_box(Vector3(0.9, 0.5, 0.9), Vector3(2.4 * s, 0.65, 0), sd)
		_box(Vector3(0.6, 5.2, 0.6), Vector3(2.4 * s, 3.5, 0), st)
		_box(Vector3(0.85, 0.3, 0.85), Vector3(2.4 * s, 6.25, 0), gold)
		_box(Vector3(0.25, 4.6, 0.12), Vector3(2.4 * s, 3.5, 0.34), _glow(oc, 1.4)) # veta de luz
	_box(Vector3(6.4, 0.55, 0.8), Vector3(0, 6.55, 0), st)
	_box(Vector3(5.4, 0.3, 0.9), Vector3(0, 7.0, 0), sd)
	_box(Vector3(6.6, 0.12, 0.95), Vector3(0, 6.2, 0), gold)
	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.4
	sm.height = 0.8
	orb.mesh = sm
	orb.position = Vector3(0, 7.5, 0)
	orb.material_override = _glow(oc, 3.0)
	add_child(orb)
	# disco de luz que gira entre los pilares
	var qm := QuadMesh.new()
	qm.size = Vector2(4.4, 4.4)
	_disc = MeshInstance3D.new()
	_disc.mesh = qm
	_disc.position = Vector3(0, 3.5, 0)
	var sh := Shader.new()
	sh.code = SWIRL
	var sm2 := ShaderMaterial.new()
	sm2.shader = sh
	sm2.set_shader_parameter("col", Vector3(oc.r, oc.g, oc.b))
	_disc.material_override = sm2
	add_child(_disc)
	# haz de luz hacia el cielo
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.9
	cyl.bottom_radius = 2.2
	cyl.height = 40.0
	cyl.radial_segments = 20
	cyl.cap_top = false
	cyl.cap_bottom = false
	var beam := MeshInstance3D.new()
	beam.mesh = cyl
	beam.position.y = 20.4
	var bs := Shader.new()
	bs.code = BEAM
	var bm2 := ShaderMaterial.new()
	bm2.shader = bs
	bm2.set_shader_parameter("col", Vector3(oc.r, oc.g, oc.b))
	beam.material_override = bm2
	add_child(beam)
	# anillo de runas que gira en el suelo
	_ring = Node3D.new()
	_ring.position.y = 0.46
	add_child(_ring)
	var rm := _glow(Color(oc, 0.9), 1.8)
	for i in 16:
		var a := i / 16.0 * TAU
		var r := _box(Vector3(0.45, 0.05, 0.16), Vector3(sin(a) * 3.0, 0, cos(a) * 3.0), rm, _ring)
		r.rotation.y = a
	# chispas que suben
	_sparks = CPUParticles3D.new()
	_sparks.amount = 40
	_sparks.lifetime = 3.0
	_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_sparks.emission_sphere_radius = 2.8
	_sparks.direction = Vector3.UP
	_sparks.spread = 8.0
	_sparks.initial_velocity_min = 1.5
	_sparks.initial_velocity_max = 3.0
	_sparks.gravity = Vector3.ZERO
	_sparks.scale_amount_min = 0.05
	_sparks.scale_amount_max = 0.12
	var pm := SphereMesh.new()
	pm.radius = 0.5
	pm.height = 1.0
	pm.radial_segments = 6
	pm.rings = 3
	_sparks.mesh = pm
	_sparks.material_override = _glow(oc, 2.5)
	_sparks.position.y = 0.6
	add_child(_sparks)
	var lt := OmniLight3D.new()
	lt.light_color = oc
	lt.light_energy = 2.0
	lt.omni_range = 14.0
	lt.position = Vector3(0, 3.5, 1.5)
	add_child(lt)


func _process(dt: float) -> void:
	_t += dt
	if _ring:
		_ring.rotation.y = _t * 0.4
