## Efectos de movimiento estilo anime del jugador local (no está en la referencia): imágenes residuales y estela
## del Anime Dash, líneas de velocidad en pantalla, estela de viento al esprintar, polvo / onda al aterrizar y, en
## los ataques con hoja en vuelo, la estela de la hoja (una cinta que se rehace cada fotograma) y ráfagas de viento.
## Todo se reutiliza: un grupo fijo de fantasmas (mallas horneadas en el sitio), un solo rectángulo de pantalla con
## shader y las partículas compartidas de fx_root (fx_particles.gd). No crea nodos mientras se juega.
## main.gd lo crea una vez y llama a update() cada fotograma, después de animar al héroe.
extends Node3D

## Imágenes residuales que deja un dash (cuantas más, más horneados de malla por dash: ~1 ms cada uno).
## Dash sobrio (2026-12-10): dos residuales tenues, del color del aire y con mezcla normal, que duran muy poco;
## nada de neón. El polvo u hojas del suelo y la bocanada al frenar están en dash_fx.gd.
@export var ghosts := 2
## Segundos que tarda en desvanecerse cada imagen residual.
@export var ghost_life := 0.17
@export var ghost_color := Color(0.9, 0.93, 0.97, 0.2)
## Desenfoque radial en los bordes de la pantalla durante el dash (0 = nada; 1 = el previsto, muy suave).
@export var dash_blur := 1.0
## Intensidad máxima de las líneas de velocidad (0 = desactivadas).
@export var lines_max := 0.85
## A partir de esta velocidad (m/s) aparecen líneas de velocidad suaves al esprintar.
@export var lines_sprint_hs := 11.0
@export var trail_color := Color(0.8, 0.95, 1.0)
## Estela de la hoja en los ataques en vuelo: color, segundos que dura cada tramo y tramos guardados.
@export var blade_color := Color(0.75, 0.9, 1.0, 0.75)
@export var blade_life := 0.14
const BLADE_N := 16

var _bl_mi: MeshInstance3D
var _bl_mesh: ImmediateMesh
var _bl_pts: Array = [] # [base, punta, edad]
var _bl_len := {} # nodo del arma → [signo, largo]
var _bl_was := false

var _pool: Array = [] # {node: Node3D, mis: Array[MeshInstance3D], meshes: Array[ArrayMesh], t: float}
var _mat: ShaderMaterial
var _layer: CanvasLayer
var _rect: ColorRect
var _lines := 0.0
var _lines_target := 0.0
var _next_ghost := 0.0
var _ghost_i := 0
var _was_dash := false
var _blur := 0.0
var dfx # dash_fx.gd: polvo / hojas del suelo y bocanada al frenar
## Recuentos para pruebas.
var stats := {"ghosts": 0, "trail": 0, "land": 0, "blade": 0, "wind": 0}

const GHOST_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.9, 0.93, 0.97, 0.2);
uniform float fade = 1.0;
void fragment() {
	// silueta de aire: casi transparente en el centro, algo más en el contorno; se apaga con fade al cuadrado
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = tint.rgb;
	ALPHA = (0.35 + 0.65 * pow(rim, 1.4)) * tint.a * fade * fade;
}
"""

const BLADE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
void fragment() {
	// UV.x 0 = tramo más viejo, 1 = la hoja ahora; UV.y 0 = cerca del puño, 1 = punta
	float a = COLOR.a * smoothstep(0.0, 0.35, UV.y) * (0.35 + 0.65 * UV.y) * UV.x;
	ALBEDO = COLOR.rgb * a * 1.6;
}
"""

const LINES_SHADER := """
shader_type canvas_item;
uniform float amount = 0.0;
uniform float t = 0.0;
uniform float blur = 0.0; // desenfoque radial suave del dash (solo bordes; el centro queda nítido)
uniform sampler2D scr : hint_screen_texture, filter_linear;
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
	float la = line * m * amount * 0.55;
	float bm = smoothstep(0.32, 0.75, r) * blur;
	vec3 acc = vec3(0.0);
	if (bm > 0.002) {
		vec2 dir = (UV - 0.5) * 0.011 * bm; // hacia el centro: 6 muestras a lo largo del radio
		for (int i = 0; i < 6; i++) acc += texture(scr, SCREEN_UV - dir * float(i) / 5.0).rgb;
		acc /= 6.0;
	}
	float ba = clamp(bm * 1.2, 0.0, 1.0);
	float ca = max(ba, la);
	COLOR = vec4(mix(acc, vec3(1.0), ca > 0.0 ? la / max(ca, 1e-4) : 0.0), ca);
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
	dfx = load("res://scripts/game/dash_fx.gd").new()
	dfx.name = "DashFx"
	add_child(dfx)
	_mat = ShaderMaterial.new()
	var gs := Shader.new()
	gs.code = GHOST_SHADER
	_mat.shader = gs
	_mat.set_shader_parameter("tint", ghost_color)
	_bl_mesh = ImmediateMesh.new()
	_bl_mi = MeshInstance3D.new()
	_bl_mi.name = "EstelaHoja"
	_bl_mi.top_level = true
	_bl_mi.mesh = _bl_mesh
	_bl_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bl_mi.extra_cull_margin = 8.0
	var bm := ShaderMaterial.new()
	var bs := Shader.new()
	bs.code = BLADE_SHADER
	bm.shader = bs
	_bl_mi.material_override = bm
	_bl_mi.visible = false
	add_child(_bl_mi)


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
			var ad = P.get("adash_dir")
			dfx.start(P.pos, Vector3(ad.x, 0, ad.y) if ad is Vector2 else Vector3.ZERO, bool(P.get("adash_air")))
		_next_ghost -= dt
		if _next_ghost <= 0.0 and not P.get("cam") == "1p":
			_spawn_ghost()
			_next_ghost = 0.075
		dfx.kick(P, dt)
	elif _was_dash:
		dfx.finish(P)
	_was_dash = dash
	dfx.step(dt)
	_blade(w, hero, fx, dt)
	if String(P.get("trick") if P.get("trick") != null else "") == "estela" and not P.on_ground: # impulso aéreo con estela
		_trail(fx, P, 3)
	# estela de viento al esprintar rápido o caer muy deprisa
	var hs: float = float(P.hs)
	if not dash and ((P.on_ground and hs > lines_sprint_hs) or (not P.on_ground and not P.fly and float(P.vel.y) < -16.0)):
		_trail(fx, P, 1)
	# líneas de velocidad: fuertes en el dash, suaves esprintando, también en caída libre larga
	_lines_target = 0.0
	if dash:
		_lines_target = 0.0 # el dash ya no pinta líneas de velocidad: solo el desenfoque suave de los bordes
	elif P.on_ground and hs > lines_sprint_hs:
		_lines_target = lines_max * 0.35 * clampf((hs - lines_sprint_hs) / 4.0, 0.0, 1.0)
	elif not P.on_ground and not P.fly and float(P.vel.y) < -14.0:
		_lines_target = lines_max * 0.4 * clampf((-float(P.vel.y) - 14.0) / 10.0, 0.0, 1.0)
	if P.get("cam") == "1p":
		_lines_target *= 0.6
	# sube deprisa y baja suave, independiente de los FPS
	var k := 1.0 - exp(-dt * (30.0 if _lines_target > _lines else 6.0))
	_lines = lerpf(_lines, _lines_target, k)
	# desenfoque del dash: entra en ~0,05 s y sale en ~0,2 s (sin cortes); menos en primera persona
	var bt := dash_blur * (0.6 if P.get("cam") == "1p" else 1.0) if dash else 0.0
	_blur = lerpf(_blur, bt, 1.0 - exp(-dt * (40.0 if bt > _blur else 12.0)))
	_rect.visible = _lines > 0.01 or _blur > 0.01
	if _rect.visible:
		var sm := _rect.material as ShaderMaterial
		sm.set_shader_parameter("amount", _lines)
		sm.set_shader_parameter("blur", _blur)
		sm.set_shader_parameter("t", float(w.T))


## Estela de la hoja y viento en un ataque con hoja en vuelo, desde el final del amago hasta poco después del golpe.
func _blade(w, hero, fx, dt: float) -> void:
	var P = w.P
	var A = P.get("atk")
	var on := false
	var wn: Node3D = null
	if P.fly and A is Dictionary and A.has("wu") and hero != null and hero.model != null:
		var t := float(A.t)
		on = t > float(A.wu) - 0.04 and t < float(A.wu) + float(A.rl) + 0.08
		var hn = hero.model.get("w_hand")
		if hn is Node3D and (hn as Node3D).is_visible_in_tree():
			wn = hn
		else:
			on = false
	for p in _bl_pts:
		p[2] += dt
	while not _bl_pts.is_empty() and float(_bl_pts[0][2]) > blade_life:
		_bl_pts.pop_front()
	if on:
		var ax := _blade_axis(wn)
		var g := wn.global_transform
		var dir: Vector3 = (g.basis.y.normalized()) * float(ax[0])
		var base: Vector3 = g.origin + dir * float(ax[1]) * 0.22
		var tip: Vector3 = g.origin + dir * float(ax[1])
		if not _bl_was and fx != null and fx.parts != null: # ráfaga al arrancar el golpe
			_wind(fx, P, tip, base, 8 + (6 if bool(A.get("big", false)) else 0))
		elif fx != null and fx.parts != null and not _bl_pts.is_empty() and fx.rng.randf() < 0.5:
			_wind(fx, P, tip, _bl_pts[-1][1], 1)
		_bl_pts.append([base, tip, 0.0])
		if _bl_pts.size() > BLADE_N:
			_bl_pts.pop_front()
		stats.blade += 1
	_bl_was = on
	_bl_mesh.clear_surfaces()
	_bl_mi.visible = _bl_pts.size() >= 2
	if not _bl_mi.visible:
		return
	_bl_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var n := _bl_pts.size()
	for i in n:
		var p: Array = _bl_pts[i]
		var k := clampf(1.0 - float(p[2]) / blade_life, 0.0, 1.0)
		var c := Color(blade_color.r, blade_color.g, blade_color.b, blade_color.a * k)
		var u := float(i) / float(n - 1)
		_bl_mesh.surface_set_color(c)
		_bl_mesh.surface_set_uv(Vector2(u, 0.0))
		_bl_mesh.surface_add_vertex(p[0])
		_bl_mesh.surface_set_color(c)
		_bl_mesh.surface_set_uv(Vector2(u, 1.0))
		_bl_mesh.surface_add_vertex(p[1])
	_bl_mesh.surface_end()


## Signo y largo de la hoja a lo largo de +y del nodo del arma (hero_model.gd w_mesh), por su caja.
func _blade_axis(wn: Node3D) -> Array:
	if _bl_len.has(wn):
		return _bl_len[wn]
	var lo := 0.0
	var hi := 0.0
	var inv := wn.global_transform.affine_inverse()
	for mi in wn.find_children("*", "MeshInstance3D", true, false):
		var bb: AABB = (inv * (mi as MeshInstance3D).global_transform) * (mi as MeshInstance3D).get_aabb()
		lo = minf(lo, bb.position.y)
		hi = maxf(hi, bb.end.y)
	var r := [-1.0, -lo] if -lo > hi else [1.0, hi]
	if float(r[1]) < 0.3:
		r[1] = 0.9
	if _bl_len.size() > 8:
		_bl_len.clear()
	_bl_len[wn] = r
	return r


## Rayas de viento que salen de la hoja en el sentido del corte.
func _wind(fx, P, tip: Vector3, prev: Vector3, n: int) -> void:
	var mv := tip - prev
	var d := mv.normalized() if mv.length() > 0.01 else Vector3.UP
	for i in n:
		var o := tip.lerp(P.pos + Vector3(0, 1.0, 0), fx.rng.randf() * 0.5) + Vector3(fx.rng.randf_range(-0.15, 0.15),
			fx.rng.randf_range(-0.15, 0.15), fx.rng.randf_range(-0.15, 0.15))
		fx.parts.emit(o, d * fx.rng.randf_range(5.0, 10.0) + P.vel * 0.6, fx.rng.randf_range(0.14, 0.24),
			Color(trail_color.r, trail_color.g, trail_color.b) * 0.7, 0.2, 0.0, 4)
	stats.wind += n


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
