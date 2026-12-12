## Cabeza cortada (dismember.gd): piel, pelo, ojos cerrados, orejas y el corte, según la raza. Sustituye a la bola lisa.
extends RefCounted

const NpcAI := preload("res://scripts/sim/npc_ai.gd")

## raza → [piel, pelo, orejas (0 redondas, 1 de punta), barba]
const LOOKS := {"elfo": ["#b98a6c", "#c9a964", 1, ""], "delfo": ["#5d4d6e", "#cfd2da", 1, ""], "gob": ["#5c8a3a", "", 1, ""],
	"orco": ["#566b3e", "#17130f", 1, ""], "enano": ["#a96f52", "#7a3d1c", 0, "#7a3d1c"], "": ["#a8765a", "#3a2a1c", 0, ""]}


static func build(kind: String, sc: float) -> Node3D:
	var look: Array = LOOKS.get(NpcAI.faction(kind), LOOKS[""])
	var head := MeshInstance3D.new()
	var skin := _mat(Color(look[0]))
	head.mesh = _ball(0.12, 0.29)
	head.material_override = skin
	if look[1] != "": # melena por arriba y por detrás
		_add(head, _ball(0.128, 0.22), _mat(Color(look[1])), Vector3(0, 0.055, -0.022))
		_add(head, _ball(0.095, 0.24), _mat(Color(look[1])), Vector3(0, -0.03, -0.075))
	if look[3] != "":
		_add(head, _ball(0.09, 0.2), _mat(Color(look[3])), Vector3(0, -0.11, 0.07))
	for s in [-1.0, 1.0]:
		_add(head, _box(0.042, 0.012, 0.012), _mat(Color("#1c120e")), Vector3(s * 0.045, 0.015, 0.112)) # ojos cerrados
		if int(look[2]) == 1:
			var ear := CylinderMesh.new()
			ear.top_radius = 0.0
			ear.bottom_radius = 0.032
			ear.height = 0.15
			ear.radial_segments = 6
			_add(head, ear, skin, Vector3(s * 0.15, 0.03, -0.01), Vector3(-0.2, 0, -s * 1.15))
		else:
			_add(head, _ball(0.03, 0.06), skin, Vector3(s * 0.12, 0, 0))
	_add(head, _box(0.028, 0.065, 0.036), skin, Vector3(0, -0.025, 0.122)) # nariz
	_add(head, _box(0.06, 0.014, 0.012), _mat(Color("#2a0d0b")), Vector3(0, -0.078, 0.102)) # boca
	var cut := CylinderMesh.new()
	cut.top_radius = 0.07
	cut.bottom_radius = 0.058
	cut.height = 0.07
	_add(head, cut, _mat(Color("#4e0505")), Vector3(0, -0.135, -0.005))
	head.scale = Vector3.ONE * sc * 1.08
	return head


static func _add(to: Node3D, mesh: Mesh, mat: Material, at: Vector3, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.rotation = rot
	to.add_child(mi)


static func _ball(r: float, h: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = h
	m.radial_segments = 16
	m.rings = 8
	return m


static func _box(x: float, y: float, z: float) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = Vector3(x, y, z)
	return m


static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	return m
