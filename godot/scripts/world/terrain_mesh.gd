## Terrain mesh + vertex colours ("terreno", mundo.html ~390-404). Heights come from terrain.gd (exact
## port). Differences from the reference, kept small on purpose and listed in MIGRATION.md:
##  - normals use central differences of H on the grid instead of three.js computeVertexNormals();
##  - the per-pixel detail-noise shader patch (terrMat.onBeforeCompile) is not ported.
## Colours: the reference sets sRGB values and lerps in linear space; we do the same and store linear
## vertex colours (material has vertex_color_is_srgb = false).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const SEG := 256


## Divisiones del terreno: 256 en la planta 1; en un mapa más grande, algo más de cuadros (de 2,5 m a ~3,3 m).
static func seg_n() -> int:
	return SEG if Terrain.map_k() == 1.0 else int(round(SEG * Terrain.map_k() * 0.75))


static func _lin(r: float, g: float, b: float) -> Color:
	return Color(r, g, b).srgb_to_linear()


## Vertex colour for a point with height h and normal y-component ny (port of the colour loop).
## Paleta anime (misma receta y mezclas que la referencia, colores más limpios): pradera verde lima, bosque
## esmeralda, arena clara, roca gris lavanda, desierto dorado, nieve blanco azulado (no blanco puro: no quema).
static func color_at(x: float, z: float, h: float, ny: float) -> Color:
	var v := Terrain.fbm(x / 40.0, z / 40.0, 3)
	# 2026-12-10: verdes naturales, menos saturados (prado de verdad, no lima de dibujo animado)
	var c := _lin(0.33 + v * 0.05, 0.48 + v * 0.06, 0.24 + v * 0.02) # verde bosque
	c = c.lerp(_lin(0.55 + v * 0.04, 0.63 + v * 0.05, 0.32), JS.smooth(-0.2, 0.4, Terrain.fbm(x / 120.0 + 5, z / 120.0, 3))) # pradera
	c = c.lerp(_lin(0.84, 0.76, 0.54), 1 - JS.smooth(0.6, 1.8, h)) # arena de la orilla
	c = c.lerp(_lin(0.5 + v * 0.05, 0.48 + v * 0.05, 0.52 + v * 0.04), 1 - JS.smooth(0.7, 0.84, ny)) # roca
	var dw := Terrain.des_w(x, z)
	var sw := Terrain.sno_w(x, z)
	c = c.lerp(_lin(0.9 + v * 0.04, 0.79 + v * 0.04, 0.54), dw * JS.smooth(0.5, 1.5, h))
	c = c.lerp(_lin(0.62, 0.64, 0.62), sw * 0.5)
	c = c.lerp(_lin(0.86, 0.9, 0.97), maxf(JS.smooth(46, 56, h + v * 6), sw * JS.smooth(1.2, 3, h) * JS.smooth(0.1, 0.6, v + 0.5)) * JS.smooth(0.55, 0.75, ny))
	if Terrain.planta == 2: # colores de los clanes (plantas/planta2.gd)
		c = Terrain.Planta2.tint(c, x, z, h, ny)
	if Terrain.planta != 2: # la planta 2 no tiene la plaza empedrada del santuario
		c = c.lerp(_lin(0.6, 0.53, 0.44), 1 - JS.smooth(Terrain.PLAZA, Terrain.PLAZA + 8, JS.hypot(x, z))) # empedrado
	return c


## Builds the full S x S terrain as one ArrayMesh with (seg+1)^2 vertices. ~6 s at SEG=256 in
## GDScript, so the scene calls this from a worker thread.
static func build(seg: int = -1) -> ArrayMesh:
	if seg < 0:
		seg = seg_n()
	var n := seg + 1
	var step := Terrain.S / seg
	var hs := PackedFloat64Array()
	hs.resize(n * n)
	for j in n:
		var z := -Terrain.HALF + j * step
		for i in n:
			hs[j * n + i] = Terrain.height(-Terrain.HALF + i * step, z)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize(n * n)
	norms.resize(n * n)
	cols.resize(n * n)
	for j in n:
		var z := -Terrain.HALF + j * step
		for i in n:
			var x := -Terrain.HALF + i * step
			var h: float = hs[j * n + i]
			var hl: float = hs[j * n + maxi(i - 1, 0)]
			var hr: float = hs[j * n + mini(i + 1, n - 1)]
			var hd: float = hs[maxi(j - 1, 0) * n + i]
			var hu: float = hs[mini(j + 1, n - 1) * n + i]
			var nrm := Vector3(hl - hr, 2 * step, hd - hu).normalized()
			verts[j * n + i] = Vector3(x, h, z)
			norms[j * n + i] = nrm
			cols[j * n + i] = color_at(x, z, h, nrm.y)
	var idx := PackedInt32Array()
	idx.resize(seg * seg * 6)
	var k := 0
	for j in seg:
		for i in seg:
			var a := j * n + i
			var b := a + 1
			var c := a + n
			var d := c + 1
			idx[k] = a; idx[k + 1] = b; idx[k + 2] = c
			idx[k + 3] = b; idx[k + 4] = d; idx[k + 5] = c
			k += 6
	var grid_verts := verts.duplicate() # la rejilla sin afinar (sombras y hierba)
	_refine(seg, hs, verts, norms, cols, idx)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.set_meta("grid_verts", grid_verts) # shadow_tiles (copy-on-write: no extra memory while unchanged)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.92
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED # winding not verified visually yet
	m.surface_set_material(0, mat)
	return m


## En las crestas la malla de 2,5 m se separaba hasta 1,6 m del suelo que se pisa (Terrain.height): el jugador se
## hundía o flotaba. Las celdas de la zona alcanzable (|x|,|z| < REFINE_LIM) que se separan más de REFINE_ERR se
## parten en SUB x SUB; los vértices del borde con una celda sin partir quedan en la recta entre sus esquinas,
## así no hay rendijas. Los n x n primeros vértices no cambian de sitio ni de orden.
const SUB := 4
const REFINE_ERR := 0.3
const REFINE_BEND := 0.2 # filtro barato antes de medir
const REFINE_LIM := 258.0


static func _refine(seg: int, hs: PackedFloat64Array, verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, idx: PackedInt32Array) -> void:
	var n := seg + 1
	var step := Terrain.S / seg
	var bent := PackedByteArray()
	bent.resize(n * n)
	for j in range(1, seg):
		for i in range(1, seg):
			var c := j * n + i
			if maxf(absf(hs[c - 1] + hs[c + 1] - 2.0 * hs[c]), absf(hs[c - n] + hs[c + n] - 2.0 * hs[c])) > REFINE_BEND:
				bent[c] = 1
	var fine := PackedByteArray()
	fine.resize(seg * seg)
	for j in seg:
		var z := -Terrain.HALF + j * step
		for i in seg:
			var x := -Terrain.HALF + i * step
			var a := j * n + i
			if absf(x) > REFINE_LIM or absf(z) > REFINE_LIM or bent[a] + bent[a + 1] + bent[a + n] + bent[a + n + 1] == 0:
				continue
			var e := absf(Terrain.height(x + step * 0.5, z + step * 0.5) - (hs[a + 1] + hs[a + n]) * 0.5)
			e = maxf(e, absf(Terrain.height(x + step * 0.5, z) - (hs[a] + hs[a + 1]) * 0.5))
			e = maxf(e, absf(Terrain.height(x, z + step * 0.5) - (hs[a] + hs[a + n]) * 0.5))
			if e > REFINE_ERR:
				fine[j * seg + i] = 1
	var kept := PackedInt32Array()
	var h := step / SUB
	for j in seg:
		for i in seg:
			var k := (j * seg + i) * 6
			if fine[j * seg + i] == 0:
				kept.append_array(idx.slice(k, k + 6))
				continue
			var base := verts.size()
			var x0 := -Terrain.HALF + i * step
			var z0 := -Terrain.HALF + j * step
			var a := j * n + i
			for sj in SUB + 1:
				for si in SUB + 1:
					var x := x0 + si * h
					var z := z0 + sj * h
					var y := Terrain.height(x, z)
					if si == 0 and (i == 0 or fine[j * seg + i - 1] == 0):
						y = lerpf(hs[a], hs[a + n], sj / float(SUB))
					elif si == SUB and (i == seg - 1 or fine[j * seg + i + 1] == 0):
						y = lerpf(hs[a + 1], hs[a + n + 1], sj / float(SUB))
					elif sj == 0 and (j == 0 or fine[(j - 1) * seg + i] == 0):
						y = lerpf(hs[a], hs[a + 1], si / float(SUB))
					elif sj == SUB and (j == seg - 1 or fine[(j + 1) * seg + i] == 0):
						y = lerpf(hs[a + n], hs[a + n + 1], si / float(SUB))
					var nrm := Vector3(Terrain.height(x - h, z) - Terrain.height(x + h, z), 2 * h, Terrain.height(x, z - h) - Terrain.height(x, z + h)).normalized()
					verts.append(Vector3(x, y, z))
					norms.append(nrm)
					cols.append(color_at(x, z, y, nrm.y))
			for sj in SUB:
				for si in SUB:
					var q := base + sj * (SUB + 1) + si
					kept.append_array([q, q + 1, q + SUB + 1, q + 1, q + SUB + 2, q + SUB + 1])
	idx.clear()
	idx.append_array(kept)


## Performance: the terrain is one mesh over the whole world, so every directional shadow split drew all of it
## (~130 k triangles per split). These shadow-only tiles (cells x cells grid squares each, same vertices as `m`)
## let each split cull what it does not cover; main.gd turns the full mesh's own shadow off. Vertices only: a
## shadow pass needs no colours. Cull disabled like both terrain materials.
const SHADOW_TILE := 32


static func shadow_tiles(m: ArrayMesh, cells: int = SHADOW_TILE) -> Array[ArrayMesh]:
	var out: Array[ArrayMesh] = []
	if m == null or m.get_surface_count() == 0:
		return out
	# build() keeps its grid vertices in meta: surface_get_arrays from the terrain worker thread would wait on
	# the main thread, which is itself waiting for the worker (main.gd finish_terrain(true))
	var vs: PackedVector3Array = m.get_meta("grid_verts") if m.has_meta("grid_verts") else m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var n := int(round(sqrt(float(vs.size()))))
	var seg := n - 1
	if n * n != vs.size() or seg <= 0:
		return out
	var mat := StandardMaterial3D.new()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for tj in range(0, seg, cells):
		for ti in range(0, seg, cells):
			var cj := mini(cells, seg - tj)
			var ci := mini(cells, seg - ti)
			var tn := ci + 1
			var tv := PackedVector3Array()
			tv.resize((cj + 1) * tn)
			for j in cj + 1:
				for i in tn:
					tv[j * tn + i] = vs[(tj + j) * n + ti + i]
			var idx := PackedInt32Array()
			idx.resize(ci * cj * 6)
			var k := 0
			for j in cj:
				for i in ci:
					var a := j * tn + i
					idx[k] = a; idx[k + 1] = a + 1; idx[k + 2] = a + tn
					idx[k + 3] = a + 1; idx[k + 4] = a + tn + 1; idx[k + 5] = a + tn
					k += 6
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = tv
			arr[Mesh.ARRAY_INDEX] = idx
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			am.surface_set_material(0, mat)
			out.append(am)
	return out


# ---------------- estilo anime: textura pintada y material del terreno ----------------
static var _detail: ImageTexture = null
static var _detail_img: Image = null
static var _rock: ImageTexture = null
static var _anime_mat: ShaderMaterial = null
const DN := 256


static func _noise_img(seed_: int, freq: float, kind: int = FastNoiseLite.TYPE_SIMPLEX_SMOOTH, ret: int = -1) -> PackedByteArray:
	var f := FastNoiseLite.new()
	f.seed = seed_
	f.noise_type = kind
	f.frequency = freq
	if ret >= 0:
		f.cellular_return_type = ret
		f.cellular_jitter = 0.9
	var im := f.get_seamless_image(DN, DN)
	im.convert(Image.FORMAT_L8)
	return im.get_data()


## Textura de detalle pintada a mano por código (256², sin costuras, cacheada). Canales:
## R hierba a pinceladas (trazos claros y oscuros sobre manchas), G roca con caras planas y grietas suaves,
## B arena con ondas de viento y granos, A manchas grandes (sombras azules de la nieve, variación de tono).
static func detail_texture() -> ImageTexture:
	if _detail != null:
		return _detail
	var base := _noise_img(7, 0.018)
	var blob := _noise_img(19, 0.006)
	var cval := _noise_img(5, 0.028, FastNoiseLite.TYPE_CELLULAR, FastNoiseLite.RETURN_CELL_VALUE)
	var cedge := _noise_img(5, 0.028, FastNoiseLite.TYPE_CELLULAR, FastNoiseLite.RETURN_DISTANCE2_SUB)
	var fine := _noise_img(3, 0.22)
	var n := DN * DN
	var gr := PackedFloat32Array()
	gr.resize(n)
	for i in n:
		gr[i] = 0.35 + base[i] / 255.0 * 0.3
	# pinceladas: trazos cortos y finos en dos direcciones dominantes (claros = luz en las puntas, oscuros = huecos)
	var g := RandomNumberGenerator.new()
	g.seed = 1207
	for s in 2600:
		var x0 := g.randf() * DN
		var y0 := g.randf() * DN
		var ang := (0.9 if s % 2 == 0 else 2.3) + g.randf_range(-0.35, 0.35)
		var ln := g.randf_range(4.0, 11.0)
		var val := g.randf_range(0.78, 1.0) if g.randf() < 0.55 else g.randf_range(0.05, 0.25)
		var dx := cos(ang)
		var dy := sin(ang)
		for k in int(ln):
			var a := 0.75 * (1.0 - absf(k / ln - 0.5) * 1.4) # el trazo se afina en los extremos
			var px := posmod(int(x0 + dx * k), DN)
			var py := posmod(int(y0 + dy * k), DN)
			var j := py * DN + px
			gr[j] = lerpf(gr[j], val, a)
	var img := Image.create_empty(DN, DN, false, Image.FORMAT_RGBA8)
	var data := PackedByteArray()
	data.resize(n * 4)
	for i in n:
		var x := i % DN
		var y := i / DN
		var e := cedge[i] / 255.0
		var rock := (0.42 + cval[i] / 255.0 * 0.4 + (base[i] / 255.0 - 0.5) * 0.15) * clampf(0.35 + e * 6.0, 0.35, 1.0)
		var wave := sin((x / float(DN) * 10.0 + y / float(DN) * 3.0 + base[i] / 255.0 * 1.6) * TAU) * 0.5 + 0.5
		var sand := 0.45 + wave * 0.3 + (fine[i] / 255.0 - 0.5) * 0.35
		data[i * 4] = int(clampf(gr[i], 0.0, 1.0) * 255.0)
		data[i * 4 + 1] = int(clampf(rock, 0.0, 1.0) * 255.0)
		data[i * 4 + 2] = int(clampf(sand, 0.0, 1.0) * 255.0)
		data[i * 4 + 3] = blob[i]
	img.set_data(DN, DN, false, Image.FORMAT_RGBA8, data)
	_detail_img = img.duplicate()
	img.generate_mipmaps()
	_detail = ImageTexture.create_from_image(img)
	return _detail


## Roca pintada (canal G de la textura de detalle, aclarado para multiplicar el color de cada roca).
static func rock_texture() -> ImageTexture:
	if _rock != null:
		return _rock
	detail_texture()
	var src := _detail_img
	var img := Image.create_empty(DN, DN, false, Image.FORMAT_RGB8)
	for y in DN:
		for x in DN:
			var v := 0.55 + src.get_pixel(x, y).g * 0.55
			img.set_pixel(x, y, Color(v, v, minf(v * 1.03, 1.0)))
	img.generate_mipmaps()
	_rock = ImageTexture.create_from_image(img)
	return _rock


const ANIME_SHADER := """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform vec3 shade_tint : source_color = vec3(0.52, 0.60, 0.74);
uniform float plaza_r = 32.0;
uniform sampler2D forest_map : hint_default_black, filter_linear, repeat_disable; // densidad de árboles (ground_cover.gd)
varying vec3 wp;
%NOISE%
varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = NORMAL; }
void fragment() {
	vec3 c = COLOR.rgb;
	vec4 d1 = texture(detail, wp.xz * 0.11);
	vec4 d2 = texture(detail, wp.xz * 0.027 + vec2(0.37, 0.61));
	vec2 sp = abs(wn.x) > abs(wn.z) ? wp.zy : wp.xy;
	vec4 dr = texture(detail, sp * 0.085);
	float slope = 1.0 - smoothstep(0.72, 0.86, wn.y);
	float grass = clamp((c.g - max(c.r, c.b)) * 8.0, 0.0, 1.0) * (1.0 - slope);
	float lum = dot(c, vec3(0.3, 0.59, 0.11));
	float snow = smoothstep(0.5, 0.65, lum) * smoothstep(-0.06, 0.0, c.b - c.r);
	float sand = clamp((c.r - c.b) * 5.0, 0.0, 1.0) * (1.0 - grass) * (1.0 - snow);
	float plaza = 1.0 - smoothstep(plaza_r, plaza_r + 7.0, length(wp.xz));
	// hierba: pinceladas (las claras tiran a lima) + manchas grandes de tono
	// mismo tono y mismos claros de tierra que la hierba de cerca (ground_cover.gd); en el bosque, suelo de hojarasca
	float fo = texture(forest_map, (wp.xz + 320.0) / 640.0).r;
	vec3 gc = gc_grass_col(c, gc_tone(wp.xz), fo) * mix(0.82, 1.12, d1.r) * mix(0.9, 1.07, d2.a);
	vec3 dirt = mix(vec3(0.21, 0.155, 0.095), vec3(0.34, 0.27, 0.17), d1.b) * mix(0.85, 1.1, d2.a);
	gc = mix(dirt, gc, mix(0.3, 1.0, gc_cover(wp.xz, fo)));
	gc = mix(gc, gc * vec3(0.82, 0.76, 0.64) + vec3(0.02, 0.012, 0.0), fo * 0.25);
	vec3 rc = c * mix(0.7, 1.14, dr.g);
	vec3 sc = c * mix(0.93, 1.04, d1.b) * mix(0.95, 1.04, d2.a);
	vec3 nc = mix(c * vec3(0.74, 0.82, 1.0), c, smoothstep(0.35, 0.65, d1.a * 0.4 + d2.a * 0.6)); // nieve: sombras azules
	vec3 cob = c * mix(0.72, 1.1, texture(detail, wp.xz * 0.16).g); // empedrado alrededor de la plaza
	vec3 col = c * mix(0.84, 1.1, d1.g);
	col = mix(col, sc, sand);
	col = mix(col, gc, grass);
	col = mix(col, nc, snow);
	col = mix(col, cob, plaza);
	col = mix(col, rc, slope);
	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
void light() {
	float ndl = dot(NORMAL, LIGHT);
	float b1 = smoothstep(-0.08, 0.22, ndl);
	float b2 = smoothstep(0.28, 0.58, ndl);
	float sh = LIGHT_IS_DIRECTIONAL ? smoothstep(0.25, 0.55, ATTENUATION) : 1.0;
	float lit = b1 * sh;
	float fall = LIGHT_IS_DIRECTIONAL ? 1.0 : ATTENUATION;
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * mix(shade_tint * 0.38, vec3(mix(0.34, 0.72, b2)), lit) * fall;
}
"""


## Material del terreno en estilo anime (ShaderMaterial propio: el Converter no lo toca). Mismos colores de
## vértice (biomas, zona oscura) con la textura pintada encima y luz en bandas como toon_kit.
static func anime_material() -> ShaderMaterial:
	if _anime_mat == null:
		var sh := Shader.new()
		sh.code = ANIME_SHADER.replace("%NOISE%", load("res://scripts/game/ground_cover.gd").NOISE)
		_anime_mat = ShaderMaterial.new()
		_anime_mat.shader = sh
		_anime_mat.set_shader_parameter("detail", detail_texture())
		_anime_mat.set_shader_parameter("plaza_r", load("res://scripts/world/town.gd").R - 3.0) # empedrado hasta el bordillo de la plaza de inicio
	return _anime_mat
