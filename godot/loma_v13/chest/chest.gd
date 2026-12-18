@tool
extends Node3D
## A floor-origin oak keepsake chest. +Z is the interaction side.
signal opened_changed(open: bool)

const SLOTS := 8
const OPEN_ANGLE := -1.60
var _open := false
var _entries: Array = []
var _lid: Node3D
var _contents: Node3D
var _tween: Tween
var _materials: Dictionary = {}

func _ready() -> void:
	_build()
	set_open(_open, true)
	_refresh()

func is_open() -> bool:
	return _open

func set_open(on: bool, instant: bool = false) -> void:
	var changed := _open != on
	_open = on
	if is_instance_valid(_lid):
		if _tween != null and _tween.is_valid():
			_tween.kill()
		var target := OPEN_ANGLE if on else 0.0
		if instant or Engine.is_editor_hint():
			_lid.rotation.x = target
		else:
			_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			_tween.tween_property(_lid, "rotation:x", target, 0.56 if on else 0.46)
	if changed:
		opened_changed.emit(on)

func set_contents(entries: Array) -> void:
	_entries.clear()
	for entry in entries:
		if entry is Dictionary and int(entry.get("count", 1)) > 0:
			_entries.append(entry.duplicate())
	if is_instance_valid(_contents):
		_refresh()

func _material(color: Color, rough := 0.7, metal := 0.0, texture := "", normal := "", roughness_map := "") -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	if not texture.is_empty():
		m.albedo_texture = load("res://loma_v13/chest/" + texture + ".jpg")
	if not normal.is_empty():
		m.normal_enabled = true
		m.normal_texture = load("res://loma_v13/chest/" + normal + ".jpg")
		m.normal_scale = 0.55
	if not roughness_map.is_empty():
		m.roughness_texture = load("res://loma_v13/chest/" + roughness_map + ".jpg")
	return m

func _mesh(parent: Node3D, model: Mesh, p: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = model
	n.material_override = mat
	parent.add_child(n)
	n.position = p
	n.rotation = rot
	return n

func _box(parent: Node3D, p: Vector3, s: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = s
	return _mesh(parent, box, p, m, rot)

func _cyl(parent: Node3D, p: Vector3, top: float, bottom: float, h: float, m: Material, rot := Vector3.ZERO, sides := 12) -> MeshInstance3D:
	var cyl := CylinderMesh.new()
	cyl.top_radius = top
	cyl.bottom_radius = bottom
	cyl.height = h
	cyl.radial_segments = sides
	return _mesh(parent, cyl, p, m, rot)

func _orb(parent: Node3D, p: Vector3, s: Vector3, m: Material) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radial_segments = 12
	sphere.rings = 6
	var n := _mesh(parent, sphere, p, m)
	n.scale = s
	return n

func _segment(parent: Node3D, a: Vector3, b: Vector3, width: float, depth: float, m: Material) -> void:
	var dir := (b - a).normalized()
	var n := _box(parent, (a + b) * 0.5, Vector3(width, a.distance_to(b), depth), m)
	if absf(dir.dot(Vector3.RIGHT)) < 0.98:
		n.basis = Basis(Vector3.RIGHT, dir, Vector3.RIGHT.cross(dir).normalized())
	else:
		var right := dir.cross(Vector3.BACK).normalized()
		n.basis = Basis(right, dir, right.cross(dir).normalized())

func _arch(z: float) -> float:
	var t := clampf((z - 0.005) / 0.45, 0.0, 1.0)
	return 0.04 + 0.095 * sin(t * PI)

func _curve_band(x: float, width: float, profile: Material, pin: Material) -> void:
	for i in range(10):
		var z0 := 0.004 + 0.045 * i
		var z1 := z0 + 0.045
		_segment(_lid, Vector3(x, _arch(z0) + 0.003, z0), Vector3(x, _arch(z1) + 0.003, z1), width, 0.010, profile)
		if i % 2 == 0:
			var z := z0 + 0.022
			_orb(_lid, Vector3(x, _arch(z) + 0.011, z), Vector3(0.010, 0.006, 0.010), pin)

func _build() -> void:
	var wood: Array[Material] = []
	for i in range(3):
		wood.append(_material(Color(0.88, 0.68, 0.50).lightened(float(i) * 0.035), 0.82, 0.0, "1%s_wood_base" % (i + 4), "wood_normal", "wood_rough"))
	var end := _material(Color(0.67, 0.47, 0.33), 0.82, 0.0, "16_wood_base", "wood_normal", "wood_rough")
	var oak := _material(Color(0.74, 0.48, 0.27), 0.75, 0.0, "15_wood_base", "wood_normal", "wood_rough")
	var line := _material(Color(0.11, 0.048, 0.026))
	var iron := _material(Color(0.34, 0.33, 0.31), 0.48, 0.67, "21_iron_base", "iron_normal", "iron_rough")
	var bronze := _material(Color(0.54, 0.35, 0.18), 0.39, 0.58)
	var stud := _material(Color(0.41, 0.37, 0.31), 0.5, 0.58)
	var cloth := _material(Color(0.20, 0.24, 0.14), 0.95, 0.0, "19_cloth_base")
	_box(self, Vector3(0, 0.082, 0), Vector3(0.83, 0.061, 0.469), end)
	_box(self, Vector3(0, 0.116, 0), Vector3(0.812, 0.017, 0.46), oak)
	_box(self, Vector3(0, 0.146, 0), Vector3(0.758, 0.02, 0.396), wood[1])
	_box(self, Vector3(0, 0.160, 0), Vector3(0.749, 0.008, 0.394), cloth)
	for x in [-0.344, 0.344]:
		for z in [-0.171, 0.171]:
			_box(self, Vector3(x, 0.034, z), Vector3(0.105, 0.068, 0.104), end)
			_box(self, Vector3(x, 0.012, z), Vector3(0.107, 0.018, 0.109), oak)
	for i in range(3):
		var y := 0.172 + 0.077 * i
		for z in [-0.214, 0.214]:
			_box(self, Vector3(0, y, z), Vector3(0.814, 0.075, 0.032), wood[i])
		for x in [-0.393, 0.393]:
			_box(self, Vector3(x, y, 0), Vector3(0.03, 0.075, 0.405), wood[(i + 1) % 3])
	for z in [-0.218, 0.218]:
		_box(self, Vector3(0, 0.357, z), Vector3(0.837, 0.024, 0.033), oak)
		_box(self, Vector3(0, 0.373, z), Vector3(0.824, 0.005, 0.024), line)
		for x in [-0.33, 0.33]:
			_box(self, Vector3(x, 0.236, z + signf(z) * 0.016), Vector3(0.061, 0.259, 0.008), iron)
			for y in [0.127, 0.195, 0.259, 0.333]:
				_orb(self, Vector3(x, y, z + signf(z) * 0.024), Vector3(0.012, 0.012, 0.007), stud)
	for x in [-0.403, 0.403]:
		_box(self, Vector3(x, 0.357, 0), Vector3(0.036, 0.024, 0.408), oak)
		for z in [-0.187, 0.187]:
			_box(self, Vector3(x * 1.024, 0.237, z), Vector3(0.008, 0.256, 0.050), iron)
			for y in [0.131, 0.225, 0.331]:
				_orb(self, Vector3(x * 1.038, y, z), Vector3(0.007, 0.012, 0.012), stud)
		# Forged carrying handle and two mount plates.
		for z in [-0.060, 0.060]:
			_box(self, Vector3(x * 1.034, 0.256, z), Vector3(0.011, 0.061, 0.030), iron)
			_orb(self, Vector3(x * 1.051, 0.273, z), Vector3(0.008, 0.009, 0.009), stud)
		var xx: float = x * 1.066
		var curve := [Vector3(xx, 0.252, -0.06), Vector3(xx, 0.214, -0.046), Vector3(xx, 0.199, -0.025), Vector3(xx, 0.199, 0.025), Vector3(xx, 0.214, 0.046), Vector3(xx, 0.252, 0.06)]
		for i in range(curve.size() - 1):
			_segment(self, curve[i], curve[i + 1], 0.010, 0.011, stud)
	# Inset in front: carved brass escutcheon and an actual dark keyhole silhouette.
	var latch_z := 0.240
	_box(self, Vector3(0, 0.288, latch_z), Vector3(0.100, 0.106, 0.008), iron)
	_box(self, Vector3(0, 0.275, latch_z + 0.008), Vector3(0.069, 0.069, 0.009), bronze, Vector3(0, 0, PI * 0.25))
	_cyl(self, Vector3(0, 0.278, latch_z + 0.016), 0.010, 0.010, 0.005, line, Vector3(PI * 0.5, 0, 0))
	_box(self, Vector3(0, 0.265, latch_z + 0.016), Vector3(0.008, 0.018, 0.005), line)
	for xx in [-0.038, 0.038]:
		_orb(self, Vector3(xx, 0.304, latch_z + 0.008), Vector3(0.010, 0.010, 0.006), bronze)
	# Stylized little willow sprigs incised into the front board, alternating leaves.
	for side in [-1, 1]:
		var points := [
			Vector3(side * 0.105, 0.186, 0.232), Vector3(side * 0.175, 0.206, 0.232),
			Vector3(side * 0.238, 0.235, 0.232), Vector3(side * 0.284, 0.269, 0.232),
		]
		for i in range(points.size() - 1):
			_segment(self, points[i], points[i+1], 0.0035, 0.003, bronze)
			var p: Vector3 = points[i].lerp(points[i+1], 0.6)
			for droop in [-1, 1]:
				var n := _orb(self, p + Vector3(side * 0.008, droop * 0.012, 0.001), Vector3(0.021, 0.009, 0.003), bronze)
				n.rotation.z = side * droop * 0.66
	# Rolled oak lid with back-axis hinge. Its curved barrel exposes the lined interior.
	_lid = Node3D.new()
	_lid.name = "LidPivot"
	add_child(_lid)
	_lid.position = Vector3(0, 0.379, -0.229)
	for i in range(10):
		var z0 := 0.004 + 0.045 * i
		var z1 := z0 + 0.045
		var y0 := _arch(z0)
		var y1 := _arch(z1)
		var s := Vector2(z1 - z0, y1 - y0)
		_box(_lid, Vector3(0, (y0 + y1) / 2.0, (z0 + z1) / 2.0), Vector3(0.827, 0.022, s.length() + 0.001), wood[(i + 1) % 3], Vector3(-s.angle(), 0, 0))
		for x in [-0.401, 0.401]:
			var h := (y0 + y1) / 2.0
			_box(_lid, Vector3(x, h / 2.0, (z0 + z1) / 2.0), Vector3(0.025, h + 0.007, 0.046), end)
	for x in [-0.331, 0.331]:
		_curve_band(x, 0.067, iron, stud)
		_box(_lid, Vector3(x, 0.022, 0.458), Vector3(0.067, 0.059, 0.009), iron)
		_orb(_lid, Vector3(x, 0.037, 0.465), Vector3(0.011, 0.011, 0.007), stud)
		_cyl(self, Vector3(x, 0.383, -0.239), 0.015, 0.015, 0.083, iron, Vector3(0, 0, PI * 0.5))
		for off in [-0.037, 0.037]:
			_cyl(self, Vector3(x + off, 0.383, -0.239), 0.016, 0.016, 0.009, bronze, Vector3(0, 0, PI * 0.5))
	_box(_lid, Vector3(0, 0.022, 0.455), Vector3(0.837, 0.047, 0.018), oak)
	_box(_lid, Vector3(0, 0.009, 0.013), Vector3(0.782, 0.024, 0.020), oak)
	_box(_lid, Vector3(0, -0.013, 0.457), Vector3(0.042, 0.065, 0.012), bronze)
	_orb(_lid, Vector3(0, -0.026, 0.465), Vector3(0.013, 0.013, 0.007), stud)
	for x in [-0.235, 0.235]:
		_box(_lid, Vector3(x, 0.037, 0.231), Vector3(0.045, 0.014, 0.398), oak)
	# Low partitions remain below the item silhouettes for easy readability.
	_box(self, Vector3(0, 0.173, 0), Vector3(0.743, 0.018, 0.007), end)
	for x in [-0.185, 0.0, 0.185]:
		_box(self, Vector3(x, 0.173, 0), Vector3(0.007, 0.018, 0.381), end)
	_contents = Node3D.new()
	_contents.name = "StoredItems"
	add_child(_contents)
	_materials = {"line": line, "oak": oak, "bronze": bronze, "iron": iron}

func _refresh() -> void:
	for child in _contents.get_children():
		_contents.remove_child(child)
		child.queue_free()
	for i in range(mini(_entries.size(), SLOTS)):
		var entry: Dictionary = _entries[i]
		var item := Node3D.new()
		item.name = "Slot%d" % (i + 1)
		_contents.add_child(item)
		item.set_meta("item_id", str(entry.get("id", "")))
		item.set_meta("count", int(entry.get("count", 1)))
		item.position = Vector3((float(i % 4) - 1.5) * 0.185, 0.177, 0.095 if i < 4 else -0.103)
		var scene: Variant = entry.get("scene")
		if scene is PackedScene:
			var instance: Node = scene.instantiate()
			if instance is Node3D:
				item.add_child(instance)
			else:
				instance.free()
				_render_item(item, entry)
		else:
			_render_item(item, entry)
		if int(entry.get("count", 1)) > 1:
			_tag(item, "×" + str(entry["count"]), Vector3(0.062, 0.024, 0.073), 24)
	if _entries.size() > SLOTS:
		_tag(_contents, "+" + str(_entries.size() - SLOTS) + " tipos", Vector3(0, 0.268, 0.190), 31)

func _tag(parent: Node3D, value: String, p: Vector3, size: int) -> void:
	var label := Label3D.new()
	label.text = value
	label.font_size = size
	label.pixel_size = 0.00072
	label.modulate = Color(0.98, 0.84, 0.59)
	label.outline_size = 7
	parent.add_child(label)
	label.position = p

func _render_item(item: Node3D, entry: Dictionary) -> void:
	var icon: Variant = entry.get("icon")
	if icon is Texture2D:
		var sprite := Sprite3D.new()
		sprite.texture = icon
		sprite.pixel_size = 0.105 / maxf(float(icon.get_width()), float(icon.get_height()))
		sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		item.add_child(sprite)
		sprite.position = Vector3(0, 0.058, 0)
		sprite.rotation.x = -0.47
		return
	var id := str(entry.get("id", "")).to_lower()
	var label := str(entry.get("label", id))
	var kind := id + " " + label.to_lower()
	var color := Color.from_hsv(float(absi(id.hash()) % 360) / 360.0, 0.34, 0.52)
	if _has_any(kind, ["mana", "pocion", "poción", "elixir", "vial", "agua"]):
		var glass := _material(Color(0.12, 0.34, 0.21) if not "mana" in kind else Color(0.32, 0.15, 0.49), 0.22, 0.18)
		_cyl(item, Vector3(0, 0.040, 0), 0.037, 0.043, 0.072, glass)
		_cyl(item, Vector3(0, 0.085, 0), 0.015, 0.037, 0.022, glass)
		_cyl(item, Vector3(0, 0.099, 0), 0.017, 0.017, 0.019, glass)
		_cyl(item, Vector3(0, 0.114, 0), 0.016, 0.015, 0.02, _materials.oak)
		_cyl(item, Vector3(0, 0.049, 0), 0.039, 0.041, 0.026, _material(Color(0.65, 0.52, 0.31)))
	elif _has_any(kind, ["esmeralda", "gema", "cristal", "gem", "runa"]):
		var green := _material(Color(0.10, 0.56, 0.29), 0.22, 0.47)
		_cyl(item, Vector3(0, 0.065, 0), 0.032, 0.052, 0.060, green, Vector3(0.12, 0.26, 0.15), 6)
		_cyl(item, Vector3(0, 0.025, 0), 0.053, 0.007, 0.031, green, Vector3(0.12, 0.26, 0.15), 6)
	elif _has_any(kind, ["hierba", "madera", "wood", "branch", "herb", "planta", "hoja", "ramita"]):
		var leaf := _material(Color(0.231, 0.341, 0.107))
		for i in range(4):
			var x := (i - 1.5) * 0.023
			var n := _cyl(item, Vector3(x, 0.032 + float(i % 2) * 0.009, 0), 0.008, 0.009, 0.114, _materials.oak, Vector3(1.40, x * 3, 0), 7)
			if not _has_any(kind, ["madera", "wood"]):
				var leaves := _orb(item, n.position + Vector3.ZERO + Vector3(0, 0.01, 0.026), Vector3(0.022, 0.014, 0.047), leaf)
				leaves.rotation.y = float(i) * 0.54
		_box(item, Vector3(0, 0.047, -0.009), Vector3(0.092, 0.008, 0.012), _materials.bronze)
	elif _has_any(kind, ["piedra", "stone", "mineral", "ore"]):
		for i in range(3):
			var p := Vector3((i - 1) * 0.039, 0.034, float(i % 2) * 0.026)
			_cyl(item, p, 0.021, 0.038, 0.053, _material(Color(0.29, 0.29, 0.25).lightened(i * 0.05)), Vector3(0.13, float(i), 0.20), 5)
	elif _has_any(kind, ["moneda", "gold", "coin", "oro"]):
		for i in range(5):
			_cyl(item, Vector3((i % 3 - 1) * 0.030, 0.008 + i * 0.006, float(i % 2) * 0.029), 0.027, 0.027, 0.009, _materials.bronze, Vector3(0.08, 0, 0.01))
	elif _has_any(kind, ["pan", "bread", "comida", "food"]):
		_orb(item, Vector3(0, 0.030, 0), Vector3(0.127, 0.064, 0.090), _material(Color(0.58, 0.27, 0.085)))
		for i in range(3):
			_box(item, Vector3((i - 1) * 0.026, 0.055, 0.0), Vector3(0.004, 0.003, 0.042), _material(Color(0.78, 0.51, 0.26)), Vector3(0, -0.42, 0))
	else:
		# Unknown item gets its own tied packet, color and legible physical ID tab.
		_orb(item, Vector3(0, 0.037, 0), Vector3(0.100, 0.080, 0.085), _material(color))
		_cyl(item, Vector3(0, 0.080, 0), 0.025, 0.011, 0.023, _material(color.lightened(0.18)))
		_cyl(item, Vector3(0, 0.070, 0), 0.016, 0.016, 0.007, _materials.bronze)
		_box(item, Vector3(0, 0.035, 0.042), Vector3(0.087, 0.027, 0.003), _materials.line)
		_tag(item, label.left(15), Vector3(0, 0.035, 0.045), 16)

func _has_any(value: String, words: Array) -> bool:
	for word in words:
		if str(word) in value:
			return true
	return false
