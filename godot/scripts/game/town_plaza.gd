## Plaza de inicio (2026-12-10), la parte que se ve: pavimento de losas en anillos con juntas, desgaste, anillos de
## bronce y una estrella de ocho brazos; bordillo; caminos empedrados; monumento central (estrado octogonal, fuente y
## cristal azul flotante dentro de dos arcos dorados apuntados); farolas de hierro con luz cálida (luces reales solo de
## noche y en una de cada dos); bancos, jardineras con flores, árboles en arriates y estandartes en las entradas.
## Disposición y choques en scripts/world/town.gd. Todo con mallas propias o MultiMesh, sin texturas externas ni
## tiradas del rnd del mundo (las flores usan su propio RandomNumberGenerator con semilla fija).
extends Node3D

const Terrain := preload("res://scripts/world/terrain.gd")
const Town := preload("res://scripts/world/town.gd")
const Toon := preload("res://scripts/game/toon_kit.gd")
const K := preload("res://scripts/game/fx_kit.gd")
const Weather := preload("res://scripts/sim/weather.gd")
const Props := preload("res://scripts/game/world_props.gd")

const Y := Terrain.PLAZA_Y + 0.03 # pavimento algo por encima del suelo del santuario (sin parpadeo)
const STONE := Color("#9a9286")
const STONE_D := Color("#77716a")
const WOOD := Color("#6b4a2e")
const IRON := Color("#2e2c2e")
const GOLD := Color("#c99a3e")
const NAVY := Color("#243660")

## Pavimento: losas en hiladas concéntricas (polar) en la plaza y adoquines a lo largo en los caminos (mode 1).
const PAVE_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform float mode = 0.0;
uniform float path_len = 58.0;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
// hilada de losas entre r0 y r0 + n·w: distancia al canto más cercano (m) y número propio de la losa
vec2 course(float r, float a, float r0, float w, float len) {
	float c = floor((r - r0) / w);
	float rc = r0 + (c + 0.5) * w;
	float n = max(6.0, floor(6.2831853 * rc / len));
	float u = a / 6.2831853 * n + h21(vec2(c, r0)) * 3.0 + mod(c, 2.0) * 0.5;
	float k = floor(u);
	float er = min(r - (r0 + c * w), r0 + (c + 1.0) * w - r);
	float ea = min(fract(u), 1.0 - fract(u)) * 6.2831853 * rc / n;
	return vec2(min(er, ea), h21(vec2(c * 13.1 + mod(k, n), r0 + 0.37)));
}
void fragment() {
	vec2 p = wp.xz;
	float r = length(p);
	float a = atan(p.x, p.y) + 3.14159265;
	vec2 st;
	vec3 base;
	if (mode > 0.5) {
		// camino: adoquines en filas, juntas alternas; borde irregular que se funde con la hierba
		vec2 q = UV / vec2(0.62, 0.5);
		q.x += mod(floor(q.y), 2.0) * 0.5;
		vec2 f = fract(q);
		st = vec2(min(min(f.x, 1.0 - f.x) * 0.62, min(f.y, 1.0 - f.y) * 0.5), h21(floor(q) + 7.0));
		base = vec3(0.46, 0.43, 0.39);
		float edge = abs(UV.x - 2.5) - (2.5 - 0.15 - n2(vec2(UV.y * 0.9, 3.0)) * 0.9);
		float tail = UV.y - (path_len - 1.0 - n2(vec2(UV.x * 0.8, 9.0)) * 5.0);
		if (max(edge, tail) > 0.0 && h21(floor(q)) > 0.25) discard;
	} else if (r < 12.0) {
		st = course(r, a, 0.0, 0.85, 1.15);
		base = vec3(0.6, 0.57, 0.52);
	} else if (r < 25.85) {
		st = course(r, a, 12.25, 1.35, 1.75);
		base = vec3(0.55, 0.53, 0.5);
	} else {
		st = course(r, a, 26.25, 0.6, 0.72);
		base = vec3(0.47, 0.45, 0.42);
	}
	float id = st.y;
	vec3 c = base * mix(0.84, 1.12, id) * mix(vec3(1.04, 1.0, 0.94), vec3(0.95, 0.99, 1.05), h21(vec2(id, 3.1)));
	float g = n2(p * 0.3) * 0.6 + n2(p * 2.6) * 0.4;
	c *= mix(0.88, 1.08, g);
	float mort = 1.0 - smoothstep(0.018, 0.045, st.x);
	float bev = smoothstep(0.04, 0.16, st.x);
	c = mix(c * 0.86, c, bev);
	c *= mix(0.93, 1.04, n2(p * 9.0 + id * 17.0)); // grano propio de cada losa
	c = mix(c, vec3(0.3, 0.28, 0.25), mort);
	float outer = mode > 0.5 ? 1.0 : smoothstep(22.0, 33.0, r);
	c = mix(c, vec3(0.22, 0.31, 0.13), mort * smoothstep(0.5, 0.78, n2(p * 0.55)) * outer * 0.85);
	float metal = 0.0;
	if (mode < 0.5) {
		// estrella de ocho brazos de pizarra entre los anillos de 12 y 25,85 m
		float am = mod(a + 0.3927, 0.7854) - 0.3927;
		float d = r * abs(sin(am));
		float hw = mix(1.3, 0.05, clamp((r - 12.0) / 13.85, 0.0, 1.0));
		float arm = (1.0 - smoothstep(hw - 0.05, hw, d)) * step(12.15, r) * step(r, 25.7);
		c = mix(c, c * vec3(0.6, 0.6, 0.64), arm);
		float armline = (1.0 - smoothstep(0.03, 0.07, abs(d - hw))) * step(12.15, r) * step(r, 25.7) * step(0.08, hw);
		// anillos de bronce incrustados
		float ring = 0.0;
		ring = max(ring, 1.0 - smoothstep(0.05, 0.09, abs(r - 5.75)));
		ring = max(ring, 1.0 - smoothstep(0.05, 0.09, abs(r - 12.0)));
		ring = max(ring, 1.0 - smoothstep(0.04, 0.08, abs(r - 12.18)));
		ring = max(ring, 1.0 - smoothstep(0.05, 0.09, abs(r - 25.85)));
		ring = max(ring, 1.0 - smoothstep(0.04, 0.08, abs(r - 26.05)));
		ring = max(ring, 1.0 - smoothstep(0.05, 0.09, abs(r - 33.5)));
		metal = max(ring, armline * 0.8);
		c = mix(c, vec3(0.66, 0.49, 0.24) * mix(0.85, 1.1, n2(p * 4.0)), metal);
	}
	ALBEDO = c;
	ROUGHNESS = mix(0.88, 0.35, metal);
	METALLIC = metal * 0.6;
}
"""

## Estandarte: tela azul con ribete dorado y una espada con alas (como el de la referencia), que ondea.
const BANNER_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 cloth : source_color = vec3(0.14, 0.21, 0.38);
uniform vec3 trim : source_color = vec3(0.79, 0.6, 0.24);
uniform float uTime = 0.0;
void vertex() {
	float k = 1.0 - UV.y; // 0 arriba (atado), 1 abajo
	VERTEX.z += sin(uTime * 1.7 + VERTEX.x * 1.3 + MODEL_MATRIX[3].x * 0.3) * 0.12 * k * k;
	VERTEX.x += sin(uTime * 1.1 + MODEL_MATRIX[3].z * 0.2) * 0.04 * k;
}
void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y); // 0 arriba
	float bx = min(uv.x, 1.0 - uv.x);
	float tip = uv.y - (0.82 + (0.5 - abs(uv.x - 0.5)) * 0.36);
	float border = max(1.0 - step(0.07, bx), 1.0 - step(0.05, uv.y));
	border = max(border, step(-0.05, tip));
	vec2 q = vec2(uv.x - 0.5, uv.y - 0.42);
	float blade = step(abs(q.x), 0.028) * step(-0.24, q.y) * step(q.y, 0.3);
	float guard = step(abs(q.y + 0.12), 0.022) * step(abs(q.x), 0.15);
	float wing = step(length(vec2(abs(q.x) - 0.12, (q.y + 0.03) * 1.4)), 0.1) * step(0.05, abs(q.x)) * step(q.y, 0.02);
	float pom = step(length(q - vec2(0.0, -0.29)), 0.045);
	float em = max(max(blade, guard), max(wing * 0.85, pom));
	vec3 c = mix(cloth, trim, max(border, em));
	ALBEDO = c * mix(0.88, 1.05, sin(uv.y * 40.0) * 0.5 + 0.5);
	ROUGHNESS = 0.9;
}
"""

## Agua de la fuente: azul verdoso con ondas que se mueven y brillos.
const WATER_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform float uTime = 0.0;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float r = length(wp.xz);
	float w = sin(r * 7.0 - uTime * 2.4) * 0.5 + 0.5;
	float w2 = sin(wp.x * 3.1 + uTime * 1.3) * sin(wp.z * 2.7 - uTime * 1.1) * 0.5 + 0.5;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 c = mix(vec3(0.07, 0.3, 0.38), vec3(0.2, 0.55, 0.62), w * 0.5 + w2 * 0.3);
	ALBEDO = mix(c, vec3(0.65, 0.85, 0.95), fres * 0.6);
	EMISSION = vec3(0.25, 0.55, 0.8) * smoothstep(0.85, 0.98, w * w2) * 0.6 + vec3(0.05, 0.12, 0.2) * (1.0 - r / 3.0);
	ROUGHNESS = 0.08;
	METALLIC = 0.0;
}
"""

var houses: Node3D = null # town_houses.gd (lo pone world_props.gd)
var crystal: Node3D = null
var shards: Array[Node3D] = []
var lights: Array[OmniLight3D] = []
var glows: Array[MeshInstance3D] = []
var crystal_light: OmniLight3D = null
var banner_mat: ShaderMaterial = null
var water_mat: ShaderMaterial = null
var tree_mat: ShaderMaterial = null
var _night := 0.0
var _sky_t := 0.0
var stats := {} # cuántas piezas (pruebas)


static func _m(c: Color, opt: Dictionary = {}) -> Material:
	if Toon.active():
		var o := {"rim_k": 0.06, "spec_k": 0.05}
		o.merge(opt, true)
		return Toon.mat(c, o)
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = float(opt.get("rough", 0.9))
	m.metallic = float(opt.get("metal", 0.0))
	if opt.has("emission"):
		m.emission_enabled = true
		m.emission = opt.emission
		m.emission_energy_multiplier = float(opt.get("emission_energy", 1.0))
	if opt.get("vcol", false):
		m.vertex_color_use_as_albedo = true
	return m


static func _pave_mat(mode: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var s := Shader.new()
	s.code = PAVE_SHADER
	m.shader = Props.toon_variant(PAVE_SHADER, 0.0) if Toon.active() else s
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("path_len", Town.PATH_LEN - Town.R)
	return m


## ---------------------------------------------------------------- piezas de malla
static func _cyl(top: float, bot: float, h: float, seg: int) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bot
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c


static func _box(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b


## Une piezas [malla, transform] en una sola malla con caras planas (cantos limpios en la luz por bandas).
static func _merge(parts: Array, color: Variant = null) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in parts:
		var arr: Array = (p[0] as Mesh).surface_get_arrays(0)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var xf: Transform3D = p[1]
		var col: Color = p[2] if p.size() > 2 else (color if color != null else Color.WHITE)
		var n := idx.size() if idx.size() > 0 else vs.size()
		for i in n:
			var vi := idx[i] if idx.size() > 0 else i
			st.set_color(col)
			st.add_vertex(xf * vs[vi])
	st.generate_normals()
	return st.commit()


## Prisma en anillo (borde de la fuente, arriates): de ri a ro, alto h, base en y = 0.
static func _ring_prism(ri: float, ro: float, h: float, seg: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var d0 := Vector3(sin(a0), 0, cos(a0))
		var d1 := Vector3(sin(a1), 0, cos(a1))
		var quads := [[d0 * ro, d1 * ro, d1 * ro + Vector3.UP * h, d0 * ro + Vector3.UP * h],
			[d1 * ri, d0 * ri, d0 * ri + Vector3.UP * h, d1 * ri + Vector3.UP * h],
			[d0 * ri + Vector3.UP * h, d0 * ro + Vector3.UP * h, d1 * ro + Vector3.UP * h, d1 * ri + Vector3.UP * h]]
		for q in quads:
			for k in [0, 2, 1, 0, 3, 2]:
				st.add_vertex(q[k])
	st.generate_normals()
	return st.commit()


## Tubo a lo largo de una polilínea (arcos del monumento).
static func _tube(pts: PackedVector3Array, rad: float, seg: int = 7) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := []
	for i in pts.size():
		var t: Vector3 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var side := t.cross(Vector3.BACK)
		if side.length() < 0.01:
			side = Vector3.RIGHT
		side = side.normalized()
		var up := side.cross(t).normalized()
		var ring := []
		for k in seg:
			var a := TAU * k / seg
			ring.append(pts[i] + (side * cos(a) + up * sin(a)) * rad)
		rings.append(ring)
	for i in pts.size() - 1:
		for k in seg:
			var a: Vector3 = rings[i][k]
			var b: Vector3 = rings[i][(k + 1) % seg]
			var c: Vector3 = rings[i + 1][(k + 1) % seg]
			var d: Vector3 = rings[i + 1][k]
			for v in [a, c, b, a, d, c]:
				st.add_vertex(v)
	st.generate_normals()
	return st.commit()


## Bipirámide (cristal): n lados, mitad de alto h, radio r en el ecuador.
static func _bipyramid(r: float, h: float, n: int = 6) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var p0 := Vector3(sin(a0) * r, 0, cos(a0) * r)
		var p1 := Vector3(sin(a1) * r, 0, cos(a1) * r)
		for v in [Vector3(0, h, 0), p0, p1, Vector3(0, -h, 0), p1, p0]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


## Arco apuntado en el plano XY: patas rectas hasta h0 y dos arcos que se cruzan en la clave (altura h0 + hp).
static func _pointed_arch(half: float, h0: float, hp: float) -> PackedVector3Array:
	var c := (hp * hp - half * half) / (2.0 * half) # centro de cada arco, al otro lado del eje
	var rho := half + c
	var pts := PackedVector3Array()
	pts.append(Vector3(-half, 0, 0))
	pts.append(Vector3(-half, h0, 0))
	var a_end := atan2(hp, c) # de la pata a la clave
	for i in range(1, 13):
		var a := a_end * i / 12.0
		pts.append(Vector3(c - cos(a) * rho, h0 + sin(a) * rho, 0))
	for i in range(11, -1, -1):
		var a := a_end * i / 12.0
		pts.append(Vector3(-c + cos(a) * rho, h0 + sin(a) * rho, 0))
	pts.append(Vector3(half, 0, 0))
	return pts


## ---------------------------------------------------------------- construcción
func build(old_plaza: Node3D = null) -> void:
	if old_plaza != null:
		old_plaza.visible = false # el disco liso del santuario queda debajo del pavimento nuevo
	_pavement()
	_paths()
	_monument()
	_lamps()
	_benches()
	_planters()
	_trees()
	_banners()


func _pavement() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 160
	var rs := [0.0, 3.0, 6.0, 10.0, 14.0, 18.0, 22.0, 26.0, 30.0, Town.R]
	for j in rs.size() - 1:
		for i in seg:
			var a0 := TAU * i / seg
			var a1 := TAU * (i + 1) / seg
			var q := [Vector3(sin(a0) * rs[j], Y, cos(a0) * rs[j]), Vector3(sin(a1) * rs[j], Y, cos(a1) * rs[j]),
				Vector3(sin(a1) * rs[j + 1], Y, cos(a1) * rs[j + 1]), Vector3(sin(a0) * rs[j + 1], Y, cos(a0) * rs[j + 1])]
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_normal(Vector3.UP)
				st.add_vertex(q[k])
	# bordillo: del borde de la plaza baja hasta el terreno
	for i in seg * 2:
		var a0 := TAU * i / (seg * 2)
		var a1 := TAU * (i + 1) / (seg * 2)
		var d0 := Vector2(sin(a0), cos(a0))
		var d1 := Vector2(sin(a1), cos(a1))
		var ro := Town.R + Town.RIM
		var o0 := d0 * ro
		var o1 := d1 * ro
		var q := [Vector3(d0.x * Town.R, Y, d0.y * Town.R), Vector3(d1.x * Town.R, Y, d1.y * Town.R),
			Vector3(o1.x, minf(Y, Terrain.height(o1.x, o1.y)) - 0.08, o1.y), Vector3(o0.x, minf(Y, Terrain.height(o0.x, o0.y)) - 0.08, o0.y)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)
			st.add_vertex(q[k])
	var mi := MeshInstance3D.new()
	mi.name = "Pavimento"
	mi.mesh = st.commit()
	mi.material_override = _pave_mat(0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Altura del camino a s metros del centro: sobre el terreno y nunca por debajo del bordillo.
static func _path_y(x: float, z: float, s: float) -> float:
	var g := Terrain.height(x, z) + 0.07
	if s < Town.R + Town.RIM + 0.3:
		var k := clampf((s - Town.R) / Town.RIM, 0.0, 1.0)
		g = maxf(g, lerpf(Y + 0.02, Terrain.height(x, z) - 0.06, k) + 0.04)
	return g


func _paths() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 7
	for deg in Town.PATHS:
		var d := Town.dir(deg)
		var sd := Vector2(d.y, -d.x)
		var rows := []
		var s := Town.R - 0.2
		while s <= Town.PATH_LEN:
			var c := d * s
			if Terrain.height(c.x, c.y) < 0.7: # no se mete en el agua
				break
			var row := []
			for k in cols:
				var u := (float(k) / (cols - 1) - 0.5) * Town.PATH_W
				var p := c + sd * u
				row.append([Vector3(p.x, _path_y(p.x, p.y, s), p.y), Vector2(u + Town.PATH_W * 0.5, s - Town.R)])
			rows.append(row)
			s += 1.0
		for j in rows.size() - 1:
			for k in cols - 1:
				var q := [rows[j][k], rows[j][k + 1], rows[j + 1][k + 1], rows[j + 1][k]]
				for v in [0, 2, 1, 0, 3, 2]:
					st.set_normal(Vector3.UP)
					st.set_uv(q[v][1])
					st.add_vertex(q[v][0])
	var mi := MeshInstance3D.new()
	mi.name = "Caminos"
	mi.mesh = st.commit()
	mi.material_override = _pave_mat(1.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _monument() -> void:
	var root := Node3D.new()
	root.name = "Monumento"
	root.position = Vector3(0, Y, 0)
	add_child(root)
	var stone := _m(STONE)
	var stone_d := _m(STONE_D)
	var gold := _m(GOLD, {"spec_k": 0.55, "rim_k": 0.25, "emission": Color("#3a2608"), "emission_energy": 0.4, "rough": 0.35, "metal": 0.8})
	# estrado: tres gradas octogonales
	var steps := [[Town.MON_R, 0.0], [3.95, 0.28], [3.3, 0.56]]
	for s in steps:
		var m := K.put(root, _cyl(s[0], s[0] + 0.05, 0.28, 8), stone if s[1] != 0.28 else stone_d, Vector3(0, s[1] + 0.14, 0), PI / 8)
		m.name = "Grada"
	var top := 0.84
	# fuente: pilón, borde y agua
	K.put(root, _cyl(2.95, 3.05, 0.42, 24), stone_d, Vector3(0, top + 0.21, 0))
	K.put(root, _ring_prism(2.7, 3.15, 0.2, 32), stone, Vector3(0, top + 0.42, 0))
	water_mat = ShaderMaterial.new()
	var ws := Shader.new()
	ws.code = WATER_SHADER
	water_mat.shader = ws
	var wd := CylinderMesh.new()
	wd.top_radius = 2.72
	wd.bottom_radius = 2.72
	wd.height = 0.04
	wd.radial_segments = 32
	K.put(root, wd, water_mat, Vector3(0, top + 0.52, 0), 0.0, false)
	# pedestal en el agua con anillo dorado
	K.put(root, _cyl(0.62, 0.9, 1.6, 8), stone, Vector3(0, top + 0.42 + 0.8, 0), PI / 8)
	K.put(root, _cyl(0.72, 0.72, 0.12, 8), gold, Vector3(0, top + 2.24, 0), PI / 8)
	K.put(root, _cyl(0.5, 0.66, 0.3, 8), stone_d, Vector3(0, top + 2.45, 0), PI / 8)
	# dos arcos dorados apuntados que se cruzan, de pie en la última grada
	var base := top - 0.28 + 0.28
	var arch := _pointed_arch(3.15, 3.4, 4.6)
	var inner := PackedVector3Array()
	for p in _pointed_arch(2.82, 3.25, 4.15):
		inner.append(p)
	var am := _merge([[_tube(arch, 0.15), Transform3D()], [_tube(inner, 0.07), Transform3D()]])
	for k in 2:
		var a := MeshInstance3D.new()
		a.mesh = am
		a.material_override = gold
		a.position = Vector3(0, base, 0)
		a.rotation.y = PI / 4 + k * PI / 2
		root.add_child(a)
	# remates: bolas en las patas y aguja en la clave
	for k in 4:
		var ang := PI / 4 + k * PI / 2
		var p := Vector3(sin(ang) * 3.15, base, cos(ang) * 3.15)
		K.put(root, _cyl(0.24, 0.3, 0.5, 8), stone, p + Vector3(0, 0.25, 0)) # zapata de piedra
		K.put(root, _cyl(0.0, 0.16, 0.7, 6), gold, p + Vector3(0, 3.75, 0))
	K.put(root, _cyl(0.0, 0.22, 1.5, 8), gold, Vector3(0, base + 8.75, 0))
	K.put(root, _cyl(0.26, 0.26, 0.14, 8), gold, Vector3(0, base + 8.0, 0))
	# cristal azul flotante con núcleo claro, esquirlas que giran y brillo
	crystal = Node3D.new()
	crystal.position = Vector3(0, top + 4.6, 0)
	root.add_child(crystal)
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.albedo_color = Color(0.36, 0.72, 1.45)
	var cr := MeshInstance3D.new()
	cr.mesh = _bipyramid(0.62, 1.75)
	cr.material_override = cm
	crystal.add_child(cr)
	var core := StandardMaterial3D.new()
	core.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core.albedo_color = Color(1.4, 1.8, 2.2)
	var cc := MeshInstance3D.new()
	cc.mesh = _bipyramid(0.2, 0.95)
	cc.material_override = core
	crystal.add_child(cc)
	for i in 3:
		var sh := Node3D.new()
		var m := MeshInstance3D.new()
		m.mesh = _bipyramid(0.13, 0.36, 4)
		m.material_override = cm
		m.position = Vector3(1.25, 0, 0)
		sh.add_child(m)
		sh.rotation.y = TAU * i / 3.0
		crystal.add_child(sh)
		shards.append(sh)
	K.sprite(root, K.glow_material(Color(0.35, 0.65, 1.0), 0.55), crystal.position, 7.5)
	crystal_light = OmniLight3D.new()
	crystal_light.light_color = Color(0.45, 0.7, 1.0)
	crystal_light.omni_range = 13.0
	crystal_light.light_energy = 0.6
	crystal_light.shadow_enabled = false
	crystal_light.position = crystal.position
	root.add_child(crystal_light)
	stats.monument = root.get_child_count()


## Farola: basa, fuste de hierro, farol con cristal cálido y caperuza.
func _lamps() -> void:
	var post := _merge([[_cyl(0.18, 0.24, 0.38, 8), Transform3D(Basis(), Vector3(0, 0.19, 0))],
		[_cyl(0.065, 0.085, 3.3, 8), Transform3D(Basis(), Vector3(0, 2.0, 0))],
		[_cyl(0.16, 0.12, 0.1, 8), Transform3D(Basis(), Vector3(0, 3.66, 0))],
		[_box(0.46, 0.05, 0.46), Transform3D(Basis(), Vector3(0, 3.73, 0))],
		[_box(0.05, 0.56, 0.05), Transform3D(Basis(), Vector3(0.2, 4.03, 0.2))],
		[_box(0.05, 0.56, 0.05), Transform3D(Basis(), Vector3(-0.2, 4.03, 0.2))],
		[_box(0.05, 0.56, 0.05), Transform3D(Basis(), Vector3(0.2, 4.03, -0.2))],
		[_box(0.05, 0.56, 0.05), Transform3D(Basis(), Vector3(-0.2, 4.03, -0.2))],
		[_cyl(0.0, 0.38, 0.34, 4), Transform3D(Basis(Vector3.UP, PI / 4), Vector3(0, 4.48, 0))],
		[_cyl(0.05, 0.05, 0.22, 6), Transform3D(Basis(), Vector3(0, 4.74, 0))]])
	var glass := _box(0.36, 0.5, 0.36)
	var degs: Array = Town.lamps()
	var mp := MultiMesh.new()
	mp.transform_format = MultiMesh.TRANSFORM_3D
	mp.mesh = post
	mp.instance_count = degs.size()
	var mg := MultiMesh.new()
	mg.transform_format = MultiMesh.TRANSFORM_3D
	mg.mesh = glass
	mg.instance_count = degs.size()
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.albedo_color = Color(1.55, 1.05, 0.5)
	var glow_m := K.glow_material(Color(1.0, 0.72, 0.38), 0.5)
	for i in degs.size():
		var p := Town.dir(degs[i]) * Town.LAMP_R
		var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(degs[i])), Vector3(p.x, Y, p.y))
		mp.set_instance_transform(i, xf)
		mg.set_instance_transform(i, xf.translated(Vector3(0, 4.03, 0)))
		glows.append(K.sprite(self, glow_m, Vector3(p.x, Y + 4.05, p.y), 2.6))
		if i % 2 == 0:
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.74, 0.45)
			l.omni_range = 11.0
			l.light_energy = 0.0
			l.shadow_enabled = false
			l.position = Vector3(p.x, Y + 3.9, p.y)
			l.visible = false
			add_child(l)
			lights.append(l)
	var a := MultiMeshInstance3D.new()
	a.name = "Farolas"
	a.multimesh = mp
	a.material_override = _m(IRON, {"spec_k": 0.3})
	add_child(a)
	var b := MultiMeshInstance3D.new()
	b.name = "Faroles"
	b.multimesh = mg
	b.material_override = gm
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(b)
	stats.lamps = degs.size()


## Banco: asiento y respaldo de tablas sobre dos patas de piedra, mirando al monumento.
func _benches() -> void:
	var wood := _merge([[_box(1.9, 0.08, 0.2), Transform3D(Basis(), Vector3(0, 0.46, -0.12))],
		[_box(1.9, 0.08, 0.2), Transform3D(Basis(), Vector3(0, 0.46, 0.12))],
		[_box(1.9, 0.14, 0.06), Transform3D(Basis(Vector3.RIGHT, -0.18), Vector3(0, 0.74, 0.27))],
		[_box(1.9, 0.14, 0.06), Transform3D(Basis(Vector3.RIGHT, -0.18), Vector3(0, 0.95, 0.31))]])
	var legs := _merge([[_box(0.18, 0.44, 0.5), Transform3D(Basis(), Vector3(0.72, 0.22, 0))],
		[_box(0.18, 0.44, 0.5), Transform3D(Basis(), Vector3(-0.72, 0.22, 0))],
		[_box(0.08, 0.6, 0.08), Transform3D(Basis(), Vector3(0.72, 0.72, 0.3))],
		[_box(0.08, 0.6, 0.08), Transform3D(Basis(), Vector3(-0.72, 0.72, 0.3))]])
	var degs: Array = Town.benches()
	var xfs := []
	for d in degs:
		var p := Town.dir(d) * Town.BENCH_R
		xfs.append(Transform3D(Basis(Vector3.UP, deg_to_rad(d)), Vector3(p.x, Y, p.y)))
	_mmi("Bancos", wood, _m(WOOD), xfs)
	_mmi("BancosPatas", legs, _m(STONE_D), xfs)
	stats.benches = degs.size()


func _mmi(nm: String, mesh: Mesh, mat: Material, xfs: Array, shadow := true) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = nm
	mi.multimesh = mm
	mi.material_override = mat
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## Flores y matas de una jardinera o arriate (colores de pradera, semilla fija).
static func _flower_parts(rng: RandomNumberGenerator, rad: float, n: int, y0: float) -> Array:
	var cols := [Color("#f2efe4"), Color("#f2cf4a"), Color("#d77aa8"), Color("#9a7ad6"), Color("#e8843c")]
	var parts := []
	var leaf := SphereMesh.new()
	leaf.radius = 0.22
	leaf.height = 0.3
	leaf.radial_segments = 6
	leaf.rings = 3
	var head := SphereMesh.new()
	head.radius = 0.06
	head.height = 0.1
	head.radial_segments = 5
	head.rings = 2
	for i in n:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * rad
		var p := Vector3(sin(a) * r, y0, cos(a) * r)
		parts.append([leaf, Transform3D(Basis().scaled(Vector3.ONE * rng.randf_range(0.7, 1.2)), p + Vector3(0, 0.08, 0)), Color("#3f6b2c").lerp(Color("#5b8a36"), rng.randf())])
		var c: Color = cols[rng.randi() % cols.size()]
		for k in 3:
			var q := p + Vector3(rng.randf_range(-0.16, 0.16), rng.randf_range(0.2, 0.34), rng.randf_range(-0.16, 0.16))
			parts.append([head, Transform3D(Basis(), q), c])
	return parts


func _planters() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7711
	var degs: Array = Town.planters()
	var boxes := []
	var flowers := []
	for d in degs:
		var p := Town.dir(d) * Town.PLANTER_R
		boxes.append(Transform3D(Basis(Vector3.UP, PI / 8), Vector3(p.x, Y, p.y)))
		for fp in _flower_parts(rng, 0.62, 7, 0.55):
			flowers.append([fp[0], Transform3D(fp[1].basis, fp[1].origin + Vector3(p.x, Y, p.y)), fp[2]])
	var box := _merge([[_cyl(0.85, 0.78, 0.55, 8), Transform3D(Basis(), Vector3(0, 0.275, 0))],
		[_cyl(0.9, 0.9, 0.08, 8), Transform3D(Basis(), Vector3(0, 0.56, 0))]])
	_mmi("Jardineras", box, _m(STONE), boxes)
	var soil := []
	for b in boxes:
		soil.append(b.translated(Vector3(0, 0.6, 0)))
	_mmi("Tierra", _cyl(0.76, 0.76, 0.02, 8), _m(Color("#3b2a1c")), soil, false)
	var fm := MeshInstance3D.new()
	fm.name = "Flores"
	fm.mesh = _merge(flowers)
	fm.material_override = _m(Color.WHITE, {"vcol": true})
	fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fm)
	stats.planters = degs.size()


## Árboles de la plaza: los robles del juego (arboles.glb) en arriates redondos de piedra con flores.
func _trees() -> void:
	var tm: Dictionary = Props.tree_meshes()
	var rng := RandomNumberGenerator.new()
	rng.seed = 9133
	var beds := []
	var flowers := []
	var xfs := []
	for d in Town.TREES:
		var p := Town.dir(d) * Town.TREE_R
		beds.append(Transform3D(Basis(), Vector3(p.x, Y, p.y)))
		xfs.append(Transform3D(Basis(Vector3.UP, deg_to_rad(d) * 3.0).scaled(Vector3(0.95, 1.0, 0.95)), Vector3(p.x, Y + 0.45, p.y)))
		for fp in _flower_parts(rng, 1.2, 9, 0.55):
			if Vector2(fp[1].origin.x, fp[1].origin.z).length() > 0.45:
				flowers.append([fp[0], Transform3D(fp[1].basis, fp[1].origin + Vector3(p.x, Y, p.y)), fp[2]])
	_mmi("Arriates", _merge([[_ring_prism(1.25, 1.55, 0.6, 20), Transform3D()]]), _m(STONE), beds)
	_mmi("ArriatesTierra", _cyl(1.28, 1.28, 0.04, 20), _m(Color("#3b2a1c")), beds.map(func(b): return b.translated(Vector3(0, 0.5, 0))), false)
	var fm := MeshInstance3D.new()
	fm.name = "FloresArriates"
	fm.mesh = _merge(flowers)
	fm.material_override = _m(Color.WHITE, {"vcol": true})
	fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fm)
	if tm.has("roble"):
		tree_mat = Props.tree_material(0.04, 0.03, 2.5, 0.8)
		var bb: AABB = tm.roble.get_aabb()
		tree_mat.set_shader_parameter("crown_y", bb.position.y + bb.size.y * 0.62)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = tm.roble
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
			mm.set_instance_color(i, Props.anime_leaf(Color("#2f5e25").lerp(Color("#44702b"), float(i) / 3.0)))
		var mi := MultiMeshInstance3D.new()
		mi.name = "ArbolesPlaza"
		mi.multimesh = mm
		mi.material_override = tree_mat
		add_child(mi)
	stats.trees = xfs.size()


## Estandartes: dos mástiles a cada lado de cada camino, con travesaño y tela que ondea.
func _banners() -> void:
	banner_mat = ShaderMaterial.new()
	var bs := Shader.new()
	bs.code = BANNER_SHADER
	banner_mat.shader = Props.toon_variant(BANNER_SHADER, 0.0) if Toon.active() else bs
	var pole := _merge([[_cyl(0.07, 0.1, 6.2, 8), Transform3D(Basis(), Vector3(0, 3.1, 0))],
		[_cyl(0.2, 0.26, 0.4, 8), Transform3D(Basis(), Vector3(0, 0.2, 0))],
		[_box(1.5, 0.07, 0.07), Transform3D(Basis(), Vector3(0, 5.75, 0))]])
	var knob := SphereMesh.new()
	knob.radius = 0.14
	knob.height = 0.28
	knob.radial_segments = 8
	knob.rings = 4
	var cloth := QuadMesh.new()
	cloth.size = Vector2(1.25, 3.0)
	cloth.subdivide_width = 4
	cloth.subdivide_depth = 10
	var xfs := []
	var knobs := []
	var cloths := []
	for deg in Town.PATHS:
		for s in [-1.0, 1.0]:
			var p := Town.dir(deg + s * 5.2) * (Town.R - 0.8)
			var b := Basis(Vector3.UP, deg_to_rad(deg)) # la tela mira por el camino
			xfs.append(Transform3D(b, Vector3(p.x, Y, p.y)))
			knobs.append(Transform3D(b, Vector3(p.x, Y + 6.3, p.y)))
			cloths.append(Transform3D(b, Vector3(p.x, Y + 5.72 - 1.5, p.y)))
	_mmi("Mastiles", pole, _m(IRON, {"spec_k": 0.3}), xfs)
	_mmi("Pomos", knob, _m(GOLD, {"spec_k": 0.55, "rim_k": 0.25}), knobs)
	_mmi("Estandartes", cloth, banner_mat, cloths)
	stats.banners = cloths.size()


## ---------------------------------------------------------------- cada fotograma
func animate(w, dt: float, t: float) -> void:
	if crystal != null:
		crystal.rotation.y += dt * 0.5
		crystal.position.y = 0.84 + 4.6 + sin(t * 1.1) * 0.12
		for i in shards.size():
			shards[i].rotation.y += dt * (0.8 + i * 0.15)
			shards[i].position.y = sin(t * 1.6 + i * 2.1) * 0.35
	for m in [banner_mat, water_mat, tree_mat]:
		if m != null:
			m.set_shader_parameter("uTime", t)
	_sky_t -= dt
	if _sky_t <= 0.0 and w != null:
		_sky_t = 0.5
		_night = 1.0 - float(Weather.sky(w).day)
		var on := _night > 0.25
		for l in lights:
			l.visible = on
			l.light_energy = 1.6 * _night
		for g in glows:
			g.visible = _night > 0.05
		if houses != null:
			houses.set_night(clampf((_night - 0.2) / 0.4, 0.0, 1.0))
		if crystal_light != null:
			crystal_light.light_energy = lerpf(0.5, 2.2, _night)
