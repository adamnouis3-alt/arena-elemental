## Luciérnagas del valle: de noche, puntos de luz verde amarillenta que flotan y se encienden a ratos cerca del agua y
## en los prados, alrededor del jugador (hasta RADIUS m). Cada celda de CELL m decide con su propio hash si tiene
## luciérnagas, así que se quedan en su sitio al moverte. Solo vista; sin w.rnd. La crea valley_night.gd.
extends Node3D

const Land := preload("res://landscape/valley_data.gd")
const CELL := 6.0
const RADIUS := 38.0
const MAX := 360
const COL := Color(0.75, 1.0, 0.35)

var main
var mm: MultiMesh
var mat: StandardMaterial3D
var cells := {} # Vector2i -> Array[Vector4] (x, z, y del suelo, fase)
var t := 0.0
var k := 0.0 # noche suavizada

static func _h(i: int, j: int, s: int) -> float:
	var n := (i * 73856093) ^ (j * 19349663) ^ (s * 83492791)
	n = (n ^ (n >> 13)) * 1274126177
	return float((n ^ (n >> 16)) & 0xffff) / 65535.0

func _ready() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(0.3, 0.3)
	# punto suave: material estándar con billboard (un shader propio con MODELVIEW no se dibujaba en Compatibility)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.18, Color(1, 1, 1, 0.9))
	g.add_point(0.45, Color(1, 1, 1, 0.18))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = tex
	mat.vertex_color_use_as_albedo = true
	mat.disable_fog = true
	mat.no_depth_test = false
	q.material = mat
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = q
	mm.instance_count = MAX
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-2000, -200, -2000), Vector3(4000, 800, 4000)) # se mueven cada fotograma: sin recorte
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 80.0
	mi.set_meta("no_toon", true)
	add_child(mi)

## Luciérnagas de una celda: muchas junto al agua, algunas en prados llanos, ninguna en roca, nieve o caminos.
func _cell(c: Vector2i) -> Array:
	if cells.has(c): return cells[c]
	var out: Array = []
	var cx := (c.x + 0.5) * CELL
	var cz := (c.y + 0.5) * CELL
	if absf(cx) < Land.HALF_X - 4.0 and absf(cz) < Land.HALF_Z - 4.0:
		var g := Land.ground(cx, cz)
		var near_water := false
		for o in [Vector2(5, 0), Vector2(-5, 0), Vector2(0, 5), Vector2(0, -5), Vector2(9, 9), Vector2(-9, -9)]:
			if Land.ground(cx + o.x, cz + o.y) < Land.WATER_LEVEL + 0.2: near_water = true
		var flat := absf(Land.ground(cx + 2.0, cz) - g) < 0.9 and absf(Land.ground(cx, cz + 2.0) - g) < 0.9
		var dry := g > Land.WATER_LEVEL + 0.25 and g < 70.0 and Land.raw(cx, cz, 1) < 0.1
		var p := (0.75 if near_water else 0.16) if (flat and dry) else 0.0
		var n := 0
		if _h(c.x, c.y, 1) < p: n = 1 + int(_h(c.x, c.y, 2) * (4.0 if near_water else 2.0))
		for i in n:
			var x := cx + (_h(c.x, c.y, 10 + i) - 0.5) * CELL
			var z := cz + (_h(c.x, c.y, 20 + i) - 0.5) * CELL
			out.append(Vector4(x, z, Land.ground(x, z), _h(c.x, c.y, 30 + i) * 100.0))
	cells[c] = out
	if cells.size() > 2400: cells.clear()
	return out

func _process(dt: float) -> void:
	t += dt
	if main == null or main.world == null: return
	var target: float = load("res://landscape/valley_night.gd").night_k(main.world)
	k = move_toward(k, smoothstep(0.55, 0.9, target), dt * 0.25)
	if k <= 0.001 or not visible:
		mm.visible_instance_count = 0
		return
	var p: Vector3 = main.cam.global_position if main.cam != null else main.world.P.pos
	var ci := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	var r := int(ceil(RADIUS / CELL))
	var n := 0
	for i in range(-r, r + 1):
		for j in range(-r, r + 1):
			for f in _cell(ci + Vector2i(i, j)):
				if n >= MAX: break
				var ph: float = f.w
				var x: float = f.x + sin(t * 0.31 + ph) * 1.6 + sin(t * 0.83 + ph * 2.1) * 0.5
				var z: float = f.y + cos(t * 0.27 + ph * 1.3) * 1.6 + cos(t * 0.71 + ph) * 0.5
				var y: float = f.z + 0.7 + 0.6 * sin(t * 0.45 + ph * 0.7) + 0.25 * sin(t * 1.9 + ph)
				var d := Vector2(x - p.x, z - p.z).length()
				if d > RADIUS: continue
				# se encienden a ratos: pulso de ~1 s en un ciclo de 3–6 s
				var cyc := fmod(t + ph * 7.0, 3.0 + fmod(ph, 3.0))
				var lit := (0.18 + 0.82 * smoothstep(0.0, 0.25, cyc) * (1.0 - smoothstep(0.6, 1.4, cyc))) * (1.0 - smoothstep(RADIUS * 0.7, RADIUS, d))
				mm.set_instance_transform(n, Transform3D(Basis(), Vector3(x, y, z)))
				var b := lit * k * 2.2 # >1 para que el brillo (glow) lo recoja
				mm.set_instance_color(n, Color(COL.r * b, COL.g * b, COL.b * b, 1.0))
				n += 1
	mm.visible_instance_count = n
