## Lanzallamas del dragón: chorro de partículas (núcleo blanco, llama, humo y brasas) que sale por la boca.
## Solo aspecto. Uso: add_child(f); f.setup(alcance); cada fotograma f.aim(boca, dirección); f.firing = true/false.
## f.hit(punto) enciende la salpicadura donde el chorro toca el suelo (o f.hit(null) para apagarla).
## f.chill_target(modelo, máscara): al escupir, la panza se vacía de fuego y queda pálida y fría desde el
## estómago hasta la mandíbula; después vuelve a calentarse. Máscara: velkrath_belly_mask.png.
extends Node3D

const SHADER := """
shader_type spatial;
render_mode unshaded, %s, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D ramp_tex : source_color, repeat_disable;
uniform float opacity = 1.0;
uniform float erosion = 0.85;
uniform float boost = 1.0;
varying float age;
varying float id;
void vertex() {
	age = INSTANCE_CUSTOM.y;
	id = fract(sin(MODEL_MATRIX[3].x * 3.1 + float(INSTANCE_ID) * 12.9898) * 43758.5453);
	float a = INSTANCE_CUSTOM.x;
	mat4 w = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	w = w * mat4(vec4(cos(a), -sin(a), 0.0, 0.0), vec4(sin(a), cos(a), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * w * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec2 q = UV * 0.8 + vec2(id, id * 1.7);
	float n = texture(noise_tex, q + vec2(0.0, TIME * 0.55)).r * 0.65 + texture(noise_tex, q * 2.4 - vec2(TIME * 0.9, 0.0)).r * 0.35;
	float shape = 1.0 - smoothstep(0.30, 1.0, length(p) + (n - 0.5) * 1.5);
	float eat = smoothstep(age * erosion - 0.22, age * erosion + 0.12, n);
	float heat = clamp(age + (0.5 - n) * 0.55, 0.0, 1.0);
	ALBEDO = texture(ramp_tex, vec2(heat, 0.5)).rgb * boost;
	ALPHA = clamp(shape * eat * COLOR.a * opacity, 0.0, 1.0);
}
"""

const CHILL := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_toon, specular_disabled;
uniform sampler2D mask_tex : filter_linear_mipmap, repeat_disable;
uniform float drain = 0.0; // hasta dónde ha subido el frío: 0 estómago, 1 mandíbula
uniform float cold = 0.0;
void fragment() {
	vec3 m = texture(mask_tex, UV).rgb;
	float front = 1.0 - smoothstep(drain - 0.22, drain, m.b);
	ALBEDO = mix(vec3(0.165, 0.205, 0.255), vec3(0.030, 0.045, 0.075), m.g); // placas de ceniza, juntas apagadas
	ROUGHNESS = 0.85;
	ALPHA = clamp(m.r * front * cold, 0.0, 1.0);
}
"""
const DRAIN_SPEED := 0.95 # recorrido del frío por segundo
const WARM_SPEED := 0.45 # recuperación del calor por segundo

var firing := false
var _chill: ShaderMaterial
var _skin: Array = [] # [MeshInstance3D, superficie]
var _cold := 0.0
var _drain := 0.0
var _len := 10.0
var _jets: Array[GPUParticles3D] = []
var _splash: Array[GPUParticles3D] = []
var _light: OmniLight3D
var _far: OmniLight3D
var _noise: NoiseTexture2D
var _t := 0.0


func setup(length: float) -> void:
	_len = length
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.022
	fn.fractal_octaves = 4
	_noise = NoiseTexture2D.new()
	_noise.width = 256
	_noise.height = 256
	_noise.seamless = true
	_noise.normalize = true
	_noise.noise = fn
	var L := length
	# humo detrás, llama, núcleo y brasas
	_jets.append(_emitter({"n": 70, "life": 1.25, "reach": 1.12, "spread": 12.0, "size": L * 0.25, "mix": true, "opacity": 0.55, "erosion": 0.75,
		"ramp": [[0.0, "#7a1c04"], [0.45, "#2a0d08"], [1.0, "#141110"]], "alpha": [[0.0, 0.0], [0.38, 0.0], [0.6, 1.0], [1.0, 0.0]], "up": 3.5}))
	_jets.append(_emitter({"n": 300, "life": 0.62, "reach": 1.0, "spread": 8.5, "size": L * 0.17, "opacity": 0.72, "mix": true, "erosion": 0.92,
		"ramp": [[0.0, "#ffbe3c"], [0.18, "#ff7406"], [0.46, "#e03002"], [0.8, "#8e1000"], [1.0, "#380400"]], "alpha": [[0.0, 0.0], [0.07, 1.0], [0.75, 0.85], [1.0, 0.0]], "up": 2.2}))
	_jets.append(_emitter({"n": 130, "life": 0.34, "reach": 0.70, "spread": 4.0, "size": L * 0.080, "opacity": 0.80, "erosion": 0.60,
		"ramp": [[0.0, "#fff4d8"], [0.4, "#ffb840"], [1.0, "#ff5a04"]], "alpha": [[0.0, 0.5], [0.1, 1.0], [1.0, 0.0]], "up": 0.0}))
	_jets.append(_emitter({"n": 110, "life": 0.95, "reach": 1.15, "spread": 14.0, "size": L * 0.012, "opacity": 1.0, "erosion": 0.0,
		"ramp": [[0.0, "#fff0b0"], [0.5, "#ff8a20"], [1.0, "#c02000"]], "alpha": [[0.0, 1.0], [0.8, 1.0], [1.0, 0.0]], "up": 4.5, "turb": true}))
	# lengua pegada a la boca: tapa el hueco que dejan las partículas rápidas al nacer
	_jets.append(_emitter({"n": 40, "life": 0.14, "reach": 0.13, "spread": 10.0, "size": L * 0.055, "opacity": 0.8, "erosion": 0.3,
		"ramp": [[0.0, "#fff0c8"], [1.0, "#ff7a10"]], "alpha": [[0.0, 1.0], [1.0, 0.0]], "up": 0.0}))
	_splash.append(_emitter({"n": 90, "life": 0.7, "reach": 0.30, "spread": 180.0, "size": L * 0.17, "opacity": 0.55, "erosion": 0.9, "flat": 0.82, "mix": true,
		"ramp": [[0.0, "#ff9820"], [0.4, "#e83802"], [1.0, "#4a0600"]], "alpha": [[0.0, 0.0], [0.1, 1.0], [1.0, 0.0]], "up": 5.0}))
	_splash.append(_emitter({"n": 50, "life": 0.9, "reach": 0.40, "spread": 80.0, "size": L * 0.012, "opacity": 1.0, "erosion": 0.0,
		"ramp": [[0.0, "#fff0b0"], [1.0, "#e04000"]], "alpha": [[0.0, 1.0], [1.0, 0.0]], "up": -6.0}))
	for s in _splash:
		(s.process_material as ParticleProcessMaterial).direction = Vector3.UP
	_light = _lamp(L * 0.9)
	_far = _lamp(L * 0.8)


func _lamp(r: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = Color("#ff8428")
	l.omni_range = r
	l.shadow_enabled = false
	l.visible = false
	l.top_level = true
	add_child(l)
	return l


func _grad(stops: Array, alpha := false) -> GradientTexture1D:
	var g := Gradient.new()
	var off := PackedFloat32Array()
	var col := PackedColorArray()
	for s in stops:
		off.append(s[0])
		col.append(Color(1, 1, 1, s[1]) if alpha else Color(s[1]))
	g.offsets = off
	g.colors = col
	var t := GradientTexture1D.new()
	t.gradient = g
	t.width = 64
	return t


func _emitter(c: Dictionary) -> GPUParticles3D:
	var e := GPUParticles3D.new()
	e.amount = c.n
	e.lifetime = c.life
	e.local_coords = false
	e.emitting = false
	e.fixed_fps = 0
	e.top_level = true
	e.visibility_aabb = AABB(Vector3.ONE * -_len * 2.0, Vector3.ONE * _len * 4.0)
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0, 1)
	pm.spread = c.spread
	pm.flatness = c.get("flat", 0.0)
	# sale rápido y se frena: recorre `reach` del alcance en su vida
	var d: float = _len * float(c.reach)
	var v: float = 1.6 * d / float(c.life)
	pm.initial_velocity_min = v * 0.82
	pm.initial_velocity_max = v * 1.08
	pm.damping_min = 1.15 * d / pow(float(c.life), 2.0)
	pm.damping_max = pm.damping_min * 1.1
	pm.gravity = Vector3(0, c.up, 0)
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.scale_min = 0.7
	pm.scale_max = 1.25
	var cv := Curve.new()
	cv.add_point(Vector2(0.0, 0.14))
	cv.add_point(Vector2(0.45, 0.68))
	cv.add_point(Vector2(1.0, 1.0))
	var ct := CurveTexture.new()
	ct.curve = cv
	pm.scale_curve = ct
	pm.color_ramp = _grad(c.alpha, true)
	if c.get("turb", false):
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = 2.5
		pm.turbulence_noise_scale = 1.6
	e.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2.ONE * float(c.size)
	var sh := Shader.new()
	sh.code = SHADER % ("blend_mix" if c.get("mix", false) else "blend_add")
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("noise_tex", _noise)
	m.set_shader_parameter("ramp_tex", _grad(c.ramp))
	m.set_shader_parameter("opacity", c.opacity)
	m.set_shader_parameter("erosion", c.erosion)
	q.material = m
	e.draw_pass_1 = q
	add_child(e)
	return e


func chill_target(model: Node, mask: Texture2D) -> void:
	var sh := Shader.new()
	sh.code = CHILL
	_chill = ShaderMaterial.new()
	_chill.shader = sh
	_chill.set_shader_parameter("mask_tex", mask)
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			if src != null and src.resource_name == "Velkrath skin":
				_skin.append([mi, i])


func _cool(dt: float) -> void:
	if _chill == null:
		return
	if firing:
		_drain = minf(1.3, _drain + dt * DRAIN_SPEED)
		_cold = minf(1.0, _cold + dt * 4.0)
	else:
		_cold = maxf(0.0, _cold - dt * WARM_SPEED)
		if _cold <= 0.0:
			_drain = 0.0
	_chill.set_shader_parameter("drain", _drain)
	_chill.set_shader_parameter("cold", _cold)
	for p in _skin:
		# El material de la piel puede cambiar (conversor toon): la capa fría se vuelve a poner encima.
		var m: Material = (p[0] as MeshInstance3D).get_active_material(p[1])
		if m != null and m.next_pass != _chill:
			_chill.next_pass = m.next_pass
			m.next_pass = _chill


func aim(mouth: Vector3, dir: Vector3) -> void:
	var z := dir.normalized()
	var x := Vector3.UP.cross(z)
	x = Vector3.RIGHT if x.length() < 0.01 else x.normalized()
	var xf := Transform3D(Basis(x, z.cross(x), z), mouth)
	for e in _jets:
		e.global_transform = xf
	_light.global_position = mouth + z * (_len * 0.18)
	_far.global_position = mouth + z * (_len * 0.68)


func hit(point: Variant) -> void:
	for e in _splash:
		if point != null:
			e.global_transform = Transform3D(Basis.IDENTITY, point)
		e.emitting = point != null and firing


func _process(dt: float) -> void:
	_t += dt
	_cool(dt)
	for e in _jets:
		e.emitting = firing
	if not firing:
		for e in _splash:
			e.emitting = false
	var flick := 0.82 + 0.18 * sin(_t * 31.0) * sin(_t * 47.0)
	_light.visible = firing
	_far.visible = firing
	_light.light_energy = 5.0 * flick
	_far.light_energy = 4.0 * flick
