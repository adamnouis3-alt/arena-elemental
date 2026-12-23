## Sky extras of updateSky (mundo.html ~351-389, ~2241-2253): the reference sky shader (gradient, sunset
## glow, sun disk, moon disk) as a Godot sky shader, 1600 stars (Points that follow the camera, opacity
## 1-day*1.6), 46 cloud sprites drifting on x, the bluish moon light, and an animated water surface
## (reference water: 0x1a6a8c, opacity .84, roughness .06, metalness .35 + scrolling normal map; here
## the normal map is procedural noise in a shader). Star/cloud layouts are the reference's exact ones
## (fx_replay.gd). No PMREM env map. The renderer/post chain ("motor", mundo.html 328-345) is mapped to
## the Environment by apply_post(): ACES tone mapping, exposure 1, glow ≈ UnrealBloomPass(strength .45,
## radius .5, threshold .88), and the grade pass as adjustments (saturation 1.06-uWet*.35, contrast 1.1,
## tint (1.03,1,.96) as a 1D colour-correction ramp). Not mappable: the vignette (1-dot(d,d)*.55), the
## exact UnrealBloom kernel, and the grade's order (Godot applies adjustments after tone mapping too, but
## its contrast/saturation formulas are its own).
## Estilo anime (toon_kit.gd activo): cielo celeste degradado con cúmulos procedurales de borde nítido (en el
## propio shader del cielo, sin sprites), atardecer naranja-rosa, noche azul-violeta; agua turquesa con espuma
## en la orilla y brillos duros; post-proceso de apply_anime_post() (ACES con punto blanco 4,2: más contraste).
extends Node3D

const Weather := preload("res://scripts/sim/weather.gd")
const Replay := preload("res://scripts/game/fx_replay.gd")
const K := preload("res://scripts/game/fx_kit.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Toon := preload("res://scripts/game/toon_kit.gd")

const SKY_SHADER := """
shader_type sky;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform float day = 1.0;
uniform float anime = 0.0;
uniform float ct = 0.0; // deriva de las nubes (s)
uniform float cover = 0.5; // cobertura de nubes (0 despejado .. 1 cubierto)
uniform vec3 cloud_col = vec3(1.0);
uniform float overcast = 0.0; // clima realista: cielo gris cubierto (0..1)
uniform float dust = 0.0; // tormenta de arena: cielo ocre
float hh(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
vec3 weather_sky(vec3 c, float h) {
	vec3 g = vec3(0.50, 0.53, 0.57) * (0.08 + 0.92 * day) * (0.85 + 0.15 * smoothstep(-0.1, 0.6, h));
	c = mix(c, g, overcast * 0.85);
	return mix(c, vec3(0.5, 0.34, 0.19) * (0.1 + 0.9 * day), dust * 0.92); // polvo marrón
}
float vn(vec2 p){ vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hh(i), hh(i + vec2(1.0, 0.0)), f.x), mix(hh(i + vec2(0.0, 1.0)), hh(i + vec2(1.0, 1.0)), f.x), f.y); }
float fbm(vec2 p){ float s = 0.0, a = 0.5; for (int i = 0; i < 4; i++) { s += a * vn(p); p = p * 2.07 + vec2(3.1, 7.7); a *= 0.5; } return s; }
uniform float aurora = 0.0; // aurora boreal (noches despejadas de la tundra)
// cortinas verdes que ondulan, con el borde de arriba violeta
vec3 aurora_col(vec3 d) {
	if (aurora <= 0.0 || d.y <= 0.02) return vec3(0.0);
	vec2 p = d.xz / (d.y + 0.25);
	float wav = p.x * 1.6 + vn(vec2(p.y * 0.8, ct * 0.04)) * 5.0 + ct * 0.05;
	float band = 1.0 - abs(sin(wav + p.y * 0.9));
	float cur = smoothstep(0.55, 1.0, band) * smoothstep(0.04, 0.22, d.y) * (1.0 - smoothstep(0.45, 0.85, d.y));
	float rays = 0.55 + 0.45 * vn(vec2(p.x * 9.0 + ct * 0.4, 0.5));
	vec3 col = mix(vec3(0.15, 1.0, 0.55), vec3(0.65, 0.3, 1.0), smoothstep(0.25, 0.6, d.y));
	return col * cur * rays * aurora * 0.9;
}
// cielo anime: degradado limpio, sol de disco nítido, cúmulos con 2 tonos y borde de luz
vec3 anime_sky(vec3 d, bool cube) {
	float h = d.y;
	float t = smoothstep(-0.02, 0.62, h);
	vec3 zen = mix(vec3(0.05, 0.07, 0.20), vec3(0.08, 0.27, 0.74), day);
	vec3 hor = mix(vec3(0.14, 0.17, 0.34), vec3(0.54, 0.74, 0.93), day);
	vec3 c = mix(hor, zen, sqrt(t));
	float s = max(dot(d, sun_dir), 0.0);
	float sh = 1.0 - smoothstep(0.0, 0.42, abs(sun_dir.y)); // cerca del ocaso
	float low = 1.0 - smoothstep(0.0, 0.5, h);
	c = mix(c, vec3(0.95, 0.52, 0.28), sh * low * (0.35 + 0.55 * pow(s, 3.0)) * 0.8);
	c = mix(c, vec3(0.74, 0.46, 0.58), sh * smoothstep(0.05, 0.5, h) * (1.0 - t * 0.5) * 0.30);
	float up = smoothstep(-0.08, 0.02, sun_dir.y);
	float clr = 1.0 - max(overcast, dust) * 0.95; // con el cielo cubierto no se ven el sol ni la luna
	c += vec3(1.0, 0.88, 0.68) * (smoothstep(0.9990, 0.9994, s) * 5.0 + pow(s, 48.0) * 0.35) * up * clr;
	float m = max(dot(d, -sun_dir), 0.0);
	c += vec3(0.82, 0.87, 0.97) * (smoothstep(0.9992, 0.9995, m) * 3.0 + pow(m, 90.0) * 0.06) * (1.0 - day) * clr;
	c = weather_sky(c, h);
	c += aurora_col(d);
	if (!cube && h > 0.0) {
		vec2 p = d.xz / (h + 0.12) * 1.1 + vec2(ct * 0.012, ct * 0.004);
		float n = fbm(p);
		float th = mix(0.66, 0.40, cover) + (vn(p * 14.0) - 0.5) * 0.03; // borde pintado, algo irregular
		float cm = smoothstep(th, th + 0.025, n) * smoothstep(0.02, 0.16, h);
		if (cm > 0.0) {
			float n2 = fbm(p + normalize(sun_dir.xz + vec2(1e-4)) * 0.09);
			float lit = smoothstep(-0.01, 0.01, n - n2 + 0.015); // lado del sol
			float rim = 1.0 - smoothstep(th + 0.02, th + 0.06, n); // borde fino del cúmulo
			float body = smoothstep(th, th + 0.25, n); // núcleo algo más oscuro que el borde iluminado
			vec3 cl = cloud_col * mix(vec3(0.64, 0.67, 0.76), vec3(1.0), lit) * mix(1.0, 0.93, body * (1.0 - lit));
			cl = mix(cl, cl * vec3(1.10, 0.78, 0.68), sh * 0.65 * (1.0 - lit * 0.5)); // ocaso: panza naranja-rosa
			cl += vec3(1.0, 0.95, 0.86) * rim * lit * 0.30 * day;
			c = mix(c, cl, cm);
		}
	}
	return mix(c, c * 0.6, smoothstep(0.0, -0.25, h));
}
void sky() {
	vec3 d = normalize(EYEDIR);
	if (anime > 0.5) {
		COLOR = anime_sky(d, AT_CUBEMAP_PASS);
	} else {
	float h = d.y;
	float t = smoothstep(-0.05, 0.55, h);
	vec3 c = mix(mix(vec3(0.10, 0.13, 0.20), vec3(0.70, 0.80, 0.88), day), mix(vec3(0.025, 0.035, 0.075), vec3(0.20, 0.40, 0.68), day), t);
	float s = max(dot(d, sun_dir), 0.0);
	float sh = 1.0 - smoothstep(0.0, 0.45, abs(sun_dir.y));
	float clr = 1.0 - max(overcast, dust) * 0.95;
	c += vec3(1.0, 0.48, 0.24) * pow(s, 5.0) * sh * 0.85 * (1.0 - t * 0.6) * clr;
	c += vec3(1.0, 0.82, 0.58) * (pow(s, 1200.0) * 30.0 + pow(s, 60.0) * 0.35) * smoothstep(-0.08, 0.02, sun_dir.y) * clr;
	float m = max(dot(d, -sun_dir), 0.0);
	c += vec3(0.82, 0.87, 0.98) * (pow(m, 2500.0) * 12.0 + pow(m, 80.0) * 0.08) * (1.0 - day) * clr;
	c = weather_sky(c, h);
	c += aurora_col(d);
	c = mix(c, c * 0.55, smoothstep(0.0, -0.25, h));
	COLOR = c;
	}
}
"""

const WATER_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;
uniform vec4 water_col : source_color = vec4(0.102, 0.416, 0.549, 0.84);
uniform float t = 0.0;
uniform float ice = 0.0; // 0 agua .. 1 helado
uniform float snow_on_ice = 0.0;
float hh(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p){ vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hh(i), hh(i + vec2(1.0, 0.0)), f.x), mix(hh(i + vec2(0.0, 1.0)), hh(i + vec2(1.0, 1.0)), f.x), f.y); }
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz * 0.35 + vec2(t * 0.42, t * 0.25);
	float e = 0.15;
	float h0 = vn(p) + 0.5 * vn(p * 2.3 + 7.0);
	float hx = vn(p + vec2(e, 0.0)) + 0.5 * vn((p + vec2(e, 0.0)) * 2.3 + 7.0);
	float hz = vn(p + vec2(0.0, e)) + 0.5 * vn((p + vec2(0.0, e)) * 2.3 + 7.0);
	vec3 n = normalize(vec3((h0 - hx) * 0.55 * 4.0, 1.0, (h0 - hz) * 0.55 * 4.0));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = water_col.rgb;
	ALPHA = water_col.a;
	ROUGHNESS = 0.06;
	METALLIC = 0.35;
	if (ice > 0.0) { // río o lago helado: hielo azulado con grietas y nieve encima
		float cr = smoothstep(0.035, 0.0, abs(vn(wp.xz * 0.6) - 0.5)) * 0.5 + smoothstep(0.025, 0.0, abs(vn(wp.xz * 1.9 + 3.0) - 0.5)) * 0.35;
		vec3 ic = mix(vec3(0.6, 0.76, 0.87), vec3(0.84, 0.91, 0.97), vn(wp.xz * 0.25)) - cr * 0.2;
		ic = mix(ic, vec3(0.94, 0.96, 1.0), snow_on_ice * smoothstep(0.3, 0.7, vn(wp.xz * 0.4) + snow_on_ice * 0.4));
		ALBEDO = mix(ALBEDO, ic, ice);
		ALPHA = mix(ALPHA, 0.98, ice);
		ROUGHNESS = mix(ROUGHNESS, 0.12, ice);
		NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, ice));

	}
}
"""

## Agua anime: turquesa clara (más clara en lo poco profundo), espuma blanca en la orilla (profundidad de la
## escena) y en crestas, brillos duros del sol en 2 bandas.
const WATER_ANIME_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;
uniform vec4 water_col : source_color = vec4(0.07, 0.52, 0.66, 0.84);
uniform vec4 shallow_col : source_color = vec4(0.50, 0.88, 0.78, 0.6);
uniform float t = 0.0;
uniform float lum = 1.0; // luz del día 0-1: de noche el agua se apaga
uniform vec3 sky_col = vec3(0.58, 0.72, 0.86); // color del horizonte (reflejo en el ángulo rasante)
uniform float ice = 0.0; // 0 agua .. 1 helado
uniform float snow_on_ice = 0.0;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
float hh(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p){ vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hh(i), hh(i + vec2(1.0, 0.0)), f.x), mix(hh(i + vec2(0.0, 1.0)), hh(i + vec2(1.0, 1.0)), f.x), f.y); }
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz * 0.35 + vec2(t * 0.42, t * 0.25);
	float e = 0.15;
	float h0 = vn(p) + 0.5 * vn(p * 2.3 + 7.0);
	float hx = vn(p + vec2(e, 0.0)) + 0.5 * vn((p + vec2(e, 0.0)) * 2.3 + 7.0);
	float hz = vn(p + vec2(0.0, e)) + 0.5 * vn((p + vec2(0.0, e)) * 2.3 + 7.0);
	vec3 n = normalize(vec3((h0 - hx) * 1.2, 1.0, (h0 - hz) * 1.2));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	// profundidad del agua bajo este píxel (OpenGL: z de -1 a 1)
	float zd = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, zd * 2.0 - 1.0, 1.0);
	float dep = max(VERTEX.z - vp.z / vp.w, 0.0);
	float sh = 1.0 - smoothstep(0.0, 3.5, dep);
	float fn = vn(wp.xz * 1.3 + vec2(t * 0.6, -t * 0.3));
	float foam = step(0.62, (1.0 - smoothstep(0.0, 0.75, dep)) + fn * 0.35);
	float crest = smoothstep(0.83, 0.86, h0 / 1.5 + fn * 0.2) * 0.6;
	vec4 wc = mix(water_col, shallow_col, sh);
	// cáusticas estilizadas: red de líneas claras que se mueve (dos capas de crestas de ruido)
	vec2 q = wp.xz * 0.55;
	float ra = 1.0 - abs(vn(q + vec2(t * 0.21, t * 0.13)) * 2.0 - 1.0);
	float rb = 1.0 - abs(vn(q * 1.37 + vec2(-t * 0.17, t * 0.19) + 5.3) * 2.0 - 1.0);
	float cau = smoothstep(0.86, 0.93, max(ra, rb)) * (0.35 + 0.65 * sh);
	wc.rgb += vec3(0.22, 0.3, 0.28) * cau;
	float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0); // fresnel: refleja el cielo de lejos
	wc.rgb = mix(wc.rgb, sky_col, fr * 0.55);
	float fringe = (1.0 - smoothstep(0.0, 1.5, dep)) * (0.25 + 0.2 * fn); // aureola suave de espuma bajo el borde duro
	wc.rgb = mix(wc.rgb, vec3(0.9, 0.97, 0.95), fringe);
	wc.rgb *= mix(0.42, 1.0, lum);
	ALBEDO = mix(wc.rgb, mix(vec3(0.55, 0.62, 0.7), vec3(0.98, 0.99, 0.97), lum), max(foam, crest));
	ALPHA = mix(wc.a, 0.95, foam);
	EMISSION = vec3(0.16, 0.18, 0.17) * max(foam, crest) * lum;
	ROUGHNESS = 0.3;
	if (ice > 0.0) { // río o lago helado: hielo azulado con grietas y nieve encima
		float cr = smoothstep(0.035, 0.0, abs(vn(wp.xz * 0.6) - 0.5)) * 0.5 + smoothstep(0.025, 0.0, abs(vn(wp.xz * 1.9 + 3.0) - 0.5)) * 0.35;
		vec3 ic = mix(vec3(0.6, 0.76, 0.87), vec3(0.84, 0.91, 0.97), vn(wp.xz * 0.25)) - cr * 0.2;
		ic = mix(ic, vec3(0.94, 0.96, 1.0), snow_on_ice * smoothstep(0.3, 0.7, vn(wp.xz * 0.4) + snow_on_ice * 0.4));
		ALBEDO = mix(ALBEDO, ic, ice);
		ALPHA = mix(ALPHA, 0.98, ice);
		ROUGHNESS = mix(ROUGHNESS, 0.12, ice);
		NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, ice));
		EMISSION *= 1.0 - ice;
	}
}
void light() {
	float ndl = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * mix(0.45, 0.68, smoothstep(0.0, 0.1, ndl)) * ATTENUATION;
	vec3 hv = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += LIGHT_COLOR / PI * smoothstep(0.985, 0.99, max(dot(NORMAL, hv), 0.0)) * 1.6 * ATTENUATION;
}
"""

var sky_mat: ShaderMaterial
var stars: MeshInstance3D
var star_mat: StandardMaterial3D
var clouds: Node3D
var cloud_mats: Array = []
var moon: DirectionalLight3D
var water_mat: ShaderMaterial
var water_node: MeshInstance3D = null
var _wt := 0.0
var _env: Environment = null
var _anime := false # estilo anime al montar el cielo (Toon.active())
const MOON_BOOST := 3.6
const BLOOM_STRENGTH := 0.45
const BLOOM_RADIUS := 0.5
const BLOOM_THRESHOLD := 0.88
const GRADE_SAT := 1.06
const GRADE_SAT_WET := 0.35
const GRADE_CONTRAST := 1.1
const GRADE_TINT := Color(1.03, 1.0, 0.96)


static func _smooth(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## renderer.toneMapping=ACESFilmicToneMapping; toneMappingExposure=1; bloom pass; grade pass.
static func apply_post(env: Environment, wet: float = 0.0) -> void:
	if env == null:
		return
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = BLOOM_STRENGTH
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = BLOOM_THRESHOLD
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	# radius .5: UnrealBloom mixes its 5 mips with weights lerp(f, 1.2-f, radius) = .6 each; use the
	# first five Godot glow levels evenly
	for i in 7:
		env.set_glow_level(i, 1.0 if i < 5 else 0.0)
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = GRADE_CONTRAST
	env.adjustment_saturation = GRADE_SAT - wet * GRADE_SAT_WET
	if env.adjustment_color_correction == null:
		var g := Gradient.new()
		g.set_color(0, Color(0, 0, 0))
		g.set_color(1, Color(minf(1.0, GRADE_TINT.r), GRADE_TINT.g, GRADE_TINT.b))
		g.add_point(0.35, Color(0.34, 0.35, 0.37)) # tono dividido: sombras algo frías, luces cálidas
		var gt := GradientTexture1D.new()
		gt.gradient = g
		gt.width = 256
		env.adjustment_color_correction = gt


## Post-proceso del estilo anime. El ACES de Godot multiplica la entrada por 1,8: un gris claro (0,3 lineal) al sol
## ya salía casi blanco (el suelo de la plaza se quemaba). Exposición 0,74 y punto blanco 4,2: más contraste que
## el 5,0 plano anterior; glow solo en lo realmente brillante y color algo menos saturado (look cinematográfico).
const ANIME_EXPOSURE := 0.74
const ANIME_WHITE := 4.6
const ANIME_SAT := 1.10
const ANIME_CONTRAST := 1.06


static func apply_anime_post(env: Environment, wet: float = 0.0) -> void:
	if env == null:
		return
	apply_post(env, wet)
	env.tonemap_exposure = ANIME_EXPOSURE
	env.tonemap_white = ANIME_WHITE
	env.fog_sky_affect = 0.26 # la niebla se funde con el horizonte (perspectiva aérea natural)
	env.glow_intensity = 0.26
	env.glow_strength = 0.85
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN # el halo aclara sin pasar de blanco
	for i in 7:
		env.set_glow_level(i, 1.0 if i >= 1 and i <= 4 else 0.0)
	env.adjustment_contrast = ANIME_CONTRAST
	env.adjustment_saturation = ANIME_SAT - wet * GRADE_SAT_WET


## grade.uniforms.uWet.value = w (updateWeather ~2269)
func set_wet(wet: float) -> void:
	if _env != null:
		_env.adjustment_saturation = (ANIME_SAT if _anime else GRADE_SAT) - wet * GRADE_SAT_WET


func setup(main) -> void:
	var L: Dictionary = Replay.get_layout(load("res://scripts/sim/world.gd").WORLD_SEED)
	# estrellas
	var am := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = L.stars
	am.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, arr)
	star_mat = StandardMaterial3D.new()
	star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	star_mat.use_point_size = true
	star_mat.point_size = 1.6
	star_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	star_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	star_mat.disable_fog = true
	stars = MeshInstance3D.new()
	stars.mesh = am
	stars.material_override = star_mat
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stars.extra_cull_margin = 2000
	add_child(stars)
	# nubes
	clouds = Node3D.new()
	add_child(clouds)
	for c in L.clouds:
		var m := K.glow_material(Color.WHITE, 0.3, false)
		m.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		cloud_mats.append(m)
		var s: Vector2 = c.s
		K.sprite(clouds, m, c.p, s.x, s.y)
	# luna
	moon = DirectionalLight3D.new()
	moon.light_color = Color("#a9b8f0") # plata azulada (no gris)
	moon.light_energy = 0.0
	moon.shadow_enabled = false
	add_child(moon)
	_anime = Toon.active()
	if _anime: # anime: las nubes van en el shader del cielo; estrellas algo mayores
		clouds.visible = false
		star_mat.point_size = 2.2
	if main != null and "env" in main and main.env != null:
		_env = main.env
		if _anime:
			apply_anime_post(_env)
		else:
			apply_post(_env)
	# cielo del juego de referencia
	if main != null and "env" in main and main.env != null and main.env.sky != null:
		sky_mat = ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = SKY_SHADER
		sky_mat.shader = sh
		sky_mat.set_shader_parameter("anime", 1.0 if _anime else 0.0)
		main.env.sky.sky_material = sky_mat
	# agua
	water_mat = ShaderMaterial.new()
	var ws := Shader.new()
	ws.code = WATER_ANIME_SHADER if _anime else WATER_SHADER
	water_mat.shader = ws
	if main != null:
		for ch in main.get_children():
			if ch is MeshInstance3D and ch.mesh is PlaneMesh and (ch.mesh as PlaneMesh).size.x >= Terrain.S * 2:
				water_node = ch
				ch.material_override = water_mat
				break


func update(w, dt: float, cam_pos: Vector3) -> void:
	var sk: Dictionary = Weather.sky(w)
	var day: float = sk.day
	if sky_mat != null:
		sky_mat.set_shader_parameter("sun_dir", sk.sun_dir)
		sky_mat.set_shader_parameter("day", day)
	# clima realista (weather.gd info): nubosidad, cielo cubierto y polvo
	var wo: Dictionary = w.get_meta("wx_out") if w.has_meta("wx_out") else {}
	var cover := float(wo.get("cover", 0.25))
	var dusty := float(wo.get("sand", 0.0))
	var oc := maxf(_smooth(0.5, 0.95, cover), float(wo.get("blizzard", 0.0)))
	if sky_mat != null:
		sky_mat.set_shader_parameter("overcast", oc)
		sky_mat.set_shader_parameter("dust", dusty)
		sky_mat.set_shader_parameter("aurora", float(wo.get("aurora", 0.0)))
		sky_mat.set_shader_parameter("ct", _wt)
	stars.position = cam_pos
	var so := float(sk.stars_opacity) * (1.0 - 0.95 * maxf(oc, dusty))
	star_mat.albedo_color = Color(1, 1, 1, so)
	stars.visible = so > 0.001
	clouds.position = Vector3(cam_pos.x * 0.9, 0, cam_pos.z * 0.9)
	var cc: Color = sk.cloud_color
	var co: float = float(sk.cloud_opacity) * (0.5 + 1.2 * cover)
	var i := 0
	for c in clouds.get_children():
		c.position.x += dt * (1 + i % 3)
		if c.position.x > 450:
			c.position.x -= 900
		cloud_mats[i].albedo_color = Color(cc.r, cc.g, cc.b, co)
		i += 1
	var sd: Vector3 = sk.sun_dir
	moon.look_at_from_position(w.P.pos - sd * 110, w.P.pos, Vector3.UP if absf(sd.y) < 0.99 else Vector3.RIGHT)
	# luna: más fuerte que en la referencia (de noche no se veía nada); bajo tierra no entra
	var under: bool = w.cols.cave_at(w.P.pos.x, w.P.pos.z, w.P.pos.y) != null
	moon.light_energy = 0.0 if under else float(sk.moon_intensity) / 3.1 * MOON_BOOST
	var wet: float = float(w.get_meta("wx").w) if w.has_meta("wx") else 0.0 # read only: never creates weather state
	if _env != null:
		set_wet(wet)
	if _anime and sky_mat != null: # cúmulos del cielo anime: color del ciclo, más cubierto con lluvia
		sky_mat.set_shader_parameter("ct", _wt)
		sky_mat.set_shader_parameter("cover", clampf(0.15 + cover * 0.8 + wet * 0.2, 0.0, 1.0))
		sky_mat.set_shader_parameter("cloud_col", Vector3(cc.r, cc.g, cc.b).lerp(Vector3(0.62, 0.64, 0.7), maxf(wet * 0.6, oc * 0.5)))
	_wt += dt
	water_mat.set_shader_parameter("t", _wt)
	if _anime:
		water_mat.set_shader_parameter("lum", clampf(0.18 + day * 0.82, 0.0, 1.0))
		water_mat.set_shader_parameter("sky_col", Vector3(lerpf(0.13, 0.58, day), lerpf(0.16, 0.72, day), lerpf(0.30, 0.86, day)))
	if water_node != null:
		water_node.position = Vector3(cam_pos.x, 0, cam_pos.z)


## Clima: ríos y lagos helados (weather.gd ice) y nieve encima del hielo.
func set_ice(ice: float, snow: float) -> void:
	if water_mat != null:
		water_mat.set_shader_parameter("ice", ice)
		water_mat.set_shader_parameter("snow_on_ice", snow)
