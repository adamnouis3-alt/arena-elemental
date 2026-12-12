## Casas de la ciudad de inicio (fase 2), lo que se ve: casas de entramado de 2-3 pisos con planta baja de piedra o
## revoque, voladizo, tejado a dos aguas de pizarra o teja, chimenea, ventanas con cuarterones que se encienden de
## noche, jardineras en los balcones, tiendas con toldo de rayas y letrero colgante, la calle en anillo y los puestos de
## mercado a la entrada de los caminos. Disposición en scripts/world/town.gd (houses, stalls, lane_arcs).
## Todo se une en pocas mallas por cuadrante (piedra, revoque y madera, tejado, cristal, toldos), sin texturas externas.
extends Node3D

const Terrain := preload("res://scripts/world/terrain.gd")
const Town := preload("res://scripts/world/town.gd")
const Toon := preload("res://scripts/game/toon_kit.gd")
const Props := preload("res://scripts/game/world_props.gd")

const STORY0 := 3.0 # planta baja
const STORY := 2.7 # pisos de arriba
const PLASTER := [Color("#e9dfc9"), Color("#efe7d6"), Color("#e2cfa6"), Color("#d9d3c4"), Color("#e8d8b8")]
const TIMBER := [Color("#4a3322"), Color("#3a2a1e"), Color("#5a3c26")]
const ROOFS := [Color("#4d5668"), Color("#424a5a"), Color("#59617a"), Color("#8c4c3a"), Color("#6e4a3a")]
const STONE := Color("#8f877b")
const AWNINGS := [[Color("#b8423a"), Color("#efe6d2")], [Color("#2f4f86"), Color("#efe6d2")], [Color("#3d6b3a"), Color("#e9dcb8")], [Color("#b8862e"), Color("#5a2e24")]]

## Paredes y madera: color de vértice con grano suave según UV (metros).
const BODY_SHADER := """
shader_type spatial;
render_mode cull_back;
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	float g = n2(UV * 1.3) * 0.6 + n2(UV * 6.0) * 0.4;
	ALBEDO = COLOR.rgb * mix(0.9, 1.06, g);
	ROUGHNESS = 0.92;
}
"""

## Piedra: sillares en hiladas (UV en metros sobre cada cara).
const STONE_SHADER := """
shader_type spatial;
render_mode cull_back;
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec2 q = UV / vec2(0.78, 0.36);
	q.x += mod(floor(q.y), 2.0) * 0.5 + h21(vec2(floor(q.y), 1.0)) * 0.3;
	vec2 f = fract(q);
	vec2 id = floor(q);
	float e = min(min(f.x, 1.0 - f.x) * 0.78, min(f.y, 1.0 - f.y) * 0.36);
	vec3 c = COLOR.rgb * mix(0.82, 1.12, h21(id)) * mix(vec3(1.03, 1.0, 0.95), vec3(0.95, 0.99, 1.04), h21(id + 3.0));
	c = mix(c * 0.84, c, smoothstep(0.02, 0.09, e));
	c = mix(c, vec3(0.27, 0.25, 0.23), 1.0 - smoothstep(0.012, 0.03, e));
	ALBEDO = c;
	ROUGHNESS = 0.95;
}
"""

## Tejado: pizarras o tejas en hileras escalonadas (UV: x a lo largo del alero, y bajando por el faldón).
const ROOF_SHADER := """
shader_type spatial;
render_mode cull_disabled;
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec2 q = UV / vec2(0.42, 0.3);
	q.x += mod(floor(q.y), 2.0) * 0.5;
	vec2 f = fract(q);
	vec2 id = floor(q);
	vec3 c = COLOR.rgb * mix(0.84, 1.12, h21(id));
	c *= mix(0.72, 1.0, smoothstep(0.0, 0.35, f.y)); // sombra bajo la hilada de arriba
	c = mix(c * 0.7, c, smoothstep(0.0, 0.06, min(f.x, 1.0 - f.x)));
	c = mix(c, c * vec3(0.8, 0.95, 0.7), smoothstep(0.75, 1.0, h21(id + 9.0)) * 0.35); // liquen
	ALBEDO = c;
	ROUGHNESS = 0.8;
}
"""

## Ventanas: cuarterones; de día oscuras con reflejo del cielo, de noche luz cálida (COLOR.r = encendida si > 0,35).
const GLASS_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform float night = 0.0;
void fragment() {
	vec2 uv = UV;
	float bar = step(abs(uv.x - 0.5), 0.035) + step(abs(uv.y - 0.55), 0.03);
	float frame = 1.0 - step(0.06, min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y)));
	float m = clamp(bar + frame, 0.0, 1.0);
	vec3 day = mix(vec3(0.12, 0.16, 0.22), vec3(0.42, 0.52, 0.62), smoothstep(0.2, 1.0, uv.y + uv.x * 0.3));
	float lit = step(0.35, COLOR.r) * night;
	vec3 warm = vec3(1.0, 0.7, 0.35) * mix(0.8, 1.0, COLOR.g);
	ALBEDO = mix(mix(day, warm * 0.6, lit), vec3(0.22, 0.16, 0.11), m);
	EMISSION = warm * lit * (1.0 - m) * 1.6;
	ROUGHNESS = mix(0.15, 0.9, m);
}
"""

## Calle en anillo: los mismos adoquines que los caminos (town_plaza.gd mode 1), con el borde irregular.
const LANE_SHADER := """
shader_type spatial;
render_mode cull_disabled;
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
uniform float width = 3.4;
void fragment() {
	vec2 q = UV / vec2(0.62, 0.5);
	q.x += mod(floor(q.y), 2.0) * 0.5;
	vec2 f = fract(q);
	float e = min(min(f.x, 1.0 - f.x) * 0.62, min(f.y, 1.0 - f.y) * 0.5);
	float edge = abs(UV.x - width * 0.5) - (width * 0.5 - 0.1 - n2(vec2(UV.y * 0.9, 3.0)) * 0.7);
	if (edge > 0.0 && h21(floor(q)) > 0.25) discard;
	vec3 c = vec3(0.46, 0.43, 0.39) * mix(0.84, 1.12, h21(floor(q) + 7.0));
	c = mix(c * 0.86, c, smoothstep(0.04, 0.16, e));
	c = mix(c, vec3(0.24, 0.3, 0.15), 1.0 - smoothstep(0.018, 0.045, e));
	ALBEDO = c;
	ROUGHNESS = 0.9;
}
"""

var glass_mats: Array = []
var stats := {}


## Acumula triángulos de un canal (piedra, cuerpo, tejado, cristal...) con color y UV por vértice.
class Buf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()

	func tri(a: Vector3, b: Vector3, d: Vector3, ua: Vector2, ub: Vector2, ud: Vector2, col: Color) -> void:
		var nn := (b - a).cross(d - a).normalized()
		for p in [[a, ua], [b, ub], [d, ud]]:
			v.append(p[0])
			n.append(nn)
			c.append(col)
			uv.append(p[1])

	## Cuadrilátero a, b, c, d (en sentido antihorario visto desde fuera) con UV propias.
	func quad(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2, col: Color) -> void:
		tri(a, cc, b, ua, uc, ub, col)
		tri(a, d, cc, ua, ud, uc, col)

	## Caja transformada; UV en metros sobre cada cara.
	func box(xf: Transform3D, size: Vector3, col: Color, faces: int = 63) -> void:
		var h := size * 0.5
		var F := [[Vector3.RIGHT, Vector3.BACK, Vector3.UP], [Vector3.LEFT, Vector3.FORWARD, Vector3.UP],
			[Vector3.UP, Vector3.RIGHT, Vector3.BACK], [Vector3.DOWN, Vector3.RIGHT, Vector3.FORWARD],
			[Vector3.BACK, Vector3.LEFT, Vector3.UP], [Vector3.FORWARD, Vector3.RIGHT, Vector3.UP]]
		for i in 6:
			if (faces >> i) & 1 == 0:
				continue
			var nn: Vector3 = F[i][0]
			var t: Vector3 = F[i][1]
			var b: Vector3 = F[i][2]
			var ext_t := absf(t.dot(h))
			var ext_b := absf(b.dot(h))
			var o := nn * absf(nn.dot(h))
			var p := [o - t * ext_t - b * ext_b, o + t * ext_t - b * ext_b, o + t * ext_t + b * ext_b, o - t * ext_t + b * ext_b]
			var u := [Vector2(0, 0), Vector2(ext_t * 2, 0), Vector2(ext_t * 2, ext_b * 2), Vector2(0, ext_b * 2)]
			# orden: queremos la normal hacia fuera
			var a3: Vector3 = xf * p[0]
			var b3: Vector3 = xf * p[1]
			var c3: Vector3 = xf * p[2]
			var d3: Vector3 = xf * p[3]
			if (b3 - a3).cross(c3 - a3).dot(xf.basis * nn) > 0.0:
				quad(a3, d3, c3, b3, u[0], u[3], u[2], u[1], col)
			else:
				quad(a3, b3, c3, d3, u[0], u[1], u[2], u[3], col)

	func mesh() -> ArrayMesh:
		var m := ArrayMesh.new()
		if v.is_empty():
			return m
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_TEX_UV] = uv
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return m


static func _shader_mat(code: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	if Toon.active():
		m.shader = Props.toon_variant(code, 0.0)
	else:
		var s := Shader.new()
		s.code = code
		m.shader = s
	return m


func build(w) -> void:
	var hs: Array = w.get_meta("town_houses") if w != null and w.has_meta("town_houses") else Town.houses(w)
	var chunks := {} # cuadrante -> {stone, body, roof, glass, cloth, flower}
	for h in hs:
		var q := int(h.x > 0) + 2 * int(h.z > 0)
		if not chunks.has(q):
			chunks[q] = {"stone": Buf.new(), "body": Buf.new(), "roof": Buf.new(), "glass": Buf.new(), "flower": Buf.new()}
		_house(h, chunks[q])
	var stall_buf := {"stone": Buf.new(), "body": Buf.new(), "roof": Buf.new(), "glass": Buf.new(), "flower": Buf.new()}
	for st in Town.stalls():
		_stall(st, stall_buf)
	chunks[9] = stall_buf
	var mats := {"stone": _shader_mat(STONE_SHADER), "body": _shader_mat(BODY_SHADER), "roof": _shader_mat(ROOF_SHADER),
		"glass": _shader_mat(GLASS_SHADER), "flower": _shader_mat(BODY_SHADER)}
	glass_mats.append(mats.glass)
	for q in chunks:
		for k in chunks[q]:
			var b: Buf = chunks[q][k]
			if b.v.is_empty():
				continue
			var mi := MeshInstance3D.new()
			mi.name = "Casas_%s_%d" % [k, q]
			mi.mesh = b.mesh()
			mi.material_override = mats[k]
			if k == "glass" or k == "flower":
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
	_lane()
	stats.houses = hs.size()
	stats.stalls = Town.stalls().size()


## ---------------------------------------------------------------- una casa
func _house(h: Dictionary, B: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(h.v)
	var W: float = h.w
	var D: float = h.d
	var fl: int = h.fl
	var base := Transform3D(Basis(Vector3.UP, h.yaw), Vector3(h.x, h.y, h.z))
	var plaster: Color = PLASTER[rng.randi() % PLASTER.size()]
	var timber: Color = TIMBER[rng.randi() % TIMBER.size()]
	var roof_c: Color = ROOFS[rng.randi() % ROOFS.size()]
	var stone_c := STONE.lerp(Color("#a39a88"), rng.randf())
	var stone_ground := rng.randf() < 0.6
	var jetty := 0.28 if rng.randf() < 0.65 else 0.0
	var ridge_x := rng.randf() < 0.6 or W > 7.2 # cumbrera paralela al frente
	var pitch := rng.randf_range(0.75, 1.0) # alto / medio ancho
	var stone: Buf = B.stone
	var body: Buf = B.body
	var roof: Buf = B.roof
	var glass: Buf = B.glass
	# zócalo hasta el terreno
	var drop: float = h.y - h.lo + 0.3
	stone.box(base * Transform3D(Basis(), Vector3(0, -drop * 0.5 + 0.02, 0)), Vector3(W + 0.36, drop + 0.04, D + 0.36), stone_c.darkened(0.08))
	# planta baja
	(stone if stone_ground else body).box(base * Transform3D(Basis(), Vector3(0, STORY0 * 0.5, 0)), Vector3(W, STORY0, D), stone_c if stone_ground else plaster)
	var y := STORY0
	var ww := W
	var dd := D
	for f in fl - 1:
		ww = W + (f + 1) * jetty * 0.0 + jetty * 2.0 * 0.5
		dd = D + jetty * 2.0
		body.box(base * Transform3D(Basis(), Vector3(0, y + STORY * 0.5, 0)), Vector3(ww, STORY, dd), plaster)
		body.box(base * Transform3D(Basis(), Vector3(0, y + 0.08, 0)), Vector3(ww + 0.12, 0.2, dd + 0.12), timber) # viga del forjado
		_frame(body, base, ww, dd, y, STORY, timber, rng)
		y += STORY
	if not stone_ground:
		_frame(body, base, W, D, 0.0, STORY0, timber, rng)
	body.box(base * Transform3D(Basis(), Vector3(0, y - 0.06, 0)), Vector3(ww + 0.14, 0.18, dd + 0.14), timber) # alero
	_roof(roof, body, base, ww, dd, y, pitch, ridge_x, roof_c, plaster, timber)
	# chimenea
	var cx := (ww * 0.5 - 0.6) * (1.0 if rng.randf() < 0.5 else -1.0)
	var top := y + (dd * 0.5 if ridge_x else ww * 0.5) * pitch + 0.9
	stone.box(base * Transform3D(Basis(), Vector3(cx, (y + top) * 0.5, -dd * 0.15)), Vector3(0.6, top - y, 0.6), stone_c)
	body.box(base * Transform3D(Basis(), Vector3(cx, top + 0.06, -dd * 0.15)), Vector3(0.74, 0.12, 0.74), Color("#3a3634"))
	# puerta y escalones
	var door_x := 0.0 if rng.randf() < 0.4 else rng.randf_range(-W * 0.28, W * 0.28)
	var dz := D * 0.5
	body.box(base * Transform3D(Basis(), Vector3(door_x, 1.08, dz + 0.04)), Vector3(1.12, 2.16, 0.1), timber.darkened(0.2))
	body.box(base * Transform3D(Basis(), Vector3(door_x, 1.12, dz + 0.07)), Vector3(0.98, 2.0, 0.06), Color("#6e4a2c").lerp(Color("#4a5a3a"), rng.randf() * 0.5))
	body.box(base * Transform3D(Basis(), Vector3(door_x + 0.32, 1.05, dz + 0.12)), Vector3(0.08, 0.08, 0.06), Color("#c9a24a"))
	var gf := Terrain.height(float(h.x) + sin(float(h.yaw)) * (dz + 0.6), float(h.z) + cos(float(h.yaw)) * (dz + 0.6))
	var rise_t: float = float(h.y) - gf + 0.1
	var steps := clampi(ceili(rise_t / 0.24), 1, 9)
	var sh: float = rise_t / steps
	for i in steps: # escalones: cada uno baja sh y sale 0,3 m
		var stop := -sh * i
		var bot := -rise_t - 0.1
		stone.box(base * Transform3D(Basis(), Vector3(door_x, (stop + bot) * 0.5, dz + 0.33 + i * 0.3)), Vector3(1.5, stop - bot, 0.3), stone_c.darkened(0.05))
	# ventanas: frente y espalda por piso, laterales si hay fondo
	var lit_seed := rng.randf()
	for f in fl:
		var fy := 0.0 if f == 0 else STORY0 + (f - 1) * STORY
		var fh := STORY0 if f == 0 else STORY
		var fw := W if f == 0 else ww
		var fd := D if f == 0 else dd
		var n := maxi(1, int((fw - 0.6) / 1.7))
		for side in [1.0, -1.0]:
			for i in n:
				var x := (float(i) + 0.5) / n * (fw - 0.8) - (fw - 0.8) * 0.5
				if f == 0 and side > 0.0 and absf(x - door_x) < 1.2:
					continue
				var shop_win: bool = f == 0 and side > 0.0 and h.shop
				var wwid := 1.5 if shop_win else 0.78
				var whei := 1.5 if shop_win else (1.05 if f > 0 else 1.0)
				_window(glass, body, B.flower, base, Vector3(x, fy + fh * 0.52, fd * 0.5 * side), side, wwid, whei, timber, rng, f > 0 and side > 0.0)
		if fd > 5.6:
			for sx in [1.0, -1.0]:
				_window_side(glass, body, base, Vector3(fw * 0.5 * sx, fy + fh * 0.52, 0.0), sx, timber, rng)
	if h.shop:
		_awning(B.body, base, W, D, door_x, rng)
	_set_lit(glass, lit_seed)


## Viga recta de p0 a p1 (coordenadas locales de xf), sección w × t; «side» es hacia dónde mira la cara ancha.
static func _beam(b: Buf, xf: Transform3D, p0: Vector3, p1: Vector3, w: float, t: float, col: Color, side: Vector3 = Vector3.BACK) -> void:
	var dv := p1 - p0
	var z := dv.normalized()
	var x := side.cross(z)
	if x.length() < 0.01:
		x = Vector3.UP.cross(z)
	x = x.normalized()
	var y := z.cross(x).normalized()
	b.box(xf * Transform3D(Basis(x, y, z), (p0 + p1) * 0.5), Vector3(w, t, dv.length()), col)


## Entramado: postes en las esquinas y cada ~1,3 m, travesaño a media altura y alguna cruz de San Andrés.
func _frame(b: Buf, base: Transform3D, ww: float, dd: float, y0: float, hh: float, timber: Color, rng: RandomNumberGenerator) -> void:
	for face in 4:
		var along := ww if face < 2 else dd
		var off := (dd if face < 2 else ww) * 0.5 + 0.03
		var sgn := 1.0 if face % 2 == 0 else -1.0
		var rot := Basis(Vector3.UP, 0.0 if face < 2 else PI * 0.5)
		var fx := Transform3D(rot, Vector3.ZERO)
		var n := maxi(2, int(along / 1.3) + 1)
		for i in n:
			var x := (float(i) / (n - 1) - 0.5) * (along - 0.14)
			b.box(base * fx * Transform3D(Basis(), Vector3(x, y0 + hh * 0.5, off * sgn)), Vector3(0.16, hh, 0.08), timber)
		b.box(base * fx * Transform3D(Basis(), Vector3(0, y0 + hh - 0.08, off * sgn)), Vector3(along, 0.16, 0.08), timber)
		b.box(base * fx * Transform3D(Basis(), Vector3(0, y0 + 0.08, off * sgn)), Vector3(along, 0.16, 0.08), timber)
		b.box(base * fx * Transform3D(Basis(), Vector3(0, y0 + hh * 0.32, off * sgn)), Vector3(along, 0.12, 0.07), timber)
		if rng.randf() < 0.55 and n >= 3: # tornapuntas en los paños de los extremos
			var pw := (along - 0.14) / (n - 1)
			for e in [0, n - 2]:
				var cxp := ((float(e) + 0.5) / (n - 1) - 0.5) * (along - 0.14)
				var dh := hh * 0.6
				var lo := cxp - pw * 0.5 if e == 0 else cxp + pw * 0.5
				var hi := cxp + pw * 0.5 if e == 0 else cxp - pw * 0.5
				_beam(b, base * fx, Vector3(lo, y0 + hh * 0.32, off * sgn + 0.005 * sgn), Vector3(hi, y0 + hh * 0.92, off * sgn + 0.005 * sgn), 0.07, 0.12, timber)


## Tejado a dos aguas con vuelo; los hastiales son de revoque con un poste central.
func _roof(roof: Buf, body: Buf, base: Transform3D, ww: float, dd: float, y: float, pitch: float, ridge_x: bool, rc: Color, plaster: Color, timber: Color) -> void:
	var L := (ww if ridge_x else dd) * 0.5 + 0.35 # medio largo de la cumbrera, con vuelo
	var S := (dd if ridge_x else ww) * 0.5 # media luz
	var rise := S * pitch
	var ov := 0.4
	var rot := Basis() if ridge_x else Basis(Vector3.UP, PI * 0.5)
	var fx := Transform3D(rot, Vector3(0, y, 0))
	var slope_len := sqrt((S + ov) * (S + ov) + (rise + ov * pitch) * (rise + ov * pitch))
	for sg in [1.0, -1.0]:
		var top := Vector3(0, rise + 0.05, 0)
		var eave := Vector3(0, -ov * pitch, (S + ov) * sg)
		var a: Vector3 = base * fx * (top + Vector3(-L, 0, 0))
		var b: Vector3 = base * fx * (top + Vector3(L, 0, 0))
		var c: Vector3 = base * fx * (eave + Vector3(L, 0, 0))
		var d: Vector3 = base * fx * (eave + Vector3(-L, 0, 0))
		roof.quad(a, b, c, d, Vector2(0, 0), Vector2(2 * L, 0), Vector2(2 * L, slope_len), Vector2(0, slope_len), rc)
		# canto del faldón (grosor)
		var dn := Vector3(0, -0.12, 0)
		roof.quad(d, c, base * fx * (eave + Vector3(L, 0, 0) + dn), base * fx * (eave + Vector3(-L, 0, 0) + dn), Vector2.ZERO, Vector2(2 * L, 0), Vector2(2 * L, 0.12), Vector2(0, 0.12), rc.darkened(0.35))
	# cumbrera
	body.box(base * fx * Transform3D(Basis(), Vector3(0, rise + 0.1, 0)), Vector3(2 * L + 0.05, 0.16, 0.22), rc.darkened(0.3))
	# hastiales
	for sx in [1.0, -1.0]:
		var gx: float = (ww if ridge_x else dd) * 0.5 * float(sx)
		var p0: Vector3 = base * fx * Vector3(gx, 0, -S)
		var p1: Vector3 = base * fx * Vector3(gx, 0, S)
		var p2: Vector3 = base * fx * Vector3(gx, rise, 0)
		if sx > 0:
			body.tri(p0, p2, p1, Vector2(0, 0), Vector2(S, rise), Vector2(2 * S, 0), plaster)
		else:
			body.tri(p0, p1, p2, Vector2(0, 0), Vector2(2 * S, 0), Vector2(S, rise), plaster)
		body.box(base * fx * Transform3D(Basis(), Vector3(gx + 0.04 * sx, rise * 0.5, 0)), Vector3(0.08, rise, 0.16), timber)
		for sz in [1.0, -1.0]: # tablas de borde bajo el vuelo del tejado
			var ex := gx + (0.35 + 0.02) * float(sx)
			_beam(body, base * fx, Vector3(ex, rise - 0.02, 0.0), Vector3(ex, -0.4 * pitch - 0.02, (S + 0.4) * float(sz)), 0.08, 0.2, timber, Vector3.RIGHT)


## Ventana del frente o la espalda: marco, alféizar, cristal con cuarterones y, a veces, jardinera con flores.
func _window(glass: Buf, body: Buf, flower: Buf, base: Transform3D, c: Vector3, side: float, w: float, h: float, timber: Color, rng: RandomNumberGenerator, box: bool) -> void:
	var rot := Basis() if side > 0.0 else Basis(Vector3.UP, PI)
	var fx := base * Transform3D(rot, Vector3(c.x * side, c.y, absf(c.z)))
	var z := 0.07
	var a: Vector3 = fx * Vector3(-w * 0.5, -h * 0.5, z)
	var b: Vector3 = fx * Vector3(w * 0.5, -h * 0.5, z)
	var cc: Vector3 = fx * Vector3(w * 0.5, h * 0.5, z)
	var d: Vector3 = fx * Vector3(-w * 0.5, h * 0.5, z)
	glass.quad(a, b, cc, d, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Color(rng.randf(), rng.randf(), 0, 1))
	body.box(fx * Transform3D(Basis(), Vector3(0, h * 0.5 + 0.06, 0.06)), Vector3(w + 0.24, 0.12, 0.12), timber)
	body.box(fx * Transform3D(Basis(), Vector3(0, -h * 0.5 - 0.05, 0.1)), Vector3(w + 0.3, 0.1, 0.2), timber.lightened(0.1))
	for sx in [-1.0, 1.0]:
		body.box(fx * Transform3D(Basis(), Vector3(sx * (w * 0.5 + 0.06), 0, 0.06)), Vector3(0.12, h + 0.1, 0.1), timber)
	if box and rng.randf() < 0.35:
		body.box(fx * Transform3D(Basis(), Vector3(0, -h * 0.5 - 0.2, 0.26)), Vector3(w + 0.1, 0.22, 0.26), Color("#6b4a2e"))
		var cols := [Color("#d0484a"), Color("#f2cf4a"), Color("#d77aa8"), Color("#f2efe4"), Color("#9a7ad6")]
		var col: Color = cols[rng.randi() % cols.size()]
		for i in 6:
			var px := (float(i) / 5.0 - 0.5) * w
			var p := Vector3(px, -h * 0.5 - 0.02 + rng.randf() * 0.06, 0.26 + rng.randf_range(-0.06, 0.06))
			flower.box(fx * Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p), Vector3(0.16, 0.14, 0.16), Color("#3f6b2c"))
			flower.box(fx * Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p + Vector3(0, 0.1, 0)), Vector3(0.09, 0.07, 0.09), col)


func _window_side(glass: Buf, body: Buf, base: Transform3D, c: Vector3, sx: float, timber: Color, rng: RandomNumberGenerator) -> void:
	var rot := Basis(Vector3.UP, PI * 0.5 * sx)
	var fx := base * Transform3D(rot, Vector3(c.x, c.y, 0))
	var w := 0.7
	var h := 0.95
	var z := 0.07
	glass.quad(fx * Vector3(-w * 0.5, -h * 0.5, z), fx * Vector3(w * 0.5, -h * 0.5, z), fx * Vector3(w * 0.5, h * 0.5, z), fx * Vector3(-w * 0.5, h * 0.5, z),
		Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Color(rng.randf(), rng.randf(), 0, 1))
	body.box(fx * Transform3D(Basis(), Vector3(0, -h * 0.5 - 0.05, 0.1)), Vector3(w + 0.26, 0.1, 0.2), timber)
	body.box(fx * Transform3D(Basis(), Vector3(0, h * 0.5 + 0.06, 0.06)), Vector3(w + 0.2, 0.12, 0.12), timber)


## Algunas casas con casi todo apagado (de noche no todas tienen luz).
func _set_lit(_glass: Buf, _seed: float) -> void:
	pass


## Toldo de rayas sobre el escaparate y letrero colgante junto a la puerta.
func _awning(body: Buf, base: Transform3D, W: float, D: float, door_x: float, rng: RandomNumberGenerator) -> void:
	var pal: Array = AWNINGS[rng.randi() % AWNINGS.size()]
	var aw := W - 0.5
	var y0 := 2.75
	var out := 1.5
	var drop := 0.55
	var n := int(aw / 0.4)
	for i in n:
		var x0 := -aw * 0.5 + aw * i / n
		var x1 := -aw * 0.5 + aw * (i + 1) / n
		var col: Color = pal[i % 2]
		var a: Vector3 = base * Vector3(x0, y0, D * 0.5 + 0.02)
		var b: Vector3 = base * Vector3(x1, y0, D * 0.5 + 0.02)
		var c: Vector3 = base * Vector3(x1, y0 - drop, D * 0.5 + out)
		var d: Vector3 = base * Vector3(x0, y0 - drop, D * 0.5 + out)
		body.quad(a, b, c, d, Vector2(0, 0), Vector2(0.4, 0), Vector2(0.4, out), Vector2(0, out), col)
		body.quad(d, c, b, a, Vector2(0, 0), Vector2(0.4, 0), Vector2(0.4, out), Vector2(0, out), col.darkened(0.25)) # por debajo
		# faldón con ondas
		var e: Vector3 = base * Vector3(x1, y0 - drop - 0.28, D * 0.5 + out)
		var f: Vector3 = base * Vector3(x0, y0 - drop - 0.28, D * 0.5 + out)
		var m: Vector3 = base * Vector3((x0 + x1) * 0.5, y0 - drop - 0.36, D * 0.5 + out)
		body.quad(d, c, e, f, Vector2(0, 0), Vector2(0.4, 0), Vector2(0.4, 0.28), Vector2(0, 0.28), col)
		body.tri(f, e, m, Vector2(0, 0), Vector2(0.4, 0), Vector2(0.2, 0.08), col)
		body.quad(c, d, f, e, Vector2(0, 0), Vector2(0.4, 0), Vector2(0.4, 0.28), Vector2(0, 0.28), col.darkened(0.25))
	for sx in [-1.0, 1.0]: # tirantes
		var a: Vector3 = Vector3(sx * aw * 0.5, y0 + 0.4, D * 0.5)
		var b: Vector3 = Vector3(sx * aw * 0.5, y0 - drop, D * 0.5 + out)
		_beam(body, base, a, b, 0.04, 0.04, Color("#2e2c2e"))
	# letrero
	var sx2 := door_x + (0.95 if door_x < W * 0.25 else -0.95)
	body.box(base * Transform3D(Basis(), Vector3(sx2, 3.35, D * 0.5 + 0.45)), Vector3(0.05, 0.05, 0.9), Color("#2e2c2e"))
	body.box(base * Transform3D(Basis(), Vector3(sx2, 3.0, D * 0.5 + 0.6)), Vector3(0.06, 0.55, 0.6), Color("#7a5230"))
	body.box(base * Transform3D(Basis(), Vector3(sx2, 3.0, D * 0.5 + 0.6)), Vector3(0.08, 0.32, 0.36), pal[0])


## ---------------------------------------------------------------- puestos de mercado
func _stall(st: Dictionary, B: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(st.x) * 1000.0 + absf(st.z) * 7.0)
	var base := Transform3D(Basis(Vector3.UP, st.yaw), Vector3(st.x, st.y, st.z))
	var wood := Color("#6b4a2e")
	var body: Buf = B.body
	var W := 2.8
	var D := 1.8
	for px in [-1.0, 1.0]:
		for pz in [-1.0, 1.0]:
			var hh := 2.5 if pz < 0.0 else 2.2
			body.box(base * Transform3D(Basis(), Vector3(px * (W * 0.5 - 0.06), hh * 0.5, pz * (D * 0.5 - 0.06))), Vector3(0.12, hh, 0.12), wood)
	body.box(base * Transform3D(Basis(), Vector3(0, 0.95, D * 0.5 - 0.35)), Vector3(W, 0.1, 0.7), wood.lightened(0.1)) # mostrador
	body.box(base * Transform3D(Basis(), Vector3(0, 0.48, D * 0.5 - 0.06)), Vector3(W, 0.9, 0.06), wood.darkened(0.1))
	B.stone.box(base * Transform3D(Basis(), Vector3(0, -0.3, 0)), Vector3(W + 0.2, 0.62, D + 0.2), Color("#86807a"))
	# techo de tela a rayas
	var pal: Array = AWNINGS[rng.randi() % AWNINGS.size()]
	var n := 7
	for i in n:
		var x0 := -W * 0.5 - 0.15 + (W + 0.3) * i / n
		var x1 := -W * 0.5 - 0.15 + (W + 0.3) * (i + 1) / n
		var col: Color = pal[i % 2]
		var a: Vector3 = base * Vector3(x0, 2.55, -D * 0.5 - 0.2)
		var b: Vector3 = base * Vector3(x1, 2.55, -D * 0.5 - 0.2)
		var c: Vector3 = base * Vector3(x1, 2.15, D * 0.5 + 0.35)
		var d: Vector3 = base * Vector3(x0, 2.15, D * 0.5 + 0.35)
		body.quad(a, b, c, d, Vector2.ZERO, Vector2(0.4, 0), Vector2(0.4, 2), Vector2(0, 2), col)
		body.quad(d, c, b, a, Vector2.ZERO, Vector2(0.4, 0), Vector2(0.4, 2), Vector2(0, 2), col.darkened(0.25))
		var e: Vector3 = base * Vector3(x1, 1.92, D * 0.5 + 0.35)
		var f: Vector3 = base * Vector3(x0, 1.92, D * 0.5 + 0.35)
		body.quad(d, c, e, f, Vector2.ZERO, Vector2(0.4, 0), Vector2(0.4, 0.2), Vector2(0, 0.2), col)
		body.quad(c, d, f, e, Vector2.ZERO, Vector2(0.4, 0), Vector2(0.4, 0.2), Vector2(0, 0.2), col.darkened(0.25))
	# mercancía: cajas, fruta, telas, jarras
	var goods := [Color("#d0483a"), Color("#e8a23a"), Color("#8ab83a"), Color("#6a3a8a"), Color("#e9dcb8"), Color("#3a6ab8")]
	for i in 6:
		var x := (float(i) + 0.5) / 6.0 * (W - 0.3) - (W - 0.3) * 0.5
		var kind := rng.randi() % 3
		var col: Color = goods[rng.randi() % goods.size()]
		var p := Vector3(x, 1.0, D * 0.5 - 0.35)
		if kind == 0: # cesta con fruta
			body.box(base * Transform3D(Basis(), p + Vector3(0, 0.08, 0)), Vector3(0.36, 0.16, 0.34), Color("#9a6a3a"))
			for k in 5:
				B.flower.box(base * Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p + Vector3(rng.randf_range(-0.12, 0.12), 0.2, rng.randf_range(-0.1, 0.1))), Vector3(0.1, 0.1, 0.1), col)
		elif kind == 1: # rollos de tela
			for k in 2:
				body.box(base * Transform3D(Basis(Vector3.BACK, PI * 0.5), p + Vector3(0, 0.07 + k * 0.13, k * 0.04)), Vector3(0.13, 0.4, 0.13), col if k == 0 else goods[(rng.randi() + 1) % goods.size()])
		else: # jarras
			for k in 2:
				body.box(base * Transform3D(Basis(Vector3.UP, 0.4), p + Vector3(k * 0.16 - 0.08, 0.13, 0)), Vector3(0.13, 0.26, 0.13), Color("#b0663a").lerp(col, 0.25))
	for i in 2: # cajas en el suelo
		body.box(base * Transform3D(Basis(Vector3.UP, rng.randf_range(-0.3, 0.3)), Vector3((i - 0.5) * 1.5, 0.22, -D * 0.5 - 0.45)), Vector3(0.5, 0.44, 0.45), Color("#8a6a42"))


## ---------------------------------------------------------------- calle en anillo
func _lane() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 5
	var any := false
	for arc in Town.lane_arcs():
		var a0: float = arc[0]
		var a1: float = arc[1]
		var steps := int(deg_to_rad(a1 - a0) * Town.LANE_R / 1.0)
		var prev = null
		for j in steps + 1:
			var deg := lerpf(a0, a1, float(j) / steps)
			var d := Town.dir(deg)
			var row := []
			var ok := true
			for k in cols:
				var u := (float(k) / (cols - 1) - 0.5) * Town.LANE_W
				var p := d * (Town.LANE_R + u)
				var g := Terrain.height(p.x, p.y)
				if g < 0.75:
					ok = false
				row.append([Vector3(p.x, g + 0.06, p.y), Vector2(u + Town.LANE_W * 0.5, deg_to_rad(deg) * Town.LANE_R)])
			if not ok:
				prev = null
				continue
			if prev != null:
				for k in cols - 1:
					var q := [prev[k], prev[k + 1], row[k + 1], row[k]]
					for v in [0, 2, 1, 0, 3, 2]:
						st.set_normal(Vector3.UP)
						st.set_uv(q[v][1])
						st.add_vertex(q[v][0])
						any = true
			prev = row
	if not any:
		return
	var mi := MeshInstance3D.new()
	mi.name = "CalleAnillo"
	mi.mesh = st.commit()
	var m := _shader_mat(LANE_SHADER)
	m.set_shader_parameter("width", Town.LANE_W)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func set_night(k: float) -> void:
	for m in glass_mats:
		m.set_shader_parameter("night", k)
