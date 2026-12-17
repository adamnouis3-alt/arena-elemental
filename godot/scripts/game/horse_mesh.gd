## The AI-made horse: a mesh generated with TRELLIS (MIT) from a reference picture of a black war horse,
## fitted in Blender to oath_horse.gd's frame (-Z forward, ground y 0, hooves on FRONT_SOLE / HIND_SOLE),
## decimated to ~10k triangles. Its coats are painted from scratch into one atlas (PAINT, a tile per coat:
## tools/blender/horse_paint.py), nothing kept of the AI texture; coat_mesh() points the UVs at the coat's
## tile, so one mesh wears every coat and toon_kit.gd cel-shades it like the rest of the game.
##
## bake() (run by tools/bake_horse_mesh.gd) skins it to the Gait's 33 bones: legs to their chains, the
## neck, head and ears, the mane to the mane bones and the tail to the tail bones (both swing in the
## gait), the rest to the trunk. It stores, per vertex, COLOR = (hair, leg, leg index / 4, 1): the regions
## the painter and the barding read.
## This horse's neck, head and tail sit lower than the procedural one's, so the Gait turns them about
## the pivots below (pivots()), and its stride is shortened (REACH) so the fused hocks and tail don't tear.
## The mane's hanging locks are told from the neck by shape (_mane_overhang()) and tagged as hair.
## The natural coats also get muscle (_shape) and flowing hair, nostrils and mouth (horse_hair.gd).
## Rebuild: tools/blender/fit_horse.py, tools/bake_horse_mesh.gd, then the paint: tools/blender/horse_maps.py,
## tools/dump_horse_paint.gd and tools/blender/horse_paint.py.
extends RefCounted

const OH := preload("res://scripts/game/oath_horse.gd")
const OK := preload("res://scripts/game/oath_kit.gd")
const HAIR := preload("res://scripts/game/horse_hair.gd")

const BODY := "res://assets/caballo/caballo_body.res"
## Passes of _smooth() over the weights.
const SMOOTHING := 6
## Passes of _smooth_normals().
const NORMAL_SMOOTHING := 4
## The Gait's stride for this hide (Gait.reach).
const REACH := 0.74
## The coats, painted (tools/blender/horse_paint.py): coat, hair, markings, hooves and form, texel by texel,
## a tile per coat in OH.COATS order then "sombra", PAINT_COLS tiles across.
const PAINT := "res://assets/caballo/caballo_coats.png"
const PAINT_COLS := 3
## The shade map is stored /1.1 (8-bit); the material multiplies it back.
const SHADE_GAIN := 1.1

# This horse's landmarks (horse frame, rest pose).
const NECK_BASE := Vector3(0.0, 1.32, -0.55)
const NECK_MID := Vector3(0.0, 1.5, -0.85)
const POLL := Vector3(0.0, 1.7, -1.2)
## Under the jaw: the head is what lies ahead of the line from here to the poll.
const THROAT := Vector3(0.0, 1.2, -1.02)
## The right ear's root (the left mirrors it).
const EAR := Vector3(0.07, 1.72, -1.32)
## Where the tuft of mane at the poll (between and behind the ears) swings from: its own bone, OH.FORELOCK.
const FORELOCK := Vector3(0.0, 1.74, -1.25)
const MUZZLE := Vector3(0.0, 1.3, -1.58)
## The right eye's centre (the left mirrors it), set a little into the head so the ball bulges out of the socket.
const EYE := Vector3(0.115, 1.6, -1.38)
const EYE_R := 0.032
const FOREHEAD := Vector3(0.0, 1.7, -1.38)
## The lower edge of the mane's locks down the neck (poll end, withers end).
const MANE_EDGE := [Vector3(0.0, 1.68, -1.1), Vector3(0.0, 1.3, -0.3)]
## _mane_overhang(): the mane's locks are looked for ahead of this z and above this height, and count
## from this much further out than the neck's bare side.
const MANE_ZONE_Z := -0.2
const MANE_ZONE_Y := 0.95
const MANE_OVERHANG := 0.012
## How far below MANE_EDGE the longest locks hang.
const MANE_LOCK := 0.3
const DOCK := Vector3(0.0, 1.28, 0.78)
const TAIL_MID := Vector3(0.0, 0.95, 0.9)
const TAIL_LOW := Vector3(0.0, 0.55, 0.93)
const TAIL_END := Vector3(0.0, 0.03, 0.92)


static func available() -> bool:
	return ResourceLoader.exists(BODY)


## Where the Gait turns this horse's neck, head, ears and tail.
static func pivots() -> Dictionary:
	return {"neck_base": NECK_BASE, "neck_mid": NECK_MID, "poll": POLL, "ear": EAR, "forelock": FORELOCK,
			"dock": DOCK, "tail_mid": TAIL_MID, "tail_low": TAIL_LOW}


## The skinned hide in a coat's colours (shared per coat), with dark eyes and a catch-light (`eyes` false:
## none, for a steed that brings its own).
static func coat_mesh(coat_name: String, eyes := true, valley_natural := false) -> ArrayMesh:
	valley_natural = valley_natural and coat_name != "sombra"
	return OK.shared("horse/ai/%s/%s/%s" % [coat_name, eyes, valley_natural], func() -> ArrayMesh:
		var base: ArrayMesh = load(BODY)
		var arrays := base.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var tags: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var colours := OH.scheme(coat_name)
		var paint := PackedColorArray()
		paint.resize(verts.size())
		# the coat is painted in its tile of PAINT: the vertices stay white and the UVs move to the tile, so
		# every coat shares one material (the horses' own copies of it survive a change of coat)
		var names: Array = OH.COATS + ["sombra"]
		var tile := maxi(names.find(coat_name), 0)
		var grid := Vector2(PAINT_COLS, ceili(float(names.size()) / PAINT_COLS))
		var at := Vector2(tile % PAINT_COLS, tile / PAINT_COLS)
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var stable_uv := PackedVector2Array()
		if valley_natural: stable_uv.resize(verts.size())
		for i in verts.size():
			paint[i] = Color.WHITE
			if valley_natural:
				paint[i] = Color(clampf(.5+verts[i].x/1.5,0.,1.), tags[i].r, 1.0, 1.0)
				stable_uv[i] = Vector2(verts[i].y,verts[i].z)
			uvs[i] = (uvs[i] + at) / grid
		var natural := coat_name != "sombra" # el corcel sombrío se queda como estaba
		_sharpen_legs(arrays, tags)
		if natural:
			_shape(arrays, tags)
		arrays[Mesh.ARRAY_COLOR] = paint
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		if valley_natural: arrays[Mesh.ARRAY_TEX_UV2] = stable_uv
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, material(valley_natural))
		if eyes:
			_add_eyes(mesh, coat_colour(FOREHEAD, Color(0, 0, 0, 1), colours).darkened(0.35),valley_natural)
		if natural:
			var shaped := base.surface_get_arrays(0)
			_sharpen_legs(shaped, tags)
			_shape(shaped, tags)
			HAIR.dress(mesh, shaped, coat_name,valley_natural)
		return mesh)


## Patas rígidas (petición del usuario: la mano se doblaba entera como un plátano). bake() suaviza los pesos
## SMOOTHING veces y eso reparte el giro de la rodilla y del menudillo por todo el antebrazo y la caña. Por debajo
## del codo (manos) y de la babilla (patas), lo que la piel da a los huesos de la pata se reparte otra vez a lo largo
## de la cadena, cada tramo rígido y la mezcla solo en una franja estrecha en cada articulación.
const LEG_BLEND := {true: [0.13, 0.07, 0.05, 0.03, 0.025], false: [0.15, 0.08, 0.035, 0.025]}

static func _sharpen_legs(arrays: Array, tags: PackedColorArray) -> void:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var legs := _leg_chains()
	for i in verts.size():
		if tags[i].g < 0.05:
			continue
		var leg_i := clampi(roundi(tags[i].b * 4.0), 0, 3)
		var L: Dictionary = legs[leg_i]
		var joints: PackedVector3Array = L.line
		var below: float = joints[2].y if L.front else joints[1].y # el codo / la babilla
		var k := 1.0 - smoothstep(below - 0.04, below + 0.08, verts[i].y)
		if k <= 0.0:
			continue
		var own := {}
		var share := 0.0
		for n in 4:
			var b := bones[i * 4 + n]
			var w := weights[i * 4 + n]
			if w <= 0.0:
				continue
			own[b] = own.get(b, 0.0) + w
			if b >= OH.LEG0:
				share += w
		if share <= 0.0:
			continue
		var fresh := {}
		var fsum := 0.0
		for p: Array in OK.SkinKit.chain_weights(verts[i], L.reach, L.chain, PackedFloat32Array(LEG_BLEND[L.front])):
			if int(p[0]) >= OH.LEG0:
				fresh[int(p[0])] = float(p[1])
				fsum += float(p[1])
		if fsum <= 0.0:
			continue
		var mixed := {}
		for b in own:
			mixed[b] = own[b] * (1.0 - k) if b >= OH.LEG0 else own[b]
		for b in fresh:
			mixed[b] = mixed.get(b, 0.0) + share * k * fresh[b] / fsum
		var pairs := []
		for b in mixed:
			pairs.append([b, mixed[b]])
		pairs = _top4(pairs)
		var tot := 0.0
		for p in pairs:
			tot += float(p[1])
		for n in 4:
			bones[i * 4 + n] = int(pairs[n][0]) if n < pairs.size() else 0
			weights[i * 4 + n] = float(pairs[n][1]) / tot if n < pairs.size() else 0.0
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights


## Músculo sobre la malla (bultos y surcos suaves a lo largo de la normal) y, bajo los mechones, la crin y la cola
## recogidas para que no asome el bulto del modelo original. Elipsoides: centro (x se refleja), radios, empuje.
const MUSCLES := [
	[Vector3(0.20, 1.20, -0.52), Vector3(0.16, 0.22, 0.17), 0.036], # hombro
	[Vector3(0.20, 1.02, -0.66), Vector3(0.12, 0.13, 0.12), 0.022], # punta del hombro
	[Vector3(0.20, 1.12, -0.33), Vector3(0.06, 0.24, 0.055), -0.022], # surco tras el hombro
	[Vector3(0.09, 0.98, -0.74), Vector3(0.07, 0.15, 0.10), 0.028], # pecho
	[Vector3(0.17, 0.80, -0.58), Vector3(0.09, 0.15, 0.10), 0.022], # antebrazo
	[Vector3(0.20, 1.25, 0.50), Vector3(0.17, 0.19, 0.19), 0.039], # grupa
	[Vector3(0.18, 0.95, 0.62), Vector3(0.13, 0.17, 0.13), 0.028], # muslo
	[Vector3(0.22, 1.05, 0.40), Vector3(0.07, 0.20, 0.055), -0.018], # surco del muslo
	[Vector3(0.10, 1.42, -0.72), Vector3(0.09, 0.07, 0.07), -0.014], # gotera de la yugular
	[Vector3(0.12, 1.54, -0.74), Vector3(0.08, 0.10, 0.10), 0.020], # cuello
	[Vector3(0.09, 1.60, -1.10), Vector3(0.05, 0.075, 0.07), 0.017], # carrillo (masetero)
	[Vector3(0.09, 1.50, -1.20), Vector3(0.045, 0.055, 0.055), -0.011], # hueco bajo el carrillo
	[Vector3(0.10, 1.755, -1.15), Vector3(0.045, 0.025, 0.045), 0.015], # arco del ojo
	[Vector3(0.06, 1.37, -1.28), Vector3(0.045, 0.05, 0.045), 0.013], # ala del ollar
]


static func _shape(arrays: Array, tags: PackedColorArray) -> void:
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in v.size():
		var p := v[i]
		if tags[i].r > 0.5:
			if p.z > 0.5: # cola: hacia su eje (solo detrás de la grupa: más cerca rasgaba la piel)
				var k := 0.38 * smoothstep(1.25, 1.0, p.y) * smoothstep(0.74, 0.9, p.z)
				p.x *= 1.0 - k
				p.z = lerpf(p.z, 0.87, k * 0.8)
			elif absf(p.x) > 0.09 and p.z > -1.0: # los colgajos de la crin, pegados al cuello
				p.x = signf(p.x) * (0.05 + (absf(p.x) - 0.05) * 0.15)
		else:
			# desplazamiento en función solo de la posición (radial desde el centro de cada músculo): las láminas
			# que se solapan se mueven juntas y no se abren grietas (con la normal de cada vértice sí)
			var sx := 1.0 if p.x >= 0.0 else -1.0
			var move := Vector3.ZERO
			for m: Array in MUSCLES:
				var c: Vector3 = m[0]
				var rel := Vector3(absf(p.x), p.y, p.z) - c
				var q := (rel / (m[1] as Vector3)).length_squared()
				if q < 4.0 and rel.length() > 1e-4:
					var out := rel.normalized()
					move += Vector3(out.x * sx, out.y, out.z) * float(m[2]) * exp(-q * 1.2)
			p += move * smoothstep(0.03, 0.08, absf(p.x)) # la costura del lomo y del pecho no se abre
		v[i] = p
	arrays[Mesh.ARRAY_VERTEX] = v
	_smooth_surface(arrays, tags)


## Normales nuevas, promediadas entre los vértices que comparten sitio (las costuras de UV los duplican), para que los
## lomos y los costados no se vean a facetas. Mover los vértices rompía la piel (son láminas que se solapan).
static func _smooth_surface(arrays: Array, tags: PackedColorArray) -> void:
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var weld := {}
	var rep := PackedInt32Array()
	rep.resize(v.size())
	for i in v.size():
		var key := Vector3i((v[i] * 2000.0).round())
		if not weld.has(key):
			weld[key] = weld.size()
		rep[i] = weld[key]
	var n := weld.size()
	var fixed := PackedByteArray()
	fixed.resize(n)
	for i in v.size():
		if tags[i].r > 0.5 or (v[i].z < -0.97 and v[i].y > 1.25): # pelo y cabeza
			fixed[rep[i]] = 1
	# suma de las normales de cada sitio; un vértice la toma solo si la suya ya apunta casi igual (no se mezclan los pliegues)
	var acc := PackedVector3Array()
	acc.resize(n)
	var nr: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in v.size():
		acc[rep[i]] += nr[i]
	var out := nr.duplicate()
	for i in v.size():
		var m := acc[rep[i]]
		if fixed[rep[i]] == 0 and m.length() > 1e-9 and m.normalized().dot(nr[i]) > 0.9:
			out[i] = m.normalized()
	nr = out
	arrays[Mesh.ARRAY_NORMAL] = nr


## Two eyes skinned to the head, drawn flush on the face as in the toon art: an almond with a dark rim
## (the lids' line), a brown iris round a wide black pupil, a soft dome, and a catch-light.
static func _add_eyes(mesh: ArrayMesh, _skin_colour: Color, valley_natural := false) -> void:
	var eyes := SurfaceTool.new()
	var lights := SurfaceTool.new()
	for st in [eyes, lights]:
		st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hide: PackedVector3Array = (load(BODY) as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for side in [-1.0, 1.0]:
		var look: Vector3 = Vector3(side, 0.05, -0.4).normalized() # out to the side and a little forward
		var at: Vector3 = Vector3(EYE.x * side, EYE.y, EYE.z)
		# on the hide's surface: the outermost hide point near the eye's axis
		var out := -INF
		for v in hide:
			var rel := v - at
			var along := rel.dot(look)
			if (rel - look * along).length() < 0.025:
				out = maxf(out, along)
		if out > -INF:
			at += look * out
		var fwd: Vector3 = MUZZLE - at
		fwd = (fwd - look * fwd.dot(look)).normalized() # along the face toward the muzzle
		var up: Vector3 = look.cross(fwd)
		if up.y < 0.0:
			up = -up
		_almond(eyes, at, look, fwd, up,valley_natural)
		if valley_natural:
			# One small, shaded reflection. No white dots or emissive eye decoration.
			_ball(lights, at + look * .0049 + up * .0088 + fwd * .006, Vector3.ONE * .0014)
		else:
			_lashes(eyes, at, look, fwd, up)
			_ball(lights, at + look * 0.009 + up * 0.014 + fwd * 0.010, Vector3.ONE * 0.0080)
			_ball(lights, at + look * 0.006 - up * 0.006 - fwd * 0.01, Vector3.ONE * 0.003)
	eyes.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, OK.shared("horse/ai/eye/%s" % valley_natural, func() -> Material:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = .35 if valley_natural else 0.2
		m.metallic_specular = .31 if valley_natural else .5
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		return m))
	lights.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, OK.shared("horse/ai/eye_light/%s" % valley_natural, func() -> Material:
		var m := StandardMaterial3D.new()
		if valley_natural:
			m.roughness = .37
			m.metallic_specular = .33
			m.albedo_color = Color(.39,.36,.30)
		else:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED # stays white under the toon shader
			m.albedo_color = Color(0.97, 0.97, 0.92)
		return m))


## Pestañas: púas finas y curvas sobre el párpado de arriba.
static func _lashes(st: SurfaceTool, at: Vector3, look: Vector3, fwd: Vector3, up: Vector3) -> void:
	var dark := Color(0.02, 0.015, 0.012)
	for i in 9:
		var u := -0.8 + 1.5 * i / 8.0
		var root := at + fwd * u * 0.050 + up * (0.62 * pow(1.0 - u * u, 0.65) + 0.08 * u) * 0.050 + look * 0.004
		var tip := root + look * 0.0045 - up * 0.005 - fwd * (0.009 - u * 0.004) # caídas: de frente no despegan de la cara
		for p: Vector3 in [root - fwd * 0.0035, root + fwd * 0.0035, tip]:
			st.set_normal(look)
			st.set_color(dark)
			st.set_bones(PackedInt32Array([OH.HEAD, 0, 0, 0]))
			st.set_weights(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
			st.add_vertex(p)


## The almond of one eye at `at` on the face (`look` out of it, `fwd` toward the muzzle, `up`).
static func _almond(st: SurfaceTool, at: Vector3, look: Vector3, fwd: Vector3, up: Vector3, valley_natural := false) -> void:
	var half_w := .039 if valley_natural else .050
	var cols := 16
	var rows := 10
	var grid := []
	for i in cols + 1:
		var u := -1.0 + 2.0 * i / cols
		var span := 1.0 - u * u
		var top := 0.62 * pow(span, 0.65) + 0.08 * u # the upper lid arches, higher toward the muzzle
		var bottom := -0.42 * pow(span, 0.8)
		var col := []
		for j in rows + 1:
			var t := float(j) / rows
			var v := lerpf(bottom, top, t)
			var vn := t * 2.0 - 1.0
			var dome := maxf(0.0, 1.0 - u * u) * (1.0 - vn * vn)
			var relief := (.0014 + .0034 * dome) if valley_natural else (.0025 + .006 * dome)
			var p := at + fwd * u * half_w + up * v * half_w + look * relief
			var n := (look + fwd * u * 0.4 + up * vn * 0.3).normalized()
			var contrast := smoothstep(0.2, 0.9, absf(vn) * 0.8 + absf(u) * 0.55)
			var c := Color(0.58,0.30,0.07).lerp(Color(0.17,0.07,0.02),contrast)
			if valley_natural:
				c = Color(.25,.153,.090).lerp(Color(.093,.066,.048),contrast)
				c *= .91 + .09 * sin(atan2(vn, u) * 11. + 2.1 * dome)
			if absf(u) < 0.52 and vn > -0.50 and vn < 0.28:
				c = Color(0.015, 0.012, 0.012) # the pupil: a wide horizontal bar
			if absf(u) > 0.82 or t > 0.82 or t < 0.12:
				c = Color(0.02, 0.015, 0.015) # the rim: the lids' dark line, heavier on top
			col.append([p, n, c])
		grid.append(col)
	for i in cols:
		for j in rows:
			for q in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j], [i + 1, j + 1], [i, j + 1]]:
				var pt: Array = grid[q[0]][q[1]]
				st.set_color(pt[2])
				st.set_normal(pt[1])
				st.set_bones(PackedInt32Array([OH.HEAD, 0, 0, 0]))
				st.set_weights(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
				st.add_vertex(pt[0])


## A small ellipsoid at `c` with radii `r`, weighted wholly to the head; `paint` (unit direction -> Color) colours it.
static func _ball(st: SurfaceTool, c: Vector3, r: Vector3, paint := Callable()) -> void:
	var rings := 12 if paint.is_valid() else 6
	var sides := 20 if paint.is_valid() else 10
	var pts := []
	for i in rings + 1:
		var a := PI * i / rings
		for j in sides:
			var b := TAU * j / sides
			pts.append(Vector3(sin(a) * cos(b), cos(a), sin(a) * sin(b)))
	for i in rings:
		for j in sides:
			var q := [i * sides + j, i * sides + (j + 1) % sides, (i + 1) * sides + (j + 1) % sides, (i + 1) * sides + j]
			for k in [0, 1, 2, 0, 2, 3]:
				var n: Vector3 = pts[q[k]]
				if paint.is_valid():
					st.set_color(paint.call(n))
				st.set_normal(n)
				st.set_bones(PackedInt32Array([OH.HEAD, 0, 0, 0]))
				st.set_weights(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
				st.add_vertex(c + n * r)


## oath_horse.gd's bridle and reins moved onto this horse: what hangs on the head, ears and neck follows this
## horse's (lower) head and neck by those bones' weights. La silla ya no es la del caballo procedural (cajas a la
## medida de otro barril): se corta de este pelaje (saddle_parts) y se añade como superficies propias.
static func tack_mesh() -> ArrayMesh:
	return OK.shared("horse/ai/tack", func() -> ArrayMesh:
		var bridle := OK.SkinKit.new()
		OH._bridle(bridle, false)
		var src := bridle.commit()
		var shift := {OH.HEAD: POLL - OH.POLL, OH.EAR_L: POLL - OH.POLL, OH.EAR_R: POLL - OH.POLL,
				OH.NECK2: NECK_MID - OH.NECK_MID, OH.NECK1: NECK_BASE - OH.NECK_BASE,
				OH.MANE2: NECK_MID - OH.NECK_MID, OH.MANE1: NECK_BASE - OH.NECK_BASE}
		var mesh := ArrayMesh.new()
		for si in src.get_surface_count():
			var arrays := src.surface_get_arrays(si)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			for i in verts.size():
				var move := Vector3.ZERO
				for k in 4:
					move += shift.get(bones[i * 4 + k], Vector3.ZERO) * weights[i * 4 + k]
				verts[i] += move
			arrays[Mesh.ARRAY_VERTEX] = verts
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(si, src.surface_get_material(si))
		for part in saddle_parts():
			var pm: ArrayMesh = part[0]
			for si in pm.get_surface_count():
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, pm.surface_get_arrays(si))
				mesh.surface_set_material(mesh.get_surface_count() - 1, part[1] if part[1] != null else pm.surface_get_material(si))
		return mesh)


# --- Saddle --------------------------------------------------------------------
## Silla de montar hecha del propio pelaje, como la barda (petición del usuario: las cajas de antes flotaban):
## manta con el borde curvo y un ribete dorado, asiento acolchado con perilla y borrén, faldones con almohadilla
## para la rodilla, cincha bajo el vientre, aciones y estribos a la anchura real del barril. Devuelve
## [[ArrayMesh, Material], ...] (pieles sobre los huesos del caballo, el lomo manda).
const SADDLE_CLOTH := Color(0.12, 0.3, 0.17)
const SADDLE_TRIM := Color(0.78, 0.6, 0.26)
const SADDLE_SEAT := Color(0.36, 0.2, 0.1)
const SADDLE_FLAP := Color(0.28, 0.15, 0.08)
const STIRRUP_Z := -0.04 # un poco por delante del centro del asiento, bajo los pies del jinete

## La perilla de la silla (marco del caballo, morro hacia -Z): [base sobre el asiento, punta] de un pomo de cuero que
## sube por delante del asiento; la mano de las riendas del jinete lo agarra (ride_motion.gd, rider_legs.gd).
static func horn() -> Array:
	return OK.shared("horse/ai/horn", func() -> Array:
		var v: PackedVector3Array = (load(BODY) as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var top := 1.3
		for p in v:
			if absf(p.x) < 0.05 and absf(p.z - HORN_Z) < 0.05:
				top = maxf(top, p.y)
		var base := Vector3(0.0, top + 0.035 + 0.05, HORN_Z) # sobre la piel, el grosor del asiento y su subida delantera
		return [base, base + Vector3(0.0, 0.11, -0.025)])

const HORN_Z := -0.19

static func saddle_parts() -> Array:
	return OK.shared("horse/ai/saddle", func() -> Array:
		var a := (load(BODY) as ArrayMesh).surface_get_arrays(0)
		var hide := {"v": a[Mesh.ARRAY_VERTEX], "n": a[Mesh.ARRAY_NORMAL], "b": a[Mesh.ARRAY_BONES],
				"w": a[Mesh.ARRAY_WEIGHTS], "tag": a[Mesh.ARRAY_COLOR]}
		var weld := _weld(hide.v)
		var tris := PackedInt32Array()
		for i in (a[Mesh.ARRAY_INDEX] as PackedInt32Array):
			tris.append(weld[i])
		var hem := func(z: float) -> float: # borde de la manta: más bajo en el centro, esquinas redondeadas
			return 1.02 + 0.16 * pow((z - 0.02) / 0.36, 2.0)
		var fhem := func(z: float) -> float: # borde del faldón
			return 1.07 + 0.13 * pow((z + 0.02) / 0.16, 2.0)
		var picks := {}
		for k in ["cloth", "trim", "seat", "flap", "knee", "girth"]:
			var b := PackedByteArray()
			b.resize(hide.v.size())
			picks[k] = b
		var xb := {} # mitad del ancho del barril a cada altura (para las aciones)
		for i in hide.v.size():
			if weld[i] != i:
				continue
			var p: Vector3 = hide.v[i]
			var n: Vector3 = hide.n[i]
			if (hide.tag[i] as Color).r > 0.5: # crin y cola
				continue
			var legs := 0.0
			for k in 4:
				if hide.b[i * 4 + k] >= OH.LEG0:
					legs += hide.w[i * 4 + k]
			if legs > 0.3:
				continue
			if absf(p.z - STIRRUP_Z) < 0.06:
				var yk := snappedf(p.y, 0.05)
				xb[yk] = maxf(float(xb.get(yk, 0.0)), absf(p.x))
			var cloth: bool = p.z > -0.34 and p.z < 0.38 and n.y > -0.35 and p.y > hem.call(p.z)
			picks.cloth[i] = int(cloth)
			picks.trim[i] = int(cloth and (p.y < hem.call(p.z) + 0.035 or p.z < -0.31 or p.z > 0.35))
			picks.seat[i] = int(p.z > -0.2 and p.z < 0.25 and absf(p.x) < 0.2 and n.y > 0.4 and p.y > 1.28)
			var flap: bool = p.z > -0.18 and p.z < 0.14 and absf(p.x) > 0.12 and n.y < 0.6 and p.y < 1.38 and p.y > fhem.call(p.z)
			picks.flap[i] = int(flap)
			picks.knee[i] = int(flap and p.z < -0.13)
			picks.girth[i] = int(absf(p.z + 0.24) < 0.03 and p.y < 1.12)
		var near := _neighbours(hide.v.size(), tris)
		for k in picks:
			picks[k] = _close(picks[k], near, 2)
		var seat_rise := func(p: Vector3) -> float: # perilla baja delante, borrén alto detrás
			return 0.06 * smoothstep(-0.1, -0.2, p.z) + 0.12 * smoothstep(0.12, 0.25, p.z) * (1.0 - 0.5 * absf(p.x) / 0.2)
		var parts := [
			[_shell(hide, tris, picks.cloth, 0.012, 0.01, 1), OK.surface(SADDLE_CLOTH, 0.95, 0.0, "cloth", 6.0)],
			[_shell(hide, tris, picks.trim, 0.017, 0.012, 1), OK.surface(SADDLE_TRIM, 0.45, 0.55)],
			[_shell(hide, tris, picks.flap, 0.026, 0.012, 1), OK.surface(SADDLE_FLAP, 0.6, 0.0, "leather", 3.0)],
			[_shell(hide, tris, picks.knee, 0.042, 0.02, 1), OK.surface(SADDLE_FLAP.darkened(0.15), 0.6, 0.0, "leather", 3.0)],
			[_shell(hide, tris, picks.seat, 0.035, 0.03, 0, seat_rise), OK.surface(SADDLE_SEAT, 0.55, 0.0, "quilt", 4.0)],
			[_shell(hide, tris, picks.girth, 0.012, 0.01, 1), OK.surface(SADDLE_FLAP.darkened(0.2), 0.65, 0.0, "leather", 3.0)],
		]
		# aciones y estribos, por fuera del faldón, a la anchura de este barril
		var wx := func(y: float) -> float:
			var best := 0.3
			var bd := INF
			for yk in xb:
				if absf(float(yk) - y) < bd:
					bd = absf(float(yk) - y)
					best = float(xb[yk])
			return best
		var kit := OK.SkinKit.new()
		kit.bones = OH.TRUNK
		kit.color = Color.WHITE
		kit.use(OK.surface(SADDLE_FLAP.darkened(0.25), 0.6, 0.0, "leather", 3.0))
		for side: float in [-1.0, 1.0]:
			kit.tube(PackedVector3Array([Vector3(side * (wx.call(1.32) + 0.03), 1.33, STIRRUP_Z), Vector3(side * (wx.call(1.15) + 0.045), 1.15, STIRRUP_Z),
					Vector3(side * (wx.call(1.0) + 0.06), 0.99, STIRRUP_Z)]), PackedVector2Array([Vector2(0.018, 0.005), Vector2(0.018, 0.005),
					Vector2(0.018, 0.005)]), 4, Vector3.FORWARD)
		kit.paint()
		kit.use(OH.metal_material())
		for side: float in [-1.0, 1.0]:
			var c := Vector3(side * (wx.call(1.0) + 0.06), 0.93, STIRRUP_Z)
			var loop := PackedVector3Array()
			var thick := PackedVector2Array()
			for i in 11:
				var t := TAU * i / 10.0
				loop.append(c + Vector3(0.0, 0.06 * cos(t), 0.058 * sin(t)))
				thick.append(Vector2(0.01, 0.018 if cos(t) < -0.7 else 0.01)) # la planta del estribo, más ancha
			kit.tube(loop, thick, 5, Vector3.RIGHT)
		# la perilla: un poste corto de cuero con un pomo arriba, donde agarra la mano
		var hn: Array = horn()
		var hb: Vector3 = hn[0]
		var ht: Vector3 = hn[1]
		kit.use(OK.surface(SADDLE_SEAT.darkened(0.1), 0.5, 0.0, "leather", 4.0))
		kit.tube(PackedVector3Array([hb - Vector3(0, 0.05, 0), hb, hb.lerp(ht, 0.7), ht, ht + Vector3(0, 0.025, -0.006)]),
				PackedVector2Array([Vector2(0.05, 0.035), Vector2(0.032, 0.026), Vector2(0.024, 0.02), Vector2(0.034, 0.03), Vector2(0.012, 0.01)]), 10, Vector3.FORWARD)
		kit.paint()
		parts.append([kit.commit(), null])
		return parts)


# --- Barding -----------------------------------------------------------------
## The shadow steeds' armour, cut from the hide itself: each plate is a patch of the body pushed out
## along its normals and given a rim, skinned like the hide under it, so it fits the head, chest and
## back and moves with them. Thorns are cones skinned to the plate vertex they grow from.
## Returns name -> ArrayMesh: "chanfron", "breast", "pad", "seat" (plates) and "thorns".
static func barding() -> Dictionary:
	return OK.shared("horse/ai/barding", func() -> Dictionary:
		var a := (load(BODY) as ArrayMesh).surface_get_arrays(0)
		var hide := {"v": a[Mesh.ARRAY_VERTEX], "n": a[Mesh.ARRAY_NORMAL], "b": a[Mesh.ARRAY_BONES],
				"w": a[Mesh.ARRAY_WEIGHTS], "tag": a[Mesh.ARRAY_COLOR]}
		var weld := _weld(hide.v)
		var tris := PackedInt32Array()
		for i in (a[Mesh.ARRAY_INDEX] as PackedInt32Array):
			tris.append(weld[i])
		var down := (MUZZLE - POLL).normalized()
		var front := Vector3.RIGHT.cross(down) # out of the forehead
		var face := POLL.distance_to(MUZZLE)
		var chanfron := PackedByteArray()
		var breast := PackedByteArray()
		var pad := PackedByteArray()
		var seat := PackedByteArray()
		chanfron.resize(hide.v.size())
		breast.resize(hide.v.size())
		pad.resize(hide.v.size())
		seat.resize(hide.v.size())
		for i in hide.v.size():
			if weld[i] != i:
				continue
			var p: Vector3 = hide.v[i]
			var n: Vector3 = hide.n[i]
			var tag: Color = hide.tag[i]
			if tag.r > 0.5: # mane and tail hair stay bare
				continue
			var legs := 0.0
			var head := 0.0
			var limb := 0.0 # below the shoulder and the hip: what no plate may ride on
			for k in 4:
				var bone: int = hide.b[i * 4 + k]
				if bone >= OH.LEG0:
					legs += hide.w[i * 4 + k]
				elif bone == OH.HEAD:
					head += hide.w[i * 4 + k]
				if bone >= OH.LEG0 and (bone - OH.LEG0) % 5 >= 2:
					limb += hide.w[i * 4 + k]
			var along := (p - POLL).dot(down) / face
			chanfron[i] = int(head > 0.6 and along > 0.06 and along < 0.8 and n.dot(front) > 0.15
					and absf(p.x) < lerpf(0.115, 0.06, along))
			breast[i] = int(limb < 0.3 and head < 0.1 and p.z < -0.5 and p.z > -1.05 and p.y > 0.9 and p.y < 1.45 and n.z < -0.2 and absf(p.x) < 0.34)
			pad[i] = int(legs < 0.3 and p.z > -0.36 and p.z < 0.4 and n.y > -0.3
					and p.y > 1.04 + 0.06 * absf(sin(p.z * 16.0))) # a scalloped hem
			seat[i] = int(p.z > -0.2 and p.z < 0.24 and absf(p.x) < 0.19 and n.y > 0.45 and p.y > 1.3)
		# clean outlines: grow each patch over its gaps, then shrink it back
		var near := _neighbours(hide.v.size(), tris)
		chanfron = _close(chanfron, near, 2)
		breast = _close(breast, near, 3)
		pad = _close(pad, near, 2)
		seat = _close(seat, near, 2)
		var picks := {"chanfron": chanfron, "breast": breast, "pad": pad, "seat": seat}
		var parts := {}
		parts.chanfron = _shell(hide, tris, picks.chanfron, 0.012, 0.016, 0)
		parts.breast = _shell(hide, tris, picks.breast, 0.02, 0.022, 0)
		parts.pad = _shell(hide, tris, picks.pad, 0.012, 0.012, 1)
		parts.seat = _shell(hide, tris, picks.seat, 0.06, 0.05, 0, func(p: Vector3) -> float:
			# a low pommel in front, a high cantle behind
			return 0.05 * smoothstep(-0.1, -0.19, p.z) + 0.14 * smoothstep(0.1, 0.23, p.z) * (1.0 - 0.5 * absf(p.x) / 0.19))
		# thorns: [part, target near the plate, direction, length, radius]
		var spec := []
		for j in 4: # a ridge down the face
			var at: Vector3 = POLL + down * face * (0.12 + 0.18 * j)
			spec.append(["chanfron", at + front * 0.3, front - down * 0.35, 0.075 - 0.01 * j, 0.016])
		for side in [-1.0, 1.0]:
			for j in 5: # both edges of the chanfron
				var al := 0.1 + 0.15 * j
				var at: Vector3 = POLL + down * face * al + Vector3.RIGHT * side * 0.2 + front * 0.04
				spec.append(["chanfron", at, front * 0.6 + Vector3.RIGHT * side - down * 0.5, 0.07 - 0.008 * j, 0.013])
			for j in 4: # hanging from the breastplate's hem
				var x: float = side * (0.06 + 0.08 * j)
				spec.append(["breast", Vector3(x, 0.82, -0.9), Vector3(0, -1, -0.3), 0.2 - 0.025 * j, 0.026])
			spec.append(["breast", Vector3(side * 0.2, 1.22, -1.1), Vector3(side * 0.3, 0.1, -1), 0.1, 0.022])
			spec.append(["breast", Vector3(side * 0.34, 1.3, -0.7), Vector3(side, 0.3, -0.6), 0.1, 0.022])
			spec.append(["seat", Vector3(side * 0.15, 1.6, 0.24), Vector3(side * 0.4, 1, 0.5), 0.1, 0.018])
			spec.append(["pad", Vector3(side * 0.5, 1.05, 0.35), Vector3(side * 0.4, -1, 0.3), 0.08, 0.016])
			spec.append(["pad", Vector3(side * 0.5, 1.05, -0.33), Vector3(side * 0.4, -1, -0.3), 0.08, 0.016])
		parts.thorns = _thorns(hide, picks, spec, {"chanfron": 0.028, "breast": 0.042, "pad": 0.024, "seat": 0.2})
		return parts)


## `pick` grown `steps` rings over the neighbour graph, then shrunk as much: holes and notches close.
static func _close(pick: PackedByteArray, near: Array[PackedInt32Array], steps: int) -> PackedByteArray:
	for grow in [true, false]:
		for s in steps:
			var next := pick.duplicate()
			for i in pick.size():
				if bool(pick[i]) == grow:
					continue
				for j in near[i]:
					if bool(pick[j]) == grow:
						next[i] = int(grow)
						break
			pick = next
	return pick


## A plate from the hide's vertices in `pick`: the patch pushed `lift` out along the normals, a back
## face `thick` under it and a wall round its rim. `uv_mode` 1 maps the pattern from the side (mail).
static func _shell(hide: Dictionary, tris: PackedInt32Array, pick: PackedByteArray, lift: float, thick: float, uv_mode: int,
		rise := Callable()) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var edges := {} # Vector2i(a, b) -> uses, directed as first seen
	var put := func(i: int, off: float, n: Vector3) -> void:
		var up: float = rise.call(hide.v[i]) if rise.is_valid() else 0.0
		var p: Vector3 = hide.v[i] + hide.n[i] * off + Vector3.UP * up
		st.set_normal(n)
		st.set_uv(Vector2(p.z * 4.0, p.y * 4.0 + p.x * 4.0) if uv_mode == 1 else Vector2(p.x * 4.0, p.z * 4.0))
		st.set_bones(hide.b.slice(i * 4, i * 4 + 4))
		st.set_weights(hide.w.slice(i * 4, i * 4 + 4))
		st.add_vertex(p)
	for t in range(0, tris.size(), 3):
		var abc := [tris[t], tris[t + 1], tris[t + 2]]
		if not (pick[abc[0]] and pick[abc[1]] and pick[abc[2]]):
			continue
		if abc[0] == abc[1] or abc[1] == abc[2] or abc[0] == abc[2]:
			continue
		for i in abc:
			put.call(i, lift, hide.n[i])
		for k in [2, 1, 0]:
			put.call(abc[k], lift - thick, -(hide.n[abc[k]] as Vector3))
		var mid: Vector3 = (hide.v[abc[0]] + hide.v[abc[1]] + hide.v[abc[2]]) / 3.0
		for k in 3:
			var e := Vector2i(abc[k], abc[(k + 1) % 3])
			var key := Vector2i(mini(e.x, e.y), maxi(e.x, e.y))
			if edges.has(key):
				edges[key][1] += 1
			else:
				edges[key] = [e, 1, mid]
	for key in edges:
		var rec: Array = edges[key]
		if rec[1] != 1:
			continue
		var e: Vector2i = rec[0]
		var pa: Vector3 = hide.v[e.x]
		var pb: Vector3 = hide.v[e.y]
		var out := (pb - pa).cross(hide.n[e.x]).normalized()
		if out.dot(pa - (rec[2] as Vector3)) < 0.0:
			out = -out
		for q in [[e.x, lift], [e.y, lift - thick], [e.y, lift], [e.x, lift], [e.x, lift - thick], [e.y, lift - thick]]:
			put.call(q[0], q[1], out)
	return st.commit()


## Cones grown from plate vertices: each `spec` row finds the plate vertex nearest its target.
static func _thorns(hide: Dictionary, picks: Dictionary, spec: Array, lifts: Dictionary) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 7
	for row in spec:
		var pick: PackedByteArray = picks[row[0]]
		var best := -1
		var best_d := INF
		for i in pick.size():
			if pick[i]:
				var d: float = (hide.v[i] as Vector3).distance_squared_to(row[1])
				if d < best_d:
					best_d = d
					best = i
		if best < 0:
			continue
		var n: Vector3 = hide.n[best]
		var base: Vector3 = hide.v[best] + n * (lifts[row[0]] - 0.01)
		var dir: Vector3 = (row[2] as Vector3).normalized()
		var tip := base + dir * float(row[3])
		var u := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
		var v := dir.cross(u)
		var bones: PackedInt32Array = hide.b.slice(best * 4, best * 4 + 4)
		var weights: PackedFloat32Array = hide.w.slice(best * 4, best * 4 + 4)
		for s in sides:
			var a0 := TAU * s / sides
			var a1 := TAU * (s + 1) / sides
			var r0 := (u * cos(a0) + v * sin(a0)) * float(row[4])
			var r1 := (u * cos(a1) + v * sin(a1)) * float(row[4])
			for p in [base + r0, tip, base + r1]:
				st.set_normal(((p - base).normalized() + dir * 0.3).normalized() if p != tip else dir)
				st.set_bones(bones)
				st.set_weights(weights)
				st.add_vertex(p)
	return st.commit()


## The colour of a vertex at `at` (rest) with region tags `tag` in a coat `colours` (OH.scheme()).
static func coat_colour(at: Vector3, tag: Color, colours: Dictionary) -> Color:
	var c: Color = colours["coat"]
	c = c.lightened(0.08 * clampf((1.0 - at.y) / 0.2, 0.0, 1.0) * (1.0 - tag.g))
	var leg := int(round(tag.b * 4.0))
	var lower: Variant = colours["points"]
	if lower != null:
		var knee := 0.5 if at.z < 0.0 else 0.58
		c = c.lerp(lower, tag.g * (1.0 - smoothstep(knee - 0.05, knee + 0.12, at.y)))
	if (colours["socks"] as Array).has(leg):
		c = c.lerp(OH.WHITE_HAIR, tag.g * (1.0 - smoothstep(0.22, 0.32, at.y)))
	c = c.lerp(colours["muzzle"], 1.0 - smoothstep(0.08, 0.2, at.distance_to(MUZZLE)))
	match String(colours.get("face", "")):
		"star":
			c = c.lerp(OH.WHITE_HAIR, 1.0 - smoothstep(0.035, 0.06, _face(at).distance_to(FOREHEAD)))
		"blaze":
			var f := _face(at)
			var along := clampf((FOREHEAD.y - f.y) / (FOREHEAD.y - MUZZLE.y), 0.0, 1.0)
			var mid := FOREHEAD.lerp(MUZZLE + Vector3(0, 0.06, 0), along)
			c = c.lerp(OH.WHITE_HAIR, 1.0 - smoothstep(0.03, 0.05, f.distance_to(mid)))
	return c.lerp(colours["hair"], tag.r)


## A point on the front of the face (markings only show there).
static func _face(at: Vector3) -> Vector3:
	return at if at.z < -1.1 and at.y > 1.3 else Vector3(9, 9, 9)


## The hide: the coats' painted atlas (PAINT). toon_kit.gd's converter cel-shades it.
static func material(valley_natural := false) -> Material:
	if valley_natural:
		return OK.shared("horse/valley/hide", func() -> Material:
			var m := ShaderMaterial.new()
			m.shader = preload("res://scripts/game/horse_valley_hide.gdshader")
			m.set_shader_parameter("coats",load(PAINT))
			return m)
	return OK.shared("horse/ai/hide", func() -> Material:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.albedo_texture = load(PAINT)
		m.roughness = 0.8
		m.cull_mode = BaseMaterial3D.CULL_DISABLED # the scan has thin shells (mane) that face both ways
		# toon_kit.gd: no specular glints (the scanned hide's small folds would scatter them into blotches)
		m.set_meta("toon", {"spec_k": 0.0, "rim_k": 0.05}) # con más rim salían filos claros en el lomo
		return m)


# --- Baking ------------------------------------------------------------------

## The fitted mesh (one surface, horse frame) skinned to the Gait's bones, with region tags in COLOR.
static func bake(src: Mesh) -> ArrayMesh:
	var arrays := src.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var tags := PackedColorArray()
	var legs := _leg_chains()
	var groups := PackedInt32Array()
	var each: Array[Dictionary] = [] # per vertex: bone -> weight
	for at in verts:
		var r := classify(at, legs)
		groups.append(r.group)
		var w := {}
		for p: Array in r.pairs:
			w[p[0]] = p[1]
		each.append(w)
		tags.append(Color(r.hair, r.leg, r.index / 4.0, 1.0))
	# colour only: the locks classify() leaves in the coat's colour (they keep their bones)
	var over := _mane_overhang(verts)
	for i in verts.size():
		tags[i].r = maxf(tags[i].r, over[i])
	var indices := _cut_fused(arrays[Mesh.ARRAY_INDEX], groups)
	# The scan is split along its texture seams: copies of one point must smooth as one vertex, or
	# they get different weights and normals and the hide cracks open when it moves.
	var weld := _weld(verts)
	var welded := PackedInt32Array()
	for i in indices:
		welded.append(weld[i])
	var near := _neighbours(verts.size(), welded)
	each = _smooth(each, near, SMOOTHING)
	var normals := _smooth_normals(arrays[Mesh.ARRAY_NORMAL], near, NORMAL_SMOOTHING)
	for i in verts.size():
		each[i] = each[weld[i]]
		normals[i] = normals[weld[i]]
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for w in each:
		var pairs := []
		for b in w:
			pairs.append([b, w[b]])
		pairs = _top4(pairs)
		for n in 4:
			bones.append(pairs[n][0] if n < pairs.size() else 0)
			weights.append(pairs[n][1] if n < pairs.size() else 0.0)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_TEX_UV] = arrays[Mesh.ARRAY_TEX_UV]
	out[Mesh.ARRAY_INDEX] = indices
	out[Mesh.ARRAY_COLOR] = tags
	out[Mesh.ARRAY_BONES] = bones
	out[Mesh.ARRAY_WEIGHTS] = weights
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return mesh


## How much each vertex is a lock of the mane hanging off the neck (0..1). The mane falls to one side, so
## there the hide is wider than on the bare side: a vertex further out than the other side's surface at
## its height and station is hair. classify() only knows the mane above its lower edge (MANE_EDGE).
static func _mane_overhang(verts: PackedVector3Array) -> PackedFloat32Array:
	const CELL := 0.02
	var half := [{}, {}] # side (x < 0, x >= 0) -> cell (y, z) -> the outermost |x|
	for at in verts:
		if at.z > MANE_ZONE_Z or at.y < MANE_ZONE_Y:
			continue
		var key := Vector2i(roundi(at.y / CELL), roundi(at.z / CELL))
		var side := 0 if at.x < 0.0 else 1
		half[side][key] = maxf(half[side].get(key, 0.0), absf(at.x))
	var out := PackedFloat32Array()
	out.resize(verts.size())
	for i in verts.size():
		var at := verts[i]
		if at.z > MANE_ZONE_Z or at.y < MANE_ZONE_Y:
			continue
		var key := Vector2i(roundi(at.y / CELL), roundi(at.z / CELL))
		var other: Dictionary = half[1 if at.x < 0.0 else 0]
		var opposite := -1.0
		for dy in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				opposite = maxf(opposite, other.get(key + Vector2i(dy, dz), -1.0))
		if opposite < 0.0:
			continue
		var fade := smoothstep(MANE_ZONE_Z, MANE_ZONE_Z - 0.06, at.z) * smoothstep(MANE_ZONE_Y, MANE_ZONE_Y + 0.06, at.y)
		# not the head (it is a little turned in the scan), nor further below the mane's edge than a lock hangs
		fade *= smoothstep(-1.02, -0.94, at.z)
		var edge := MANE_EDGE[0].y + (at.z - MANE_EDGE[0].z) * (MANE_EDGE[1].y - MANE_EDGE[0].y) / (MANE_EDGE[1].z - MANE_EDGE[0].z)
		fade *= smoothstep(edge - MANE_LOCK - 0.05, edge - MANE_LOCK, at.y)
		out[i] = smoothstep(MANE_OVERHANG, MANE_OVERHANG + 0.02, absf(at.x) - opposite) * fade
	return out


## For each vertex, the first vertex at the same place (itself when it is the first).
static func _weld(verts: PackedVector3Array) -> PackedInt32Array:
	var first := {}
	var out := PackedInt32Array()
	for i in verts.size():
		var key := Vector3i((verts[i] * 2000.0).round())
		if not first.has(key):
			first[key] = i
		out.append(first[key])
	return out


## Each vertex's neighbours along the triangles.
static func _neighbours(count: int, indices: PackedInt32Array) -> Array[PackedInt32Array]:
	var near: Array[PackedInt32Array] = []
	near.resize(count)
	for t in range(0, indices.size(), 3):
		for k in 3:
			var a := indices[t + k]
			var b := indices[t + (k + 1) % 3]
			if not near[a].has(b):
				near[a].append(b)
			if not near[b].has(a):
				near[b].append(a)
	return near


## Normals averaged with their neighbours': the cel bands then follow the horse's form, not the scan's
## small folds.
static func _smooth_normals(normals: PackedVector3Array, near: Array[PackedInt32Array], passes: int) -> PackedVector3Array:
	for pass_ in passes:
		var next := normals.duplicate()
		for i in normals.size():
			var n := normals[i]
			for j in near[i]:
				n += normals[j]
			next[i] = n.normalized() if n.length() > 1e-6 else normals[i]
		normals = next
	return normals


## Each vertex's weights blended `passes` times with its neighbours' (along the kept triangles), so
## neighbouring vertices never follow very different bones: joints stretch instead of tearing.
static func _smooth(each: Array[Dictionary], near: Array[PackedInt32Array], passes: int) -> Array[Dictionary]:
	for pass_ in passes:
		var next: Array[Dictionary] = []
		next.resize(each.size())
		for i in each.size():
			var w: Dictionary = {}
			for b in each[i]:
				w[b] = each[i][b] * 0.5
			var count := near[i].size()
			for j in near[i]:
				for b in each[j]:
					w[b] = w.get(b, 0.0) + each[j][b] * 0.5 / count
			if count == 0:
				w = each[i]
			next[i] = w
		each = next
	return each


## Each leg's joints (rest), bone chain and blend radii, as oath_horse.gd's _leg() weights them.
static func _leg_chains() -> Array:
	var result := []
	for leg in 4:
		var front := leg < 2
		var joints := OH.solve_leg(leg, Transform3D.IDENTITY, OH.home(leg), 0.0, 0.0)
		var first := OH.LEG0 + 5 * leg
		var chain := PackedInt32Array([OH.FORE if front else OH.HIND])
		var count := 5 if front else 4
		for k in count:
			chain.append(first + (5 - count) + k)
		var reach := PackedVector3Array()
		for k in joints.size() - 1:
			reach.append(joints[k])
		var line := PackedVector3Array()
		for k in joints.size():
			line.append(joints[k])
		result.append({"reach": reach, "chain": chain, "line": line, "front": front,
				"radii": PackedFloat32Array([0.13, 0.08, 0.07, 0.045, 0.035] if front else [0.15, 0.09, 0.05, 0.035])})
	return result


## Bone weights and region of a vertex: {pairs, hair 0..1, leg 0..1, index (the leg), group (_cut_fused)}.
static func classify(at: Vector3, legs: Array) -> Dictionary:
	# legs: how much the vertex belongs to its nearest leg (and how far out, in leg radii)
	var best_leg := 0
	var leg_w := 0.0
	var leg_d := INF
	for i in legs.size():
		var l: Dictionary = legs[i]
		var d := _polyline_distance(at, l.line)
		# the hind quarters are broad: the thigh and gaskin take the muscle around them
		var r := lerpf(0.11, 0.17 if l.front else 0.21, smoothstep(0.15, 0.9, at.y))
		var top: float = l.line[0].y # the shoulder blade's top, the hip: the chain blends into the body there
		var w := (1.0 - smoothstep(r, r + 0.08, d)) * (1.0 - smoothstep(top - 0.1, top + 0.05, at.y))
		if l.front: # detrás del codo la barriga no sigue a la pata delantera (si no, al levantarla cuelga una falda)
			w *= 1.0 - smoothstep(-0.52, -0.3, at.z) * smoothstep(0.3, 0.6, at.y)
		else: # la barriga delante del muslo no sigue a la pata trasera
			w *= lerpf(1.0, smoothstep(0.05, 0.3, at.z), smoothstep(0.55, 0.8, at.y))
		w *= lerpf(1.0, smoothstep(0.05, 0.14, absf(at.x)), smoothstep(0.55, 0.8, at.y)) # the belly's midline stays with the trunk: no flap when a thigh swings
		if w > leg_w or (w == leg_w and d / r < leg_d):
			leg_w = w
			best_leg = i
			leg_d = d / r
	# tail: the hanging mass behind the quarters (the picture's tail touches the hocks)
	var tail_w := 0.0
	var tail_d := INF
	if at.z > 0.6:
		var line := PackedVector3Array([DOCK, TAIL_MID, TAIL_LOW, TAIL_END])
		var d := _polyline_distance(at, line)
		var rt := lerpf(0.24, 0.1, smoothstep(0.1, 1.3, at.y))
		tail_d = d / rt
		tail_w = (1.0 - smoothstep(rt, rt + 0.05, d)) * smoothstep(0.64, 0.74, at.z + 0.12 * (1.0 - smoothstep(0.7, 1.0, at.y)))
		if tail_w > 0.0 and leg_w > 0.0:
			# where they touch, each vertex goes (almost wholly) to the nearer, in radii, so nothing is torn
			var k := 1.0 if leg_d > d / rt * 0.8 else 0.0 # the tail wins unless the leg is clearly nearer
			var both := maxf(leg_w, tail_w)
			leg_w = both * (1.0 - k)
			tail_w = both * k
	var sum := leg_w + tail_w
	# below the belly there is only leg and tail
	var low := 1.0 - smoothstep(0.62, 0.8, at.y)
	if sum < 0.5 and low > 0.0 and minf(leg_d, tail_d) < 1.7: # a stray fringe: to the nearest limb (si queda lejos de todas, es barriga: tronco)
		if tail_d < leg_d:
			tail_w = maxf(tail_w, low)
		else:
			leg_w = maxf(leg_w, low)
		sum = leg_w + tail_w
	if sum > 1e-4:
		var scale := lerpf(1.0, 1.0 / sum, low) if sum < 1.0 else 1.0 / sum
		leg_w *= scale
		tail_w *= scale
	var body_w := 1.0 - leg_w - tail_w
	# body, neck, head and ears, and the mane
	var hair := 0.0
	var body: Array = OH.body_weights(at)
	if at.z < -0.4 and at.y > 0.85:
		var neck := _neck(at)
		var into := (1.0 - smoothstep(-0.5, -0.4, at.z)) * smoothstep(0.85, 1.0, at.y)
		hair = neck.hair * into
		body = _mix(body, neck.pairs, into)
	var leg: Dictionary = legs[best_leg]
	var pairs := _mix(body, OK.SkinKit.chain_weights(at, leg.reach, leg.chain, leg.radii),
			leg_w / maxf(leg_w + body_w, 1e-6))
	if tail_w > 0.0:
		var tail: Array = OK.SkinKit.chain_weights(at, PackedVector3Array([DOCK, TAIL_MID, TAIL_LOW]),
				PackedInt32Array([OH.HIND, OH.TAIL1, OH.TAIL2, OH.TAIL3]), PackedFloat32Array([0.04, 0.14, 0.18]))
		pairs = _mix(pairs, tail, tail_w)
	var group := 0
	if leg_w >= 0.5:
		group = 1 + best_leg
	elif tail_w >= 0.5:
		group = 5
	return {"pairs": _top4(pairs), "hair": maxf(hair, tail_w), "leg": leg_w, "index": best_leg, "group": group}


## Drops the triangles joining two limbs (a leg and the tail, or two legs): the picture's tail hangs
## against the hocks and the model fused them, and these would stretch into sheets when the legs swing.
## group per vertex: 0 body, 1..4 a leg, 5 the tail.
static func _cut_fused(indices: PackedInt32Array, groups: PackedInt32Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	for t in range(0, indices.size(), 3):
		var seen := 0
		var mixed := false
		for k in 3:
			var g := groups[indices[t + k]]
			if g == 0:
				continue
			if seen != 0 and g != seen:
				mixed = true
			seen = g
		if not mixed:
			out.append_array([indices[t], indices[t + 1], indices[t + 2]])
	return out


## Neck, head and ear weights; hair: how much of the mane (it swings on the mane bones).
static func _neck(at: Vector3) -> Dictionary:
	var path := PackedVector3Array([NECK_BASE, NECK_MID, POLL])
	var radii := PackedFloat32Array([0.16, 0.2, 0.08])
	# the mane: above the line its locks hang down to, either side of the neck, from the poll to the withers
	var edge := MANE_EDGE[0].y + (at.z - MANE_EDGE[0].z) * (MANE_EDGE[1].y - MANE_EDGE[0].y) / (MANE_EDGE[1].z - MANE_EDGE[0].z)
	var hair := smoothstep(edge - 0.04, edge + 0.02, at.y) * (1.0 - smoothstep(-0.45, -0.38, at.z))
	var neck: Array = OK.SkinKit.chain_weights(at, path, PackedInt32Array([OH.FORE, OH.NECK1, OH.NECK2, OH.HEAD]), radii)
	var mane: Array = OK.SkinKit.chain_weights(at, path, PackedInt32Array([OH.FORE, OH.MANE1, OH.MANE2, OH.HEAD]), radii)
	var pairs := _mix(neck, mane, hair)
	# the front of the mane, at the poll: on the forelock bone, so it swings instead of riding the head
	var lock := hair * smoothstep(-0.96, -1.04, at.z)
	# the head: ahead of the throat-poll line
	var up := (POLL - THROAT).normalized()
	var ahead := Vector3(0.0, up.z, -up.y) # perpendicular, pointing forward (-Z)
	if ahead.z > 0.0:
		ahead = -ahead
	var h := smoothstep(-0.03, 0.05, (at - POLL).dot(ahead))
	pairs = _mix(pairs, [[OH.HEAD, 1.0]], h)
	hair *= 1.0 - h
	pairs = _mix(pairs, [[OH.FORELOCK, 1.0]], lock * 0.9)
	hair = maxf(hair, lock)
	# ears: above the poll, beside it
	var root := Vector3(EAR.x * signf(at.x if at.x != 0.0 else 1.0), EAR.y, EAR.z)
	if at.y > POLL.y - 0.02 and at.distance_to(root) < 0.14:
		var ear := OH.EAR_L if at.x < 0.0 else OH.EAR_R
		pairs = _mix(pairs, [[ear, 1.0]], smoothstep(POLL.y - 0.02, POLL.y + 0.04, at.y))
	return {"pairs": pairs, "hair": hair}


static func _polyline_distance(at: Vector3, line: PackedVector3Array) -> float:
	var best := INF
	for k in line.size() - 1:
		var a := line[k]
		var b := line[k + 1]
		var t := clampf((at - a).dot(b - a) / maxf((b - a).length_squared(), 1e-8), 0.0, 1.0)
		best = minf(best, at.distance_to(a.lerp(b, t)))
	return best


## (1 - t) of `a` plus t of `b`, as [bone, weight] pairs.
static func _mix(a: Array, b: Array, t: float) -> Array:
	var sum := {}
	if t < 1.0:
		var total := 0.0
		for p: Array in a:
			total += p[1]
		for p: Array in a:
			sum[p[0]] = sum.get(p[0], 0.0) + p[1] / maxf(total, 1e-6) * (1.0 - t)
	if t > 0.0:
		var total := 0.0
		for p: Array in b:
			total += p[1]
		for p: Array in b:
			sum[p[0]] = sum.get(p[0], 0.0) + p[1] / maxf(total, 1e-6) * t
	var out := []
	for k in sum:
		out.append([k, sum[k]])
	return out


## The four heaviest pairs, normalised.
static func _top4(pairs: Array) -> Array:
	pairs.sort_custom(func(x: Array, y: Array) -> bool: return x[1] > y[1])
	var out := pairs.slice(0, 4)
	var total := 0.0
	for p: Array in out:
		total += p[1]
	for p: Array in out:
		p[1] = p[1] / maxf(total, 1e-6)
	return out
