## Lo que se ve de las ciudades de la planta 2 (plantas/ciudades.gd): un glTF por casa (assets/ciudades/
## <clan>_<variante>.gltf), con su nodo «exterior» siempre y su «interior» solo de cerca (INTERIOR_R).
## Solo vista: la colisión ya está en el mundo.
extends Node3D

const Ciudades := preload("res://scripts/world/plantas/ciudades.gd")

## más allá no se dibujan suelos ni muebles de dentro (se ven por la puerta y las ventanas de cerca)
const INTERIOR_R := 45.0

## de lejos, las casas no se dibujan
const EXTERIOR_R := 240.0

## luces de verdad por casa (el resto de faroles brillan por su material); con 60-80 casas por ciudad, una
const MAX_LUCES := 1

var houses := 0
var lights := 0
var bridges := 0
var _scenes := {}


static func build(w) -> Node3D:
	var v = load("res://scripts/game/ciudad_visual.gd").new()
	v.name = "Ciudades"
	for c in Ciudades.list(w):
		v.add_house(c)
	for b in w.get_meta("ciudad_puentes", []):
		v.add_bridge(b)
	return v


## Madera de los puentes: lacada en el este, oscura en el norte, natural en el oeste
const BRIDGE_COL := {"norte": Color(0.24, 0.18, 0.13), "este": Color(0.62, 0.14, 0.1), "oeste": Color(0.45, 0.33, 0.22)}
var _wood := {}


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	m.mesh = bm
	m.material_override = mat
	m.position = pos
	parent.add_child(m)


## Puente de madera sobre un canal (ciudades.gd bridges): tablero, vigas, barandillas y postes.
func add_bridge(b: Dictionary) -> void:
	var clan := String(b.get("clan", "oeste"))
	if not _wood.has(clan):
		var mt := StandardMaterial3D.new()
		mt.albedo_color = BRIDGE_COL.get(clan, BRIDGE_COL.oeste)
		mt.roughness = 0.8
		_wood[clan] = mt
	var mat: Material = _wood[clan]
	var n := Node3D.new()
	var lx: bool = b.lx
	var L: float = (b.x1 - b.x0) if lx else (b.z1 - b.z0)
	var W: float = (b.z1 - b.z0) if lx else (b.x1 - b.x0)
	n.position = Vector3((b.x0 + b.x1) / 2.0, float(b.y), (b.z0 + b.z1) / 2.0)
	n.rotation.y = 0.0 if lx else PI / 2.0 # el largo del puente, a lo largo de X local
	add_child(n)
	_box(n, Vector3(L, 0.2, W), Vector3(0, -0.1, 0), mat) # tablero
	for s in [-1.0, 1.0]:
		_box(n, Vector3(L, 0.35, 0.3), Vector3(0, -0.35, s * (W / 2.0 - 0.4)), mat) # vigas
		_box(n, Vector3(L, 0.12, 0.14), Vector3(0, 0.95, s * (W / 2.0 - 0.07)), mat) # pasamanos
		_box(n, Vector3(L, 0.08, 0.08), Vector3(0, 0.45, s * (W / 2.0 - 0.07)), mat)
		var k := int(ceil(L / 2.0))
		for i in k + 1:
			_box(n, Vector3(0.16, 1.1, 0.16), Vector3(-L / 2.0 + L * i / k, 0.45, s * (W / 2.0 - 0.07)), mat) # postes
	bridges += 1


func add_house(c: Dictionary) -> Node3D:
	var path := "res://assets/ciudades/%s_%s.gltf" % [String(c.clan), String(c.v)]
	if not _scenes.has(path):
		_scenes[path] = load(path) if ResourceLoader.exists(path) else null
	var ps: PackedScene = _scenes[path]
	if ps == null:
		return null
	var n := ps.instantiate() as Node3D
	n.position = Vector3(float(c.x), float(c.y), float(c.z))
	n.rotation.y = int(c.rot) * PI / 2.0
	add_child(n)
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if String(m.name).begins_with("interior") or String(m.get_parent().name).begins_with("interior"):
			m.visibility_range_end = INTERIOR_R
			m.visibility_range_end_margin = 5.0
			m.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else: # las otras ciudades están a más de 200 m: no se dibujan desde aquí
			m.visibility_range_end = EXTERIOR_R
			m.visibility_range_end_margin = 20.0
			m.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	# luz cálida de las lámparas de papel y del hogar (casas.json "luces"): solo de cerca, sin sombras
	var luces: Array = Ciudades.data().get(String(c.v), {}).get("luces", [])
	for i in mini(luces.size(), MAX_LUCES):
		var p: Array = luces[i]
		var l := OmniLight3D.new()
		l.position = Vector3(float(p[0]), float(p[1]), float(p[2])) # en la casa: el nodo ya va girado
		l.light_color = Color(1.0, 0.72, 0.42)
		l.light_energy = 1.6
		l.omni_range = 5.0
		l.shadow_enabled = false
		l.distance_fade_enabled = true
		l.distance_fade_begin = INTERIOR_R - 15.0
		l.distance_fade_length = 10.0
		n.add_child(l)
		lights += 1
	houses += 1
	return n
