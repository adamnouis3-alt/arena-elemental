## Texturas procedurales de los personajes anime (hero_model.gd, mage_model.gd): pelo con degradado de raíz a
## puntas y banda de brillo, piel, tela con pliegues pintados, cuero con costuras, metal dorado con reflejo
## pintado y la capa con bordado dorado. Se pintan con Image una vez y se guardan en static var (las comparten
## todos los personajes). Las primitivas de mob_models.gd no traen UV: `uv()` les pone UV cilíndricas o
## esféricas (sin costura) y se cachea por malla. Los materiales siguen siendo StandardMaterial3D con
## albedo_texture: el Converter toon los pasa a toon con la textura y la luz en bandas encima.
extends RefCounted

static var _t := {} # clave -> ImageTexture
static var _m := {} # id de malla + modo -> ArrayMesh con UV


static func _sm(a: float, b: float, x: float) -> float:
	return smoothstep(a, b, x)


static func _done(key: String, img: Image) -> ImageTexture:
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_t[key] = t
	return t


## Ruido de valor periódico en u (para que no haya costura), 0..1.
static func _hash(i: int, j: int) -> float:
	var h := (i * 374761393 + j * 668265263) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float(h & 0xffff) / 65535.0


static func _noise(u: float, v: float, nu: int, nv: int) -> float:
	var x := u * nu
	var y := v * nv
	var i := int(floor(x))
	var j := int(floor(y))
	var fx := x - i
	var fy := y - j
	fx = fx * fx * (3 - 2 * fx)
	fy = fy * fy * (3 - 2 * fy)
	var a := _hash(posmod(i, nu), j)
	var b := _hash(posmod(i + 1, nu), j)
	var c := _hash(posmod(i, nu), j + 1)
	var d := _hash(posmod(i + 1, nu), j + 1)
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fy)


## Pelo (color propio, albedo blanco): raíz más oscura, puntas claras, mechas finas y, si `ring`, la banda de
## brillo anime en zigzag (v≈.26 en el casquete, a unos 45° de la coronilla). En los mechones (cono, v=0 en la
## punta) un brillo corto a media altura.
static func hair(base: Color, ring: bool) -> ImageTexture:
	var key := "pelo|%s|%s" % [base.to_html(), ring]
	if _t.has(key):
		return _t[key]
	var W := 64
	var H := 128
	var img := Image.create(W, H, false, Image.FORMAT_RGB8)
	var hi := base.lightened(0.5)
	for py in H:
		var v := (py + 0.5) / H
		for px in W:
			var u := (px + 0.5) / W
			var c: Color
			if ring:
				c = base.lightened(0.08).lerp(base.darkened(0.3), _sm(0.15, 0.9, v))
			else:
				c = base.lightened(0.16).lerp(base.darkened(0.28), _sm(0.05, 1.0, v))
			var st := 0.5 + 0.5 * sin(u * TAU * 9.0 + sin(u * TAU * 3.0) * 1.5)
			c = c.darkened(0.1 * st * _sm(0.0, 0.3, v))
			var bc := (0.26 + 0.02 * sin(u * TAU * 14.0) + 0.012 * sin(u * TAU * 5.0)) if ring else 0.42
			var bw := 0.03 if ring else 0.035
			var k := clampf((1.0 - absf(v - bc) / bw) * 2.5, 0.0, 1.0)
			if k > 0.0:
				c = c.lerp(hi, k * (0.8 if ring else 0.55) * (0.75 + 0.25 * st))
			img.set_pixel(px, py, c)
	return _done(key, img)


## Piel (gris cálido, se tiñe con el albedo): un pelín más rosada y oscura hacia abajo (sombra del cuello).
static func skin() -> ImageTexture:
	if _t.has("piel"):
		return _t["piel"]
	var img := Image.create(8, 64, false, Image.FORMAT_RGB8)
	for py in 64:
		var v := (py + 0.5) / 64
		var c := Color(1, 1, 1).lerp(Color(0.95, 0.88, 0.88), _sm(0.55, 1.0, v))
		for px in 8:
			img.set_pixel(px, py, c)
	return _done("piel", img)


## Tela (gris, se tiñe con el albedo): pliegues verticales suaves, sombra hacia el bajo y un brillo arriba.
## folds: número de pliegues alrededor.
static func cloth(folds := 6) -> ImageTexture:
	var key := "tela|%d" % folds
	if _t.has(key):
		return _t[key]
	var W := 128
	var H := 64
	var img := Image.create(W, H, false, Image.FORMAT_RGB8)
	for py in H:
		var v := (py + 0.5) / H
		for px in W:
			var u := (px + 0.5) / W
			var f := sin(u * TAU * folds + 1.4 * sin(u * TAU * 2.0) + v * 1.2)
			var k := 0.9 + 0.1 * f # pliegue: luz y sombra pintadas
			k -= 0.08 * _sm(0.6, 1.0, f) * _sm(0.3, 1.0, v) # sombra honda en el fondo del pliegue
			k *= 1.0 - 0.1 * _sm(0.55, 1.0, v)
			k += 0.04 * (1.0 - _sm(0.0, 0.12, v))
			k += (_noise(u, v, 32, 16) - 0.5) * 0.03 # trama
			k = clampf(k, 0.0, 1.0)
			img.set_pixel(px, py, Color(k, k * 0.99, k * 0.97))
	return _done(key, img)


## Cuero (gris cálido, se tiñe con el albedo): manchas suaves, arrugas y dos costuras de puntadas claras.
static func leather() -> ImageTexture:
	if _t.has("cuero"):
		return _t["cuero"]
	var W := 64
	var H := 64
	var img := Image.create(W, H, false, Image.FORMAT_RGB8)
	for py in H:
		var v := (py + 0.5) / H
		for px in W:
			var u := (px + 0.5) / W
			var k := 0.84 + (_noise(u, v, 8, 8) - 0.5) * 0.16 + (_noise(u, v, 32, 32) - 0.5) * 0.06
			for sv in [0.1, 0.9]:
				if absf(v - sv) < 0.018 and fmod(u * 32.0, 1.0) < 0.55:
					k = 1.0 # puntadas
				elif absf(v - sv) < 0.04:
					k -= 0.06
			k = clampf(k, 0.0, 1.0)
			img.set_pixel(px, py, Color(k, k * 0.97, k * 0.94))
	return _done("cuero", img)


## Metal pulido (color propio, albedo blanco): reflejo pintado en bandas, cielo claro arriba, horizonte oscuro
## y rebote cálido abajo, con un destello blanco.
static func metal(base: Color) -> ImageTexture:
	var key := "metal|%s" % base.to_html()
	if _t.has(key):
		return _t[key]
	var H := 64
	var img := Image.create(4, H, false, Image.FORMAT_RGB8)
	for py in H:
		var v := (py + 0.5) / H
		var c := base.lightened(0.35).lerp(base, _sm(0.1, 0.42, v))
		c = c.lerp(base.darkened(0.45), _sm(0.42, 0.52, v) * (1.0 - _sm(0.56, 0.8, v)))
		c = c.lerp(base.lightened(0.15), _sm(0.8, 1.0, v))
		if absf(v - 0.2) < 0.035:
			c = c.lerp(Color(1, 1, 0.95), 0.85) # destello
		for px in 4:
			img.set_pixel(px, py, c)
	return _done(key, img)


## Capa (color propio, albedo blanco): degradado de c0 a c1 con pliegues verticales, ribete dorado en los
## lados y cenefa bordada con rombos en el bajo. u a lo ancho, v de arriba (0) al bajo (1).
static func cape(c0: Color, c1: Color, gold: Color) -> ImageTexture:
	var key := "capa|%s|%s|%s" % [c0.to_html(), c1.to_html(), gold.to_html()]
	if _t.has(key):
		return _t[key]
	var W := 128
	var H := 256
	var img := Image.create(W, H, false, Image.FORMAT_RGB8)
	var gd := gold.darkened(0.35)
	for py in H:
		var v := (py + 0.5) / H
		for px in W:
			var u := (px + 0.5) / W
			var c := c0.lerp(c1, _sm(0.1, 0.9, v))
			var f := sin(u * TAU * 3.0 + 0.8 * sin(v * 5.0) + 0.6)
			c = c.darkened(0.12 * _sm(0.2, 1.0, f) * _sm(0.05, 0.6, v))
			c = c.lightened(0.07 * _sm(0.5, 1.0, -f) * _sm(0.05, 0.6, v))
			# ribete en los lados
			if u < 0.035 or u > 0.965:
				c = gold.lerp(gd, 0.3 * absf(sin(v * 60.0)))
			# cenefa del bajo: dos filetes y rombos bordados
			var hb := 0.76
			if v > hb and v < hb + 0.012 or v > hb + 0.1 and v < hb + 0.112:
				c = gold
			elif v >= hb + 0.012 and v <= hb + 0.1:
				var cu := fmod(u * 8.0, 1.0) - 0.5
				var cv := (v - (hb + 0.056)) / 0.044
				var dd := absf(cu) * 2.0 + absf(cv)
				if dd < 0.75:
					c = gold.lerp(gold.lightened(0.4), 1.0 - dd / 0.75) if dd < 0.5 or dd > 0.62 else c1.darkened(0.2)
			elif v > hb + 0.112:
				c = c1.darkened(0.12)
			img.set_pixel(px, py, c)
	return _done(key, img)


## Copia de `mesh` sin índices y con UV: "y" cilíndrica (u = ángulo, v = 0 arriba → 1 abajo según su AABB),
## "sph" esférica respecto al origen (v = ángulo polar / PI), "z" para toros. Cada triángulo que cruza la costura se corrige
## sumando 1 a u (las texturas se repiten), así no hay franja estirada.
static func uv(mesh: Mesh, mode: String) -> Mesh:
	var key := "%d|%s" % [mesh.get_instance_id(), mode]
	if _m.has(key):
		return _m[key]
	var src := mesh.surface_get_arrays(0)
	var v0: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var n0: PackedVector3Array = src[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = src[Mesh.ARRAY_INDEX] if src[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if idx.is_empty():
		idx.resize(v0.size())
		for i in v0.size():
			idx[i] = i
	var ab := mesh.get_aabb()
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uvs := PackedVector2Array()
	for i in range(0, idx.size(), 3):
		var tri: Array[Vector2] = []
		for k in 3:
			var p := v0[idx[i + k]]
			var u := atan2(p.x, p.z) / TAU + 0.5
			var w := 0.0
			if mode == "z": # toros (en el plano XY, girados PI/2 en X): v de delante a atrás = de arriba abajo
				u = atan2(p.x, p.y) / TAU + 0.5
				w = (ab.end.z - p.z) / maxf(ab.size.z, 1e-6)
			elif mode == "sph":
				w = acos(clampf(p.y / maxf(p.length(), 1e-6), -1.0, 1.0)) / PI
			else:
				w = (ab.end.y - p.y) / maxf(ab.size.y, 1e-6)
			if (Vector2(p.x, p.y) if mode == "z" else Vector2(p.x, p.z)).length() < 1e-5:
				u = -1.0 # polo/punta: se arregla abajo con la media de los otros dos
			tri.append(Vector2(u, w))
		var us: Array[float] = []
		for t in tri:
			if t.x >= 0.0:
				us.append(t.x)
		if us.size() > 1 and us.max() - us.min() > 0.5:
			for k in 3:
				if tri[k].x >= 0.0 and tri[k].x < 0.5:
					tri[k].x += 1.0
		for k in 3:
			if tri[k].x < 0.0:
				var s := 0.0
				var c := 0
				for t in tri:
					if t.x >= 0.0:
						s += t.x
						c += 1
				tri[k].x = s / c if c > 0 else 0.5
		for k in 3:
			v.append(v0[idx[i + k]])
			n.append(n0[idx[i + k]])
			uvs.append(tri[k])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uvs
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_m[key] = m
	return m


## StandardMaterial3D con textura; `uv_mode` se guarda en la meta "uv" para que hero_model._add ponga UV a
## la malla. Si la textura trae el color propio (pelo, metal, capa), `c` es blanco.
static func mat(c: Color, tex: Texture2D, uv_mode: String, rough := 0.7, metal_k := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.albedo_texture = tex
	m.roughness = rough
	m.metallic = metal_k
	m.set_meta("uv", uv_mode)
	return m
