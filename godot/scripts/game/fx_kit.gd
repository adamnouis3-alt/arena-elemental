## Small mesh/material helpers shared by the visual layer (fx_*.gd, camp_visual.gd, world_props.gd).
## Primitive sizes follow three.js conventions: cone(r,h,seg) = CylinderGeometry(0,r,h) centred,
## cyl(top,bottom,h,seg), box(x,y,z). Flat shading (three's flatShading) is not reproduced.
extends RefCounted

static var _glow: Texture2D = null
static var _cache := {}


static func mat(c: Color, rough: float = 0.9, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


## MeshBasicMaterial: unshaded; colour may be HDR (>1).
static func basic(c: Color, alpha: float = 1.0, additive: bool = false, double_side: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(c.r, c.g, c.b, alpha)
	if alpha < 1.0 or additive:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	if double_side:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func emissive(c: Color, e: Color, ei: float, rough: float = 0.5, metal: float = 0.0) -> StandardMaterial3D:
	var m := mat(c, rough, metal)
	m.emission_enabled = true
	m.emission = e
	m.emission_energy_multiplier = ei
	return m


static func hdr(hex: String, k: float) -> Color:
	var c := Color(hex)
	return Color(c.r * k, c.g * k, c.b * k)


static func cyl(top: float, bot: float, h: float, seg: int) -> CylinderMesh:
	var key := "cyl%s_%s_%s_%d" % [top, bot, h, seg]
	if _cache.has(key):
		return _cache[key]
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bot
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	_cache[key] = c
	return c


static func cone(r: float, h: float, seg: int) -> CylinderMesh:
	return cyl(0.0, r, h, seg)


static func box(x: float, y: float, z: float) -> BoxMesh:
	var key := "box%s_%s_%s" % [x, y, z]
	if _cache.has(key):
		return _cache[key]
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	_cache[key] = b
	return b


static func ball(r: float, seg: int = 8, rings: int = 6) -> SphereMesh:
	var key := "ball%s_%d_%d" % [r, seg, rings]
	if _cache.has(key):
		return _cache[key]
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2
	s.radial_segments = seg
	s.rings = rings
	_cache[key] = s
	return s


## OctahedronGeometry(r) / low icosahedron stand-in
static func octa(r: float) -> SphereMesh:
	return ball(r, 4, 2)


static func put(parent: Node, mesh: Mesh, m: Material, pos: Vector3, ry: float = 0.0, shadow: bool = true) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.mesh = mesh
	o.material_override = m
	o.position = pos
	o.rotation.y = ry
	if not shadow:
		o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(o)
	return o


## three.js Euler 'XYZ' (matrix = Rx*Ry*Rz)
static func euler_xyz(rx: float, ry: float, rz: float) -> Basis:
	return Basis(Vector3.RIGHT, rx) * Basis(Vector3.UP, ry) * Basis(Vector3.BACK, rz)


## glowTex: 64 px radial gradient (1 → .45 at .3 → 0)
static func glow_tex() -> Texture2D:
	if _glow == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.width = 64
		t.height = 64
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		_glow = t
	return _glow


## THREE.Sprite(SpriteMaterial({map:glowTex,color,opacity,blending:Additive,depthWrite:false}))
static func glow_material(c: Color, opacity: float, fog: bool = true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.albedo_texture = glow_tex()
	m.albedo_color = Color(c.r, c.g, c.b, opacity)
	m.disable_fog = not fog
	return m


static func sprite(parent: Node, m: Material, pos: Vector3, sx: float, sy: float = -1.0) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var o := MeshInstance3D.new()
	o.mesh = q
	o.material_override = m
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	o.position = pos
	o.scale = Vector3(sx, sy if sy > 0 else sx, 1)
	parent.add_child(o)
	return o


## CircleGeometry(r, seg, thetaStart, thetaLength) in the XY plane (faces +z).
static func disc(r: float, seg: int, t0: float = 0.0, tl: float = TAU) -> ArrayMesh:
	var key := "disc%s_%d_%s_%s" % [r, seg, t0, tl]
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in seg:
		var a0 := t0 + tl * i / seg
		var a1 := t0 + tl * (i + 1) / seg
		st.set_normal(Vector3.BACK)
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(Vector3(cos(a1) * r, sin(a1) * r, 0))
		st.add_vertex(Vector3(cos(a0) * r, sin(a0) * r, 0))
	var m := st.commit()
	_cache[key] = m
	return m


## RingGeometry(inner, outer, thetaSeg, phiSeg, thetaStart, thetaLength) in the XY plane; with
## `colors` a Callable(x, y) -> float gives a grey vertex colour (slashFx). flat=true rotates it to XZ.
static func ring(inner: float, outer: float, seg: int, phi: int = 1, t0: float = 0.0, tl: float = TAU, colors: Callable = Callable(), flat: bool = false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := []
	for j in phi + 1:
		var rr := inner + (outer - inner) * j / phi
		var row := []
		for i in seg + 1:
			var a := t0 + tl * i / seg
			row.append(Vector2(cos(a) * rr, sin(a) * rr))
		pts.append(row)
	for j in phi:
		for i in seg:
			var quad := [pts[j][i], pts[j][i + 1], pts[j + 1][i + 1], pts[j][i], pts[j + 1][i + 1], pts[j + 1][i]]
			for p in quad:
				var v: Vector2 = p
				if colors.is_valid():
					var k: float = colors.call(v.x, v.y)
					st.set_color(Color(k, k, k))
				st.set_normal(Vector3.UP if flat else Vector3.BACK)
				st.add_vertex(Vector3(v.x, 0, -v.y) if flat else Vector3(v.x, v.y, 0))
	return st.commit()


## RingGeometry(.85,1,64).rotateX(-PI/2) — shared ring of shockwaves, telegraphs and the rayo mark.
static func ring_g() -> ArrayMesh:
	if not _cache.has("ringG"):
		_cache["ringG"] = ring(0.85, 1.0, 64, 1, 0.0, TAU, Callable(), true)
	return _cache["ringG"]


## CircleGeometry(1,40).rotateX(-PI/2)
static func flat_disc() -> ArrayMesh:
	if not _cache.has("flatdisc"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 40:
			var a0 := TAU * i / 40.0
			var a1 := TAU * (i + 1) / 40.0
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3.ZERO)
			st.add_vertex(Vector3(cos(a0), 0, -sin(a0)))
			st.add_vertex(Vector3(cos(a1), 0, -sin(a1)))
		_cache["flatdisc"] = st.commit()
	return _cache["flatdisc"]


## Merge [mesh, Transform3D] pairs into one mesh (mergeGeometries).
static func merge(parts: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	for p in parts:
		st.append_from(p[0], 0, p[1])
	st.generate_normals()
	return st.commit()


# ---------------- estilo anime: shaders de efectos (aditivos, sin sombrear; el Converter no los toca) ----------------
## Colores de los shaders sin conversión sRGB (como las partículas): un valor > 1 es brillo HDR.
## Las líneas se blanquean en el centro (pow) para dar el «núcleo blanco con halo de color».

## Destello en cartel (siempre mira a la cámara): 0 resplandor redondo, 1 estrella de 4 puntas, 2 estrella de 8.
const FLARE_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec4 col = vec4(1.0);
uniform float alpha = 1.0;
uniform float spin = 0.0;
uniform float shape = 1.0;
void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	float c = cos(spin);
	float si = sin(spin);
	vec2 v = vec2(c * VERTEX.x - si * VERTEX.y, si * VERTEX.x + c * VERTEX.y);
	vec3 wp = MODEL_MATRIX[3].xyz + (INV_VIEW_MATRIX[0].xyz * v.x + INV_VIEW_MATRIX[1].xyz * v.y) * s;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float d = length(p);
	vec2 q = abs(p);
	float ray = max(0.0, 1.0 - q.x * 9.0 - q.y) + max(0.0, 1.0 - q.y * 9.0 - q.x);
	if (shape > 1.5) {
		vec2 r = abs(vec2(p.x + p.y, p.x - p.y) * 0.7071);
		ray += 0.55 * (max(0.0, 1.0 - r.x * 12.0 - r.y * 1.7) + max(0.0, 1.0 - r.y * 12.0 - r.x * 1.7));
	}
	float glow = pow(max(0.0, 1.0 - d), 3.0);
	float core = smoothstep(0.24, 0.1, d);
	float s = shape < 0.5 ? glow * 1.3 + core : ray + glow * 0.7 + core;
	ALBEDO = col.rgb * s + vec3(0.9) * (core + ray * ray * 0.45);
	ALPHA = clamp(alpha, 0.0, 1.0);
}
"""

## Círculo mágico en el suelo (cuadrado XZ de 2×2): anillos, runas que giran, hexagrama y un arco que se llena.
## Mezcla con alfa (no aditivo) para que el trazo de color se lea también sobre suelo claro a pleno día.
const CIRCLE_CODE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec4 col = vec4(1.0, 0.6, 0.3, 1.0);
uniform float alpha = 1.0;
uniform float fill = 1.0;
uniform float spin = 0.0;
uniform float runes = 16.0;
uniform float glow = 0.25;
float band(float x, float c, float w) {
	w = max(w, fwidth(x) * 1.2);
	return smoothstep(w, 0.0, abs(x - c));
}
float tri(vec2 q, float a0, float R) {
	float d0 = dot(q, vec2(cos(a0), sin(a0)));
	float d1 = dot(q, vec2(cos(a0 + 2.0944), sin(a0 + 2.0944)));
	float d2 = dot(q, vec2(cos(a0 + 4.1888), sin(a0 + 4.1888)));
	return band(max(d0, max(d1, d2)), R * 0.5, 0.012);
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	if (r > 1.0) discard;
	float a = atan(p.y, p.x);
	float ring = band(r, 0.965, 0.022) + band(r, 0.9, 0.01) + band(r, 0.62, 0.012) + band(r, 0.57, 0.007);
	// runas entre los anillos (trazos según un hash por casilla)
	float seg = 6.28318 / runes;
	float ar = a + spin;
	float id = floor(ar / seg);
	float u = fract(ar / seg);
	float v = (r - 0.66) / 0.2;
	float h = fract(sin(id * 12.9898) * 43758.5453);
	float h2 = fract(sin(id * 78.233) * 12543.123);
	float g = 0.0;
	if (v > 0.05 && v < 0.95 && u > 0.2 && u < 0.8) {
		float uu = u - 0.5;
		float bar = band(uu, 0.0, 0.05) * step(0.35, h2);
		float b1 = band(v, 0.25 + 0.5 * h, 0.05) * step(abs(uu), 0.24);
		float b2 = band(v, 0.85, 0.05) * step(h2, 0.6) * step(abs(uu), 0.2);
		float dg = band(uu, (v - 0.5) * (h2 > 0.5 ? 0.45 : -0.45), 0.045) * step(0.45, h);
		float dot1 = band(length(vec2(uu * 1.6, v - 0.15)), 0.0, 0.09) * step(h, 0.4);
		g = max(max(bar, b1), max(max(b2, dg), dot1));
	}
	// sello interior: hexagrama que gira al revés
	float c2 = cos(-spin * 0.7);
	float s2 = sin(-spin * 0.7);
	vec2 q = vec2(c2 * p.x - s2 * p.y, s2 * p.x + c2 * p.y);
	float seal = (tri(q, 1.5708, 0.57) + tri(q, -1.5708, 0.57)) * step(r, 0.6);
	// arco de carga sobre el anillo exterior y brillo del centro
	float af = fract((-a + 1.5708) / 6.28318);
	float arc = band(r, 0.935, 0.03) * step(af, fill);
	float s = min(ring + g * 0.9 + seal * 0.8, 1.5) + glow * fill * (1.0 - r) * (1.0 - r);
	float wh = clamp(pow(min(s, 1.0), 4.0) * 0.4 + arc * 0.35, 0.0, 1.0);
	ALBEDO = mix(col.rgb, vec3(1.25), wh);
	ALPHA = clamp(s * 0.95 + arc, 0.0, 1.0) * clamp(alpha, 0.0, 1.0);
}
"""

## Burbuja (mezcla con alfa): borde fresnel brillante, panal hexagonal suave que ondula y destello al recibir un golpe.
const SHIELD_CODE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
uniform vec4 col = vec4(1.0);
uniform float alpha = 1.0;
uniform float hex = 1.0;
uniform float hit = 0.0;
void fragment() {
	float f = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = f * f * f;
	vec2 uv = UV * vec2(30.0, 15.0);
	vec2 rr = vec2(1.0, 1.7320508);
	vec2 a = mod(uv, rr) - rr * 0.5;
	vec2 b = mod(uv - rr * 0.5, rr) - rr * 0.5;
	vec2 gv = dot(a, a) < dot(b, b) ? a : b;
	vec2 ag = abs(gv);
	float hd = 0.5 - max(dot(ag, normalize(rr)), ag.x);
	float edge = smoothstep(0.07, 0.0, hd) * hex;
	float wave = 0.45 + 0.55 * sin(UV.y * 18.0 - TIME * 3.0);
	float s = 0.05 + rim * 1.1 + edge * (0.1 + 0.22 * wave + rim * 0.4) + hit * (0.2 + edge * 0.8);
	ALBEDO = mix(col.rgb, vec3(1.3), clamp(pow(rim, 4.0) * 0.8 + hit * edge * 0.6, 0.0, 1.0));
	ALPHA = clamp(s, 0.0, 1.0) * clamp(alpha, 0.0, 1.0);
}
"""


static func _shader(key: String, code: String) -> Shader:
	if not _cache.has(key):
		var s := Shader.new()
		s.code = code
		_cache[key] = s
	return _cache[key]


## Destello/estrella en cartel. shape: 0 redondo, 1 estrella de 4 puntas, 2 estrella de 8. Color HDR.
static func flare_mat(c: Color, alpha: float = 1.0, shape: float = 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("flareS", FLARE_CODE)
	m.set_shader_parameter("col", c)
	m.set_shader_parameter("alpha", alpha)
	m.set_shader_parameter("shape", shape)
	return m


## Círculo mágico (va en un `circle_mesh()` plano de radio 1). fill: arco de carga 0..1.
static func circle_mat(c: Color, alpha: float = 1.0, runes: int = 16) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("circleS", CIRCLE_CODE)
	m.set_shader_parameter("col", c)
	m.set_shader_parameter("alpha", alpha)
	m.set_shader_parameter("runes", float(runes))
	return m


## Burbuja fresnel con panal (hex = 0 para solo el borde, p. ej. el agujero negro).
static func shield_mat(c: Color, alpha: float = 1.0, hex: float = 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("shieldS", SHIELD_CODE)
	m.set_shader_parameter("col", c)
	m.set_shader_parameter("alpha", alpha)
	m.set_shader_parameter("hex", hex)
	return m


## Cuadrado 1×1 de los destellos (el shader lo orienta a la cámara).
static func quad() -> QuadMesh:
	if not _cache.has("quad1"):
		var q := QuadMesh.new()
		q.size = Vector2(1, 1)
		_cache["quad1"] = q
	return _cache["quad1"]


## Plano XZ de 2×2 (radio 1) para los círculos mágicos.
static func circle_mesh() -> PlaneMesh:
	if not _cache.has("plane2"):
		var p := PlaneMesh.new()
		p.size = Vector2(2, 2)
		_cache["plane2"] = p
	return _cache["plane2"]


## Cristal facetado: prisma hexagonal con punta (sombreado plano), base en y=0, alto h.
static func crystal(r: float, h: float) -> ArrayMesh:
	var key := "crys%s_%s" % [r, h]
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var hb := h * 0.62
	for i in 6:
		var a0 := TAU * i / 6.0
		var a1 := TAU * (i + 1) / 6.0
		var p0 := Vector3(sin(a0) * r, 0, cos(a0) * r)
		var p1 := Vector3(sin(a1) * r, 0, cos(a1) * r)
		var q0 := Vector3(sin(a0) * r * 0.86, hb, cos(a0) * r * 0.86)
		var q1 := Vector3(sin(a1) * r * 0.86, hb, cos(a1) * r * 0.86)
		var tip := Vector3(0, h, 0)
		for v in [p0, q1, p1, p0, q0, q1, q0, tip, q1]: # orden horario visto desde fuera (cara delantera)
			st.add_vertex(v)
	st.generate_normals()
	var m := st.commit()
	_cache[key] = m
	return m


## Pone un destello en `parent` (tamaño s en metros).
static func flare(parent: Node, c: Color, pos: Vector3, s: float, alpha: float = 1.0, shape: float = 1.0) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.mesh = quad()
	o.material_override = flare_mat(c, alpha, shape)
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	o.extra_cull_margin = 4.0
	o.position = pos
	o.scale = Vector3.ONE * s
	parent.add_child(o)
	return o
