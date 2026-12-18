## El gólem titán que sostiene el Valle (planta 1, abajo del todo de la torre de plantas): bajo la tierra
## cuelga una panza de roca, como una isla flotante, y debajo el gólem de La Puerta (assets/golem) a escala de
## montaña la carga con la nuca y los hombros y la sujeta con los puños cerca de los bordes de poniente y
## levante. Se ve asomándose por los bordes del valle, volando o desde lejos. Solo vista: sin choques ni
## simulación, no proyecta sombras y no toca la generación del mundo. Se quita con --sin-titan.
extends Node3D

const Land := preload("res://landscape/valley_data.gd")
const Gate := preload("res://landscape/valley_portal.gd")
const Weather := preload("res://scripts/sim/weather.gd")
const ROCK_SH := preload("res://landscape/valley_atlas_rock.gdshader")

const SCALE := 340.0 # el GLB mide 2,65 m: unos 900 m de gólem
const CELL := 20.0 # rejilla de la panza de roca
const BELLY := 230.0 # lo que cuelga la roca en el centro
const FIST_X := 1.95 # puños en el GLB (x), a ±663 m del centro
const FIST_Z := -0.15
const SPINE := -0.22 # espalda echada adelante
const HEAD := -0.6 # cabeza agachada: carga con la nuca
const COL := Color(0.48, 0.84, 1.0)

var w
var rock_mat: ShaderMaterial
var glow_mats: Array = []
var t := 0.0

static func enabled() -> bool:
	return not OS.get_cmdline_user_args().has("--sin-titan")

static func install(main_node, world):
	if not enabled() or not load("res://scripts/world/terrain.gd").valley: return null
	var g = load("res://landscape/valley_atlas.gd").new()
	g.name = "TitanDelValle"
	g.w = world
	main_node.add_child(g)
	g._build()
	return g

## Altura del borde del valle más cercano a (x, z) (la panza se cose ahí con el terreno).
static func rim_y(x: float, z: float) -> float:
	var hx := Land.HALF_X - 0.05
	var hz := Land.HALF_Z - 0.05
	var dx := hx - absf(x)
	var dz := hz - absf(z)
	if dx < dz: return Land.ground(signf(x) * hx, clampf(z, -hz, hz))
	return Land.ground(clampf(x, -hx, hx), signf(z) * hz)

## Ruido suave determinista (sin w.rnd).
static func _n2(x: float, z: float) -> float:
	var s := sin(x * 0.0123 + 1.7) * cos(z * 0.0151 - 0.4) + 0.5 * sin(x * 0.031 + z * 0.027 + 2.1) + 0.25 * sin(x * 0.071 - z * 0.063)
	return s / 1.75

## Cuánto cuelga la roca bajo el borde en (x, z): poco en los bordes, mucho en el centro, con crestas colgantes.
static func belly(x: float, z: float) -> float:
	var e := minf(Land.HALF_X - absf(x), Land.HALF_Z - absf(z))
	var k := pow(clampf(e / 700.0, 0.0, 1.0), 0.7)
	var ridges := absf(_n2(x * 1.3, z * 1.3)) * 70.0 + _n2(x * 3.1 + 40.0, z * 3.1) * 18.0
	return 6.0 + BELLY * k + ridges * minf(k * 3.0, 1.0)

## Suelo más bajo alrededor de (x, z): la roca cuelga desde ahí, así el fondo del valle nunca asoma por debajo.
static func low_y(x: float, z: float) -> float:
	var hx := Land.HALF_X - 0.05
	var hz := Land.HALF_Z - 0.05
	var lo := INF
	for o in [Vector2.ZERO, Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1), Vector2(0.7, 0.7), Vector2(-0.7, 0.7), Vector2(0.7, -0.7), Vector2(-0.7, -0.7)]:
		lo = minf(lo, Land.ground(clampf(x + o.x * CELL * 1.5, -hx, hx), clampf(z + o.y * CELL * 1.5, -hz, hz)))
	return minf(lo, Land.WATER_LEVEL - 3.0)

static func under_y(x: float, z: float) -> float:
	return low_y(x, z) - belly(x, z)

## Mar de levante (valley_coast.gd build_water): x 800…2540, z ±2010, a la altura del agua (y = 0).
const SEA_X0 := 800.0
const SEA_X1 := 2540.0
const SEA_Z := 2010.0
const SEA_CELL := 60.0

## Cuánto cuelga la roca bajo el mar: poco en sus bordes libres, más hacia dentro (pegado a la isla, sin borde).
static func sea_belly(x: float, z: float) -> float:
	var e := minf(SEA_X1 - x, SEA_Z - absf(z))
	if absf(z) > Land.HALF_Z: e = minf(e, x - SEA_X0)
	var k := pow(clampf(e / 600.0, 0.0, 1.0), 0.7)
	return 20.0 + 150.0 * k + (absf(_n2(x * 0.8, z * 0.8)) * 50.0 + _n2(x * 2.3, z * 2.3 + 90.0) * 12.0) * minf(k * 3.0, 1.0)

## Rejilla de la cara de abajo: top(x, z) en el borde (cosida con lo de arriba), top - deep(x, z) dentro.
## Mira hacia abajo, que es desde donde se ve.
func _rock_mesh(x0: float, x1: float, z0: float, z1: float, cell: float, top: Callable, deep: Callable) -> ArrayMesh:
	var nx := int(ceil((x1 - x0) / cell))
	var nz := int(ceil((z1 - z0) / cell))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vtx := func(i: int, j: int) -> void:
		var x := lerpf(x0, x1, float(i) / nx)
		var z := lerpf(z0, z1, float(j) / nz)
		var edge := i == 0 or j == 0 or i == nx or j == nz
		var d: float = 0.3 if edge else float(deep.call(x, z))
		st.set_uv(Vector2(d, 0.0))
		st.add_vertex(Vector3(x, float(top.call(x, z)) - d, z))
	for i in nx:
		for j in nz:
			vtx.call(i, j); vtx.call(i + 1, j + 1); vtx.call(i + 1, j)
			vtx.call(i, j); vtx.call(i, j + 1); vtx.call(i + 1, j + 1)
	st.generate_normals()
	st.index()
	return st.commit()

func _build() -> void:
	rock_mat = ShaderMaterial.new()
	rock_mat.shader = ROCK_SH
	rock_mat.set_shader_parameter("alb", load("res://landscape/assets/cliff.jpg"))
	rock_mat.set_shader_parameter("glow", COL)
	var rock := MeshInstance3D.new()
	rock.name = "PanzaDeRoca"
	var hx := Land.HALF_X - 0.05
	var hz := Land.HALF_Z - 0.05
	rock.mesh = _rock_mesh(-Land.HALF_X, Land.HALF_X, -Land.HALF_Z, Land.HALF_Z, CELL,
		func(x: float, z: float) -> float: return Land.ground(clampf(x, -hx, hx), clampf(z, -hz, hz)) if absf(x) >= hx or absf(z) >= hz else low_y(x, z),
		func(x: float, z: float) -> float: return belly(x, z))
	rock.material_override = rock_mat
	rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rock.extra_cull_margin = 64.0
	add_child(rock)
	if load("res://landscape/valley_coast.gd").enabled(): # el mar de levante también tiene fondo
		var sea := MeshInstance3D.new()
		sea.name = "PanzaDelMar"
		sea.mesh = _rock_mesh(SEA_X0, SEA_X1, -SEA_Z, SEA_Z, SEA_CELL, func(_x: float, _z: float) -> float: return -0.6,
			func(x: float, z: float) -> float: return sea_belly(x, z))
		sea.material_override = rock_mat
		sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sea.extra_cull_margin = 64.0
		add_child(sea)
	_titan()

func _titan() -> void:
	if not ResourceLoader.exists("res://assets/golem/golem.glb"): return
	var rig := (load("res://assets/golem/golem.glb") as PackedScene).instantiate() as Node3D
	var ap := rig.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap: ap.queue_free()
	var sk := rig.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	# (se posa ya dentro del árbol: al entrar, el esqueleto vuelve al reposo)
	var holder := Node3D.new()
	holder.name = "Titan"
	holder.scale = Vector3.ONE * SCALE
	add_child(holder)
	rig.rotation.y = PI
	holder.add_child(rig)
	# la nuca toca la roca del centro: de ahí sale la altura de los pies (cabeza agachada, espalda adelante)
	Gate.atlas_pose(sk, {}, 0.6, SPINE, HEAD)
	var hp := sk.get_bone_global_pose(sk.find_bone("head")).origin
	var head_top := hp.y + 0.42
	var base_y := under_y(0.0, -hp.z * SCALE) - head_top * SCALE + 14.0
	# puños: donde la roca queda sobre ellos, a cada lado (GLB mira a -Z; girado PI, x del GLB = -x del mundo)
	var hands := {}
	var fists: Array = []
	for sd in [["L", -1.0], ["R", 1.0]]:
		var wx: float = -float(sd[1]) * FIST_X * SCALE
		var wz := -FIST_Z * SCALE
		var wy := under_y(wx, wz) - 0.28 * SCALE # el puño queda justo debajo
		hands[sd[0]] = Vector3(float(sd[1]) * FIST_X, (wy - base_y) / SCALE, FIST_Z)
		fists.append(Vector3(wx, wy + 0.28 * SCALE, wz))
	rock_mat.set_shader_parameter("fist_l", fists[0])
	rock_mat.set_shader_parameter("fist_r", fists[1])
	Gate.atlas_pose(sk, hands, 0.6, SPINE, HEAD)
	holder.position = Vector3(0.0, base_y, 0.0)
	for mi in rig.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		m3.set_meta("no_toon", true)
		m3.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m3.extra_cull_margin = 4.0
		for si in m3.mesh.get_surface_count():
			var src := m3.get_active_material(si) as StandardMaterial3D
			if src == null: continue
			var m := src.duplicate() as StandardMaterial3D
			m.emission = COL
			m.albedo_color = m.albedo_color * Color(0.72, 0.72, 0.76) # a la sombra de la tierra que carga
			if String(src.resource_name) == "golem_glow": m.albedo_color = COL
			glow_mats.append(m)
			m3.set_surface_override_material(si, m)
	print("TITAN_VALLE base_y=", snappedf(base_y, 0.1), " puños=", fists)

func _process(dt: float) -> void:
	t += dt
	var night := 1.0
	if w != null: night = 1.0 - float(Weather.sky(w).day)
	var pulse := 0.8 + 0.2 * sin(t * 0.35)
	rock_mat.set_shader_parameter("power", (0.5 + 0.9 * night) * pulse)
	rock_mat.set_shader_parameter("light", 1.0 - 0.7 * night)
	for m in glow_mats: m.emission_energy_multiplier = (0.6 + 1.6 * night) * pulse
