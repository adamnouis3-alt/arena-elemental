extends RefCounted
## Malla de arbusto hecha de tarjetas con recorte alfa (atlas assets/flora/arbusto_hojas.png, 2x2).
## Cada tarjeta es un ramillete que nace hacia el centro de la mata y apunta hacia fuera, como las
## ramas de una zarza; las normales son esféricas para que la mata se ilumine como un volumen.
## La altura local va de 0 a HEIGHT (el shader dobla más las puntas). Detalle: ~40 tarjetas; lejos: 14.
const HEIGHT := 1.25
const RADIUS := 0.92
const ATLAS := "res://assets/flora/arbusto_hojas.png"
const SHADER := preload("res://landscape/bush_foliage.gdshader")

## Celdas del atlas: 0 verde oscuro, 1 brotes claros, 2 con bayas, 3 oliva.
static func cell_uv(cell: int) -> Rect2:
	return Rect2(float(cell % 2) * .5, float(cell / 2) * .5, .5, .5)


static func material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("atlas", load(ATLAS))
	m.set_shader_parameter("bush_height", HEIGHT)
	return m


static func build(seed_id: int, berry: bool, detailed: bool) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_id
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center := Vector3(0., HEIGHT * .38, 0.)
	var cards := 40 if detailed else 14
	var size_k := 1.0 if detailed else 1.45
	# Núcleo: dos planos cruzados grandes, para que la mata no se transparente por el centro.
	for k in 2:
		var a := rng.randf() * PI + float(k) * PI * .5
		var right := Vector3(cos(a), 0., sin(a))
		_card(st, Vector3(0., -.04, 0.), right, Vector3.UP, RADIUS * 1.5, HEIGHT * .95, 0 if k == 0 else 3, Color(.86, .9, .84, .25), center)
	for i in cards:
		# Punto sobre un elipsoide algo achatado; más tarjetas arriba y en el contorno.
		var az := float(i) * 2.39996 + rng.randf_range(-.3, .3)
		var el := lerpf(.05, 1.35, pow(rng.randf(), .8))
		var out := Vector3(cos(az) * cos(el * .9), sin(el * .9) * 1.1 + .12, sin(az) * cos(el * .9)).normalized()
		var tip := center + Vector3(out.x * RADIUS, out.y * HEIGHT * .62, out.z * RADIUS)
		var base := center.lerp(tip, rng.randf_range(.05, .3))
		base.y = maxf(base.y - .25, -.03)
		var up := (tip - base).normalized()
		# Gira la tarjeta sobre su eje para que no se vea de canto desde ningún lado.
		var side := up.cross(Vector3(rng.randf_range(-1, 1), rng.randf_range(-.2, .2), rng.randf_range(-1, 1))).normalized()
		if side.length_squared() < .01: side = Vector3.RIGHT
		var length := base.distance_to(tip) * rng.randf_range(1.05, 1.3) * size_k
		var width := length * rng.randf_range(.78, 1.0)
		var cell: int
		if berry and out.y > -.1 and rng.randf() < .5: cell = 2
		else: cell = [0, 0, 1, 3][rng.randi() % 4] if berry else [0, 1, 3][rng.randi() % 3]
		var depth := clampf(.45 + .55 * out.y + rng.randf_range(-.1, .1), .2, 1.)
		var tint := Color(rng.randf_range(.9, 1.06), rng.randf_range(.94, 1.06), rng.randf_range(.88, 1.), depth)
		_card(st, base, side, up, width, length, cell, tint, center)
	st.index()
	var mesh := st.commit()
	return mesh


## Tarjeta: base en `base`, se extiende `length` hacia `up` y `width` a lo ancho de `side`.
static func _card(st: SurfaceTool, base: Vector3, side: Vector3, up: Vector3, width: float, length: float, cell: int, tint: Color, center: Vector3) -> void:
	var r := cell_uv(cell)
	var half := side * width * .5
	var corners := [base - half, base + half, base + half + up * length, base - half + up * length]
	var uvs := [Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.end.y), Vector2(r.end.x, r.position.y), r.position]
	for tri in [[0, 1, 2], [0, 2, 3]]:
		for k in tri:
			var p: Vector3 = corners[k]
			# Normal esférica (desde el centro de la mata), con algo de cielo.
			var n := ((p - center).normalized() + Vector3.UP * .35).normalized()
			st.set_normal(n)
			st.set_color(tint)
			st.set_uv(uvs[k])
			st.add_vertex(p)
