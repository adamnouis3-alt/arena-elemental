## Efectos de movimiento estilo anime del jugador local (no está en la referencia): imágenes residuales y estela
## del Anime Dash, líneas de velocidad en pantalla, estela de viento al esprintar y polvo / onda al aterrizar.
## Todo se reutiliza: un grupo fijo de fantasmas (mallas horneadas en el sitio), un solo rectángulo de pantalla con
## shader y las partículas compartidas de fx_root (fx_particles.gd). No crea nodos mientras se juega.
## main.gd lo crea una vez y llama a update() cada fotograma, después de animar al héroe.
extends Node3D

## Imágenes residuales que deja un dash (cuantas más, más horneados de malla por dash: ~1 ms cada uno).
@export var ghosts := 3
## Segundos que tarda en desvanecerse cada imagen residual.
@export var ghost_life := 0.28
@export var ghost_color := Color(0.55, 0.85, 1.0, 0.4)
## Intensidad máxima de las líneas de velocidad (0 = desactivadas).
@export var lines_max := 0.85
## A partir de esta velocidad (m/s) aparecen líneas de velocidad suaves al esprintar.
@export var lines_sprint_hs := 11.0
@export var trail_color := Color(0.8, 0.95, 1.0)

var _pool: Array = [] # {node: Node3D, mis: Array[MeshInstance3D], meshes: Array[ArrayMesh], t: float}
var _mat: ShaderMaterial
var _layer: CanvasLayer
var _rect: ColorRect
var _lines := 0.0
var _lines_target := 0.0
var _next_ghost := 0.0
var _ghost_i := 0
var _was_dash := false
## Recuentos para pruebas.
var stats := {"ghosts": 0, "trail": 0, "land": 0}

const GHOST_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(0.55, 0.85, 1.0, 0.55);
uniform float fade = 1.0;
void fragment() {
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float a = (0.25 + 0.75 * pow(rim, 1.6)) * tint.a * fade;
	ALBEDO = tint.rgb * a * 2.0;
}
"""

const LINES_SHADER := """
shader_type canvas_item;
uniform float amount = 0.0;
uniform float t = 0.0;
float h(float n) { return fract(sin(n * 127.1) * 43758.5453); }
void fragment() {
	vec2 p = (UV - 0.5) * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	float r = length(p);
	float a = atan(p.y, p.x);
	float n = 90.0;
	float id = floor((a / 6.2831853 + 0.5) * n);
	float rnd = h(id + floor(t * 14.0) * 3.1);
	float w = fract((a / 6.2831853 + 0.5) * n);
	float line = smoothstep(0.5 - 0.06 * rnd, 0.5, w) * smoothstep(0.5 + 0.06 * rnd, 0.5, w);
	float start = 0.32 + 0.22 * rnd; // las líneas nacen lejos del centro: el personaje queda limpio
	float m = smoothstep(start, start + 0.18, r) * step(0.45, rnd);
	COLOR = vec4(1.0, 1.0, 1.0, line * m * amount * 0.55);
}
"""


func _ready() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = -1 # bajo el HUD
	add_child(_layer)
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = LINES_SHADER
	sm.shader = sh
	_rect.material = sm
	_rect.visible = false
	_layer.add_child(_rect)
	_mat = ShaderMaterial.new()
	var gs := Shader.new()
	gs.code = GHOST_SHADER
	_mat.shader = gs
	_mat.set_shader_parameter("tint", ghost_color)


## Fantasmas: una copia por malla con piel del VRM, con su propia ArrayMesh que se rehornea en cada uso.
func _ensure_pool(vrm_root: Node) -> void:
	if not _pool.is_empty() or vrm_root == null:
		return
	var skinned: Array = []
	for mi in vrm_root.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).skin != null and mi.visible:
			skinned.append(mi)
	if skinned.is_empty():
		return
	for i in ghosts:
		var g := Node3D.new()
		g.name = "Residual%d" % i
		g.visible = false
		g.top_level = true
		add_child(g)
		var rec := {"node": g, "src": skinned, "mis": [], "meshes": [], "mat": _mat.duplicate(), "t": 0.0}
		for s in skinned:
			var m := MeshInstance3D.new()
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.material_override = rec.mat
			g.add_child(m)
			rec.mis.append(m)
			rec.meshes.append(ArrayMesh.new())
		_pool.append(rec)


func _spawn_ghost() -> void:
	if _pool.is_empty():
		return
	var rec: Dictionary = _pool[_ghost_i % _pool.size()]
	_ghost_i += 1
	var src: Array = rec.src
	for k in src.size():
		var s: MeshInstance3D = src[k]
		var baked: ArrayMesh = s.bake_mesh_from_current_skeleton_pose(rec.meshes[k])
		var m: MeshInstance3D = rec.mis[k]
		m.mesh = baked
		m.global_transform = s.global_transform
	rec.t = ghost_life
	(rec.node as Node3D).visible = true
	stats.ghosts += 1


## hero: hero_visual.gd · fx: fx_root.gd · cam: Camera3D (para las líneas de velocidad).
func update(w, hero, fx, dt: float) -> void:
	var P = w.P
	var dash: bool = float(P.get("adash_t") if P.get("adash_t") != null else 0.0) > 0.0
	# imágenes residuales
	for rec in _pool:
		if rec.t > 0.0:
			rec.t -= dt
			(rec.mat as ShaderMaterial).set_shader_parameter("fade", clampf(rec.t / ghost_life, 0.0, 1.0))
			if rec.t <= 0.0:
				(rec.node as Node3D).visible = false
	if dash:
		if hero != null and hero.model != null and hero.model.vrm != null:
			_ensure_pool(hero.model.vrm.root)
		if not _was_dash:
			_next_ghost = 0.05 # la primera, cuando la pose del dash ya ha entrado
		_next_ghost -= dt
		if _next_ghost <= 0.0 and not P.get("cam") == "1p":
			_spawn_ghost()
			_next_ghost = 0.055
		_trail(fx, P, 6)
	_was_dash = dash
	if String(P.get("trick") if P.get("trick") != null else "") == "estela" and not P.on_ground: # impulso aéreo con estela
		_trail(fx, P, 3)
	# estela de viento al esprintar rápido o caer muy deprisa
	var hs: float = float(P.hs)
	if not dash and ((P.on_ground and hs > lines_sprint_hs) or (not P.on_ground and not P.fly and float(P.vel.y) < -16.0)):
		_trail(fx, P, 1)
	# líneas de velocidad: fuertes en el dash, suaves esprintando, también en caída libre larga
	_lines_target = 0.0
	if dash:
		_lines_target = lines_max
	elif P.on_ground and hs > lines_sprint_hs:
		_lines_target = lines_max * 0.35 * clampf((hs - lines_sprint_hs) / 4.0, 0.0, 1.0)
	elif not P.on_ground and not P.fly and float(P.vel.y) < -14.0:
		_lines_target = lines_max * 0.4 * clampf((-float(P.vel.y) - 14.0) / 10.0, 0.0, 1.0)
	if P.get("cam") == "1p":
		_lines_target *= 0.6
	# sube deprisa y baja suave, independiente de los FPS
	var k := 1.0 - exp(-dt * (30.0 if _lines_target > _lines else 6.0))
	_lines = lerpf(_lines, _lines_target, k)
	_rect.visible = _lines > 0.01
	if _rect.visible:
		var sm := _rect.material as ShaderMaterial
		sm.set_shader_parameter("amount", _lines)
		sm.set_shader_parameter("t", float(w.T))


## Rayas de viento que salen hacia atrás desde el cuerpo (partículas alargadas, forma 4).
func _trail(fx, P, n: int) -> void:
	if fx == null or fx.parts == null:
		return
	var v: Vector3 = P.vel
	var hv := Vector3(v.x, 0, v.z)
	var l := hv.length()
	if l < 0.5:
		return
	var back := -hv / l
	for i in n:
		var off := Vector3(fx.rng.randf_range(-0.35, 0.35), fx.rng.randf_range(0.2, 1.6), fx.rng.randf_range(-0.35, 0.35))
		fx.parts.emit(P.pos + off, back * fx.rng.randf_range(4.0, 9.0) + Vector3(0, fx.rng.randf_range(-0.3, 0.6), 0),
			fx.rng.randf_range(0.18, 0.3), Color(trail_color.r, trail_color.g, trail_color.b) * 0.6, 0.22, 0.0, 4)
	stats.trail += n


## Aterrizaje (evento "land" de player_sim.gd): polvo en anillo; los fuertes añaden una onda de impacto.
func land(fx, p: Vector3, k: float) -> void:
	if fx == null:
		return
	var g := p + Vector3(0, 0.12, 0)
	var n := int(8 + 22 * k)
	for i in n:
		var a: float = TAU * float(i) / n + fx.rng.randf() * 0.3
		var sp := 2.0 + 4.0 * k
		fx.parts.emit(g, Vector3(sin(a) * sp, 0.6 + fx.rng.randf() * 0.8, cos(a) * sp), 0.35 + 0.25 * k,
			Color("#c9bfae") * 0.5, 0.35 + 0.3 * k, -3.0, 5)
	if k > 0.55:
		fx.shockwave(g, "#e9f6ff", 2.0 + 3.0 * k, 0.32)
		fx.add_shake(0.1 + 0.25 * k)
	stats.land += 1
