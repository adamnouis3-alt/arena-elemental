## Visual of a landmark placed by scripts/world/landmarks.gd (not in the reference): the Torre Oscura or the
## Salón de la Colina. Instantiates the landmark's glTF (assets/capitals/) with Landmarks.model_transform(L),
## removes the triangles of the shared cuts (data/landmark_walk.json "cuts", the same cuts the walk bake used;
## none at present), casts shadows, and adds the apron ramp at the entrance, the side ramps and the stone
## foundation under the low side. No floating name: the HUD shows the place name when the player walks in.
##
## Torre Oscura: exterior-only. The glTF is drawn whole (no cut-out door, no procedural interior, nothing
## hidden or swapped while the player is near): the keep and the watchtowers are solid, as in the walk bake.
extends Node3D

const Landmarks := preload("res://scripts/world/landmarks.gd")
const T := preload("res://scripts/world/terrain.gd")
const BV := preload("res://scripts/game/build_visual.gd") # texturas pintadas

var L: Dictionary = {}
var model: Node3D = null
var mesh_count := 0
var surface_count := 0
var cut_tris := 0
var foundation_n := 0 # skirt blocks under the low side
var sign_label: Label3D = null # no floating names (user request)

var _stone: StandardMaterial3D
var _floor: StandardMaterial3D


func build(rec: Dictionary) -> void:
	L = rec
	name = "Landmark_" + String(rec.k)
	_mats()
	var ps := load(String(rec.model)) as PackedScene
	if ps != null:
		model = ps.instantiate() as Node3D
	if model != null:
		model.transform = Landmarks.model_transform(rec)
		add_child(model)
		var cuts: Array = Landmarks.walk_data(String(rec.walk)).get("cuts", [])
		for mi in model.find_children("*", "MeshInstance3D", true, false):
			var inst := mi as MeshInstance3D
			mesh_count += 1
			inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if inst.mesh != null:
				surface_count += inst.mesh.get_surface_count()
				_apply_cuts(inst, cuts)
				_restyle(inst)
	_apron()
	_ramps()
	_foundation()


# ---------------- estilo anime: colores de los materiales del glTF ----------------
## Nombre del material del glTF → [albedo, emisión (o null), energía]. Torre: piedra pizarra violeta, hierro
## plateado, vanos y cristales que brillan en violeta. Salón de la Colina: hierba lima, piedra cálida, madera
## rojiza, tejados bermellón y oro.
const PALETTE := {
	"torre_oscura": {"Stone_Black": ["#2e2846"], "Stone_Basalt": ["#4a4068"], "Iron": ["#9a9ab8"],
		"Deep_Recess": ["#241634", "#6a28c8", 0.9], "Fire_Emissive": ["#c890ff", "#a040ff", 3.0]},
	"salon_colina": {"Grass": ["#7cc850"], "Earth": ["#b08058"], "Stone_Grey": ["#c8b8a0"], "Wood": ["#8a4e2a"],
		"Wood_Carved": ["#c87c3a"], "Thatch": ["#d84a30"], "Deep_Recess": ["#2a1c18"], "Leaf": ["#3cb860"],
		"Gold": ["#ffc84a", "#ff9a20", 0.5]},
}
## Textura pintada de cada material del glTF: [tipo de build_visual.tex, metros por repetición].
const TEXK := {"Stone_Black": ["piedra", 4.0], "Stone_Basalt": ["piedra", 3.0], "Iron": ["oro", 2.0], "Stone_Grey": ["piedra", 2.5],
	"Wood": ["madera", 2.0], "Wood_Carved": ["madera", 1.5], "Thatch": ["tejas", 2.5], "Gold": ["oro", 1.0], "Grass": ["suave", 8.0],
	"Earth": ["suave", 5.0], "Leaf": ["suave", 3.0]}
var _restyled := {} # material original → copia recoloreada


func _restyle(inst: MeshInstance3D) -> void:
	var pal: Dictionary = PALETTE.get(String(L.get("k", "")), {})
	if pal.is_empty() or inst.mesh == null:
		return
	_planar_uv(inst, float(L.get("s", 1.0)))
	for i in inst.mesh.get_surface_count():
		var m := inst.mesh.surface_get_material(i) as StandardMaterial3D
		if m == null or not pal.has(m.resource_name):
			continue
		if not _restyled.has(m):
			var e: Array = pal[m.resource_name]
			var n := m.duplicate() as StandardMaterial3D
			n.albedo_color = Color(e[0])
			if e.size() > 1:
				n.emission_enabled = true
				n.emission = Color(e[1])
				n.emission_energy_multiplier = float(e[2])
			if TEXK.has(m.resource_name):
				var tk: Array = TEXK[m.resource_name]
				BV.textured(n, String(tk[0]), Vector2.ONE / float(tk[1]))
			_restyled[m] = n
		inst.set_surface_override_material(i, _restyled[m])


## El glTF no trae UV: se proyectan en plano según la normal de cada vértice (en metros del mundo, escala s),
## para que las texturas pintadas tengan el mismo tamaño en todo el modelo.
func _planar_uv(inst: MeshInstance3D, s: float) -> void:
	var src := inst.mesh
	if src.get_surface_count() == 0 or src.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV] != null:
		return
	var out := ArrayMesh.new()
	for si in src.get_surface_count():
		var arr := src.surface_get_arrays(si)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var uv := PackedVector2Array()
		uv.resize(vs.size())
		for i in vs.size():
			var p := vs[i] * s
			var n := ns[i].abs()
			if n.y >= n.x and n.y >= n.z:
				uv[i] = Vector2(p.x, p.z)
			elif n.x >= n.z:
				uv[i] = Vector2(p.z, -p.y)
			else:
				uv[i] = Vector2(p.x, -p.y)
		arr[Mesh.ARRAY_TEX_UV] = uv
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(si, src.surface_get_material(si))
	inst.mesh = out


# ---------------- cuts ----------------
static func _cut_hit(c: Vector3, cuts: Array, n: String) -> bool:
	for k in cuts:
		if String(k.mesh) != n:
			continue
		if k.has("cyl"):
			if Vector2(c.x - float(k.cyl[0]), c.z - float(k.cyl[1])).length() < float(k.cyl[2]):
				return true
		elif c.x >= float(k.min[0]) and c.y >= float(k.min[1]) and c.z >= float(k.min[2]) and c.x <= float(k.max[0]) and c.y <= float(k.max[1]) and c.z <= float(k.max[2]):
			return true
	return false


## Removes the triangles of `inst` whose centroid lies in a cut of its glTF node (model frame = mesh frame:
## the landmark nodes carry no transform).
func _apply_cuts(inst: MeshInstance3D, cuts: Array) -> void:
	var n := String(inst.name)
	var p := inst.get_parent()
	var mine := cuts.filter(func(k): return String(k.mesh) == n or (p != null and String(k.mesh) == String(p.name)) or String(k.mesh).replace(" ", "_") == n)
	if mine.is_empty():
		return
	var nm := String(mine[0].mesh)
	var src := inst.mesh
	var out := ArrayMesh.new()
	for si in src.get_surface_count():
		var arr := src.surface_get_arrays(si)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if idx.is_empty():
			idx.resize(vs.size())
			for i in vs.size():
				idx[i] = i
		var keep := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			var c := (vs[idx[t]] + vs[idx[t + 1]] + vs[idx[t + 2]]) / 3.0
			if _cut_hit(c, mine, nm):
				cut_tris += 1
				continue
			keep.append(idx[t])
			keep.append(idx[t + 1])
			keep.append(idx[t + 2])
		arr[Mesh.ARRAY_INDEX] = keep
		if keep.is_empty():
			continue
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(out.get_surface_count() - 1, src.surface_get_material(si))
	inst.mesh = out


# ---------------- materials ----------------
func _mats() -> void:
	# estilo anime (amigo): piedra pizarra violeta
	_stone = _m(Color("#3a3052"), 0.92)
	_floor = _m(Color("#4a3e64"), 0.85)


static func _m(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


# ---------------- foundation under the low side ----------------
## Stone skirt from the model's base down into the terrain along the edge of the footprint (the cells of the
## baked grid that hold geometry or floor, with an empty neighbour), where the ground is lower than the base.
func _foundation() -> void:
	var D := Landmarks.walk_data(String(L.walk))
	if D.is_empty():
		return
	var nx: int = D.nx
	var nz: int = D.nz
	var cell: float = D.cell
	var s: float = float(L.s)
	var base: float = float(L.y)
	var used := func(i: int, j: int) -> bool:
		if i < 0 or j < 0 or i >= nx or j >= nz:
			return false
		var c := j * nx + i
		return D.O[c] == 1 or not is_nan(D.F[c])
	var xf := Landmarks.model_transform(L)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var bm := BoxMesh.new()
	bm.size = Vector3(1, 1, 1)
	mm.mesh = bm
	var tf: Array = []
	for j in nz:
		for i in nx:
			if not used.call(i, j):
				continue
			if used.call(i + 1, j) and used.call(i - 1, j) and used.call(i, j + 1) and used.call(i, j - 1):
				continue
			var mc := Vector2(float(D.x0) + (i + 0.5) * cell, float(D.z0) + (j + 0.5) * cell)
			var q := Landmarks.to_world(L, mc.x, mc.y)
			var g := T.ground(q.x, q.y)
			if g > base - 0.2:
				continue
			var hgt := base - g + 1.0
			var t := Transform3D(xf.basis.orthonormalized().scaled(Vector3(cell * s * 1.02, hgt, cell * s * 1.02)), Vector3(q.x, base - hgt * 0.5 + 0.05, q.y))
			tf.append(t)
	if tf.is_empty():
		return
	mm.instance_count = tf.size()
	for k in tf.size():
		mm.set_instance_transform(k, tf[k])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var mat := _stone.duplicate() as StandardMaterial3D
	if String(L.k) == Landmarks.TOWN_KEY:
		mat.albedo_color = Color("#a89880")
	mi.material_override = mat
	mi.name = "Foundation"
	add_child(mi)
	foundation_n = tf.size()


# ---------------- apron ramp at the entrance ----------------
func _apron() -> void:
	if not L.has("apron") or float(L.apron.len) <= 0.0:
		return
	var A: Dictionary = L.apron
	var s: float = float(L.s)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := Landmarks.APRON_HALF
	var ln: float = float(A.len)
	var corner := func(side: float, along: float, top: bool) -> Vector3:
		var q: Vector2 = Landmarks.to_world(L, float(A.mx) + side / s, float(A.mz) + along / s)
		var y: float = float(A.y) - maxf(0.0, along) * Landmarks.APRON_SLOPE
		return Vector3(q.x, y if top else y - 3.0, q.y)
	var a: Vector3 = corner.call(-hw, -0.5, true)
	var b: Vector3 = corner.call(hw, -0.5, true)
	var c: Vector3 = corner.call(hw, ln, true)
	var d: Vector3 = corner.call(-hw, ln, true)
	_quad(st, a, b, c, d)
	for sd in [-hw, hw]:
		_quad(st, corner.call(sd, -0.5, false), corner.call(sd, -0.5, true), corner.call(sd, ln, true), corner.call(sd, ln, false))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := _floor.duplicate() as StandardMaterial3D
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if String(L.k) == Landmarks.TOWN_KEY:
		mat.albedo_color = Color("#b8a888")
	mi.material_override = mat
	mi.name = "Apron"
	add_child(mi)


## The extra side ramps (Landmarks.add_ramps): same stone slab as the front apron.
func _ramps() -> void:
	var rs: Array = L.get("ramps", [])
	if rs.is_empty():
		return
	var s: float = float(L.s)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := Landmarks.APRON_HALF
	for R in rs:
		var dir := Vector2(float(R.dx), float(R.dz))
		var pp := Vector2(dir.y, -dir.x)
		var ln: float = float(R.len)
		var corner := func(side: float, along: float, top: bool) -> Vector3:
			var mq: Vector2 = Vector2(float(R.mx), float(R.mz)) + (dir * along + pp * side) / s
			var q: Vector2 = Landmarks.to_world(L, mq.x, mq.y)
			var y: float = float(R.y) - maxf(0.0, along) * Landmarks.APRON_SLOPE
			return Vector3(q.x, y if top else y - 3.0, q.y)
		_quad(st, corner.call(-hw, -0.5, true), corner.call(hw, -0.5, true), corner.call(hw, ln, true), corner.call(-hw, ln, true))
		for sd in [-hw, hw]:
			_quad(st, corner.call(sd, -0.5, false), corner.call(sd, -0.5, true), corner.call(sd, ln, true), corner.call(sd, ln, false))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := _floor.duplicate() as StandardMaterial3D
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if String(L.k) == Landmarks.TOWN_KEY:
		mat.albedo_color = Color("#5a564e")
	mi.material_override = mat
	mi.name = "Ramps"
	add_child(mi)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var n := (b - a).cross(c - a).normalized()
	for v in [a, b, c, a, c, d]:
		st.set_normal(n)
		st.add_vertex(v)
