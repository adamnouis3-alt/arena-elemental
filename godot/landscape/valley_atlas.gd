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

static func under_y(x: float, z: float) -> float:
	return rim_y(x, z) - belly(x, z)

func _rock_mesh() -> ArrayMesh:
	var nx := int(Land.HALF_X * 2.0 / CELL)
	var nz := int(Land.HALF_Z * 2.0 / CELL)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vtx := func(i: int, j: int) -> void:
		var x := -Land.HALF_X + i * CELL
		var z := -Land.HALF_Z + j * CELL
		var y: float
		if i == 0 or j == 0 or i == nx or j == nz:
			y = Land.ground(clampf(x, -Land.HALF_X + 0.05, Land.HALF_X - 0.05), clampf(z, -Land.HALF_Z + 0.05, Land.HALF_Z - 0.05)) - 0.3
		else:
			y = under_y(x, z)
		st.set_uv(Vector2(rim_y(x, z) - y, 0.0))
		st.add_vertex(Vector3(x, y, z))
	for i in nx:
		for j in nz:
			# mirando hacia abajo
			vtx.call(i, j); vtx.call(i + 1, j); vtx.call(i + 1, j + 1)
			vtx.call(i, j); vtx.call(i + 1, j + 1); vtx.call(i, j + 1)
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
	rock.mesh = _rock_mesh()
	rock.material_override = rock_mat
	rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rock.extra_cull_margin = 64.0
	add_child(rock)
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
	for m in glow_mats: m.emission_energy_multiplier = (0.6 + 1.6 * night) * pulse
