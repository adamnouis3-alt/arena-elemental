## Aspecto de los elfos de IA (assets/elf_ai) a la manera del caballo (horse_mesh.gd): la malla lleva en COLOR sus
## regiones (R pelo, G piel, B metal, A cuero; el resto, tela) y como textura un mapa de sombra gris en bandas
## (tools/elf_ai/elf_look.py, sacado de la textura de TRELLIS). Aquí se pinta con la paleta de la raza y el rol
## (elfo / elfo oscuro, chamán, rey, mercader), el material multiplica la sombra y toon_kit.gd lo sombrea en cel
## con su meta "toon". Los ojos van modelados (esclerótica, iris, pupila, párpado, ceja, brillos) sobre el hueso
## Head, en la posición que elf_look.py midió en la imagen de referencia (EYES).
extends RefCounted

const OK := preload("res://scripts/game/oath_kit.gd")

## El mapa de sombra se guarda /1.1 (8 bits); el material lo multiplica de vuelta.
const SHADE_GAIN := 1.1
const REGIONS := ["hair", "skin", "metal", "leather", "cloth"]

## Paletas (sRGB) por raza; los roles cambian solo lo que nombran.
const PALETTE := {
	"elfo": {"hair": "#efdca0", "skin": "#f3d6be", "metal": "#d6dbe4", "leather": "#7a4c2c", "cloth": "#3f7d4c",
		"eye": "#3f9a48", "brow": "#a88850", "lid": "#3a2418"},
	"delfo": {"hair": "#eeeaf6", "skin": "#6c5c84", "metal": "#8e84ac", "leather": "#2a2032", "cloth": "#30244a",
		"eye": "#b060ff", "brow": "#d8d2e8", "lid": "#1a1222", "glow": true},
}
const ROLE := {
	"elfo_cha": {"cloth": "#2e6a3a", "leather": "#5a3a20"},
	"elfo_rey": {"cloth": "#e8e4d8", "metal": "#e0b030"},
	"elfo_mer": {"cloth": "#2a8a4a"},
	"delfo_cha": {"cloth": "#4a1a6a"},
	"delfo_rey": {"cloth": "#3a1050", "metal": "#a040e0"},
	"delfo_mer": {"cloth": "#6a2a9a"},
}

## Ojos de cada cuerpo (espacio del modelo en reposo): centro sobre la piel, radio del iris y normal de la cara.
## Medidos por tools/elf_ai/elf_look.py en la referencia (<modelo>_look.json).
const EYES := {
}


static func palette(race: String, role: String) -> Dictionary:
	var p: Dictionary = (PALETTE.get(race, PALETTE.elfo) as Dictionary).duplicate()
	p.merge(ROLE.get(race + "_" + role, {}), true)
	return p


## Pinta el cuerpo con la paleta, pone el material de sombra y los ojos. `mats`: materiales propios de la criatura
## (el destello de golpe de creature_visual.gd los usa).
static func dress(root: Node3D, model_path: String, race: String, role: String) -> bool:
	var skel := root.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return false
	var hide: MeshInstance3D = null
	for c in skel.get_children():
		if c is MeshInstance3D and String(c.name).ends_with("_Hide"):
			hide = c
	if hide == null or hide.mesh == null:
		return false
	var src := hide.mesh
	if not (src.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR):
		return false # cuerpo sin regiones (versión vieja con textura de color): se queda como está
	var key := "%s/%s_%s" % [model_path.get_file().get_basename(), race, role]
	var pal := palette(race, role)
	var override := hide.get_surface_override_material(0)
	hide.mesh = OK.shared("elf/ai/" + key, func() -> ArrayMesh: return _painted(src, pal))
	var m := override as StandardMaterial3D
	if m == null:
		m = StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.albedo_color = Color(SHADE_GAIN, SHADE_GAIN, SHADE_GAIN)
	m.metallic = 0.0
	m.roughness = 0.8
	m.cull_mode = BaseMaterial3D.CULL_DISABLED # el escaneo tiene capas finas (pelo, capa) que miran a los dos lados
	# toon_kit.gd: sin brillos especulares (los pliegues finos del escaneo los esparcirían), un borde de luz suave
	m.set_meta("toon", {"spec_k": 0.0, "rim_k": 0.22})
	hide.set_surface_override_material(0, m)
	_add_eyes(skel, model_path.get_file().get_basename(), pal)
	return true


## La malla con COLOR = mezcla de la paleta según las regiones de cada vértice.
static func _painted(src: Mesh, pal: Dictionary) -> ArrayMesh:
	var arrays := src.surface_get_arrays(0)
	var tags: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var c := []
	for r in REGIONS:
		c.append(Color(String(pal[r])))
	var paint := PackedColorArray()
	paint.resize(tags.size())
	for i in tags.size():
		var t := tags[i]
		var cloth := maxf(0.0, 1.0 - t.r - t.g - t.b - t.a)
		var col: Color = c[0] * t.r + c[1] * t.g + c[2] * t.b + c[3] * t.a + c[4] * cloth
		col.a = 1.0
		paint[i] = col
	arrays[Mesh.ARRAY_COLOR] = paint
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, src.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	return mesh


## Los dos ojos (y las cejas) en un BoneAttachment3D de Head.
static func _add_eyes(skel: Skeleton3D, body: String, pal: Dictionary) -> void:
	var spec: Array = EYES.get(body, [])
	var hb := skel.find_bone("Head")
	if spec.is_empty() or hb < 0:
		return
	var att := BoneAttachment3D.new()
	att.name = "ElfEyes"
	att.bone_name = "Head"
	skel.add_child(att)
	var rest_inv := skel.get_bone_global_rest(hb).affine_inverse()
	var key := "elf/ai/eyes/%s/%s/%s" % [body, pal.eye, pal.brow]
	var mi := MeshInstance3D.new()
	mi.name = "Eyes"
	mi.mesh = OK.shared(key, func() -> ArrayMesh: return _eyes_mesh(spec, pal))
	mi.transform = rest_inv
	mi.set_meta("no_toon", true) # colores planos de dibujo, sin cel
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	att.add_child(mi)


static func _eyes_mesh(spec: Array, pal: Dictionary) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var eye := Color(String(pal.eye))
	var lid := Color(String(pal.lid))
	var brow := Color(String(pal.brow)).darkened(0.25)
	var mid_x := 0.0
	for e in spec:
		mid_x += float(e.at[0]) / spec.size()
	for e in spec:
		var at := Vector3(e.at[0], e.at[1], e.at[2])
		var r: float = maxf(0.006, float(e.r))
		var n := Vector3(e.n[0], e.n[1], e.n[2]).normalized()
		var side := signf(at.x - mid_x) # +1: el ojo de la izquierda del personaje (+X)
		var tx := Vector3.UP.cross(n).normalized() # hacia +X en la cara
		var ty := n.cross(tx).normalized()
		var P := func(x: float, y: float, lift: float) -> Vector3: return at + tx * x + ty * y + n * lift
		# esclerótica: almendra ancha, el rabillo exterior un poco más alto
		_ellipse(st, P, Vector2(0.0, -0.05 * r), Vector2(1.45 * r, 1.0 * r), 0.0012, Color("#f6f3ee"), side, 0.12)
		# iris alto de dibujo, con el borde de arriba más oscuro, y la pupila
		_ellipse(st, P, Vector2(0.0, 0.0), Vector2(0.86 * r, 1.08 * r), 0.0022, eye, 0.0, 0.0, eye.darkened(0.45))
		_ellipse(st, P, Vector2(0.0, -0.05 * r), Vector2(0.38 * r, 0.52 * r), 0.0028, eye.darkened(0.75), 0.0, 0.0)
		# párpado superior: arco grueso con la punta exterior estirada
		_arc(st, P, Vector2(0.0, -0.05 * r), Vector2(1.5 * r, 1.08 * r), 0.24 * r, 0.12, PI - 0.12, 0.0034, lid, side, 0.35 * r)
		# ceja
		_arc(st, P, Vector2(0.15 * r * side, 1.9 * r), Vector2(1.7 * r, 0.55 * r), 0.16 * r, 0.35, PI - 0.25, 0.0026, brow, side, 0.0)
		# brillos
		_ellipse(st, P, Vector2(-0.32 * r * side, 0.42 * r), Vector2(0.24 * r, 0.24 * r), 0.0038, Color(1, 1, 1), 0.0, 0.0)
		_ellipse(st, P, Vector2(0.3 * r * side, -0.45 * r), Vector2(0.11 * r, 0.11 * r), 0.0038, Color(1, 1, 1, 1), 0.0, 0.0)
	var mesh := st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if bool(pal.get("glow", false)): # los elfos oscuros: el iris brilla un poco de noche
		m.emission_enabled = true
		m.emission = Color(String(pal.eye)).darkened(0.4)
		m.emission_energy_multiplier = 0.6
	mesh.surface_set_material(0, m)
	return mesh


## Elipse rellena (abanico) en el plano de la cara. `tilt`: sube el lado exterior (`side`); `top`: color del borde
## de arriba (degradado).
static func _ellipse(st: SurfaceTool, P: Callable, c: Vector2, rad: Vector2, lift: float, col: Color, side: float,
		tilt: float, top: Variant = null) -> void:
	var N := 20
	for i in N:
		var a0 := TAU * i / N
		var a1 := TAU * (i + 1) / N
		var pts := [c, c + Vector2(cos(a0) * rad.x, sin(a0) * rad.y), c + Vector2(cos(a1) * rad.x, sin(a1) * rad.y)]
		for k in 3:
			var q: Vector2 = pts[k]
			q.y += tilt * (q.x - c.x) * side
			var cc := col
			if top is Color and k > 0:
				cc = col.lerp(top, clampf((q.y - c.y) / rad.y, 0.0, 1.0))
			st.set_color(cc)
			st.add_vertex(P.call(q.x, q.y, lift))


## Banda en arco (párpado, ceja) entre los ángulos a0..a1 de una elipse; `flick`: se alarga hacia fuera.
static func _arc(st: SurfaceTool, P: Callable, c: Vector2, rad: Vector2, thick: float, a0: float, a1: float, lift: float,
		col: Color, side: float, flick: float) -> void:
	var N := 14
	st.set_color(col)
	for i in N:
		var t0 := a0 + (a1 - a0) * i / N
		var t1 := a0 + (a1 - a0) * (i + 1) / N
		var o0 := c + Vector2(cos(t0) * rad.x, sin(t0) * rad.y)
		var o1 := c + Vector2(cos(t1) * rad.x, sin(t1) * rad.y)
		# más grueso en el centro, fino en las puntas; la punta exterior se estira
		var w0 := thick * sin(PI * float(i) / N) + thick * 0.25
		var w1 := thick * sin(PI * float(i + 1) / N) + thick * 0.25
		var i0 := c + Vector2(cos(t0) * (rad.x - w0), sin(t0) * (rad.y - w0))
		var i1 := c + Vector2(cos(t1) * (rad.x - w1), sin(t1) * (rad.y - w1))
		var ext := func(q: Vector2) -> Vector2:
			var outward := (q.x - c.x) * side
			return q + Vector2(side * flick, -0.25 * flick) * clampf(outward / rad.x - 0.6, 0.0, 1.0) * 2.5
		for q in [ext.call(o0), ext.call(o1), ext.call(i1), ext.call(o0), ext.call(i1), ext.call(i0)]:
			st.add_vertex(P.call(q.x, q.y, lift))
