## Minimapa circular del HUD (fantasía oscura): el mundo entero (640 m, terrain.gd) pintado una vez en una imagen
## de MAP_PX² (agua, plaza, pradera, desierto, tundra, roca y nieve con sombreado de relieve), en un hilo aparte y
## guardado en user:// para las siguientes partidas; se muestra recortado en círculo alrededor del jugador con el
## norte arriba. Encima: anillo dorado, la N, puntos cardinales, el santuario, guaridas (☠), aldea (⌂),
## campamentos descubiertos (⚔), marcas de mazmorra y la flecha del jugador según hacia dónde mira la cámara.
## No crea nodos mientras se juega: un TextureRect con shader y un dibujo propio que se rehace cada fotograma.
extends Control

const Terrain := preload("res://scripts/world/terrain.gd")
const JS := preload("res://scripts/core/jsmath.gd")

const MAP_PX := 256 # 2,5 m por píxel
const CACHE := "user://minimapa_v1.png"
## Metros de mundo del centro al borde del círculo.
@export var view_r := 95.0
const GOLD := Color("#e9c77a")
const GOLD_D := Color("#9a7a3e")

static var _tex: Texture2D = null # compartida: la imagen del mundo no cambia
static var _task := -1
static var _img: Image = null

var _map: TextureRect
var _over: Control
var _mat: ShaderMaterial
var _font: Font
## [[x, z, glifo, color]] de las marcas, puestas por update().
var _marks: Array = []
var _hd := 0.0 # rumbo de la cámara (0 = norte, horario)
var _night := 0.0

const SHADER := """
shader_type canvas_item;
uniform vec2 center = vec2(0.5);
uniform float span = 0.15;
uniform float night = 0.0;
uniform float ready = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	vec2 uv = center + p * span;
	vec3 c = texture(TEXTURE, clamp(uv, vec2(0.0), vec2(1.0))).rgb;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0 || ready < 0.5) c = vec3(0.08, 0.07, 0.16);
	// paleta de fantasía oscura: algo desaturado y teñido de azul-violeta, más oscuro de noche
	float l = dot(c, vec3(0.3, 0.55, 0.15));
	c = mix(c, vec3(l), 0.18) * vec3(0.86, 0.86, 1.04);
	c *= mix(1.0, 0.62, night);
	c = mix(c, vec3(0.16, 0.12, 0.32), 0.12 + 0.12 * night);
	c *= mix(1.0, 0.55, smoothstep(0.55, 1.0, r)); // viñeta hacia el anillo
	float a = 1.0 - smoothstep(0.975, 1.0, r);
	COLOR = vec4(c, a * 0.96);
}
"""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map = TextureRect.new()
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map.stretch_mode = TextureRect.STRETCH_SCALE
	_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	_mat.shader = sh
	_map.material = _mat
	_map.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_map)
	_over = Control.new() # anillo, marcas y flecha: encima del mapa
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.set_anchors_preset(Control.PRESET_FULL_RECT)
	_over.draw.connect(_draw_over)
	add_child(_over)
	# una textura blanca de 1 px hasta que el mapa esté listo (el shader pinta el fondo)
	var ph := Image.create(1, 1, false, Image.FORMAT_RGB8)
	_map.texture = ImageTexture.create_from_image(ph)
	_start_map()


func set_font(f: Font) -> void:
	_font = f


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _map != null:
		var m := 7.0 # el anillo dorado tapa el borde
		_map.position = Vector2(m, m)
		_map.size = size - Vector2(m, m) * 2.0


## Lanza (una vez por ejecución) la imagen del mundo: de la caché de user:// o calculada en un hilo.
static func _start_map() -> void:
	if _tex != null or _task >= 0:
		return
	if FileAccess.file_exists(CACHE):
		var im := Image.load_from_file(ProjectSettings.globalize_path(CACHE))
		if im != null and im.get_width() == MAP_PX:
			_tex = ImageTexture.create_from_image(im)
			return
	_task = WorkerThreadPool.add_task(_bake_map, false, "minimapa")


## Pinta el mundo (hilo aparte; terrain.gd es puro y sin estado).
static func _bake_map() -> void:
	var n := MAP_PX
	var step := Terrain.S / n
	var hs := PackedFloat32Array()
	hs.resize(n * n)
	for j in n:
		for i in n:
			hs[j * n + i] = Terrain.ground(-Terrain.HALF + (i + 0.5) * step, -Terrain.HALF + (j + 0.5) * step)
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for j in n:
		for i in n:
			var x := -Terrain.HALF + (i + 0.5) * step
			var z := -Terrain.HALF + (j + 0.5) * step
			var h: float = hs[j * n + i]
			var c := _color_at(x, z, h)
			# relieve: luz del noroeste
			var hx: float = hs[j * n + mini(i + 1, n - 1)] - hs[j * n + maxi(i - 1, 0)]
			var hz: float = hs[mini(j + 1, n - 1) * n + i] - hs[maxi(j - 1, 0) * n + i]
			var sh := clampf(1.0 - (hx + hz) * 0.045, 0.55, 1.35)
			if h >= 0.5:
				c = Color(c.r * sh, c.g * sh, c.b * sh)
			img.set_pixel(i, j, c)
	_img = img


static func _color_at(x: float, z: float, h: float) -> Color:
	var d := JS.hypot(x, z)
	if d < Terrain.PLAZA:
		return Color("#6a6290") if d < Terrain.PLAZA - 2.5 else Color("#c9a95a") # plaza del santuario y su borde
	if h < 0.5:
		return Color("#1d3f78").lerp(Color("#2f63a8"), clampf(h + 1.0, 0.0, 1.0)) # agua
	if h > 40.0:
		return Color("#e6ecf6")
	if h > 18.0:
		return Color("#6f6a7a").lerp(Color("#a8a2b4"), clampf((h - 18.0) / 22.0, 0.0, 1.0))
	var bi := Terrain.biome(x, z)
	if bi == "desierto":
		return Color("#b8955a").lerp(Color("#d8b878"), Terrain.fbm(x / 40.0, z / 40.0, 2))
	if bi == "tundra":
		return Color("#b8c6da").lerp(Color("#dce6f2"), Terrain.fbm(x / 40.0, z / 40.0, 2))
	if h < 1.4:
		return Color("#8a8a5a") # orilla
	return Color("#2c5a32").lerp(Color("#5a9a48"), Terrain.fbm(x / 34.0 + 11.0, z / 34.0 - 7.0, 3))


## Cada fotograma: centra el mapa en el jugador, recoge las marcas y rehace el dibujo.
func update(w) -> void:
	if _tex == null and _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		if _img != null:
			_tex = ImageTexture.create_from_image(_img)
			_img.save_png(CACHE)
			_img = null
	var m := 7.0 # el anillo dorado tapa el borde del mapa
	if _map.size != size - Vector2(m, m) * 2.0:
		_map.position = Vector2(m, m)
		_map.size = size - Vector2(m, m) * 2.0
	if _tex != null and _map.texture != _tex:
		_map.texture = _tex
	var P = w.P
	_mat.set_shader_parameter("ready", 1.0 if _tex != null else 0.0)
	_mat.set_shader_parameter("center", Vector2((P.pos.x + Terrain.HALF) / Terrain.S, (P.pos.z + Terrain.HALF) / Terrain.S))
	_mat.set_shader_parameter("span", view_r / Terrain.S)
	_night = move_toward(_night, 1.0 if w.is_night() else 0.0, 0.02)
	_mat.set_shader_parameter("night", _night)
	_hd = atan2(sin(P.yaw), -cos(P.yaw))
	_marks.clear()
	_marks.append([0.0, 0.0, "✦", Color("#c9a0ff")]) # santuario
	for L in w.lairs:
		_marks.append([float(L.x), float(L.z), "☠", Color("#ff6a5a")])
	if w.village != null:
		_marks.append([float(w.village.x), float(w.village.z), "⌂", Color("#ffe08a")])
	for c in w.camps:
		if c.get("found", false):
			_marks.append([float(c.x), float(c.z), "⚔", Color("#9adf3a")])
	_dn += 1
	if _dn % 10 == 1:
		_dmarks = load("res://scripts/sim/dungeon_sim.gd").marks(w)
	for dm in _dmarks:
		_marks.append([float(dm[0]), float(dm[1]), String(dm[2]), Color(String(dm[3]))])
	_px = P.pos.x
	_pz = P.pos.z
	_over.queue_redraw()


var _px := 0.0
var _pz := 0.0
var _dn := 0
var _dmarks: Array = []


func _draw_over() -> void:
	var c := size * 0.5
	var R := minf(size.x, size.y) * 0.5
	var Ri := R - 7.0
	# anillo: sombra, banda oscura, dos filetes dorados
	_over.draw_circle(c, R + 2.0, Color(0, 0, 0, 0.35), false, 4.0, true)
	_over.draw_arc(c, R - 3.5, 0, TAU, 96, Color(0.07, 0.05, 0.15, 0.95), 7.0, true)
	_over.draw_arc(c, R - 0.5, 0, TAU, 96, GOLD, 1.6, true)
	_over.draw_arc(c, R - 6.5, 0, TAU, 96, Color(GOLD, 0.7), 1.0, true)
	# puntos cardinales: rombos dorados en E, S, O y la N arriba
	for k in 4:
		var a := -PI / 2 + k * PI / 2
		var p := c + Vector2(cos(a), sin(a)) * (R - 3.5)
		if k == 0:
			continue
		_diamond(p, 4.0, GOLD)
	var np := c + Vector2(0, -(R - 3.5))
	_diamond(np, 11.0, Color(0.07, 0.05, 0.15, 1.0))
	_diamond(np, 11.0, GOLD, false)
	if _font != null:
		var ts := _font.get_string_size("N", HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
		_over.draw_string(_font, np + Vector2(-ts.x * 0.5, ts.y * 0.32), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, GOLD)
	# marcas: dentro del círculo a escala; fuera, pegadas al borde y más tenues
	var k := Ri / view_r
	for m in _marks:
		var v := Vector2(float(m[0]) - _px, float(m[1]) - _pz) * k
		if v.length() > Ri * 2.2: # lejos: lo indica la brújula de arriba
			continue
		var out := v.length() > Ri - 10.0
		if out:
			v = v.normalized() * (Ri - 10.0)
		_mark(c + v, String(m[2]), Color(m[3]) * Color(1, 1, 1, 0.55 if out else 1.0))
	# jugador: flecha dorada con contorno oscuro hacia donde mira la cámara
	var f := Vector2(sin(_hd), -cos(_hd))
	var s := Vector2(-f.y, f.x)
	var tip := c + f * 9.0
	var pts := PackedVector2Array([tip, c - f * 6.0 + s * 6.5, c - f * 3.0, c - f * 6.0 - s * 6.5])
	_over.draw_colored_polygon(pts, Color("#fff2c4"))
	pts.append(tip)
	_over.draw_polyline(pts, Color(0.1, 0.06, 0.2, 0.95), 1.4, true)


func _diamond(p: Vector2, r: float, col: Color, fill: bool = true) -> void:
	var pts := PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)])
	if fill:
		_over.draw_colored_polygon(pts, col)
	else:
		pts.append(pts[0])
		_over.draw_polyline(pts, col, 1.2, true)


func _mark(p: Vector2, g: String, col: Color) -> void:
	if _font == null:
		_over.draw_circle(p, 3.0, col)
		return
	var fs := 13
	var ts := _font.get_string_size(g, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var o := p + Vector2(-ts.x * 0.5, ts.y * 0.3)
	_over.draw_string_outline(_font, o, g, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(0.05, 0.03, 0.1, 0.9))
	_over.draw_string(_font, o, g, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
