## Presentación del dash del jugador local (la mecánica de player_sim.gd `dash` no cambia): polvo, hojas o nieve
## según el suelo que pisa, poco y breve, y una bocanada corta al frenar. Partículas propias con mezcla normal
## (no aditiva: el polvo no brilla), un solo MultiMesh de MAXD tarjetas reutilizadas; no crea nodos al jugar.
## anime_move_fx.gd lo crea y lo llama: start() al entrar, kick() cada fotograma del dash, finish() al salir.
extends Node3D

const Terrain := preload("res://scripts/world/terrain.gd")
const TerrainMesh := preload("res://scripts/world/terrain_mesh.gd")
const MAXD := 96
## Partículas por segundo mientras dura el dash en el suelo (el dash dura 0,2 s: unas 6-7 en total).
@export var rate := 32.0
## Formas: 0 bocanada de polvo, 1 hoja o brizna, 2 grano.
const SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, diffuse_lambert, specular_disabled;
varying vec4 col;
varying float shp;
void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	float a = INSTANCE_CUSTOM.y;
	vec2 v = vec2(cos(a) * VERTEX.x - sin(a) * VERTEX.y, sin(a) * VERTEX.x + cos(a) * VERTEX.y);
	vec3 wp = c + (INV_VIEW_MATRIX[0].xyz * v.x + INV_VIEW_MATRIX[1].xyz * v.y) * s;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
	col = COLOR;
	shp = INSTANCE_CUSTOM.x;
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float d = length(p);
	float a;
	if (shp < 0.5) { // bocanada: borde suave, algo más densa abajo
		a = smoothstep(1.0, 0.2, d) * (0.75 + 0.25 * p.y);
	} else if (shp < 1.5) { // hoja: lente con nervio
		float l = max(length(p - vec2(0.55, 0.0)), length(p + vec2(0.55, 0.0)));
		a = smoothstep(1.0, 0.9, l);
	} else { // grano
		a = smoothstep(1.0, 0.8, abs(p.x) * 1.4 + abs(p.y));
	}
	if (a < 0.02) discard;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.2, 0.0)).xyz); // luz del suelo, como la hierba
	ALBEDO = col.rgb;
	ALPHA = col.a * a;
}
"""

var rng := RandomNumberGenerator.new()
var _ps: Array = [] # {p, v, life, max, c: Color, size, grav, sh, rot, spin, drag}
var _mm: MultiMesh
var _mi: MultiMeshInstance3D
var _acc := 0.0
var _kind := 0 # suelo del dash: 0 hierba, 1 tierra/arena, 2 nieve, 3 roca
var _ground_c := Color(0.5, 0.45, 0.35)
## Recuentos para pruebas.
var stats := {"debris": 0, "start": 0, "finish": 0}


func _ready() -> void:
	rng.seed = 5309
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = q
	_mm.instance_count = MAXD
	_mm.visible_instance_count = 0
	_mi = MultiMeshInstance3D.new()
	_mi.name = "PolvoDash"
	_mi.top_level = true
	_mi.multimesh = _mm
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.extra_cull_margin = 16384.0 # posiciones en el mundo
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	sm.shader = sh
	_mi.material_override = sm
	add_child(_mi)


## Tipo de suelo y color en (x, z): mismo color de vértice que el terreno.
static func ground_kind(x: float, z: float) -> Array:
	var h := Terrain.height(x, z)
	var c := TerrainMesh.color_at(x, z, h, 0.95)
	var lum := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
	if lum > 0.5 and c.b >= c.r - 0.02:
		return [2, c]
	if c.g > maxf(c.r, c.b) * 1.04 and h > 0.9:
		return [0, c]
	if c.r > c.b + 0.05:
		return [1, c]
	return [3, c]


func _emit(p: Vector3, v: Vector3, life: float, c: Color, size: float, grav: float, sh: int, drag: float) -> void:
	if _ps.size() >= MAXD:
		_ps.pop_front()
	_ps.append({"p": p, "v": v, "life": life, "max": life, "c": c, "size": size, "grav": grav, "sh": sh,
		"rot": rng.randf() * TAU, "spin": rng.randf_range(-6.0, 6.0) if sh == 1 else 0.0, "drag": drag})
	stats.debris += 1


## Al empezar el dash: el pie de apoyo empuja un poco de suelo hacia atrás (en el aire, nada).
func start(p: Vector3, d: Vector3, air: bool) -> void:
	stats.start += 1
	if air:
		return
	var gk := ground_kind(p.x, p.z)
	_kind = int(gk[0])
	_ground_c = gk[1]
	var back := -Vector3(d.x, 0, d.z).normalized() if d.length() > 0.01 else Vector3.ZERO
	for i in 5:
		var side := Vector3(back.z, 0, -back.x) * rng.randf_range(-1.0, 1.0)
		_puff(p + Vector3(0, 0.08, 0) + side * 0.15, back * rng.randf_range(1.2, 2.6) + side * 0.8 + Vector3(0, rng.randf_range(0.3, 0.9), 0), 1.0)
	_acc = 0.0


## Cada fotograma del dash: pocas partículas desde los pies, a ritmo fijo (independiente de los FPS).
func kick(P, dt: float) -> void:
	if not bool(P.on_ground) or bool(P.fly) or bool(P.swim):
		return
	_acc += dt * rate
	var hv := Vector3(P.vel.x, 0, P.vel.z)
	var back := -hv.normalized() if hv.length() > 0.5 else Vector3.ZERO
	while _acc >= 1.0:
		_acc -= 1.0
		var side := Vector3(back.z, 0, -back.x) * rng.randf_range(-1.0, 1.0)
		var p: Vector3 = P.pos + Vector3(0, 0.06, 0) + side * 0.2
		var v := back * rng.randf_range(0.8, 2.2) + side * 0.5 + Vector3(0, rng.randf_range(0.4, 1.4), 0)
		_puff(p, v, 0.8)


## Al terminar en el suelo: bocanada corta hacia delante (el frenazo) y algo de suelo que se asienta.
func finish(P) -> void:
	stats.finish += 1
	if not bool(P.on_ground) or bool(P.fly) or bool(P.swim):
		return
	var gk := ground_kind(P.pos.x, P.pos.z)
	_kind = int(gk[0])
	_ground_c = gk[1]
	var hv := Vector3(P.vel.x, 0, P.vel.z)
	var fw := hv.normalized() if hv.length() > 0.5 else Vector3(sin(float(P.vis_rot)), 0, cos(float(P.vis_rot)))
	for i in 4:
		var side := Vector3(fw.z, 0, -fw.x) * rng.randf_range(-1.0, 1.0)
		_puff(P.pos + Vector3(0, 0.06, 0) + fw * 0.25 + side * 0.2, fw * rng.randf_range(0.6, 1.6) + side * 0.9 + Vector3(0, rng.randf_range(0.2, 0.6), 0), 0.9)


## Una partícula del suelo actual: polvo claro y, en la hierba, alguna brizna u hoja; en la nieve, polvo blanco.
func _puff(p: Vector3, v: Vector3, k: float) -> void:
	var c := _ground_c
	match _kind:
		0: # hierba: briznas y hojas (verde algo apagado o seco), y polvo fino de la tierra de debajo
			if rng.randf() < 0.55:
				var leaf := Color(c.r * 0.9, c.g * 0.95, c.b * 0.7).lerp(Color(0.42, 0.36, 0.2), rng.randf() * 0.5)
				_emit(p, v * 1.2 + Vector3(0, 0.6, 0), rng.randf_range(0.45, 0.7), Color(leaf, 0.95), rng.randf_range(0.07, 0.11) * k, -4.5, 1, 1.8)
			else:
				_emit(p, v * 0.8, rng.randf_range(0.35, 0.5), Color(0.56, 0.5, 0.4, 0.28), rng.randf_range(0.35, 0.55) * k, 0.4, 0, 3.0)
		2: # nieve: polvo blanco que cae despacio
			_emit(p, v, rng.randf_range(0.4, 0.6), Color(0.92, 0.95, 1.0, 0.4), rng.randf_range(0.35, 0.6) * k, -0.6, 0, 2.5)
		_: # tierra, arena, roca: polvo del color del suelo y algún grano
			if rng.randf() < 0.25:
				_emit(p, v * 1.3 + Vector3(0, 0.8, 0), rng.randf_range(0.3, 0.45), Color(c.r * 0.7, c.g * 0.66, c.b * 0.6, 0.9), rng.randf_range(0.03, 0.05) * k, -9.0, 2, 1.0)
			else:
				var dc := c.lerp(Color(0.62, 0.56, 0.46), 0.4)
				_emit(p, v * 0.9, rng.randf_range(0.4, 0.6), Color(dc, 0.32), rng.randf_range(0.4, 0.65) * k, 0.3, 0, 2.8)


## Integra y sube las instancias (cada fotograma).
func step(dt: float) -> void:
	var i := 0
	while i < _ps.size():
		var q: Dictionary = _ps[i]
		q.life -= dt
		if q.life <= 0.0:
			_ps.remove_at(i)
			continue
		var v: Vector3 = q.v
		v *= exp(-float(q.drag) * dt)
		v.y += float(q.grav) * dt
		q.v = v
		q.p += v * dt
		q.rot += float(q.spin) * dt
		i += 1
	_mm.visible_instance_count = _ps.size()
	for k in _ps.size():
		var q: Dictionary = _ps[k]
		var f := float(q.life) / float(q.max)
		var s: float = float(q.size) * (1.0 + (1.0 - f) * (1.2 if int(q.sh) == 0 else 0.0)) # el polvo se abre
		_mm.set_instance_transform(k, Transform3D(Basis().scaled(Vector3(s, s, s)), q.p))
		var c: Color = q.c
		_mm.set_instance_color(k, Color(c.r, c.g, c.b, c.a * minf(1.0, f * 2.0) * minf(1.0, (1.0 - f) * 8.0 + 0.3)))
		_mm.set_instance_custom_data(k, Color(float(q.sh), float(q.rot), 0, 0))


func clear() -> void:
	_ps.clear()
	_mm.visible_instance_count = 0
