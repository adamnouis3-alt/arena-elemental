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
## Live particles: {p: Vector3, v: Vector3, life, max, c: Color, size, grav, sh: forma, rot}
var parts: Array = []
var mm: MultiMesh
var mmi: MultiMeshInstance3D

## Estilo anime: cada partícula tiene forma (INSTANCE_CUSTOM.x): 0 chispa redonda con núcleo blanco, 1 estrella de
## 4 puntas, 2 pétalo/hoja (viento), 3 esquirla en rombo (tierra, hielo), 4 chispa alargada en la dirección en que
## se mueve (INSTANCE_CUSTOM.z = estiramiento), 5 bocanada de humo estilizado (lóbulos de borde nítido, dos tonos).
## INSTANCE_CUSTOM.y es el giro en pantalla.
## Los colores brillantes (HDR) se blanquean en el centro; los apagados (polvo) conservan su color.
const SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
varying vec4 col;
varying float shp;
void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	float ca = cos(INSTANCE_CUSTOM.y);
	float sa = sin(INSTANCE_CUSTOM.y);
	vec2 v0 = VERTEX.xy;
	if (INSTANCE_CUSTOM.x > 3.5 && INSTANCE_CUSTOM.x < 4.5) v0.x *= INSTANCE_CUSTOM.z;
	vec2 v = vec2(ca * v0.x - sa * v0.y, sa * v0.x + ca * v0.y);
	vec3 wp = c + (INV_VIEW_MATRIX[0].xyz * v.x + INV_VIEW_MATRIX[1].xyz * v.y) * s;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
	col = COLOR;
	shp = INSTANCE_CUSTOM.x;
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float d = length(p);
	vec3 c = col.rgb * 4.0;
	float mx = max(c.r, max(c.g, c.b));
	vec3 wc = mix(c, vec3(min(mx, 1.6)), smoothstep(0.8, 1.6, mx));
	float body;
	float core;
	if (shp < 0.5) {
		if (d > 1.0) discard;
		body = smoothstep(1.0, 0.45, d) * 0.8;
		core = smoothstep(0.32, 0.18, d);
	} else if (shp < 1.5) {
		vec2 q = abs(p);
		float ray = max(0.0, 1.0 - q.x * 6.0 - q.y) + max(0.0, 1.0 - q.y * 6.0 - q.x);
		body = clamp(ray + smoothstep(0.6, 0.0, d) * 0.5, 0.0, 1.0);
		core = smoothstep(0.3, 0.12, d);
	} else if (shp < 2.5) {
		float l = max(length(p - vec2(0.62, 0.0)), length(p + vec2(0.62, 0.0)));
		if (l > 1.0) discard;
		body = smoothstep(1.0, 0.86, l);
		core = smoothstep(0.06, 0.0, abs(p.x)) * (1.0 - abs(p.y)) * 0.8;
	} else if (shp < 3.5) {
		float l = abs(p.x) * 1.7 + abs(p.y);
		if (l > 1.0) discard;
		body = smoothstep(1.0, 0.85, l);
		core = smoothstep(0.55, 0.3, l);
	} else if (shp < 4.5) {
		float l = length(vec2(p.x, p.y * 3.2));
		if (l > 1.0) discard;
		body = smoothstep(1.0, 0.35, l);
		core = smoothstep(0.55, 0.2, l);
	} else {
		float an = atan(p.y, p.x);
		float rr = 0.8 + 0.09 * sin(an * 5.0) + 0.04 * sin(an * 9.0 + 1.3);
		if (d > rr) discard;
		body = smoothstep(rr, rr - 0.05, d) * 0.75;
		core = step(length(p - vec2(-0.18, 0.22)), rr * 0.62) * 0.3;
	}
	ALBEDO = c * body + wc * core * 0.9;
	ALPHA = col.a * max(body, core);
}
"""

func _init() -> void:
	rng.seed = 0x5eed
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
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


## function emit(x,y,z,vx,vy,vz,life,c,size,grav=0). shape: -1 elige sola (algunas chispas brillantes salen
## como estrellas de 4 puntas), 0 redonda, 1 estrella, 2 pétalo, 3 esquirla.
func emit(p: Vector3, v: Vector3, life: float, c: Color, size: float, grav: float = 0.0, shape: int = -1) -> void:
	if parts.size() >= MAXP:
		parts.pop_front()
	var sh := shape
	if sh < 0:
		sh = 1 if maxf(c.r, maxf(c.g, c.b)) > 1.25 and r() < 0.22 else 0
	parts.append({"p": p, "v": v, "life": life, "max": life, "c": c, "size": size, "grav": grav, "sh": sh, "rot": r() * TAU})


## function burst(p,c,n,sp,size=.4,life=.6,grav=0)
func burst(p: Vector3, c: Color, n: int, sp: float, size: float = 0.4, life: float = 0.6, grav: float = 0.0, shape: int = -1) -> void:
	for i in n:
		var u := r() * 2 - 1
		var a := r() * 6.283
		var rr := sqrt(1 - u * u)
		var v := sp * (0.3 + r() * 0.7)
		emit(p, Vector3(cos(a) * rr * v, u * v, sin(a) * rr * v), life * (0.6 + r() * 0.6), c, size * (0.6 + r() * 0.8), grav, shape)


## Integrates (sim loop) and uploads the instances (frame loop).
func step(dt: float) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cr := cam.global_basis.x if cam != null else Vector3.RIGHT
	var cu := cam.global_basis.y if cam != null else Vector3.UP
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
		var fr: float = float(q.life) / float(q.max)
		# estalla (crece un instante al nacer) y se encoge al apagarse
		var s: float = float(q.size) * SIZE_K * minf(1.0, 0.35 + fr * 2.2) * (1.0 + 0.35 * maxf(0.0, fr - 0.85) / 0.15)
		mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3(s, s, s)), q.p))
		var c: Color = q.c
		mm.set_instance_color(k, Color(c.r / 4.0, c.g / 4.0, c.b / 4.0, minf(1.0, fr * 1.5)))
		var sh: int = int(q.get("sh", 0))
		var rot: float = float(q.get("rot", 0.0))
		var st := 1.0
		if sh == 2: # los pétalos dan vueltas
			rot += float(q.life) * 6.0
		elif sh == 4: # chispa alargada: orientada a su velocidad en pantalla
			var vv: Vector3 = q.v
			rot = atan2(vv.dot(cu), vv.dot(cr))
			st = clampf(1.0 + vv.length() * 0.22, 1.5, 4.5)
		mm.set_instance_custom_data(k, Color(sh, rot, st, 0))
	mm.visible_instance_count = n


func clear() -> void:
	parts.clear()
	mm.visible_instance_count = 0


## C(hex).multiplyScalar(k)
static func col(hex: String, k: float = 1.0) -> Color:
	var c := Color(hex)
	return Color(c.r * k, c.g * k, c.b * k, 1.0)
