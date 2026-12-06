## Meshes for built pieces (addPiece / mkFire, mundo.html ~1521-1560) and the build ghost.
## Sizes and placement follow the reference; the wood/stone canvas textures are replaced by flat
## colours (#8a5a32 wood, #7a7280 stone) and the forge is reduced to its stone block.
extends RefCounted


static func _mat(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


static func _box(size: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	return mi


## Adorno sin colisión hijo de parent (coordenadas locales de la pieza).
static func _deco(parent: Node3D, size: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:
	var mi := _box(size, m)
	mi.position = pos
	parent.add_child(mi)
	return mi


## Node for one piece dictionary q {type,x,y,z,r}.
## Estilo anime: madera cálida con tablas marcadas, pared clara con entramado de vigas, piedra de tono cálido.
static func make(q: Dictionary) -> Node3D:
	# BoxMesh reparte sus 6 caras en una rejilla 3×2 de la UV: uv (3,2) pone la textura entera en cada cara
	var wood := textured(_mat(Color("#c8804a"), 0.85), "madera", Vector2(3, 2))
	var stone := textured(_mat(Color("#c4b49e"), 0.9), "piedra", Vector2(3, 2))
	var beam := textured(_mat(Color("#8a5230"), 0.85), "madera", Vector2(3, 2)) # vigas y juntas de madera oscura
	var plaster := textured(_mat(Color("#fff4dc"), 0.9), "yeso", Vector2(3, 2)) # pared clara entre las vigas
	var mortar := _mat(Color("#8a7a68"), 0.95)
	var root := Node3D.new()
	var r: int = int(q.r)
	var d := Vector2(sin(r * PI / 2), cos(r * PI / 2))
	var x: float = q.x
	var y: float = q.y
	var z: float = q.z
	match String(q.type):
		"suelo":
			var m := _box(Vector3(3, 0.25, 3), wood)
			m.position = Vector3(x, y + 0.125, z)
			root.add_child(m)
			for k in 3: # juntas de las tablas
				_deco(m, Vector3(3.0, 0.02, 0.05), Vector3(0, 0.13, -0.75 + k * 0.75), beam)
		"pared", "muro":
			var th := 0.4 if q.type == "muro" else 0.25
			var m := _box(Vector3(3, 3.3, th), stone if q.type == "muro" else plaster)
			m.position = Vector3(x + d.x * 1.5, y + 1.35, z + d.y * 1.5)
			m.rotation.y = r * PI / 2
			root.add_child(m)
			if q.type == "muro": # hiladas de sillares y albardilla
				for k in [-0.85, 0.0, 0.85]:
					_deco(m, Vector3(3.02, 0.06, th + 0.04), Vector3(0, k, 0), mortar)
				_deco(m, Vector3(3.1, 0.18, th + 0.14), Vector3(0, 1.62, 0), stone)
			else: # entramado de vigas de madera
				var bt := th + 0.06
				for sx in [-1.0, 1.0]:
					_deco(m, Vector3(0.16, 3.3, bt), Vector3(sx * 1.42, 0, 0), beam)
				for yy in [-1.57, 0.0, 1.57]:
					_deco(m, Vector3(3.0, 0.16, bt), Vector3(0, yy, 0), beam)
				var dg := _deco(m, Vector3(0.12, 1.9, bt - 0.02), Vector3(-0.7, -0.78, 0), beam) # tornapuntas
				dg.rotation.z = 0.62
				dg = _deco(m, Vector3(0.12, 1.9, bt - 0.02), Vector3(0.7, -0.78, 0), beam)
				dg.rotation.z = -0.62
		"rampa":
			var m := _box(Vector3(3, 0.22, 4.25), wood)
			m.position = Vector3(x, y + 1.5, z)
			m.basis = Basis.from_euler(Vector3(-PI / 4, r * PI / 2, 0), EULER_ORDER_YXZ)
			root.add_child(m)
			for k in 5: # listones para no resbalar
				_deco(m, Vector3(3.0, 0.05, 0.1), Vector3(0, 0.13, -1.7 + k * 0.85), beam)
		"forja":
			var m := _box(Vector3(1.6, 1.1, 1.2), stone)
			m.position = Vector3(x, y + 0.55, z)
			m.rotation.y = r * PI / 2
			root.add_child(m)
			_deco(m, Vector3(1.7, 0.14, 1.3), Vector3(0, 0.6, 0), _mat(Color("#5a5068"), 0.6)) # losa de hierro
			var ember := _mat(Color("#ff8a3a"), 0.5) # boca de brasas: brilla por emisión (sin luz nueva)
			ember.emission_enabled = true
			ember.emission = Color("#ff6a1a")
			ember.emission_energy_multiplier = 2.5
			_deco(m, Vector3(0.7, 0.35, 0.04), Vector3(0, -0.05, 0.6), ember)
			_deco(m, Vector3(0.9, 0.08, 0.08), Vector3(0, 0.17, 0.62), _mat(Color("#cf8a3c"), 0.35)) # dintel de bronce
		"hoguera":
			root.add_child(make_fire(Vector3(x, y, z)))
	return root


## mkFire: 9 stones in a .5 ring, 3 logs, 3 flames (flame flicker not animated)
static func make_fire(p: Vector3) -> Node3D:
	var g := Node3D.new()
	g.position = p
	var sm := textured(_mat(Color("#b8ac9a"), 1.0), "piedra")
	var lm := textured(_mat(Color("#8a5230"), 1.0), "madera")
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(1, 0.55, 0.15, 0.9)
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for i in 9:
		var a := i / 9.0 * TAU
		var s := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.16
		sp.height = 0.32
		sp.radial_segments = 5
		sp.rings = 3
		s.mesh = sp
		s.material_override = sm
		s.position = Vector3(cos(a) * 0.5, 0.08, sin(a) * 0.5)
		g.add_child(s)
	for i in 3:
		var l := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.07
		c.bottom_radius = 0.08
		c.height = 0.9
		c.radial_segments = 6
		l.mesh = c
		l.material_override = lm
		l.basis = Basis.from_euler(Vector3(1.2, i * 2.1, 0), EULER_ORDER_YXZ)
		l.position.y = 0.2
		g.add_child(l)
	for i in 3:
		var f := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0
		c.bottom_radius = 0.22
		c.height = 0.7
		c.radial_segments = 7
		f.mesh = c
		f.material_override = fm
		f.position = Vector3((i - 1) * 0.1, 0.15 + 0.35, (i % 2) * 0.08 - 0.04)
		g.add_child(f)
	var light := OmniLight3D.new()
	light.light_color = Color(1, 0.6, 0.3)
	light.light_energy = 1.5
	light.omni_range = 9
	light.position.y = 0.8
	g.add_child(light)
	return g


## Translucent ghost box sized like the selected piece (reference uses the piece geometry).
static func make_ghost() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(3, 0.25, 3)
	mi.mesh = b
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.4, 1, 0.55, 0.45)
	mi.material_override = m
	mi.visible = false
	return mi


const GHOST_SIZE := {"suelo": Vector3(3, 0.25, 3), "pared": Vector3(3, 3.3, 0.25), "muro": Vector3(3, 3.3, 0.4),
	"rampa": Vector3(3, 0.22, 4.25), "forja": Vector3(1.6, 1.1, 1.2), "hoguera": Vector3(1.1, 0.4, 1.1)}


static func update_ghost(gh: MeshInstance3D, t, g) -> void:
	if t == null or g == null or g.is_empty():
		gh.visible = false
		return
	gh.visible = true
	(gh.mesh as BoxMesh).size = GHOST_SIZE.get(String(t.type), Vector3.ONE)
	gh.position = g.pos
	gh.basis = Basis.from_euler(g.rot, EULER_ORDER_YXZ)
	var c: Color = g.color
	(gh.material_override as StandardMaterial3D).albedo_color = Color(c.r, c.g, c.b, 0.45)


# ---------------- texturas pintadas por código (estilo anime) ----------------
## Texturas de 128 px casi blancas que se multiplican por el color del material (así cada raza conserva su
## paleta): tejas, madera, piedra, yeso, tela, oro, runa, piel, suave. Se generan una vez (caché estática) con un
## hash propio, sin tocar w.rnd. Las usan también camp_visual.gd, market_visual.gd y landmark_visual.gd.
static var _tex := {}
const TS := 128


static func _hash(x: int, y: int, s: int) -> float:
	var h := (x * 374761393 + y * 668265263 + s * 1442695041) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	h = h ^ (h >> 16)
	return float(h & 0xffff) / 65535.0


## Ruido de valor que se repite cada p celdas (la textura enlaza sin costura).
static func _vn(x: float, y: float, p: int, s: int) -> float:
	var xi := int(floor(x))
	var yi := int(floor(y))
	var fx := x - xi
	var fy := y - yi
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var a := _hash(posmod(xi, p), posmod(yi, p), s)
	var b := _hash(posmod(xi + 1, p), posmod(yi, p), s)
	var c := _hash(posmod(xi, p), posmod(yi + 1, p), s)
	var d := _hash(posmod(xi + 1, p), posmod(yi + 1, p), s)
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fy)


static func _fbm(u: float, v: float, s: int) -> float:
	return (_vn(u * 4, v * 4, 4, s) + _vn(u * 8, v * 8, 8, s + 1) * 0.5 + _vn(u * 16, v * 16, 16, s + 2) * 0.25) / 1.75


## Textura por nombre (caché). Ver la lista en la cabecera de esta sección.
static func tex(kind: String) -> Texture2D:
	if _tex.has(kind):
		return _tex[kind]
	var img := Image.create(TS, TS, false, Image.FORMAT_RGBA8)
	for y in TS:
		for x in TS:
			var k := clampf(_px(kind, x, y), 0.0, 1.0)
			img.set_pixel(x, y, Color(k, k, k) if kind != "oro" else Color(k, k * 0.97, k * 0.9))
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_tex[kind] = t
	return t


static func _px(kind: String, x: int, y: int) -> float:
	var u := float(x) / TS
	var v := float(y) / TS
	var n := _fbm(u, v, kind.length() * 7)
	match kind:
		"tejas": # filas de tejas con el labio redondeado, sombra debajo y un brillo pintado
			var ry := v * 6.0
			var row := int(ry)
			var ty := ry - row
			var cx := u * 6.0 + (0.5 if row % 2 == 1 else 0.0)
			var col := int(floor(cx))
			var tx := cx - col
			var k := 0.7 + 0.3 * ty
			var lip := 0.86 - 0.22 * pow(2.0 * tx - 1.0, 2)
			if ty > lip:
				k = 0.5 + 0.12 * (ty - lip) / maxf(0.01, 1.0 - lip)
			elif ty > 0.5 and absf(tx - 0.33) < 0.07:
				k += 0.12
			if tx < 0.04 or tx > 0.96:
				k *= 0.8
			return k * (0.92 + 0.14 * _hash(posmod(col, 6), row, 3)) + (n - 0.5) * 0.08
		"madera": # tablas horizontales con vetas, juntas y algún nudo
			var pl := v * 4.0
			var pi := int(pl)
			var py := pl - pi
			var g := sin(py * TAU * 2.5 + _vn(u * 6, py * 2 + pi * 3, 6, 11) * 5.0 + pi)
			var k := 0.8 + 0.07 * g + 0.1 * (_hash(pi, 0, 5) - 0.5) + (n - 0.5) * 0.1
			var jp := _hash(pi, 1, 5)
			if absf(u - jp) < 0.008:
				k = 0.58
			var kn := Vector2(fposmod(u - _hash(pi, 2, 5), 1.0) * 4.0, py)
			if (kn - Vector2(0.5, 0.5)).length() < 0.12:
				k -= 0.18
			if py < 0.05:
				k = 0.55
			elif py > 0.94:
				k -= 0.1
			return k
		"piedra": # sillares en hiladas: juntas, bisel claro arriba-izquierda, desgaste en las esquinas
			var ry := v * 4.0
			var row := int(ry)
			var ty := ry - row
			var cx := u * 3.0 + (0.5 if row % 2 == 1 else 0.0)
			var col := int(floor(cx))
			var tx := cx - col
			var ex := minf(tx, 1.0 - tx) * TS / 3.0
			var ey := minf(ty, 1.0 - ty) * TS / 4.0
			if ex < 1.5 or ey < 1.5:
				return 0.5 + n * 0.08
			var k := 0.82 + 0.14 * _hash(posmod(col, 3), row, 9) + (n - 0.5) * 0.14
			if ty * TS / 4.0 < 4.0 or tx * TS / 3.0 < 4.0:
				k += 0.1
			elif (1.0 - ty) * TS / 4.0 < 4.0 or (1.0 - tx) * TS / 3.0 < 4.0:
				k -= 0.12
			if ex < 7.0 and ey < 7.0 and n > 0.55: # esquina desgastada
				k -= 0.15
			return k
		"yeso": # encalado con manchas suaves y suciedad abajo
			var k := 0.95 + (n - 0.5) * 0.1
			if v > 0.72:
				k -= (v - 0.72) / 0.28 * 0.2 * (0.6 + 0.8 * n)
			return k
		"tela": # tejido con trama, ribete arriba y abajo y pespunte
			var k := 0.9 + (0.04 if (x + y) % 2 == 0 else -0.02) + (n - 0.5) * 0.08
			if v < 0.05 or v > 0.95:
				k = 1.0
			elif (v < 0.09 or v > 0.91) and (x / 4) % 2 == 0:
				k = 0.66
			return k
		"oro": # metal pulido: reflejo pintado arriba, banda oscura abajo
			var k := 0.78 + 0.22 * smoothstep(0.42, 0.3, absf(v - 0.28) * 3.0) - 0.2 * smoothstep(0.25, 0.0, absf(v - 0.74))
			return k + (n - 0.5) * 0.06 + (0.2 if _hash(x, y, 13) > 0.995 else 0.0)
		"runa": # glifos brillantes sobre fondo tenue
			var cs := 32
			var gx := x / cs
			var gy := y / cs
			var lx := float(x % cs) / cs - 0.5
			var ly := float(y % cs) / cs - 0.5
			var h1 := _hash(gx, gy, 21)
			var h2 := _hash(gx, gy, 22)
			var s := 0.0
			if absf(lx) < 0.06 and absf(ly) < 0.36 and h1 > 0.25:
				s = 1.0
			if absf(ly - (h2 - 0.5) * 0.5) < 0.06 and absf(lx) < 0.3:
				s = 1.0
			if h1 > 0.55 and absf(ly - lx * (1.0 if h2 > 0.5 else -1.0)) < 0.07 and absf(lx) < 0.3:
				s = 1.0
			if h2 < 0.35 and absf(Vector2(lx, ly + 0.2).length() - 0.13) < 0.05:
				s = 1.0
			return 0.3 + 0.7 * s
		"piel": # cuero con manchas y una costura
			var k := 0.84 + (n - 0.5) * 0.3
			if absf(u - 0.5) < 0.006 or (absf(u - 0.5) < 0.03 and y % 8 < 2):
				k = 0.55
			return k
	return 0.92 + (n - 0.5) * 0.14 # "suave": hierba, tierra, superficies lisas


## Pone una textura pintada en un StandardMaterial3D (el Converter la conserva en el modo anime).
static func textured(m: StandardMaterial3D, kind: String, uv := Vector2.ONE) -> StandardMaterial3D:
	m.albedo_texture = tex(kind)
	m.uv1_scale = Vector3(uv.x, uv.y, 1)
	return m


## Estandarte bordado del color c: campo con trama, ribete dorado con pespunte crema y rombo central.
static func banner_tex(c: Color) -> Texture2D:
	var key := "ban_" + c.to_html(false)
	if _tex.has(key):
		return _tex[key]
	var gold := Color("#f2c440")
	var cream := Color("#fff4e0")
	var img := Image.create(64, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 64:
			var u := (x + 0.5) / 64.0
			var v := (y + 0.5) / 128.0
			var e := minf(minf(u, 1.0 - u) * 64.0, minf(v, 1.0 - v) * 128.0)
			var col := c * (0.94 + (0.05 if (x + y) % 2 == 0 else 0.0))
			col.a = 1.0
			if e < 5.0:
				col = gold * (1.05 if e > 2.0 else 0.85)
			elif e < 7.5 and (x + y) / 3 % 2 == 0:
				col = cream
			var d := absf(u - 0.5) * 2.0 + absf(v - 0.45) * 1.4 # rombo
			if d < 0.62 and d > 0.48:
				col = gold
			elif d < 0.3:
				col = cream if d > 0.2 else gold
			if v > 0.82 and absf(fposmod(u * 4.0, 1.0) - 0.5) < (v - 0.82) * 2.2: # puntas bordadas abajo
				col = gold
			col.a = 1.0
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_tex[key] = t
	return t