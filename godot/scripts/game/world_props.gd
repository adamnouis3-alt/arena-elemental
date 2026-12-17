## Static props of the seeded world (worldgen.gd output) drawn with MultiMesh, mirroring the reference's
## InstancedMesh blocks (mundo.html ~472-548): plaza + 6 element pillars (with crystals, glows, banners,
## rune ring), trees (trunk / pine / round), cacti, rocks (with ore tint), bushes + berries, chests.
## Added by the visual-layer helper (see fx_root.gd):
##  - ruins (~487-494): pillars, fallen blocks and crystal. Exact reference layout, replayed on a private
##    mulberry32 (fx_replay.gd) and checked against w.ruins; if it ever disagrees a local-RNG layout is used;
##  - flowers (~449-453, exact positions/colours via fx_replay.gd), grass (~424-447, instanced blades that
##    follow the player; needs the terrain colour/height texture, so it starts once the terrain exists);
##  - ore sparkles (~529-530; positions from a local RNG, not the reference's exact jitter);
##  - boss lairs (~977-981): 10 obelisks + crystals at 27 m and the big coloured glow;
##  - village (~995-1013, 1135-1145): 4 houses, well, forge, 6 lamp posts, arcana table, Maestra Ilia
##    (mkMage('#7a3aa0') via mage_model.gd, label + quest marker);
##  - animate(): crystals spin/bob, rune pulse, NPC turns to the player within 10 m and idles with
##    animHero({hs:0,ground:true}) (updateNpc ~1014), wind time for the tree shaders (windU, addWind ~369).
## Goblin camps, tunnels and traps are drawn by camp_visual.gd (built by fx_root.gd).
## Trees use addWind (~369, ~516) as a ShaderMaterial (wind_material()): pine .035, round .05, from 2.5.
## Not ported: vnoise displacement of round trees, stone/wood canvas textures, flat shading of the pines.
extends Node3D

const Terrain := preload("res://scripts/world/terrain.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const JS := preload("res://scripts/core/jsmath.gd")
const K := preload("res://scripts/game/fx_kit.gd")
const Replay := preload("res://scripts/game/fx_replay.gd")
const TerrainMesh := preload("res://scripts/world/terrain_mesh.gd")
const MageModel := preload("res://scripts/game/mage_model.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const LandmarkVisual := preload("res://scripts/game/landmark_visual.gd")
const Toon := preload("res://scripts/game/toon_kit.gd")
const GroundCover := preload("res://scripts/game/ground_cover.gd") # hierba, flores, piedrecitas y plantas
const Town := preload("res://scripts/world/town.gd") # plaza de inicio: radio y caminos
const TownPlaza := preload("res://scripts/game/town_plaza.gd") # plaza de inicio: lo que se ve

## Estilo anime: los ShaderMaterial propios (árboles con viento, hierba) no los toca el Converter de toon_kit,
## así que llevan su propia luz en bandas (sombra tintada azul-violeta, media luz, luz plena) y un borde de luz.
## Se activa con `#define TOON` al principio del shader (toon_variant()).
const TOON_LIGHT := """
void light() {
	float ndl = dot(NORMAL, LIGHT);
#ifdef TOON_LEAFY
	ndl += (leafn - 0.5) * 0.55; // borde luz/sombra a racimos de hojas, no una línea recta
#endif
	float b1 = smoothstep(-0.12, 0.16, ndl); // copas: la sombra envuelve un poco menos (formas más redondas)
	float b2 = smoothstep(0.26, 0.56, ndl);
	float sh = LIGHT_IS_DIRECTIONAL ? smoothstep(0.25, 0.55, ATTENUATION) : 1.0;
	float lit = b1 * sh;
	float fall = LIGHT_IS_DIRECTIONAL ? 1.0 : ATTENUATION;
#ifdef TOON_LEAFY
	float dk = 0.62; // follaje: la sombra conserva color (verde profundo), no negro
#else
	float dk = TOON_RIM < 0.01 ? 0.52 : 0.26; // hierba (rim 0) algo más abierta que el resto
#endif
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * mix(vec3(0.50, 0.62, 0.76) * dk, vec3(mix(0.34, 0.72, b2)), lit) * fall;
#ifdef TOON_LEAFY
	// contraluz: el sol detrás de la copa la hace brillar verde-amarillo (hojas translúcidas), sin quemar
	float tl = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 3.0) * (LIGHT_IS_DIRECTIONAL ? 1.0 : 0.0);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * vec3(0.3, 0.34, 0.1) * tl * (0.45 + 0.55 * sh) * leafn * 1.4;
#endif
	float rim = smoothstep(0.58, 0.86, 1.0 - max(dot(NORMAL, VIEW), 0.0)) * lit * TOON_RIM;
	SPECULAR_LIGHT += LIGHT_COLOR / PI * vec3(rim) * fall;
}
"""
static var _toon_shaders := {}


## Shader con luz toon a partir del código normal (cacheado por código).
static func toon_variant(code: String, rim: float = 0.18) -> Shader:
	var key := "%d:%s" % [code.hash(), rim]
	if not _toon_shaders.has(key):
		var s := Shader.new()
		s.code = code.replace("shader_type spatial;", "shader_type spatial;\n#define TOON\n#define TOON_RIM %.3f" % rim) + TOON_LIGHT
		_toon_shaders[key] = s
	return _toon_shaders[key]


## Racimos de hojas pintados por código (128², sin costuras, cacheado): hojas ovaladas superpuestas, cada una
## con su degradado de luz (claro en la punta de arriba, oscuro en la base) sobre un fondo de hueco oscuro.
static var _leaf_tex: ImageTexture = null
static func leaf_texture() -> ImageTexture:
	if _leaf_tex != null:
		return _leaf_tex
	const N := 128
	var v := PackedFloat32Array()
	v.resize(N * N)
	v.fill(0.3)
	var g := RandomNumberGenerator.new()
	g.seed = 5150
	for k in 420:
		var cx := g.randf() * N
		var cy := g.randf() * N
		var ang := g.randf_range(-0.6, 0.6) - PI / 2 # hojas más o menos hacia arriba
		var ll := g.randf_range(5.0, 9.0)
		var ww := ll * g.randf_range(0.38, 0.5)
		var tone := g.randf_range(0.55, 1.0)
		var ca := cos(ang)
		var sa := sin(ang)
		var r := int(ll) + 1
		for yy in range(-r, r + 1):
			for xx in range(-r, r + 1):
				var u := (xx * ca + yy * sa) / ll # a lo largo de la hoja (-1..1)
				var q := (-xx * sa + yy * ca) / ww
				if u * u + q * q > 1.0:
					continue
				var j := posmod(int(cy) + yy, N) * N + posmod(int(cx) + xx, N)
				v[j] = tone * (0.72 + 0.28 * (-u * 0.5 + 0.5)) * (1.0 - 0.18 * absf(q)) # nervio claro, borde algo oscuro
	var img := Image.create_empty(N, N, false, Image.FORMAT_L8)
	var data := PackedByteArray()
	data.resize(N * N)
	for i in N * N:
		data[i] = int(clampf(v[i], 0.0, 1.0) * 255.0)
	img.set_data(N, N, false, Image.FORMAT_L8, data)
	img.generate_mipmaps()
	_leaf_tex = ImageTexture.create_from_image(img)
	return _leaf_tex


## Hojas más vivas en anime (el sombreado en bandas oscurece menos que el lambert, pero las copas de la
## referencia son verdes muy oscuros).
static func anime_leaf(c: Color) -> Color:
	if not Toon.active():
		return c
	return Color.from_hsv(c.h, minf(c.s * 0.88, 1.0), minf(c.v * 1.22 + 0.03, 1.0), c.a) # 2026-12-10: menos saturado

var trees_mm: Array[MultiMesh] = [] # [trunks, pines, rounds] + [cypresses, olives] with the glTF trees
var tree_slot: Array = [] # tree index -> [mm_index_in_kind]
var tree_xf: Array[Transform3D] = []
var _removed_seen := {}
## Last transform handed to each tree instance (the headless dummy renderer does not keep MultiMesh
## transforms, so tests read this mirror instead).
var tree_shown: Array[Transform3D] = []
var crystals: Array = [] # MeshInstance3D (rotate + bob like the reference's crystals[])
var rune_mat: StandardMaterial3D
var pine_mat: ShaderMaterial
var round_mat: ShaderMaterial
var npc: Node3D = null
var npc_mark: Label3D = null
var npc_model = null # mage_model.gd (mkMage rig)
const NPC_SCALE := 1.35
var ruins_exact := false
var ruin_nodes := 0
var flower_count := 0
var sparkle_count := 0
var village_built := false
var lair_obelisks := 0
var landmarks: Array = [] # landmark_visual.gd nodes (Salón de la Colina)
## Grass (instanced blades): off in headless runs (it needs the GPU and a terrain texture).
var grass_enabled := DisplayServer.get_name() != "headless"
var grass_mi: MultiMeshInstance3D = null
var grass_mat: ShaderMaterial = null
var _grass_task := -1
var _grass_img: Image = null
var bush_mat: ShaderMaterial = null # arbustos con el shader de hojas de los árboles (viento, racimos, variedad)
var _root_mat: StandardMaterial3D = null
var _root_mesh: ArrayMesh = null
var _forest_img: Image = null
var town: Node3D = null # plaza de inicio (town_plaza.gd)
var cover_mats: Array = [] # ground_cover.gd: hierba, flores, piedrecitas, plantas (uC y uTime cada fotograma)
var forest_tex: ImageTexture = null # mapa de densidad de árboles (ground_cover.gd forest_image)
var _pil_mat: StandardMaterial3D
var _seed := 20261204


static func _merge(parts: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	for p in parts:
		st.append_from(p[0], 0, p[1])
	st.generate_normals()
	return st.commit()


static func _cyl(top: float, bot: float, h: float, seg: int) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bot
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c


static func _ball(r: float, seg: int = 6, rings: int = 4) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2
	s.radial_segments = seg
	s.rings = rings
	return s


## Caras planas (cada triángulo con su normal): rocas de caras limpias en el sombreado por bandas.
static func _facets(m: Mesh) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.create_from(m, 0)
	st.deindex()
	st.generate_normals()
	return st.commit()


static func _capsule(r: float, len_: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = len_ + 2 * r # three.js CapsuleGeometry(radius, length) = cylinder length + caps
	c.radial_segments = 8
	c.rings = 2
	return c


static func _mat(c: Color, rough: float, vcol: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.vertex_color_use_as_albedo = vcol
	return m


func _mm(mesh: Mesh, mat: Material, n: int, colors: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.mesh = mesh
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	add_child(mi)
	return mm


var _w = null # el mundo de build()


func build(w) -> void:
	_w = w
	_pil_mat = _mat(Color("#7a7280"), 0.9)
	var limpia := Terrain.planta == 2 # planta 2: solo paisaje, árboles y edificios japoneses (sin plaza, ruinas ni aldea)
	if not limpia: _plaza()
	_trees(w)
	_cacti(w)
	_rocks(w)
	_bushes(w)
	if not limpia:
		_markers(w)
		_ruins(w)
	_flowers()
	_sparkles(w)
	if not limpia:
		_lairs(w)
		_village(w)
	_landmarks(w)


## Landmarks placed by landmarks.gd (Landmarks.place(w) runs after worldgen, before build()).
func _landmarks(w) -> void:
	for L in Landmarks.list(w):
		var lv = LandmarkVisual.new()
		add_child(lv)
		lv.build(L)
		landmarks.append(lv)


## Resources removed during generation (lairs, village, camps, landmarks) are not drawn.
static func _hidden(o: Dictionary) -> bool:
	return bool(o.get("removed", false))


func _plaza() -> void:
	var pl := MeshInstance3D.new()
	pl.mesh = _cyl(Terrain.PLAZA, Terrain.PLAZA + 0.6, 1.2, 96)
	pl.position.y = Terrain.PLAZA_Y - 0.6
	pl.material_override = _mat(Color("#8f8376"), 0.9) # piedra arenisca cálida (el gris claro se veía blanco)
	if Toon.active(): # anime: toon propio sin borde de luz (en un suelo enorme visto de lado el rim lo blanqueaba)
		pl.material_override = Toon.mat(Color("#8f8376"), {"rim_k": 0.0, "spec_k": 0.0})
	add_child(pl)
	if Terrain.planta == 1: # la ciudad europea de inicio solo está en la planta 1 (la 2 es de edificios japoneses)
		town = TownPlaza.new() # plaza de inicio: pavimento, monumento, farolas, bancos, árboles y caminos
		town.name = "PlazaInicio"
		add_child(town)
		town.build(pl)
		town.houses = load("res://scripts/game/town_houses.gd").new() # casas, tiendas, puestos y calle en anillo
		town.houses.name = "Casas"
		town.add_child(town.houses)
		town.houses.build(_w)
	var keys: Array = Ref.t("KEYS")
	var pil := _mat(Color("#857c98"), 0.9) # piedra lavanda
	for i in keys.size():
		var a := i / 6.0 * TAU + PI / 6
		var x := sin(a) * 21
		var z := cos(a) * 21
		var p := MeshInstance3D.new()
		p.mesh = _cyl(0.7, 0.85, 8, 10)
		p.position = Vector3(x, Terrain.PLAZA_Y + 4, z)
		p.material_override = pil
		add_child(p)
		var cap := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2, 0.5, 2)
		cap.mesh = bm
		cap.position = Vector3(x, Terrain.PLAZA_Y + 8.2, z)
		cap.material_override = pil
		add_child(cap)
		var cr := MeshInstance3D.new()
		cr.mesh = _ball(0.7, 4, 2) # OctahedronGeometry(.7)
		cr.position = Vector3(x, Terrain.PLAZA_Y + 9.6, z)
		var cm := StandardMaterial3D.new()
		cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cm.albedo_color = Color(Ref.t("EL")[keys[i]].c)
		cr.material_override = cm
		add_child(cr)
		crystals.append(cr)
		var ec := Color(Ref.t("EL")[keys[i]].c)
		K.sprite(self, K.glow_material(ec, 0.7), cr.position, 4)
		var bm2 := _mat(ec, 0.9)
		bm2.emission_enabled = true
		bm2.emission = ec
		bm2.emission_energy_multiplier = 0.35
		K.put(self, K.box(1.1, 3, 0.06), bm2, Vector3(x * 0.955, Terrain.PLAZA_Y + 5, z * 0.955), a)
	rune_mat = K.basic(Color(1.6, 1.2, 0.5), 0.7, false, true)
	K.put(self, K.ring(5, 5.4, 96, 1, 0.0, TAU, Callable(), true), rune_mat, Vector3(0, Terrain.PLAZA_Y + 0.02, 0), 0.0, false)


## addWind(mat,amt,from) (mundo.html 369-375) on a MeshStandardMaterial({color:0xffffff}) whose colour
## comes from the instance colour (setColorAt): ip = instance translation (x,z);
## wh = max(position.y - from, 0); x += sin(uTime*1.6 + ip.x*.21 + ip.y*.13)*wh*amt;
## z += cos(uTime*1.2 + ip.y*.19)*wh*amtZ. uTime = windU = W_T (set every frame in animate()).
const WIND_SHADER := """
shader_type spatial;
uniform float uTime = 0.0;
uniform float amt = 0.05;
uniform float amt_z = 0.035;
uniform float from_y = 2.0;
uniform float rough = 0.8;
void vertex() {
	vec2 ip = vec2(MODEL_MATRIX[3].x, MODEL_MATRIX[3].z);
	float wh = max(VERTEX.y - from_y, 0.0);
	VERTEX.x += sin(uTime * 1.6 + ip.x * 0.21 + ip.y * 0.13) * wh * amt;
	VERTEX.z += cos(uTime * 1.2 + ip.y * 0.19) * wh * amt_z;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = rough;
}
"""
static var _wind_shader: Shader = null


static func wind_material(amt: float, amt_z: float, from: float, rough: float) -> ShaderMaterial:
	if _wind_shader == null:
		_wind_shader = Shader.new()
		_wind_shader.code = WIND_SHADER
	var m := ShaderMaterial.new()
	m.shader = toon_variant(WIND_SHADER) if Toon.active() else _wind_shader
	m.set_shader_parameter("amt", amt)
	m.set_shader_parameter("amt_z", amt_z)
	m.set_shader_parameter("from_y", from)
	m.set_shader_parameter("rough", rough)
	return m


## Tree meshes from the user's own vegetation library (tools/make_trees.py): pino, cipres, roble, olivo.
## UV0 carries u = shade / 2 and v = leaf flag; leaves take the instance colour (biome / snow tint).
const TREES_GLB := "res://assets/trees/arboles.glb"
const TREE_SHADER := """
shader_type spatial;
uniform float uTime = 0.0;
uniform float amt = 0.05;
uniform float amt_z = 0.035;
uniform float from_y = 2.0;
uniform float rough = 0.8;
uniform float crown_y = 4.0;
uniform float birch = 0.0; // 1: parte de estos árboles son abedules (corteza blanca, hoja clara)
uniform float lump = 0.3; // m de bultos en el contorno de la copa
varying float shade;
varying float leaf;
varying float ih; // azar propio de cada árbol (por su posición)
varying float ih2;
varying float tv; // variación de tono por árbol (0-1)
#ifdef TOON
#define TOON_LEAFY
uniform sampler2D leaf_tex : filter_linear_mipmap, repeat_enable;
varying vec3 lp;
varying vec3 ln;
varying float leafn;
#endif
void vertex() {
	vec2 ip = vec2(MODEL_MATRIX[3].x, MODEL_MATRIX[3].z);
	float wh = max(VERTEX.y - from_y, 0.0);
	tv = fract(sin(dot(ip, vec2(12.9898, 78.233))) * 43758.5453);
	ih = fract(sin(dot(ip, vec2(12.9898, 78.233))) * 43758.5453);
	ih2 = fract(ih * 7.31 + 0.17);
	if (UV.y > 0.5) {
		// copa: cada árbol con su tamaño y forma, y un contorno menos geométrico (bultos de ramas)
		vec3 cc = vec3(0.0, crown_y, 0.0);
		vec3 d = (VERTEX - cc) * vec3(mix(0.86, 1.16, ih), mix(0.84, 1.18, ih2), mix(0.86, 1.16, ih));
		float n = sin(VERTEX.x * 1.7 + ih * 20.0) * sin(VERTEX.y * 1.9 + 3.0) * sin(VERTEX.z * 1.6 + ih2 * 20.0);
		vec3 rd = normalize((VERTEX - cc) * vec3(1.0, 0.7, 1.0) + vec3(0.0, 0.001, 0.0)); // radial: sin abrir grietas entre caras
		VERTEX = cc + d + rd * n * lump;
		// hojas: temblor pequeño y rápido encima del vaivén de las ramas
		VERTEX += rd * sin(uTime * 5.3 + VERTEX.x * 3.1 + VERTEX.z * 2.7 + ih * 30.0) * 0.035 * smoothstep(1.5, 4.0, VERTEX.y);
	}
#ifdef TOON
	lp = VERTEX;
	ln = NORMAL;
	if (UV.y > 0.5) { // copa: normales hacia fuera desde el centro (luz redonda y suave en vez de facetas)
		vec3 sn = normalize((VERTEX - vec3(0.0, crown_y, 0.0)) * vec3(1.0, 1.3, 1.0));
		NORMAL = normalize(mix(NORMAL, sn, 0.85));
		ln = NORMAL; // la textura de hojas tampoco cambia de proyección en cada faceta
	}
#endif
	VERTEX.x += sin(uTime * 1.6 + ip.x * 0.21 + ip.y * 0.13) * wh * amt;
	VERTEX.z += cos(uTime * 1.2 + ip.y * 0.19) * wh * amt_z;
	shade = UV.x * 2.0;
	leaf = UV.y;
}
void fragment() {
#ifdef TOON
	// copas en 3 tonos limpios: hueco en sombra (más azulado), masa, y la parte alta amarilla-verdosa
	float sb = smoothstep(0.38, 0.46, shade) * 0.5 + smoothstep(0.74, 0.82, shade) * 0.5;
	vec3 lc = COLOR.rgb;
	vec3 leafc = mix(lc * vec3(0.66, 0.76, 0.98), lc * vec3(1.12, 1.1, 0.86), sb);
	// racimos de hojas pintadas (triplanar en espacio del modelo) y degradado: copa clara arriba, oscura abajo
	vec3 bw = pow(abs(ln), vec3(4.0));
	bw /= (bw.x + bw.y + bw.z + 1e-4);
	float lt = texture(leaf_tex, lp.zy * 0.42).r * bw.x + texture(leaf_tex, lp.xz * 0.42).r * bw.y + texture(leaf_tex, lp.xy * 0.42).r * bw.z;
	leafc *= mix(0.72, 1.15, lt) * mix(0.84, 1.08, smoothstep(1.8, 6.5, lp.y));
	leafc *= mix(vec3(1.08, 1.02, 0.86), vec3(0.92, 1.02, 1.07), tv) * 1.22; // cada árbol, su tono: lima cálido o verde azulado
	// variedad por árbol: más claro u oscuro, alguno tirando a amarillo; hueco interior más oscuro (oclusión)
	leafc *= mix(0.86, 1.1, ih);
	leafc = mix(leafc, leafc * vec3(1.1, 1.02, 0.78), smoothstep(0.6, 1.0, ih2) * 0.6);
	leafc *= mix(0.86, 1.0, smoothstep(0.3, 0.75, shade));
	vec3 bark = vec3(0.24, 0.15, 0.1) * mix(0.75, 1.1, step(0.5, shade)) * mix(0.85, 1.1, lt) * mix(0.8, 1.2, ih2);
	float isb = birch * step(0.84, ih); // abedul: corteza blanca con marcas oscuras y hoja verde claro
	bark = mix(bark, mix(vec3(0.62, 0.6, 0.55), vec3(0.08, 0.07, 0.06), step(0.78, fract(lp.y * 2.7 + sin(lp.x * 9.0) * 0.2)) * 0.85), isb);
	leafc = mix(leafc, leafc * vec3(1.12, 1.15, 0.72) + vec3(0.03, 0.04, 0.0), isb);
	float isleaf = step(0.5, leaf);
	leafn = mix(0.5, lt, isleaf);
	ALBEDO = mix(bark, leafc, isleaf);
#else
	vec3 bark = vec3(0.16, 0.105, 0.07) * shade * mix(0.8, 1.2, ih2);
	ALBEDO = mix(bark, COLOR.rgb * (0.55 + 0.5 * shade), step(0.5, leaf));
#endif
	ROUGHNESS = rough;
}
"""
static var _tree_shader: Shader = null
static var _tree_meshes: Dictionary = {}


static func tree_meshes() -> Dictionary:
	if _tree_meshes.is_empty() and ResourceLoader.exists(TREES_GLB):
		var ps = load(TREES_GLB)
		if ps is PackedScene:
			var root: Node = ps.instantiate()
			for n in ["pino", "cipres", "roble", "olivo"]:
				var mi := root.find_child(n, true, false) as MeshInstance3D
				if mi != null and mi.mesh != null:
					_tree_meshes[n] = mi.mesh
			root.free()
	return _tree_meshes


static func tree_material(amt: float, amt_z: float, from: float, rough: float) -> ShaderMaterial:
	if _tree_shader == null:
		_tree_shader = Shader.new()
		_tree_shader.code = TREE_SHADER
	var m := ShaderMaterial.new()
	m.shader = toon_variant(TREE_SHADER, 0.08) if Toon.active() else _tree_shader # borde de luz suave (no halo claro)
	if Toon.active():
		m.set_shader_parameter("leaf_tex", leaf_texture())
	m.set_shader_parameter("amt", amt)
	m.set_shader_parameter("amt_z", amt_z)
	m.set_shader_parameter("from_y", from)
	m.set_shader_parameter("rough", rough)
	return m


## Variant of a tree: 1 pino / 2 roble from the reference kinds, 3 cipres (snowy or high conifers),
## 4 olivo (every third broadleaf, by index so it is stable across runs).
static func tree_variant(t: Dictionary, i: int) -> int:
	if not t.k:
		return 3 if (float(t.get("sn", 0.0)) > 0.3 or float(t.h) > 24.0) else 1
	return 4 if i % 3 == 0 else 2


func _trees(w) -> void:
	var tm := tree_meshes()
	var nice := tm.size() == 4
	# trunkG CylinderGeometry(.14,.32,2.8,7).translate(0,1.4,0); pineG 4 cones; roundG 5 icosahedra
	var trunk := _merge([[_cyl(0.14, 0.32, 2.8, 7), Transform3D(Basis(), Vector3(0, 1.4, 0))]])
	var pine: Mesh = tm.get("pino") if nice else _merge([
		[_cyl(0, 1.9, 2.6, 9), Transform3D(Basis(), Vector3(0, 2.9, 0))],
		[_cyl(0, 1.5, 2.3, 9), Transform3D(Basis(), Vector3(0, 4.2, 0))],
		[_cyl(0, 1.05, 2, 9), Transform3D(Basis(), Vector3(0, 5.4, 0))],
		[_cyl(0, 0.55, 1.3, 8), Transform3D(Basis(), Vector3(0, 6.5, 0))]])
	var round_: Mesh = tm.get("roble") if nice else _merge([
		[_ball(1.7, 8, 5), Transform3D(Basis(), Vector3(0, 3.8, 0))],
		[_ball(1.25, 8, 5), Transform3D(Basis(), Vector3(1, 3.3, 0.4))],
		[_ball(1.2, 8, 5), Transform3D(Basis(), Vector3(-0.9, 3.4, -0.5))],
		[_ball(1.1, 8, 5), Transform3D(Basis(), Vector3(0.2, 4.8, -0.2))],
		[_ball(1.0, 8, 5), Transform3D(Basis(), Vector3(-0.3, 3.2, 1))]])
	var counts := [0, 0, 0, 0, 0]
	var vars: Array[int] = []
	for i in w.trees.size():
		var v := tree_variant(w.trees[i], i) if nice else (1 if not w.trees[i].k else 2)
		vars.append(v)
		counts[v] += 1
	var mt := _mm(trunk, _mat(Color("#5a3d26"), 1.0), w.trees.size(), false)
	# addWind(pineMat,.035,2.5); addWind(roundMat,.05,2.5) — z amplitude is (amt*.7).toFixed(3)
	if nice:
		pine_mat = tree_material(0.035, 0.024, 2.5, 0.85)
		round_mat = tree_material(0.05, 0.035, 2.5, 0.8)
		mt_instance(mt).visible = false # the user's meshes carry their own trunks
	else:
		pine_mat = wind_material(0.035, 0.024, 2.5, 0.85)
		round_mat = wind_material(0.05, 0.035, 2.5, 0.8)
	trees_mm = [mt, _mm(pine, pine_mat, counts[1], true), _mm(round_, round_mat, counts[2], true)]
	if nice: # centro de la copa: normales redondeadas (toon), forma y tamaño propios de cada árbol
		round_mat.set_shader_parameter("birch", 1.0) # entre robles y olivos, algún abedul
		for pr in [[pine_mat, tm.pino], [round_mat, tm.roble]]:
			var bb: AABB = pr[1].get_aabb()
			pr[0].set_shader_parameter("crown_y", bb.position.y + bb.size.y * 0.62)
	if nice:
		trees_mm.append(_mm(tm.cipres, pine_mat, counts[3], true))
		trees_mm.append(_mm(tm.olivo, round_mat, counts[4], true))
	var next := [0, 0, 0, 0, 0]
	for i in w.trees.size():
		var t: Dictionary = w.trees[i]
		var xf := Transform3D(Basis(Vector3.UP, t.rot).scaled(Vector3(t.s, t.sy, t.s)), Vector3(t.x, t.h - 0.2, t.z))
		tree_xf.append(xf)
		tree_shown.append(xf)
		mt.set_instance_transform(i, xf)
		var v: int = vars[i]
		var mm: MultiMesh = trees_mm[v]
		var c: Color = t.c
		if Terrain.planta == 2 and nice and (v == 2 or v == 4): # estilo japonés: cerezos en flor y arces rojos
			c = Color(0.6, 0.3, 0.4) if i % 3 != 0 else Color(0.5, 0.12, 0.06)
		elif nice and v == 4:
			c = c.lerp(Color(0.2, 0.26, 0.17), 0.55) # olive: grey-green leaves
		elif nice and (v == 1 or v == 3):
			c = Color(minf(c.r * 2.6, 1.0), minf(c.g * 2.2, 1.0), minf(c.b * 2.4, 1.0)) # needle clumps self-shade: lift the reference's dark conifer green
		mm.set_instance_transform(next[v], xf)
		mm.set_instance_color(next[v], anime_leaf(c))
		tree_slot.append([v, next[v]])
		next[v] += 1
	_chunk_trees(w, vars)


## Performance: the tree MultiMeshes span the whole world, so the renderer drew every tree every frame and again
## for every shadow split (~1.5 M triangles per pass). The drawn trees are split into TREE_CHUNK m tiles instead,
## each its own MultiMeshInstance3D: tiles outside the view or a shadow split are skipped, and far tiles fade out
## past the fog. trees_mm stays the full per-kind list (tests, removal); its own instances are hidden.
const TREE_CHUNK := 64.0
const TREE_FAR := 460.0 # m: beyond this (in the fog) a tile is not drawn; main.gd follows the fog (set_tree_far)
var tree_chunk: Array = [] # tree index -> [chunk MultiMesh, index] per drawn kind ([] if none)
var tree_tiles: Array[MultiMeshInstance3D] = [] # the far (lower-detail) tiles, whose end follows the fog
var _tree_far := TREE_FAR
## Near tiles draw the full mesh, far ones the import's first LOD (~30 % of the triangles); shadows always come from
## a shadow-only LOD copy (soft at this distance anyway). Ranges are to the tile's centre (tiles are TREE_CHUNK wide).
const TREE_NEAR := 100.0
const TREE_SHADOW := 150.0 # sun shadow_max_distance 100 + half a tile's diagonal
## Rendimiento: más allá de TREE_MID (en la niebla, un árbol mide unas decenas de píxeles) las teselas usan el segundo
## LOD del import si lo hay (pino ~190 triángulos en vez de ~420, ciprés ~80 en vez de ~310); el roble y el olivo no traen.
const TREE_MID := 200.0
static var _lods := {}


## A copy of mesh `m` (one surface) using its imported LOD `level` (Godot's generate_lods), or `m` if it has none.
static func lod_mesh(m: Mesh, level: int = 0) -> Mesh:
	var key := [m, level]
	if _lods.has(key):
		return _lods[key]
	var out: Mesh = m
	if m != null and m.get_surface_count() == 1 and DisplayServer.get_name() != "headless":
		var d: Dictionary = RenderingServer.mesh_get_surface(m.get_rid(), 0)
		var lods: Array = d.get("lods", [])
		if level > 0 and level >= lods.size(): # no hay tantos LOD: el último que haya (la misma copia)
			out = lod_mesh(m, maxi(0, lods.size() - 1)) if not lods.is_empty() else m
			_lods[key] = out
			return out
		if not lods.is_empty():
			var raw: PackedByteArray = lods[mini(level, lods.size() - 1)].index_data
			var arrays := m.surface_get_arrays(0)
			var nv: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			var idx := PackedInt32Array()
			if nv > 65535:
				idx = raw.to_int32_array()
			else:
				idx.resize(raw.size() / 2)
				for i in idx.size():
					idx[i] = raw.decode_u16(i * 2)
			arrays[Mesh.ARRAY_INDEX] = idx
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			out = am
	_lods[key] = out
	return out


func _tile_mm(src: MultiMesh, mesh: Mesh, ids: Array, v: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = src.use_colors
	mm.mesh = mesh
	mm.instance_count = ids.size()
	for k in ids.size():
		var i: int = ids[k]
		var slot: int = i if v == 0 else int(tree_slot[i][1])
		mm.set_instance_transform(k, src.get_instance_transform(slot) if DisplayServer.get_name() != "headless" else tree_xf[i])
		if src.use_colors:
			mm.set_instance_color(k, src.get_instance_color(slot))
	return mm


func _tile_mi(nm: String, mm: MultiMesh, mat: Material, from: float, to: float) -> MultiMeshInstance3D:
	var mi := MultiMeshInstance3D.new()
	mi.name = nm
	mi.multimesh = mm
	mi.material_override = mat
	mi.visibility_range_begin = from
	mi.visibility_range_end = to
	mi.visibility_range_begin_margin = 8.0 # hysteresis at the near / far switch (no fade)
	mi.visibility_range_end_margin = 8.0
	add_child(mi)
	return mi


## Tiles stop being drawn past `m` metres (the fog's end plus a margin: fully fogged trees cost the same).
func set_tree_far(m: float) -> void:
	if absf(m - _tree_far) < 15.0:
		return
	_tree_far = m
	for mi in tree_tiles:
		mi.visibility_range_end = m


func _chunk_trees(w, vars: Array[int]) -> void:
	var groups := {} # [kind, cx, cz] -> tree indices
	for i in w.trees.size():
		for v in ([0, vars[i]] if vars[i] != 0 else [0]):
			var src: MultiMesh = trees_mm[v]
			var mi := mt_instance(src)
			if mi == null or not mi.visible:
				continue
			var key := [v, floori(float(w.trees[i].x) / TREE_CHUNK), floori(float(w.trees[i].z) / TREE_CHUNK)]
			if not groups.has(key):
				groups[key] = []
			groups[key].append(i)
	tree_chunk.resize(w.trees.size())
	for i in w.trees.size():
		tree_chunk[i] = []
	var hide := {}
	for key in groups:
		var v: int = key[0]
		var src: MultiMesh = trees_mm[v]
		var ids: Array = groups[key]
		var lo := lod_mesh(src.mesh)
		var full := _tile_mm(src, src.mesh, ids, v)
		var low := _tile_mm(src, lo, ids, v) if lo != src.mesh else full
		var lo2 := lod_mesh(src.mesh, 1)
		var low2: MultiMesh = _tile_mm(src, lo2, ids, v) if lo2 != lo else null
		for k in ids.size():
			tree_chunk[ids[k]].append([full, k])
			if low != full:
				tree_chunk[ids[k]].append([low, k])
			if low2 != null:
				tree_chunk[ids[k]].append([low2, k])
		if v != 0: # raíces que asoman al pie del tronco, solo de cerca (se ocultan con el árbol talado)
			var rmm := _tile_mm(src, root_mesh(), ids, v)
			for k in ids.size():
				tree_chunk[ids[k]].append([rmm, k])
			if _root_mat == null:
				_root_mat = _mat(Color("#4a3424"), 1.0)
			var rmi := _tile_mi("Raices_%d_%d_%d" % key, rmm, _root_mat, 0.0, ROOTS_FAR)
			rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var orig := mt_instance(src)
		var shadows := orig.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var near := _tile_mi("Trees_%d_%d_%d" % key, full, orig.material_override, 0.0, TREE_NEAR)
		var far := _tile_mi("Trees_%d_%d_%d_lod" % key, low, orig.material_override, TREE_NEAR, _tree_far if low2 == null else TREE_MID)
		if low2 == null:
			tree_tiles.append(far)
		else:
			var far2 := _tile_mi("Trees_%d_%d_%d_lod2" % key, low2, orig.material_override, TREE_MID, _tree_far)
			far2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			tree_tiles.append(far2)
		if shadows:
			var sh := _tile_mi("Trees_%d_%d_%d_shadow" % key, low, orig.material_override, 0.0, TREE_SHADOW)
			sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hide[orig] = true
	for orig in hide:
		orig.visible = false


const ROOTS_FAR := 70.0


## Raíces: cinco troncos cónicos que salen del pie del árbol y se hunden en el suelo (en metros del árbol a escala 1).
func root_mesh() -> ArrayMesh:
	if _root_mesh != null:
		return _root_mesh
	var parts := []
	for i in 5:
		var a := TAU * i / 5.0 + (0.4 if i % 2 else 0.0)
		var ln := 0.95 if i % 2 == 0 else 0.7
		var d := Vector3(cos(a), -0.38, sin(a)).normalized()
		var st := Vector3(cos(a) * 0.1, 0.34, sin(a) * 0.1)
		var b := Basis(Quaternion(Vector3.UP, d))
		parts.append([_cyl(0.03, 0.15, ln, 5), Transform3D(b, st + d * ln * 0.5)])
	_root_mesh = _merge(parts)
	return _root_mesh


## Densidad de bosque (0..1) en un punto (mapa de ground_cover.gd); 0 antes de que exista.
func forest_at(p: Vector3) -> float:
	if forest_tex == null:
		return 0.0
	if _forest_img == null:
		_forest_img = forest_tex.get_image()
	var n := _forest_img.get_width()
	var x := clampi(int((p.x + Terrain.HALF) / Terrain.S * n), 0, n - 1)
	var z := clampi(int((p.z + Terrain.HALF) / Terrain.S * n), 0, n - 1)
	return _forest_img.get_pixel(x, z).r


## The MultiMeshInstance3D drawing a given MultiMesh (a child of this node).
func mt_instance(mm: MultiMesh) -> MultiMeshInstance3D:
	for c in get_children():
		if c is MultiMeshInstance3D and c.multimesh == mm:
			return c
	return null


## Hides trees that the sim marked removed (felled); call after gathering changes them.
func sync_removed(w) -> void:
	for i in w.trees.size():
		var rm: bool = w.trees[i].removed
		if rm == _removed_seen.get(i, false):
			continue
		_removed_seen[i] = rm
		var xf: Transform3D = Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO) if rm else tree_xf[i]
		tree_shown[i] = xf
		trees_mm[0].set_instance_transform(i, xf)
		trees_mm[tree_slot[i][0]].set_instance_transform(tree_slot[i][1], xf)
		if i < tree_chunk.size():
			for c in tree_chunk[i]:
				(c[0] as MultiMesh).set_instance_transform(int(c[1]), xf)


func _cacti(w) -> void:
	var rz := Basis(Vector3.BACK, PI / 2)
	var cg := _merge([
		[_capsule(0.32, 2.6), Transform3D(Basis(), Vector3(0, 1.6, 0))],
		[_capsule(0.2, 0.8), Transform3D(Basis(), Vector3(0.62, 2, 0))],
		[_capsule(0.2, 0.4), Transform3D(rz, Vector3(0.38, 1.55, 0))],
		[_capsule(0.18, 0.7), Transform3D(Basis(), Vector3(-0.58, 2.4, 0))],
		[_capsule(0.18, 0.35), Transform3D(rz, Vector3(-0.36, 2.05, 0))]])
	var mm := _mm(cg, _mat(Color("#4f8a3a"), 0.7), w.cacti.size(), false)
	for i in w.cacti.size():
		var c: Dictionary = w.cacti[i]
		var cs: float = 0.0 if _hidden(c) else c.s
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, c.rot).scaled(Vector3.ONE * cs), Vector3(c.x, c.h - 0.2, c.z)))


func _rocks(w) -> void:
	# DodecahedronGeometry(1,0) → low-poly sphere placeholder; ore rocks tinted like the reference
	var rm := _mat(Color.WHITE, 0.95, true)
	rm.albedo_texture = TerrainMesh.rock_texture() # caras pintadas con grietas suaves
	rm.uv1_scale = Vector3(2, 1, 1)
	var mm := _mm(_facets(_ball(1.0, 6, 4)), rm, w.rocks.size(), true)
	for i in w.rocks.size():
		var q: Dictionary = w.rocks[i]
		var r: Vector3 = q.rot
		var bs := Basis.from_euler(r, EULER_ORDER_XYZ).scaled(Vector3.ZERO if _hidden(q) else q.scl)
		mm.set_instance_transform(i, Transform3D(bs, Vector3(q.x, q.h + q.s * 0.1, q.z)))
		var c: Color
		if q.ore == "oro":
			c = Color("#d8b040")
		elif q.ore == "hierro":
			c = Color("#9a5a3a")
		else:
			var g: float = q.g
			c = Color(g * 0.97, g * 0.96, g).srgb_to_linear() # gris frío limpio
		mm.set_instance_color(i, c)


## Arbusto: varias bolas de hojas fundidas (contorno irregular) con el shader de las copas (racimos, viento, variedad
## por arbusto). UV como los árboles: u = sombra / 2 (más claro arriba), v = 1 (hoja).
static func bush_mesh() -> ArrayMesh:
	var m := _merge([[_ball(0.6, 8, 5), Transform3D()], [_ball(0.44, 7, 4), Transform3D(Basis(), Vector3(0.42, -0.08, 0.15))],
		[_ball(0.42, 7, 4), Transform3D(Basis(), Vector3(-0.38, -0.1, -0.2))], [_ball(0.38, 7, 4), Transform3D(Basis(), Vector3(0.05, 0.24, -0.32))],
		[_ball(0.36, 7, 4), Transform3D(Basis(), Vector3(-0.12, -0.04, 0.42))]])
	var arr := m.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uv := PackedVector2Array()
	uv.resize(vs.size())
	for i in vs.size():
		uv[i] = Vector2(clampf(0.45 + (vs[i].y + 0.5) * 0.6, 0.35, 1.0) * 0.5, 1.0)
	arr[Mesh.ARRAY_TEX_UV] = uv
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out


func _bushes(w) -> void:
	var bm: Material = _mat(Color.WHITE, 0.9, true)
	var bmesh: Mesh = _ball(0.75, 8, 5)
	if Toon.active():
		bush_mat = tree_material(0.03, 0.02, -0.6, 0.85)
		bush_mat.set_shader_parameter("crown_y", 0.0)
		bush_mat.set_shader_parameter("lump", 0.1)
		bm = bush_mat
		bmesh = bush_mesh()
	var mb := _mm(bmesh, bm, w.bushes.size(), true) # arbusto
	var berry := _mat(Color("#d8204a"), 0.4)
	berry.emission_enabled = true
	berry.emission = Color("#5a0010")
	var mbe := _mm(_ball(0.11, 6, 5), berry, w.bushes.size() * 5, false)
	for i in w.bushes.size():
		var b: Dictionary = w.bushes[i]
		var hide := _hidden(b)
		mb.set_instance_transform(i, Transform3D(Basis(Vector3.UP, b.rot).scaled(Vector3.ZERO if hide else Vector3(1, 0.75, 1)), Vector3(b.x, b.h + 0.35, b.z)))
		mb.set_instance_color(i, anime_leaf(b.c))
		for k in 5:
			mbe.set_instance_transform(i * 5 + k, Transform3D(Basis().scaled(Vector3.ZERO) if hide else Basis(), b.berries[k]))


## Chests stay PLACEHOLDER boxes (lid state belongs to the chest logic). Camps/tunnels/traps: camp_visual.gd.
func _markers(w) -> void:
	var wood := _mat(Color("#7a5230"), 0.9)
	for c in w.chests:
		_box(Vector3(1.0, 0.7, 0.7), Vector3(c.x, c.y + 0.35, c.z), c.rot, wood)


func _ruins(w) -> void:
	var L: Dictionary = Replay.get_layout(_seed)
	var rs: Array = L.ruins
	ruins_exact = rs.size() == w.ruins.size()
	if ruins_exact:
		for i in rs.size():
			if absf(float(rs[i].x) - float(w.ruins[i].x)) > 1e-6 or absf(float(rs[i].z) - float(w.ruins[i].z)) > 1e-6:
				ruins_exact = false
	if not ruins_exact: # fallback: same recipe on a local RNG per ruin (not the reference's layout)
		rs = []
		var g := RandomNumberGenerator.new()
		for i in w.ruins.size():
			g.seed = 4241 + i * 977
			var x: float = w.ruins[i].x
			var z: float = w.ruins[i].z
			var ru := {"x": x, "z": z, "pillars": [], "blocks": []}
			var cnt := 4 + int(g.randf() * 4)
			for k in cnt:
				var aa := k / float(cnt) * 6.283
				ru.pillars.append({"x": x + sin(aa) * 7, "z": z + cos(aa) * 7, "ph": 1.5 + g.randf() * 6, "rz": (g.randf() - 0.5) * 0.12})
			for k in 5:
				ru.blocks.append({"x": x + (g.randf() - 0.5) * 14, "z": z + (g.randf() - 0.5) * 14, "s": 0.8 + g.randf() * 1.2,
					"rot": Vector3(g.randf() * 0.4, g.randf() * 3, g.randf() * 0.4)})
			rs.append(ru)
	var cm := K.basic(Color(1.2, 0.9, 2.4))
	for ru in rs:
		for p in ru.pillars:
			var ph: float = p.ph
			var o := K.put(self, K.cyl(0.6, 0.75, ph, 9), _pil_mat, Vector3(p.x, Terrain.height(p.x, p.z) + ph / 2 - 0.3, p.z))
			o.rotation.z = p.rz
			ruin_nodes += 1
		for b in ru.blocks:
			var s: float = b.s
			var o := K.put(self, K.box(s * 1.6, s, s), _pil_mat, Vector3(b.x, Terrain.height(b.x, b.z) + s * 0.3, b.z))
			var rr: Vector3 = b.rot
			o.basis = K.euler_xyz(rr.x, rr.y, rr.z)
			ruin_nodes += 1
		var cr := K.put(self, K.octa(0.6), cm, Vector3(ru.x, Terrain.height(ru.x, ru.z) + 2, ru.z), 0.0, false)
		crystals.append(cr)


## flores: stems + icosahedron heads (exact positions/colours from the replayed rnd stream)
func _flowers() -> void:
	var fl: Array = Replay.get_layout(_seed).flowers
	flower_count = fl.size()
	if fl.is_empty():
		return
	var head := _mat(Color.WHITE, 0.6, true)
	head.emission_enabled = true
	head.emission = Color("#222222")
	var fm := _mm(K.ball(0.09, 5, 3), head, fl.size(), true)
	var stem := K.merge([[K.cyl(0.012, 0.012, 0.36, 3), Transform3D(Basis(), Vector3(0, 0.18, 0))]])
	var sm := _mm(stem, _mat(Color("#3a7a2a"), 1.0), fl.size(), false)
	for i in fl.size():
		var f: Dictionary = fl[i]
		var p := Vector3(f.x, float(f.h) - 0.02, f.z)
		sm.set_instance_transform(i, Transform3D(Basis(), p))
		fm.set_instance_transform(i, Transform3D(Basis(), p + Vector3(0, 0.36, 0)))
		fm.set_instance_color(i, Color(f.c))


const SPARKLE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 wp = c + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * s;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
}
void fragment() {
	if (length(UV - 0.5) > 0.5) discard;
	ALBEDO = vec3(1.0, 0.941, 0.627);
	ALPHA = 0.9;
}
"""


## ore sparkles: 4 additive points (size .16) per ore rock; jitter from a local RNG
func _sparkles(w) -> void:
	var pts: Array = []
	var g := RandomNumberGenerator.new()
	g.seed = 1601
	for q in w.rocks:
		if q.ore == null:
			continue
		var s: float = q.s
		for k in 4:
			pts.append(Vector3(q.x + (g.randf() - 0.5) * s * 1.6, Terrain.height(q.x, q.z) + s * (0.3 + g.randf() * 0.5), q.z + (g.randf() - 0.5) * s * 1.6))
	sparkle_count = pts.size()
	if pts.is_empty():
		return
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SPARKLE_SHADER
	sm.shader = sh
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var mm := _mm(q, sm, pts.size(), false)
	for i in pts.size():
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.16), pts[i]))


## guaridas: 10 obelisks (r 27) with crystals + big glow (fog off)
func _lairs(w) -> void:
	var om := _mat(Color("#2e2a30"), 0.9)
	for L in w.lairs:
		var col := Color(Ref.mob(L.k).col)
		var cm := K.basic(Color(col.r * 2.4, col.g * 2.4, col.b * 2.4))
		for i in 10:
			var a := i / 10.0 * 6.283
			var x: float = L.x + sin(a) * 27
			var z: float = L.z + cos(a) * 27
			var hh := 3 + (i % 3) * 1.4
			var y := Terrain.height(x, z)
			K.put(self, K.cyl(0.5, 1, hh, 5), om, Vector3(x, y + hh / 2 - 0.3, z), a)
			crystals.append(K.put(self, K.octa(0.4), cm, Vector3(x, y + hh + 0.4, z), 0.0, false))
			lair_obelisks += 1
		K.sprite(self, K.glow_material(col, 0.25, false), Vector3(L.x, float(L.h) + 8, L.z), 60, 30)


## aldea de Ilia: casas, pozo, forja, farolas, mesa arcana y la Maestra (stand-in)
func _village(w) -> void:
	if w.village == null:
		return
	var V: Dictionary = w.village
	var wood := _mat(Color("#7a5434"), 0.9)
	var wall := _mat(Color("#d8c8a8"), 0.9)
	var roof := _mat(Color("#9a3a2a"), 0.8)
	var H := func(x: float, z: float) -> float: return Terrain.height(x, z)
	for i in 4:
		var a := i / 4.0 * 6.283 + 0.4
		var x: float = V.x + sin(a) * 11
		var z: float = V.z + cos(a) * 11
		var g: float = H.call(x, z)
		var ry := a + PI
		K.put(self, K.box(4.2, 3, 4.2), wall, Vector3(x, g + 1.3, z), ry)
		K.put(self, K.cone(3.6, 2.4, 4), roof, Vector3(x, g + 4, z), ry + PI / 4)
		K.put(self, K.box(1.1, 1.9, 0.12), wood, Vector3(x - sin(a) * 2.12, g + 0.95, z - cos(a) * 2.12), ry)
		for s in [-1, 1]:
			K.put(self, K.box(0.18, 3.2, 0.18), wood, Vector3(x + cos(a) * 2.1 * s - sin(a) * 2.1, g + 1.4, z - sin(a) * 2.1 * s - cos(a) * 2.1), ry)
	var g0: float = H.call(V.x, V.z)
	var wm := wall.duplicate()
	wm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var well := CylinderMesh.new()
	well.top_radius = 1.2
	well.bottom_radius = 1.3
	well.height = 1
	well.radial_segments = 14
	well.cap_top = false
	well.cap_bottom = false
	K.put(self, well, wm, Vector3(V.x, g0 + 0.5, V.z))
	var wt := K.put(self, K.flat_disc(), _mat(Color("#1f9bb0"), 0.06, false), Vector3(V.x, g0 + 0.3, V.z), 0.0, false)
	wt.scale = Vector3.ONE * 1.1
	for s in [-1, 1]:
		K.put(self, K.box(0.15, 2, 0.15), wood, Vector3(V.x + s * 1.15, g0 + 1.5, V.z))
	K.put(self, K.box(2.6, 0.2, 0.2), wood, Vector3(V.x, g0 + 2.5, V.z))
	# forja
	var fa := 2.4
	var fx: float = V.fx
	var fz: float = V.fz
	var fg: float = H.call(fx, fz)
	K.put(self, K.box(2.2, 1.4, 1.6), _pil_mat, Vector3(fx, fg + 0.7, fz), fa)
	K.put(self, K.box(0.6, 2.6, 0.6), _pil_mat, Vector3(fx - sin(fa) * 0.4, fg + 2.3, fz - cos(fa) * 0.4), fa)
	K.put(self, K.box(0.8, 0.5, 0.1), K.basic(Color(3, 1.2, 0.3)), Vector3(fx + sin(fa) * 0.81, fg + 0.75, fz + cos(fa) * 0.81), fa, false)
	K.put(self, K.box(0.7, 0.35, 0.35), _mat(Color("#333338"), 0.4, false), Vector3(fx + sin(fa + 1.6) * 1.8, fg + 0.75, fz + cos(fa + 1.6) * 1.8), fa)
	# farolas
	for i in 6:
		var a := i / 6.0 * 6.283
		var x: float = V.x + sin(a) * 16
		var z: float = V.z + cos(a) * 16
		var g: float = H.call(x, z)
		K.put(self, K.cyl(0.07, 0.09, 2.2, 6), wood, Vector3(x, g + 1.1, z))
		K.sprite(self, K.glow_material(Color("#ffb060"), 0.8), Vector3(x, g + 2.3, z), 1.3)
	# mesa arcana
	if V.has("ax"):
		var a := -2.2
		var ax: float = V.ax
		var az: float = V.az
		var g: float = H.call(ax, az)
		var wd := _mat(Color("#4a2e5a"), 0.7)
		var gm := _mat(Color("#d8a830"), 0.3)
		gm.metallic = 0.8
		K.put(self, K.box(1.8, 0.16, 1.1), wd, Vector3(ax, g + 0.95, az), a)
		for o in [[-0.75, -0.4], [0.75, -0.4], [-0.75, 0.4], [0.75, 0.4]]:
			K.put(self, K.box(0.12, 0.9, 0.12), wd, Vector3(ax + o[0] * cos(a) + o[1] * sin(a), g + 0.45, az - o[0] * sin(a) + o[1] * cos(a)))
		crystals.append(K.put(self, K.ball(0.28, 6, 4), K.basic(Color(1.8, 0.9, 3.2)), Vector3(ax, g + 1.45, az), 0.0, false))
		K.put(self, K.ring(1.5, 1.7, 40, 1, 0.0, TAU, Callable(), true), K.basic(Color(1.4, 0.7, 2.6), 0.6, false, true), Vector3(ax, g + 0.05, az), 0.0, false)
		K.sprite(self, K.glow_material(Color("#a060ff"), 0.6), Vector3(ax, g + 1.45, az), 2.2)
		K.put(self, K.box(0.4, 0.08, 0.3), gm, Vector3(ax + 0.4, g + 1.07, az), a + 0.3)
	# Maestra Ilia: mkMage('#7a3aa0') at (V.x+3, V.z+2); label/marker are children of the scaled (1.35)
	# group in the reference, so their local y (1.7 / 2.05) is multiplied by 1.35 here.
	var nx: float = V.nx
	var nz: float = V.nz
	npc = Node3D.new()
	npc.name = "MaestraIlia"
	npc.position = Vector3(nx, H.call(nx, nz), nz)
	add_child(npc)
	npc_model = MageModel.new()
	npc.add_child(npc_model.build("#7a3aa0"))
	var lb := Label3D.new()
	lb.text = "Maestra Ilia"
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.pixel_size = 0.004
	lb.font_size = 48
	lb.outline_size = 8
	lb.no_depth_test = true # mkLabel: depthTest:false
	lb.position.y = 1.7 * NPC_SCALE
	lb.name = "Nombre"
	npc.add_child(lb)
	npc_mark = Label3D.new()
	npc_mark.text = "!"
	npc_mark.modulate = Color("#ffd84a")
	npc_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	npc_mark.pixel_size = 0.004
	npc_mark.font_size = 64
	npc_mark.outline_size = 8
	npc_mark.no_depth_test = true
	npc_mark.position.y = 2.05 * NPC_SCALE
	npc.add_child(npc_mark)
	village_built = true


## Per-frame animation of static props (updateSky crystals/rune, updateNpc, grass uniforms).
func animate(w, dt: float, t: float) -> void:
	if town != null:
		town.animate(w, dt, t)
	for i in crystals.size():
		var c: Node3D = crystals[i]
		c.rotation.y += dt
		c.position.y += sin(t * 1000.0 / 600.0 + i) * 0.003
	for m in [pine_mat, round_mat, bush_mat]:
		if m != null:
			m.set_shader_parameter("uTime", t)
	if rune_mat != null:
		rune_mat.albedo_color.a = 0.5 + 0.3 * sin(t * 1000.0 / 500.0)
	if npc != null:
		var dx: float = w.P.pos.x - npc.position.x
		var dz: float = w.P.pos.z - npc.position.z
		if JS.hypot(dx, dz) < 10:
			npc.rotation.y += JS.wrap_a(atan2(dx, dz) - npc.rotation.y) * 0.08
		var q: Dictionary = w.P.q
		var nl = npc.get_node_or_null("Nombre")
		if nl != null:
			nl.visible = load("res://scripts/game/settings.gd").show_texts
		npc_mark.visible = bool(q.get("done", false)) or int(q.get("n", 0)) == 0
		npc_mark.position.y = (2.05 + sin(t * 3) * 0.06) * NPC_SCALE
		npc_model.anim({"hs": 0.0, "ground": true}, t)
	_grass_tick(w, t)
	_terrain_skin()


## Estilo anime: el terreno lleva la textura pintada (terrain_mesh.gd anime_material) en cuanto existe.
var _skinned := false
func _terrain_skin() -> void:
	if _skinned or not Toon.active():
		return
	var par := get_parent()
	if par == null or not ("terrain_node" in par) or par.terrain_node == null:
		return
	_skinned = true
	par.terrain_node.set_meta("no_toon", true)
	par.terrain_node.material_override = TerrainMesh.anime_material()


# ---------------- grass ----------------
const GR := 40.0
const GN := 48000
const GRASS_SHADER := """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
uniform vec2 uC;
uniform sampler2D uTerr : filter_linear, repeat_disable;
uniform float uTime;
varying vec3 vGC;
varying float vGY;
varying float vGV;
void vertex() {
	vec4 off = INSTANCE_CUSTOM;
	vec2 o = (off.xy * 2.0 - 1.0) * %GR%;
	float S2 = %GR% * 2.0;
	vec2 w = o + S2 * floor((uC - o) / S2 + 0.5);
	vec2 tuv = (w + %HALF%) / %S% * %K1% + %K2%;
	vec4 tr = textureLod(uTerr, tuv, 0.0);
	float green = clamp((tr.g - max(tr.r, tr.b)) * 9.0, 0.0, 1.0);
	float dd = length(w - uC);
	float fade = 1.0 - smoothstep(%GR% * 0.7, %GR%, dd);
	float pl = step(%PL%, length(w));
	float hgt = (0.26 + off.z * 0.4) * green * fade * pl * step(0.9, tr.a);
	float a = off.w * 6.283;
	vec3 tp = vec3(VERTEX.x * cos(a) - VERTEX.z * sin(a), VERTEX.y * hgt, VERTEX.x * sin(a) + VERTEX.z * cos(a));
	float wv = sin(uTime * 2.1 + w.x * 0.35 + w.y * 0.25) + 0.5 * sin(uTime * 3.7 + w.x * 0.9);
	tp.x += wv * VERTEX.y * VERTEX.y * 0.22 * hgt;
	tp.z += wv * VERTEX.y * VERTEX.y * 0.12 * hgt;
	vGC = tr.rgb;
	vGY = VERTEX.y;
	vGV = smoothstep(-0.5, 0.5, sin(w.x * 0.045 + sin(w.y * 0.031) * 2.0) * sin(w.y * 0.05 + 1.3)); // parches grandes
	VERTEX = vec3(w.x, tr.a - 0.05, w.y) + tp;
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
#ifdef TOON
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz); // las dos caras de la brizna, luz del suelo
	vec3 g = vGC * vec3(0.95, 1.08, 0.85);
	g *= mix(vec3(0.92, 1.0, 1.06), vec3(1.10, 1.02, 0.80), vGV) * 1.12; // manchas de pradera: verde fresco ↔ lima seco
	ALBEDO = mix(g * 0.88, g * 1.22 + vec3(0.02, 0.035, 0.0), smoothstep(0.5, 0.62, vGY)); // punta lima en 2 tonos
#else
	ALBEDO = vGC * mix(0.75, 1.3, vGY) * vec3(0.95, 1.08, 0.85);
#endif
}
"""


## Terrain colour (rgb, linear) + height (a) at the 257x257 grid vertices (the reference's terrTex).
static func terrain_image() -> Image:
	var seg := TerrainMesh.seg_n()
	var n := seg + 1
	var step := Terrain.S / seg
	var hs := PackedFloat32Array()
	hs.resize(n * n)
	for j in n:
		for i in n:
			hs[j * n + i] = Terrain.height(-Terrain.HALF + i * step, -Terrain.HALF + j * step)
	var img := Image.create_empty(n, n, false, Image.FORMAT_RGBAF)
	for j in n:
		for i in n:
			var h: float = hs[j * n + i]
			var nrm := Vector3(hs[j * n + maxi(i - 1, 0)] - hs[j * n + mini(i + 1, n - 1)], 2 * step, hs[maxi(j - 1, 0) * n + i] - hs[mini(j + 1, n - 1) * n + i]).normalized()
			var c := TerrainMesh.color_at(-Terrain.HALF + i * step, -Terrain.HALF + j * step, h, nrm.y)
			img.set_pixel(i, j, Color(c.r, c.g, c.b, h))
	return img


## Tries the live terrain mesh arrays first (cheap); otherwise computes the image on a worker thread.
func _grass_tick(w, t: float) -> void:
	if not grass_enabled:
		return
	if grass_mi != null:
		for m in cover_mats:
			m.set_shader_parameter("uC", Vector2(w.P.pos.x, w.P.pos.z))
			m.set_shader_parameter("uTime", t)
		return
	if _grass_task >= 0:
		if WorkerThreadPool.is_task_completed(_grass_task):
			WorkerThreadPool.wait_for_task_completion(_grass_task)
			_grass_task = -1
			_build_grass(_grass_img)
		return
	var par := get_parent()
	if par == null or not ("terrain_node" in par) or par.terrain_node == null:
		return
	var arrs: Array = par.terrain_node.mesh.surface_get_arrays(0) if par.terrain_node.mesh != null else []
	var n := TerrainMesh.seg_n() + 1
	if arrs.size() > Mesh.ARRAY_COLOR and arrs[Mesh.ARRAY_VERTEX] is PackedVector3Array and arrs[Mesh.ARRAY_VERTEX].size() >= n * n and arrs[Mesh.ARRAY_COLOR] is PackedColorArray and arrs[Mesh.ARRAY_COLOR].size() >= n * n:
		var vs: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
		var cs: PackedColorArray = arrs[Mesh.ARRAY_COLOR]
		var img := Image.create_empty(n, n, false, Image.FORMAT_RGBAF)
		for k in n * n:
			var c: Color = cs[k]
			img.set_pixel(k % n, k / n, Color(c.r, c.g, c.b, vs[k].y))
		_build_grass(img)
	else:
		_grass_task = WorkerThreadPool.add_task(func(): _grass_img = terrain_image())


## La hierba también crece en la ladera de la montaña (landmarks.gd): sube la altura del mapa de hierba.
func _grass_mountain(img: Image) -> void:
	var step := Terrain.S / TerrainMesh.SEG
	for L in Landmarks.list(_w):
		var o := float(L.out)
		var i0 := maxi(0, int((float(L.x) - o + Terrain.HALF) / step))
		var j0 := maxi(0, int((float(L.z) - o + Terrain.HALF) / step))
		var i1 := mini(TerrainMesh.SEG, int((float(L.x) + o + Terrain.HALF) / step) + 1)
		var j1 := mini(TerrainMesh.SEG, int((float(L.z) + o + Terrain.HALF) / step) + 1)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var x := -Terrain.HALF + i * step
				var z := -Terrain.HALF + j * step
				var c := img.get_pixel(i, j)
				if Landmarks.walk_floor(L, x, z) > -1e8:
					continue # el pueblo: su suelo es del modelo
				var h := Landmarks.skirt_h(L, x, z)
				if h > c.a:
					c.a = h
					img.set_pixel(i, j, c)


## 2026-12-10: la hierba y el resto de la cubierta del suelo son de ground_cover.gd (tonos naturales, matas, claros
## de tierra, flores silvestres, piedrecitas, plantas y helechos, viento con rachas). GRASS_SHADER y la brizna
## antigua quedan debajo como reserva (si ground_cover no pudiera construirse).
func _build_grass(img: Image) -> void:
	_grass_mountain(img)
	var tex := ImageTexture.create_from_image(img)
	if forest_tex == null:
		forest_tex = ImageTexture.create_from_image(GroundCover.forest_image(_w.trees if _w != null else []))
	_skin_forest()
	var tv := Callable()
	if Toon.active():
		tv = func(c: String) -> Shader: return toon_variant(c, 0.0)
	cover_mats = GroundCover.build(self, tex, forest_tex, tv, Town.R + Town.RIM + 0.5)
	if not cover_mats.is_empty():
		grass_mat = cover_mats[0]
		grass_mi = get_node("Hierba") as MultiMeshInstance3D
		return
	var seg := float(TerrainMesh.seg_n())
	var code := GRASS_SHADER.replace("%GR%", "%.1f" % GR).replace("%HALF%", "%.1f" % Terrain.HALF).replace("%S%", "%.1f" % Terrain.S)
	code = code.replace("%K1%", "%.5f" % (seg / (seg + 1))).replace("%K2%", "%.5f" % (0.5 / (seg + 1))).replace("%PL%", "%.1f" % (Town.R + Town.RIM + 0.5))
	var sh := Shader.new()
	sh.code = code
	grass_mat = ShaderMaterial.new()
	grass_mat.shader = toon_variant(code, 0.0) if Toon.active() else sh
	grass_mat.set_shader_parameter("uTerr", tex)
	# PlaneGeometry(.11,1,1,4) translated up, tapered and bent
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vtx := func(xs: float, y: float) -> Vector3: return Vector3(xs * 0.055 * (1 - y * 0.85), y, y * y * 0.18)
	for j in 4:
		var y0 := j / 4.0
		var y1 := (j + 1) / 4.0
		for q in [vtx.call(-1, y0), vtx.call(1, y0), vtx.call(1, y1), vtx.call(-1, y0), vtx.call(1, y1), vtx.call(-1, y1)]:
			st.set_normal(Vector3.UP)
			st.add_vertex(q)
	var blade := st.commit()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = blade
	mm.instance_count = GN
	var buf := PackedFloat32Array()
	buf.resize(GN * 16)
	var g := RandomNumberGenerator.new()
	g.seed = 424
	for i in GN:
		var o := i * 16
		buf[o] = 1; buf[o + 5] = 1; buf[o + 10] = 1
		buf[o + 12] = g.randf(); buf[o + 13] = g.randf(); buf[o + 14] = g.randf(); buf[o + 15] = g.randf()
	mm.buffer = buf
	grass_mi = MultiMeshInstance3D.new()
	grass_mi.multimesh = mm
	grass_mi.material_override = grass_mat
	grass_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grass_mi.custom_aabb = AABB(Vector3(-Terrain.HALF - 60, -20, -Terrain.HALF - 60), Vector3(Terrain.S + 120, 120, Terrain.S + 120))
	add_child(grass_mi)
	cover_mats = [grass_mat]


## El terreno pinta los claros de tierra y el suelo del bosque con el mismo ruido y el mismo mapa de bosque.
func _skin_forest() -> void:
	if forest_tex != null and Toon.active():
		TerrainMesh.anime_material().set_shader_parameter("forest_map", forest_tex)


func _exit_tree() -> void:
	if _grass_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_grass_task)
		_grass_task = -1


func _box(size: Vector3, pos: Vector3, ry: float, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.rotation.y = ry
	mi.material_override = m
	add_child(mi)
