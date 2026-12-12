## Cubierta del suelo alrededor del jugador (2026-12-10): hierba con tonos naturales, matas de distintas alturas,
## claros de tierra, flores silvestres (margaritas, dientes de león y algunas lilas), piedrecitas y plantas bajas
## (helechos en el bosque) y viento suave con rachas. Todo son MultiMesh que se repiten alrededor del jugador (la
## posición de cada instancia se envuelve en el shader, como la hierba de siempre) y leen la textura del terreno
## (color + altura) y el mapa de bosque (forest_image, densidad de árboles). No usa el rnd del mundo: las tiradas
## son de un RandomNumberGenerator propio y el resto es ruido en el shader (sin patrones repetidos a la vista).
## world_props.gd lo usa en _build_grass; terrain_mesh.gd anime_material comparte el mismo ruido (GLSL) para que
## los claros de tierra y el tono de la hierba lejana (pintada en el terreno) coincidan con la de cerca.
extends RefCounted

const Terrain := preload("res://scripts/world/terrain.gd")

## Ruido común (GLSL) de hierba, flores, plantas y terreno. Coordenadas del mundo en metros.
const NOISE := """
float gc_h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float gc_n(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(gc_h(i), gc_h(i + vec2(1.0, 0.0)), f.x), mix(gc_h(i + vec2(0.0, 1.0)), gc_h(i + vec2(1.0, 1.0)), f.x), f.y);
}
// 0 = tierra a la vista, 1 = hierba cerrada (menos bajo los árboles)
float gc_cover(vec2 w, float forest) {
	float n = gc_n(w * 0.045) * 0.6 + gc_n(w * 0.13 + 7.3) * 0.3 + gc_n(w * 0.5 + 2.1) * 0.1;
	return smoothstep(0.38, 0.53, n - forest * 0.08);
}
// matas altas (0..1)
float gc_tall(vec2 w) { return smoothstep(0.42, 0.78, gc_n(w * 0.055 + 31.0) * 0.7 + gc_n(w * 0.23) * 0.3); }
// tono: 0 verde oscuro, 0.5 verde fresco, 1 seco
float gc_tone(vec2 w) { return gc_n(w * 0.06 + 53.0) * 0.6 + gc_n(w * 0.21 + 11.0) * 0.4; }
// manchas de flores (0..1)
float gc_flowers(vec2 w) { return smoothstep(0.5, 0.78, gc_n(w * 0.05 + 91.0) * 0.75 + gc_n(w * 0.31 + 4.0) * 0.25); }
// rachas de viento que cruzan el prado (0..1)
float gc_gust(vec2 w, float t) {
	float s = dot(w, vec2(0.8, 0.6)) * 0.11 - t * 1.35;
	return pow(sin(s) * 0.5 + 0.5, 3.0) * (0.55 + 0.45 * gc_n(w * 0.02 + vec2(t * 0.07, 0.0)));
}
// color natural de la hierba a partir del color del terreno (lineal) y el tono
vec3 gc_grass_col(vec3 base, float tone, float forest) {
	vec3 dark = base * vec3(0.72, 0.84, 0.74);
	vec3 fresh = base * vec3(1.06, 1.04, 0.86);
	vec3 dry = mix(base, vec3(0.46, 0.41, 0.17), 0.6);
	vec3 c = mix(dark, fresh, smoothstep(0.3, 0.55, tone));
	c = mix(c, dry, smoothstep(0.62, 0.88, tone) * 0.6);
	return mix(c, c * vec3(0.78, 0.86, 0.8), forest * 0.45);
}
"""

const WIND_DIR := Vector2(0.8, 0.6)


## Cabecera común: envuelve la instancia alrededor del jugador y lee terreno y bosque.
static func _head(r: float) -> String:
	return """
	vec4 off = INSTANCE_CUSTOM;
	vec2 o = (off.xy * 2.0 - 1.0) * %R%;
	float S2 = %R% * 2.0;
	vec2 w = o + S2 * floor((uC - o) / S2 + 0.5);
	vec2 tuv = (w + %HALF%) / %S% * %K1% + %K2%;
	vec4 tr = textureLod(uTerr, tuv, 0.0);
	float forest = textureLod(uForest, (w + %HALF%) / %S%, 0.0).r;
	float green = clamp((tr.g - max(tr.r, tr.b)) * 9.0, 0.0, 1.0) * step(0.9, tr.a) * step(%PL%, length(w));
	float dd = length(w - uC);
	float fade = 1.0 - smoothstep(%R% * 0.72, %R%, dd);
	float rot = off.w * 6.2831853;
	float cr = cos(rot);
	float sr = sin(rot);
""".replace("%R%", "%.1f" % r)


const UNIFORMS := """
uniform vec2 uC;
uniform sampler2D uTerr : filter_linear, repeat_disable;
uniform sampler2D uForest : filter_linear, repeat_disable;
uniform float uTime;
"""

const GRASS := """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
%UNI%
varying vec3 vGC;
varying float vGY;
varying float vTone;
varying float vF;
%NOISE%
void vertex() {
%HEAD%
	float cover = gc_cover(w, forest);
	float tall = gc_tall(w);
	float keep = step(off.z * 0.9 + 0.05, cover); // donde hay poca hierba quedan briznas sueltas, luego tierra
	float hgt = mix(0.22, 0.5, off.z) * mix(0.75, 1.85, tall * tall) * mix(1.0, 0.65, forest) * green * fade * keep;
	float wd = mix(1.0, 1.45, tall);
	vec3 tp = vec3((VERTEX.x * wd) * cr - VERTEX.z * sr, VERTEX.y * hgt, (VERTEX.x * wd) * sr + VERTEX.z * cr);
	// viento: rachas que cruzan el prado, más un leve temblor propio de cada brizna
	float gust = gc_gust(w, uTime);
	float fl = sin(uTime * 2.7 + off.w * 37.0 + w.x * 0.6) * 0.5 + sin(uTime * 4.3 + off.z * 21.0) * 0.25;
	float bend = (0.12 + gust * 0.5 + fl * 0.08) * VERTEX.y * VERTEX.y * hgt;
	tp.xz += vec2(0.8, 0.6) * bend;
	tp.y -= bend * bend * 0.6 * VERTEX.y;
	vGC = tr.rgb;
	vGY = VERTEX.y;
	vTone = gc_tone(w) + (fract(off.w * 7.13) - 0.5) * 0.35 + step(0.93, fract(off.z * 3.7)) * 0.5; // alguna brizna seca suelta
	vF = forest;
	VERTEX = vec3(w.x, tr.a - 0.05, w.y) + tp;
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
	vec3 g = gc_grass_col(vGC, vTone, vF);
	// raíz en sombra, punta algo más clara y amarillenta (luz que atraviesa la brizna)
	vec3 c = mix(g * 0.62, g * 1.2 + vec3(0.025, 0.02, 0.0), smoothstep(0.0, 0.95, vGY));
#ifdef TOON
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
#endif
	ALBEDO = c;
}
"""

const FLOWERS := """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
%UNI%
varying vec3 vCol;
varying float vHead;
varying float vR;
varying float vKind;
%NOISE%
void vertex() {
%HEAD%
	float cover = gc_cover(w, forest);
	float fz = gc_flowers(w) * cover * (1.0 - forest * 0.8);
	float keep = step(off.z, fz * 0.75 + 0.07); // sueltas por todo el prado, muchas más en las manchas
	float kind = fract(off.w * 13.7 + off.z * 5.1); // 0-.55 margarita, -.85 diente de león, resto lila
	float sh = green * fade * keep;
	float stem = mix(0.22, 0.5, fract(off.z * 7.3)) * mix(1.0, 1.3, gc_tall(w)) * sh;
	float hs = (kind < 0.55 ? 0.09 : (kind < 0.85 ? 0.07 : 0.055)) * mix(0.8, 1.2, fract(off.w * 3.1)) * sh;
	vec3 p;
	if (UV.x > 0.5) { // cabeza: abanico de pétalos en el plano, algo inclinado al sol
		vec3 hp = VERTEX * vec3(hs, hs, hs);
		hp = vec3(hp.x * cr - hp.z * sr, hp.y, hp.x * sr + hp.z * cr);
		hp.y += hp.x * 0.35;
		p = vec3(0.0, stem, 0.0) + hp;
	} else {
		p = vec3(VERTEX.x * 0.008 * sh * cr - VERTEX.z * 0.008 * sh * sr, VERTEX.y * stem, VERTEX.x * 0.008 * sh * sr + VERTEX.z * 0.008 * sh * cr);
	}
	float gust = gc_gust(w, uTime);
	float sway = (0.1 + gust * 0.45 + sin(uTime * 2.3 + off.w * 29.0) * 0.06) * (p.y / max(stem, 0.01)) * stem * 0.5;
	p.xz += vec2(0.8, 0.6) * sway;
	vHead = UV.x;
	vR = UV.y;
	vKind = kind;
	vCol = tr.rgb;
	VERTEX = vec3(w.x, tr.a - 0.04, w.y) + p;
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
	vec3 c;
	if (vHead > 0.5) {
		if (vKind < 0.55) c = vR < 0.32 ? vec3(0.78, 0.55, 0.05) : vec3(0.82, 0.82, 0.76); // margarita
		else if (vKind < 0.85) c = mix(vec3(0.78, 0.5, 0.03), vec3(0.85, 0.66, 0.08), vR); // diente de león
		else c = vR < 0.25 ? vec3(0.7, 0.6, 0.2) : vec3(0.38, 0.27, 0.55); // lila apagada
	} else {
		c = vCol * vec3(0.6, 0.75, 0.55);
	}
#ifdef TOON
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
#endif
	ALBEDO = c;
}
"""

const PEBBLES := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
%UNI%
varying vec3 vCol;
%NOISE%
void vertex() {
%HEAD%
	float cover = gc_cover(w, forest);
	// más piedras donde se ve la tierra; casi ninguna en la hierba cerrada
	float keep = step(off.z, (1.0 - cover) * 0.55 + 0.05 + forest * 0.12) * step(0.9, tr.a) * step(%PL%, length(w));
	float s = mix(0.05, 0.2, pow(fract(off.z * 9.7), 2.5)) * fade * keep;
	vec3 v = VERTEX * vec3(s * mix(0.9, 1.4, fract(off.w * 5.0)), s * 0.55, s);
	VERTEX = vec3(w.x, tr.a - 0.03 - s * 0.15, w.y) + vec3(v.x * cr - v.z * sr, v.y, v.x * sr + v.z * cr);
	NORMAL = vec3(NORMAL.x * cr - NORMAL.z * sr, NORMAL.y, NORMAL.x * sr + NORMAL.z * cr);
	float g = mix(0.32, 0.5, fract(off.w * 17.0));
	vCol = mix(vec3(g, g * 0.97, g * 0.93), tr.rgb * 0.6, 0.25);
}
void fragment() {
	ALBEDO = vCol;
}
"""

const PLANTS := """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
%UNI%
varying vec3 vCol;
varying float vY;
%NOISE%
void vertex() {
%HEAD%
	float cover = gc_cover(w, forest);
	float fern = smoothstep(0.15, 0.6, forest); // en el bosque, helechos grandes
	float keep = step(off.z, 0.06 + fern * 0.75 + (1.0 - cover) * 0.08) * step(0.9, tr.a) * step(%PL%, length(w)) * max(green, fern);
	float s = mix(0.16, 0.34, fract(off.z * 7.7)) * mix(1.0, 2.6, fern) * fade * keep;
	vec3 v = VERTEX * s;
	float gust = gc_gust(w, uTime);
	v.xz += vec2(0.8, 0.6) * (0.04 + gust * 0.18 + sin(uTime * 2.1 + off.w * 19.0) * 0.03) * VERTEX.y * s;
	VERTEX = vec3(w.x, tr.a - 0.04, w.y) + vec3(v.x * cr - v.z * sr, v.y, v.x * sr + v.z * cr);
	vY = UV.y;
	vCol = mix(gc_grass_col(tr.rgb, gc_tone(w), forest) * vec3(0.85, 1.0, 0.82), vec3(0.12, 0.22, 0.07), fern * 0.35);
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
	vec3 c = mix(vCol * 0.55, vCol * 1.1, vY);
#ifdef TOON
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
#endif
	ALBEDO = c;
}
"""

## Capas: [nombre, shader, radio (m), instancias, malla]
const LAYERS := [["Hierba", "grass", 40.0, 64000], ["HierbaCerca", "grass", 15.0, 24000], ["Flores", "flowers", 30.0, 9000],
	["Piedrecitas", "pebbles", 26.0, 2400], ["Plantas", "plants", 28.0, 4200]]


## Sin hierba en la plaza de inicio ni en sus caminos (scripts/world/town.gd): 0 dentro, 1 fuera.
static func town_clear() -> String:
	var T = load("res://scripts/world/town.gd")
	var dirs := []
	for deg in T.PATHS:
		var d: Vector2 = T.dir(deg)
		dirs.append("vec2(%.5f, %.5f)" % [d.x, d.y])
	return """
float gc_town(vec2 w) {
	float k = step(%PL%, length(w.xy));
	vec2 pd[4] = vec2[4](""" + ", ".join(dirs) + """);
	for (int i = 0; i < 4; i++) {
		float t = dot(w, pd[i]);
		float off = abs(w.x * pd[i].y - w.y * pd[i].x);
		k *= 1.0 - step(off, %HW%) * step(t, %PLEN%);
	}
	k *= 1.0 - step(abs(length(w) - %LR%), %LW%); // calle en anillo entre las casas
	return k;
}
""".replace("%HW%", "%.2f" % (T.PATH_W * 0.5 - 0.35)).replace("%PLEN%", "%.1f" % (T.PATH_LEN - 3.0)).replace("%LR%", "%.2f" % T.LANE_R).replace("%LW%", "%.2f" % (T.LANE_W * 0.5 - 0.3))


static func shader_code(kind: String, r: float, plaza: float) -> String:
	var body: String = {"grass": GRASS, "flowers": FLOWERS, "pebbles": PEBBLES, "plants": PLANTS}[kind]
	var seg := 256.0 # terrain_mesh.gd SEG
	var code := body.replace("%UNI%", UNIFORMS).replace("%NOISE%", NOISE + town_clear()).replace("%HEAD%", _head(r))
	code = code.replace("step(%PL%, length(w))", "gc_town(w)")
	code = code.replace("%HALF%", "%.1f" % Terrain.HALF).replace("%S%", "%.1f" % Terrain.S)
	code = code.replace("%K1%", "%.5f" % (seg / (seg + 1))).replace("%K2%", "%.5f" % (0.5 / (seg + 1))).replace("%PL%", "%.1f" % plaza)
	return code


## Brizna: 3 tramos, ancha abajo y afilada arriba, algo curvada.
static func blade_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vtx := func(xs: float, y: float) -> Vector3: return Vector3(xs * 0.045 * (1.0 - y * 0.92), y, y * y * 0.2)
	for j in 3:
		var y0 := j / 3.0
		var y1 := (j + 1) / 3.0
		for q in [vtx.call(-1, y0), vtx.call(1, y0), vtx.call(1, y1), vtx.call(-1, y0), vtx.call(1, y1), vtx.call(-1, y1)]:
			st.set_normal(Vector3.UP)
			st.add_vertex(q)
	return st.commit()


## Flor: tallo en cruz (UV.x 0) y cabeza de 7 pétalos en abanico (UV.x 1, UV.y = distancia al centro).
static func flower_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for a in [0.0, PI / 2]:
		var d := Vector3(cos(a), 0, sin(a))
		for q in [[-d, 0.0], [d, 0.0], [d * 0.5, 1.0], [-d, 0.0], [d * 0.5, 1.0], [-d * 0.5, 1.0]]:
			st.set_uv(Vector2(0, 0))
			st.set_normal(Vector3.UP)
			st.add_vertex((q[0] as Vector3) + Vector3(0, float(q[1]), 0))
	var n := 7
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 0.5) / n
		var a2 := TAU * (i + 1) / n
		for q in [[Vector3.ZERO, 0.0], [Vector3(cos(a0), 0, sin(a0)) * 0.55, 0.6], [Vector3(cos(a1), 0.05, sin(a1)), 1.0],
				[Vector3.ZERO, 0.0], [Vector3(cos(a1), 0.05, sin(a1)), 1.0], [Vector3(cos(a2), 0, sin(a2)) * 0.55, 0.6]]:
			st.set_uv(Vector2(1, float(q[1])))
			st.set_normal(Vector3.UP)
			st.add_vertex(q[0])
	return st.commit()


## Piedrecita: icosaedro de pocas caras (se aplana en el shader).
static func pebble_mesh() -> ArrayMesh:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 6
	sm.rings = 3
	var st := SurfaceTool.new()
	st.create_from(sm, 0)
	st.deindex()
	st.generate_normals() # caras planas: se leen como piedra
	return st.commit()


## Planta baja: 6 hojas en roseta, cada una doblada por el nervio (UV.y 0 base, 1 punta).
static func plant_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 6
	for i in n:
		var a := TAU * i / n + (0.3 if i % 2 else 0.0)
		var d := Vector3(cos(a), 0, sin(a))
		var s := Vector3(-d.z, 0, d.x)
		var ln := 1.0 if i % 2 == 0 else 0.75
		var base := Vector3(0, 0, 0)
		var mid := d * 0.5 * ln + Vector3(0, 0.55 * ln, 0)
		var tip := d * 1.0 * ln + Vector3(0, 0.35 * ln, 0)
		var l := mid + s * 0.17 * ln + Vector3(0, -0.04, 0)
		var r := mid - s * 0.17 * ln + Vector3(0, -0.04, 0)
		for q in [[base, 0.0], [l, 0.55], [mid, 0.6], [base, 0.0], [mid, 0.6], [r, 0.55],
				[l, 0.55], [tip, 1.0], [mid, 0.6], [mid, 0.6], [tip, 1.0], [r, 0.55]]:
			st.set_uv(Vector2(0, float(q[1])))
			st.set_normal(Vector3.UP)
			st.add_vertex(q[0])
	return st.commit()


static func mesh_of(kind: String) -> ArrayMesh:
	match kind:
		"flowers":
			return flower_mesh()
		"pebbles":
			return pebble_mesh()
		"plants":
			return plant_mesh()
	return blade_mesh()


## Mapa de bosque (R8, 160², 4 m por píxel): densidad de árboles suavizada (0 prado, 1 bosque cerrado).
static func forest_image(trees: Array) -> Image:
	const N := 160
	var cell := Terrain.S / N
	var acc := PackedFloat32Array()
	acc.resize(N * N)
	for t in trees:
		if bool(t.get("removed", false)):
			continue
		var fx := (float(t.x) + Terrain.HALF) / cell
		var fz := (float(t.z) + Terrain.HALF) / cell
		var ix := int(fx)
		var iz := int(fz)
		for dz in range(-2, 3): # cada árbol pesa en un disco de ~10 m
			for dx in range(-2, 3):
				var x := ix + dx
				var z := iz + dz
				if x < 0 or z < 0 or x >= N or z >= N:
					continue
				var d := Vector2(x + 0.5 - fx, z + 0.5 - fz).length()
				acc[z * N + x] += maxf(0.0, 1.0 - d / 2.6)
	var img := Image.create_empty(N, N, false, Image.FORMAT_L8)
	for z in N:
		for x in N:
			img.set_pixel(x, z, Color(clampf(acc[z * N + x] / 2.2, 0.0, 1.0), 0, 0))
	return img


## Construye las capas bajo `parent`. Devuelve los materiales (para tick).
static func build(parent: Node3D, terr: Texture2D, forest: Texture2D, toon_variant: Callable, plaza: float) -> Array:
	var mats: Array = []
	var g := RandomNumberGenerator.new()
	for L in LAYERS:
		var kind: String = L[1]
		var r: float = L[2]
		var n: int = L[3]
		var code := shader_code(kind, r, plaza)
		var sh := Shader.new()
		sh.code = code
		var mat := ShaderMaterial.new()
		mat.shader = toon_variant.call(code) if toon_variant.is_valid() else sh
		mat.set_shader_parameter("uTerr", terr)
		mat.set_shader_parameter("uForest", forest)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = mesh_of(kind)
		mm.instance_count = n
		var buf := PackedFloat32Array()
		buf.resize(n * 16)
		g.seed = hash(String(L[0])) if L[0] != "Hierba" else 424
		for i in n:
			var o := i * 16
			buf[o] = 1; buf[o + 5] = 1; buf[o + 10] = 1
			buf[o + 12] = g.randf(); buf[o + 13] = g.randf(); buf[o + 14] = g.randf(); buf[o + 15] = g.randf()
		mm.buffer = buf
		var mi := MultiMeshInstance3D.new()
		mi.name = String(L[0])
		mi.multimesh = mm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-Terrain.HALF - 60, -20, -Terrain.HALF - 60), Vector3(Terrain.S + 120, 140, Terrain.S + 120))
		parent.add_child(mi)
		mats.append(mat)
	return mats
