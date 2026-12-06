## Visual of a landmark placed by scripts/world/landmarks.gd (not in the reference): the Torre Oscura or the
## Salón de la Colina. Instantiates the landmark's glTF (assets/capitals/) with Landmarks.model_transform(L),
## removes the triangles of the shared cuts (data/landmark_walk.json "cuts": the passage through the
## watchtowers and the keep's door, the same cuts the walk bake used), casts shadows, and adds the apron
## ramp at the entrance. No floating name: the HUD shows the place name when the player walks in.
##
## Torre Oscura: the keep's interior (tower_interior.gd geometry, keep-local frame) is always built: walls
## (octagon, faces turned inward so they are see-through from outside), hall floor, upper floors, the
## spiral ramp, balustrade, pillars, the throne, torches with lights (lit while a player is near). While the
## local player is inside the keep (TowerInterior.inside), the glTF 'Torre del homenaje' and 'Torres de
## vigia' are hidden so the camera sees the interior; outside, the glTF hides the interior except through
## the door.
extends Node3D

const Landmarks := preload("res://scripts/world/landmarks.gd")
const TI := preload("res://scripts/world/tower_interior.gd")
const T := preload("res://scripts/world/terrain.gd")

const KEEP_NODE := "Torre del homenaje"
const WATCH_NODE := "Torres de vigia"
const LIGHT_R := 80.0

var L: Dictionary = {}
var model: Node3D = null
var keep_node: Node3D = null
var watch_node: Node3D = null
var interior: Node3D = null
var lights: Array = []
var inside := false
var mesh_count := 0
var surface_count := 0
var cut_tris := 0
var foundation_n := 0 # skirt blocks under the low side
var sign_label: Label3D = null # no floating names (user request)

var _stone: StandardMaterial3D
var _floor: StandardMaterial3D
var _iron: StandardMaterial3D
var _red: StandardMaterial3D
var _flame: StandardMaterial3D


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
		keep_node = _find(KEEP_NODE)
		watch_node = _find(WATCH_NODE)
	_apron()
	_ramps()
	_foundation()
	if rec.has("interior"):
		interior = _build_interior(rec.interior)
		add_child(interior)


## Node of the model by its glTF name (the importer may keep it on the MeshInstance3D or its parent).
func _find(n: String) -> Node3D:
	if model == null:
		return null
	var x := model.find_child(n, true, false)
	if x == null:
		x = model.find_child(n.replace(" ", "_"), true, false)
	return x as Node3D


## Per frame: swap the glTF keep for the interior while the local player is inside; torches near only.
func update(pos: Vector3, _dt: float) -> void:
	if L.has("interior"):
		var ins := TI.inside(L.interior, pos)
		if ins != inside:
			inside = ins
			if keep_node != null:
				keep_node.visible = not ins
			if watch_node != null:
				watch_node.visible = not ins
		var near := Vector2(pos.x - float(L.interior.x), pos.z - float(L.interior.z)).length() < LIGHT_R
		for l in lights:
			l.visible = near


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
	_stone = _m(Color("#1d1a22"), 0.92)
	_floor = _m(Color("#2a2530"), 0.85)
	_iron = _m(Color("#2c2e35"), 0.45)
	_iron.metallic = 0.5
	_red = _m(Color("#5e0f12"), 0.7)
	_flame = _m(Color("#ff8a2a"), 0.5)
	_flame.emission_enabled = true
	_flame.emission = Color("#ff6a1a")
	_flame.emission_energy_multiplier = 3.0
	_flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


static func _m(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, ry: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation.y = ry
	parent.add_child(mi)
	return mi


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
		mat.albedo_color = Color("#5a564e")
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
		mat.albedo_color = Color("#5a564e")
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


# ---------------- the keep's interior (keep-local frame) ----------------
func _build_interior(I: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "KeepInterior"
	root.position = Vector3(float(I.x), float(I.y0), float(I.z))
	root.rotation.y = float(I.rot)
	var wall_mat := _stone.duplicate() as StandardMaterial3D # inward faces only: see-through from outside
	var two := _floor.duplicate() as StandardMaterial3D
	two.cull_mode = BaseMaterial3D.CULL_DISABLED
	var stone2 := _stone.duplicate() as StandardMaterial3D
	stone2.cull_mode = BaseMaterial3D.CULL_DISABLED
	# walls: octagon, door in the front face, closed above DOOR_H
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ap := TI.R_WALL
	var cr := ap / cos(PI / 8)
	for f in 8:
		var a0 := f * PI / 4 - PI / 8
		var a1 := a0 + PI / 4
		var p0 := Vector3(sin(a0) * cr, 0, cos(a0) * cr)
		var p1 := Vector3(sin(a1) * cr, 0, cos(a1) * cr)
		if f == 0: # front face: jambs and the wall above the door
			var dl := Vector3(-TI.DOOR_HALF, 0, ap)
			var dr := Vector3(TI.DOOR_HALF, 0, ap)
			_wall_in(st, p0, dl, -0.3, TI.TOP_H) # p0 is on the -x side? (a0 < 0 → x < 0)
			_wall_in(st, dr, p1, -0.3, TI.TOP_H)
			_wall_in(st, dl, dr, TI.DOOR_H, TI.TOP_H)
		else:
			_wall_in(st, p0, p1, -0.3, TI.TOP_H)
	var walls := MeshInstance3D.new()
	walls.name = "Walls"
	walls.mesh = st.commit()
	walls.material_override = wall_mat
	root.add_child(walls)
	# hall floor, ceiling (inward) and the floors
	var oct := func(y: float, up: bool) -> void:
		var s2 := SurfaceTool.new()
		s2.begin(Mesh.PRIMITIVE_TRIANGLES)
		for f in 8:
			var a0 := f * PI / 4 - PI / 8
			var a1 := a0 + PI / 4
			var p0 := Vector3(sin(a0) * cr, y, cos(a0) * cr)
			var p1 := Vector3(sin(a1) * cr, y, cos(a1) * cr)
			var c := Vector3(0, y, 0)
			var n := Vector3.UP if up else Vector3.DOWN
			for v in ([c, p1, p0] if up else [c, p0, p1]):
				s2.set_normal(n)
				s2.add_vertex(v)
		var mi := MeshInstance3D.new()
		mi.mesh = s2.commit()
		mi.material_override = _floor if up else _stone
		root.add_child(mi)
	oct.call(0.03, true)
	oct.call(TI.TOP_H, false)
	for k in [1, 2]:
		var disc := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = TI.R_RAIL + 0.4
		cm.bottom_radius = TI.R_RAIL + 0.4
		cm.height = 0.4
		cm.radial_segments = 32
		disc.mesh = cm
		disc.material_override = _floor
		disc.position.y = float(TI.LV[k]) - 0.2
		disc.name = "Floor%d" % k
		root.add_child(disc)
	root.add_child(_top_floor(two))
	root.add_child(_ramp(stone2))
	root.add_child(_rail())
	for q in TI.PILLARS:
		var p := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = TI.PILLAR_R
		cm.bottom_radius = TI.PILLAR_R * 1.15
		cm.height = TI.TOP_H
		cm.radial_segments = 10
		p.mesh = cm
		p.material_override = _stone
		p.position = Vector3(q.x, TI.TOP_H * 0.5, q.y)
		root.add_child(p)
	_throne(root)
	_torches(root)
	# iron grate over the door (the door column is closed above DOOR_H)
	_box(root, Vector3(TI.DOOR_HALF * 2, 3.0, 0.2), Vector3(0, TI.DOOR_H + 1.5, ap + 0.4), _iron)
	for sd in [-1.0, 1.0]: # open door leaves against the jambs
		_box(root, Vector3(0.18, TI.DOOR_H - 0.2, TI.DOOR_HALF - 0.4), Vector3(sd * (TI.DOOR_HALF - 0.15), (TI.DOOR_H - 0.2) * 0.5, ap - (TI.DOOR_HALF - 0.4) * 0.5), _iron)
	return root


## Quad from a to b (y0..y1) facing the keep's centre.
static func _wall_in(st: SurfaceTool, a: Vector3, b: Vector3, y0: float, y1: float) -> void:
	var A := Vector3(a.x, y0, a.z)
	var B := Vector3(b.x, y0, b.z)
	var C := Vector3(b.x, y1, b.z)
	var D := Vector3(a.x, y1, a.z)
	var mid := (A + C) * 0.5
	var n := (B - A).cross(D - A).normalized()
	if n.dot(-Vector3(mid.x, 0, mid.z)) < 0:
		for v in [A, C, B, A, D, C]:
			st.set_normal(-n)
			st.add_vertex(v)
	else:
		for v in [A, B, C, A, C, D]:
			st.set_normal(n)
			st.add_vertex(v)


## Top floor: whole octagon except the stairwell of the ramp's last quarter turn.
func _top_floor(mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := float(TI.LV[3])
	var steps := 96
	var cr := TI.R_WALL / cos(PI / 8)
	for i in steps:
		var a0 := TI.A0 + i * TAU / steps
		var a1 := TI.A0 + (i + 1) * TAU / steps
		var tm := TI.turn_t((a0 + a1) * 0.5)
		var r0 := (TI.R_RAIL + 0.4) if tm > TI.STAIRWELL else _oct_r(a0, cr)
		var r1 := (TI.R_RAIL + 0.4) if tm > TI.STAIRWELL else _oct_r(a1, cr)
		var c := Vector3(0, y, 0)
		var p0 := Vector3(sin(a0) * r0, y, cos(a0) * r0)
		var p1 := Vector3(sin(a1) * r1, y, cos(a1) * r1)
		for v in [c, p1, p0]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.name = "TopFloor"
	return mi


## Radius of a regular octagon (circumradius cr, flat faces at 0, 45, ... degrees) at angle a.
static func _oct_r(a: float, cr: float) -> float:
	var ap := cr * cos(PI / 8)
	var rel := fposmod(a + PI / 8, PI / 4) - PI / 8
	return ap / cos(rel)


## Spiral ramp: three turns, top surface at the sim height, 0.4 m slab.
func _ramp(mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 90
	var ro := TI.R_WALL - 0.05
	var ri := TI.R_RAIL
	for k in 3:
		for i in n:
			var t0 := float(i) / n
			var t1 := float(i + 1) / n
			var a0 := TI.A0 + t0 * TAU
			var a1 := TI.A0 + t1 * TAU
			var h0 := (k + t0) * TI.TURN
			var h1 := (k + t1) * TI.TURN
			var ro0 := minf(ro, _oct_r(a0, TI.R_WALL / cos(PI / 8)) - 0.05)
			var ro1 := minf(ro, _oct_r(a1, TI.R_WALL / cos(PI / 8)) - 0.05)
			var i0 := Vector3(sin(a0) * ri, h0, cos(a0) * ri)
			var i1 := Vector3(sin(a1) * ri, h1, cos(a1) * ri)
			var o0 := Vector3(sin(a0) * ro0, h0, cos(a0) * ro0)
			var o1 := Vector3(sin(a1) * ro1, h1, cos(a1) * ro1)
			var dn := Vector3(0, -0.4, 0)
			_quad(st, i0, o0, o1, i1) # top
			_quad(st, i0 + dn, i1 + dn, o1 + dn, o0 + dn) # underside
			_quad(st, i0 + dn, i0, i1, i1 + dn) # inner edge
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.name = "Ramp"
	return mi


## Balustrade on r = R_RAIL at every level (gaps as in the sim: the landing at the back everywhere, the door
## side open on the hall and the top floor).
func _rail() -> Node3D:
	var root := Node3D.new()
	root.name = "Rail"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var bm := BoxMesh.new()
	bm.size = Vector3(0.62, 1.0, 0.22)
	mm.mesh = bm
	var xs: Array = []
	var n := int(ceil(TAU * TI.R_RAIL / 0.6))
	for k in 4:
		for i in n:
			var a := i * TAU / n
			if absf(wrapf(a - TI.A0, -PI, PI)) < TI.GAP_BACK:
				continue
			if (k == 0 or k == 3) and absf(wrapf(a, -PI, PI)) < TI.GAP_FRONT:
				continue
			xs.append(Transform3D(Basis(Vector3.UP, a + PI / 2), Vector3(sin(a) * TI.R_RAIL, float(TI.LV[k]) + 0.5, cos(a) * TI.R_RAIL)))
	mm.instance_count = xs.size()
	for i in xs.size():
		mm.set_instance_transform(i, xs[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _iron
	root.add_child(mi)
	return root


func _throne(root: Node3D) -> void:
	var t := Node3D.new()
	t.name = "Throne"
	t.position = Vector3(TI.THRONE.x, 0, TI.THRONE.y)
	root.add_child(t)
	_box(t, Vector3(3.4, 0.35, 3.0), Vector3(0, 0.175, 0), _stone) # dais
	_box(t, Vector3(1.6, 0.6, 1.2), Vector3(0, 0.65, 0.1), _iron) # seat
	_box(t, Vector3(1.4, 0.12, 1.0), Vector3(0, 1.0, 0.12), _red) # cushion
	_box(t, Vector3(1.7, 3.4, 0.3), Vector3(0, 2.05, -0.55), _iron) # back
	for sd in [-1.0, 1.0]:
		_box(t, Vector3(0.22, 0.5, 1.2), Vector3(sd * 0.8, 1.2, 0.1), _iron) # arms
		_box(t, Vector3(0.25, 1.1, 0.25), Vector3(sd * 0.75, 4.1, -0.55), _iron) # spikes
		_box(t, Vector3(0.35, 0.5, 0.35), Vector3(sd * 1.4, 0.6, 0.9), _iron) # braziers
		_box(t, Vector3(0.25, 0.35, 0.25), Vector3(sd * 1.4, 1.0, 0.9), _flame)


## Wall torches: two per level on the side walls, each with a light (lit only while a player is near).
func _torches(root: Node3D) -> void:
	for k in 4:
		for a in [PI / 2, -PI / 2, PI / 4 * 3, -PI / 4 * 3]:
			if k > 0 and absf(a) > PI / 2: # upper floors: two torches
				continue
			var r := TI.R_WALL - 0.25
			var p := Vector3(sin(a) * r, float(TI.LV[k]) + 2.5, cos(a) * r)
			_box(root, Vector3(0.14, 0.5, 0.14), p, _iron)
			_box(root, Vector3(0.2, 0.28, 0.2), p + Vector3(0, 0.38, 0), _flame)
			var l := OmniLight3D.new()
			l.light_color = Color("#ff8a3a")
			l.light_energy = 1.6
			l.omni_range = 11.0
			l.position = p + Vector3(0, 0.6, 0) - Vector3(sin(a), 0, cos(a)) * 0.4
			l.visible = false
			root.add_child(l)
			lights.append(l)
