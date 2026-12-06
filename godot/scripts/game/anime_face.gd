## Cara de estilo anime para los modelos de personaje (hero_model.gd, mage_model.gd): una textura procedural
## pequeña (ojos grandes con iris de color, pupila y dos brillos, pestañas, cejas, nariz, boca y rubor) pintada
## con Image una sola vez por combinación de colores, sobre un parche curvo pegado a la esfera de la cabeza.
## El material es un StandardMaterial3D sombreado con recorte alfa: en modo anime el Converter lo pasa a toon
## (sin contorno) y en el clásico se ve igual pero con luz normal.
extends RefCounted

const TEX := 256
static var _tex := {} # clave de colores -> ImageTexture
static var _mesh := {} # radio -> ArrayMesh


## Ventana del parche en unidades del radio: |x| < W y |y - YC| < W (proyección plana de frente).
const W := 0.62
const YC := -0.12


static func _ell(x: float, y: float, cx: float, cy: float, a: float, b: float) -> float:
	var dx := (x - cx) / a
	var dy := (y - cy) / b
	return dx * dx + dy * dy


## Pinta la cara en coordenadas 0..1 (u a la derecha de la imagen, v hacia abajo). fem: pestañas más marcadas.
static func texture(iris: Color, brow: Color, skin: Color, fem := false) -> ImageTexture:
	var key := "%s|%s|%s|%s" % [iris.to_html(), brow.to_html(), skin.to_html(), fem]
	if _tex.has(key):
		return _tex[key]
	var img := Image.create(TEX, TEX, false, Image.FORMAT_RGBA8)
	img.fill(Color(skin.r, skin.g, skin.b, 0.0))
	var lash := Color(0.16, 0.09, 0.08)
	var lash2 := Color(0.42, 0.24, 0.2)
	var white := Color(0.99, 0.98, 1.0)
	var iris_d := iris.darkened(0.45)
	var iris_l := iris.lightened(0.35)
	var pupil := iris.darkened(0.82)
	var blush := Color(1.0, 0.55, 0.55)
	var mouth := Color(0.62, 0.26, 0.26)
	var lt := 0.036 if fem else 0.03 # grosor del párpado superior
	var sides: Array[float] = [-1.0, 1.0]
	for py in TEX:
		var y := (py + 0.5) / TEX
		for px in TEX:
			var x := (px + 0.5) / TEX
			var c := Color(0, 0, 0, 0)
			# rubor suave en las mejillas (opaco, mezclado con el color de la piel para que no se note el borde)
			for s in sides:
				var e := _ell(x, y, 0.5 + s * 0.33, 0.72, 0.09, 0.04)
				if e < 1.0:
					var k := (1.0 - e) * 0.55
					if k > 0.06:
						c = skin.lerp(blush, k)
			# nariz: un trazo corto y claro
			if absf(x - 0.515) < 0.008 and y > 0.72 and y < 0.75:
				c = skin.darkened(0.18)
			# boca pequeña con una sonrisa leve
			var mx := (x - 0.5) / 0.045
			if absf(mx) < 1.0:
				var my := 0.855 + 0.012 * mx * mx
				if absf(y - my) < 0.007:
					c = mouth
			for s in sides:
				var cx := 0.5 + s * 0.245
				var cy := 0.53
				var a := 0.125
				var b := 0.16
				# ceja fina y arqueada
				var bx := (x - cx - s * 0.012) / 0.11
				if absf(bx) < 1.0:
					var by := cy - 0.25 - 0.03 * (1.0 - bx * bx) + s * bx * 0.015
					if absf(y - by) < 0.011 * (1.0 - 0.5 * absf(bx)) + 0.003:
						c = brow
				var e1 := _ell(x, y, cx, cy, a, b)
				var top := cy - b * 0.7 # el párpado superior es casi recto
				if e1 < 1.0 and y >= top:
					c = white
					var ei := _ell(x, y, cx, cy + 0.018, 0.085, 0.13)
					if ei < 1.0:
						var t := clampf((y - (cy - 0.11)) / 0.25, 0.0, 1.0)
						c = iris_d.lerp(iris_l, t * t)
						if ei > 0.78:
							c = c.darkened(0.35) # anillo oscuro del iris
						if _ell(x, y, cx, cy + 0.03, 0.038, 0.062) < 1.0:
							c = pupil
					# sombra del párpado sobre el ojo
					if y < top + 0.026:
						c = c.darkened(0.18)
					# dos brillos blancos (luz arriba a la izquierda en los dos ojos)
					if _ell(x, y, cx - 0.032, cy - 0.04, 0.03, 0.032) < 1.0 or _ell(x, y, cx + 0.035, cy + 0.06, 0.014, 0.014) < 1.0:
						c = white
				# párpado superior grueso con el rabillo exterior hacia arriba
				var ex := (x - cx) / a
				if absf(ex) < 1.12 + (0.12 if fem else 0.0):
					var lid := top - 0.004 + maxf(0.0, (absf(ex) - 0.55)) * 0.07
					if s * ex > 0.8:
						lid -= (s * ex - 0.8) * 0.06
					if y > lid - lt and y < lid + 0.006 and (e1 < 1.25 or s * ex > 0.8):
						c = lash
				# pestaña inferior fina
				if e1 > 0.93 and e1 < 1.1 and y > cy + b * 0.5:
					c = lash2
			img.set_pixel(px, py, c)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_tex[key] = t
	return t


## Parche curvo sobre una esfera de radio r centrada en el origen (lado +z), con UV planas de la ventana W/YC.
static func mesh(r: float) -> ArrayMesh:
	if _mesh.has(r):
		return _mesh[r]
	var n := 12
	var v := PackedVector3Array()
	var nm := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for j in n + 1:
		for i in n + 1:
			var u := float(i) / n
			var w := float(j) / n
			var x := (u - 0.5) * 2.0 * W
			var y := YC - (w - 0.5) * 2.0 * W
			var z := sqrt(maxf(0.0, 1.0 - x * x - y * y))
			var p := Vector3(x, y, z)
			v.append(p * r)
			nm.append(p.normalized())
			uv.append(Vector2(u, w))
	for j in n:
		for i in n:
			var a := j * (n + 1) + i
			var b := a + 1
			var c := b + n + 1
			var d := a + n + 1
			idx.append_array([a, b, c, a, c, d])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nm
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_mesh[r] = m
	return m


## Añade la cara («Face») delante de una cabeza esférica de radio r en `pos` (mismo escalado que la cabeza).
static func add(parent: Node3D, pos: Vector3, r: float, scl: Vector3, iris: Color, brow: Color, skin: Color, fem := false) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = texture(iris, brow, skin, fem)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.roughness = 0.6
	var mi := MeshInstance3D.new()
	mi.name = "Face"
	mi.rotation_order = EULER_ORDER_XYZ
	mi.mesh = mesh(r * 1.006)
	mi.material_override = m
	mi.position = pos
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("no_outline", true)
	parent.add_child(mi)
	return mi
