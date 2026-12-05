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


## Node for one piece dictionary q {type,x,y,z,r}.
static func make(q: Dictionary) -> Node3D:
	var wood := _mat(Color("#8a5a32"), 0.85)
	var stone := _mat(Color("#7a7280"), 0.9)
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
		"pared", "muro":
			var th := 0.4 if q.type == "muro" else 0.25
			var m := _box(Vector3(3, 3.3, th), stone if q.type == "muro" else wood)
			m.position = Vector3(x + d.x * 1.5, y + 1.35, z + d.y * 1.5)
			m.rotation.y = r * PI / 2
			root.add_child(m)
		"rampa":
			var m := _box(Vector3(3, 0.22, 4.25), wood)
			m.position = Vector3(x, y + 1.5, z)
			m.basis = Basis.from_euler(Vector3(-PI / 4, r * PI / 2, 0), EULER_ORDER_YXZ)
			root.add_child(m)
		"forja":
			var m := _box(Vector3(1.6, 1.1, 1.2), stone)
			m.position = Vector3(x, y + 0.55, z)
			m.rotation.y = r * PI / 2
			root.add_child(m)
		"hoguera":
			root.add_child(make_fire(Vector3(x, y, z)))
	return root


## mkFire: 9 stones in a .5 ring, 3 logs, 3 flames (flame flicker not animated)
static func make_fire(p: Vector3) -> Node3D:
	var g := Node3D.new()
	g.position = p
	var sm := _mat(Color("#77726a"), 1.0)
	var lm := _mat(Color("#4a2e18"), 1.0)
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
