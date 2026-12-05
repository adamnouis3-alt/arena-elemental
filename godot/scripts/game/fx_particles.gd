## CPU particle system of the reference ("partículas", mundo.html ~559-572: emit/burst, MAXP 5000,
## additive round points whose alpha is min(1, life/max*1.5); integrated in sim() ~2317).
## Drawn as one MultiMesh of camera-facing quads (Compatibility-safe: no GPUParticles, no point sprites).
## Colours are HDR in the reference (C(c).multiplyScalar(k)); the instance colour stores colour/4 and the
## shader multiplies by 4 so values above 1 survive an 8-bit colour path.
## All randomness comes from a local RandomNumberGenerator, never from the world's rnd stream.
extends Node3D

const MAXP := 5000
## Point size in the reference is psize*500/depth pixels; at the default 62° fov and 720 px that is
## about 0.83*psize metres wide.
const SIZE_K := 0.83

var rng := RandomNumberGenerator.new()
## Live particles: {p: Vector3, v: Vector3, life, max, c: Color, size, grav}
var parts: Array = []
var mm: MultiMesh
var mmi: MultiMeshInstance3D

const SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
varying vec4 col;
void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 wp = c + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * s;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
	col = COLOR;
}
void fragment() {
	float d = length(UV - 0.5);
	if (d > 0.5) discard;
	float a = smoothstep(0.5, 0.0, d);
	ALBEDO = col.rgb * 4.0 * (1.0 + a);
	ALPHA = a * col.a;
}
"""


func _init() -> void:
	rng.seed = 0x5eed
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	mm.mesh = q
	mm.instance_count = MAXP
	mm.visible_instance_count = 0
	mmi = MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.extra_cull_margin = 16384.0 # positions are world-space; never cull the whole cloud
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	sm.shader = sh
	mmi.material_override = sm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func r() -> float:
	return rng.randf()


## function emit(x,y,z,vx,vy,vz,life,c,size,grav=0)
func emit(p: Vector3, v: Vector3, life: float, c: Color, size: float, grav: float = 0.0) -> void:
	if parts.size() >= MAXP:
		parts.pop_front()
	parts.append({"p": p, "v": v, "life": life, "max": life, "c": c, "size": size, "grav": grav})


## function burst(p,c,n,sp,size=.4,life=.6,grav=0)
func burst(p: Vector3, c: Color, n: int, sp: float, size: float = 0.4, life: float = 0.6, grav: float = 0.0) -> void:
	for i in n:
		var u := r() * 2 - 1
		var a := r() * 6.283
		var rr := sqrt(1 - u * u)
		var v := sp * (0.3 + r() * 0.7)
		emit(p, Vector3(cos(a) * rr * v, u * v, sin(a) * rr * v), life * (0.6 + r() * 0.6), c, size * (0.6 + r() * 0.8), grav)


## Integrates (sim loop) and uploads the instances (frame loop).
func step(dt: float) -> void:
	var i := parts.size() - 1
	while i >= 0:
		var q: Dictionary = parts[i]
		q.life -= dt
		if q.life <= 0:
			parts.remove_at(i)
		else:
			var v: Vector3 = q.v
			v.y += float(q.grav) * dt
			q.v = v
			q.p += v * dt
		i -= 1
	var n := mini(parts.size(), MAXP)
	for k in n:
		var q: Dictionary = parts[k]
		var s: float = float(q.size) * SIZE_K
		mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3(s, s, s)), q.p))
		var c: Color = q.c
		mm.set_instance_color(k, Color(c.r / 4.0, c.g / 4.0, c.b / 4.0, minf(1.0, float(q.life) / float(q.max) * 1.5)))
	mm.visible_instance_count = n


func clear() -> void:
	parts.clear()
	mm.visible_instance_count = 0


## C(hex).multiplyScalar(k)
static func col(hex: String, k: float = 1.0) -> Color:
	var c := Color(hex)
	return Color(c.r * k, c.g * k, c.b * k, 1.0)
