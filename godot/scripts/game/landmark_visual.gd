## Visual of a landmark placed by scripts/world/landmarks.gd (not in the reference): the Salón de la Colina.
## Instantiates the landmark's glTF (assets/capitals/) with Landmarks.model_transform(L), removes the triangles of
## the shared cuts (data/landmark_walk.json "cuts", the same cuts the walk bake used; none at present), casts
## shadows, and adds the grassy mountainside under it. No floating name: the HUD shows the place name.
extends Node3D

const Landmarks := preload("res://scripts/world/landmarks.gd")
const T := preload("res://scripts/world/terrain.gd")
const BV := preload("res://scripts/game/build_visual.gd") # texturas pintadas
const TerrainMesh := preload("res://scripts/world/terrain_mesh.gd")
const Toon := preload("res://scripts/game/toon_kit.gd")

var L: Dictionary = {}
var model: Node3D = null
var mesh_count := 0
var surface_count := 0
var cut_tris := 0
var skirt_n := 0 # triángulos de la ladera
var sign_label: Label3D = null # no floating names (user request)



func build(rec: Dictionary) -> void:
	L = rec
	name = "Landmark_" + String(rec.k)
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
	_skirt()


# ---------------- estilo anime: colores de los materiales del glTF ----------------
## Nombre del material del glTF → [albedo, emisión (o null), energía]. Salón de la Colina: hierba lima, piedra cálida, madera
## rojiza, tejados bermellón y oro.
const PALETTE := {
	"salon_colina": {"Grass": ["#7cc850"], "Earth": ["#b08058"], "Stone_Grey": ["#c8b8a0"], "Wood": ["#8a4e2a"],
		"Wood_Carved": ["#c87c3a"], "Thatch": ["#d84a30"], "Deep_Recess": ["#2a1c18"], "Leaf": ["#3cb860"],
		"Gold": ["#ffc84a", "#ff9a20", 0.5]},
}
## Textura pintada de cada material del glTF: [tipo de build_visual.tex, metros por repetición].
const TEXK := {"Stone_Grey": ["piedra", 2.5],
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


# ---------------- la ladera de la montaña (Landmarks.make_skirt) ----------------
const SKIRT_STEP := 2 # celdas de la rejilla por vértice (~2 m)


## Malla de la ladera: la misma rejilla que pisa el jugador, con los colores y la pintura del terreno.
func _skirt() -> void:
	if not L.has("skirt"):
		return
	var K: Dictionary = L.skirt
	var D := Landmarks.walk_data(String(L.walk))
	var S: PackedFloat32Array = K.S
	var cell: float = K.cell
	var nx: int = (int(K.nx) - 1) / SKIRT_STEP + 1
	var nz: int = (int(K.nz) - 1) / SKIRT_STEP + 1
	var ext := _outside(D)
	var vs := PackedVector3Array()
	var town := PackedByteArray() # vértice sobre el suelo del pueblo (lo tapa el modelo)
	var vis := PackedByteArray() # vértice por encima del terreno
	vs.resize(nx * nz)
	town.resize(nx * nz)
	vis.resize(nx * nz)
	for j in nz:
		for i in nx:
			var gi := i * SKIRT_STEP
			var gj := j * SKIRT_STEP
			var q := Landmarks.to_world(L, float(K.x0) + (gi + 0.5) * cell, float(K.z0) + (gj + 0.5) * cell)
			var g := T.ground(q.x, q.y)
			var y: float = S[gj * int(K.nx) + gi]
			var mi := gi - Landmarks.SKIRT_CELLS
			var mj := gj - Landmarks.SKIRT_CELLS
			var k := j * nx + i
			if mi >= 0 and mj >= 0 and mi < int(D.nx) and mj < int(D.nz) and ext[mj * int(D.nx) + mi] == 0:
				town[k] = 1 # dentro del pueblo (suelo, casas): lo tapa el modelo
				y -= 0.25 if not is_nan(D.F[mj * int(D.nx) + mi]) else 1.5
			vis[k] = 1 if y > g - 0.2 else 0
			vs[k] = Vector3(q.x, maxf(y, g - 0.6), q.y) # el borde se mete bajo el terreno: sin rendijas
	var ns := PackedVector3Array()
	var cs := PackedColorArray()
	ns.resize(nx * nz)
	cs.resize(nx * nz)
	var dd := cell * float(L.s) * SKIRT_STEP * 2.0
	for j in nz:
		for i in nx:
			var l: Vector3 = vs[j * nx + maxi(i - 1, 0)]
			var r: Vector3 = vs[j * nx + mini(i + 1, nx - 1)]
			var d: Vector3 = vs[maxi(j - 1, 0) * nx + i]
			var u: Vector3 = vs[mini(j + 1, nz - 1) * nx + i]
			var nm := (u - d).cross(r - l)
			if nm.y < 0:
				nm = -nm
			nm = nm.normalized() if nm.length() > dd * 0.01 else Vector3.UP
			var v := vs[j * nx + i]
			ns[j * nx + i] = nm
			# color del terreno (sin la nieve de las cumbres), con vetas de roca
			var col := TerrainMesh.color_at(v.x, v.z, minf(v.y, 30.0), nm.y)
			var rock := smoothstep(0.12, 0.3, T.fbm(v.x / 9.0, v.z / 9.0, 3))
			cs[j * nx + i] = col.lerp(Color(0.2, 0.17, 0.17), rock * 0.75)
	var idx := PackedInt32Array()
	for j in nz - 1:
		for i in nx - 1:
			var a := j * nx + i
			var q := [a, a + 1, a + nx, a + nx + 1]
			if q.all(func(k): return town[k] == 1) or not q.any(func(k): return vis[k] == 1):
				continue
			idx.append_array([a, a + 1, a + nx, a + 1, a + nx + 1, a + nx])
	skirt_n = idx.size() / 3
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_COLOR] = cs
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	if Toon.active():
		mi.material_override = TerrainMesh.anime_material()
		mi.set_meta("no_toon", true)
	else:
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.92
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = mat
	mi.name = "Ladera"
	add_child(mi)


## 1 en las celdas del horneado que quedan fuera del pueblo (no pisables y unidas al borde de la rejilla).
static func _outside(D: Dictionary) -> PackedByteArray:
	var nx: int = D.nx
	var nz: int = D.nz
	var out := PackedByteArray()
	out.resize(nx * nz)
	var open_: Array = []
	for j in nz:
		for i in nx:
			if (i == 0 or j == 0 or i == nx - 1 or j == nz - 1) and is_nan(D.F[j * nx + i]):
				out[j * nx + i] = 1
				open_.append(j * nx + i)
	while not open_.is_empty():
		var c: int = open_.pop_back()
		var i := c % nx
		var j := c / nx
		for e in [c - 1 if i > 0 else -1, c + 1 if i < nx - 1 else -1, c - nx if j > 0 else -1, c + nx if j < nz - 1 else -1]:
			if e >= 0 and out[e] == 0 and is_nan(D.F[e]):
				out[e] = 1
				open_.append(e)
	return out
