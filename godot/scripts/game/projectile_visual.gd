## Lo que se ve de projectiles.gd (armas lanzadas, flechas, jabalinas): los vuelos (girando sobre su punto
## de equilibrio o de punta, como en Oathless world_items.gd), lo que quedó clavado en el suelo o en una
## criatura o tumbado (con un anillo para recogerlo), la postura del héroe al tensar el arco (bend_bow) y al
## lanzar, y la retícula del arco. main.gd lo crea en _ready: add_child(ProjectileVisual.new(self)).
## Corre después de main._process (es su hijo), así que la postura se pone encima de hero.anim().
extends Node3D

const RM := preload("res://scripts/game/ranged_models.gd")
const OK := preload("res://scripts/game/oath_kit.gd")
const Prj := preload("res://scripts/sim/projectiles.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const SLANT_POINT := 0.0 # (tilt ya viene del vuelo)
const RING := Color(1.0, 0.82, 0.4)

var main
var fly_nodes := {} # id -> Node3D (pivote en el equilibrio)
var drop_nodes := {} # id -> {root, model, ring, item}
var reticle: Control
var _posed := false
var _ring_mesh: Mesh
var _ring_mat: StandardMaterial3D
var _ring_hi: StandardMaterial3D
var _swapped := false
var _clock := 0.0


func _init(m = null) -> void:
	main = m
	name = "ProjectileVisual"


func _ready() -> void:
	var tor := TorusMesh.new() # aro fino a ras de suelo (no un disco)
	tor.inner_radius = 0.47
	tor.outer_radius = 0.5
	tor.rings = 32
	tor.ring_segments = 4
	_ring_mesh = tor
	_ring_mat = _additive(RING * 0.22)
	_ring_hi = _additive(RING * 0.85)
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	reticle = Reticle.new()
	reticle.set_anchors_preset(Control.PRESET_FULL_RECT)
	reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(reticle)


static func _additive(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(c.r, c.g, c.b, 1.0)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _process(dt: float) -> void:
	_clock += dt
	var w = main.world if main != null else null
	if w == null or not w.generated:
		return
	if not _swapped and main.fx != null and "_arrow_mesh" in main.fx:
		# las flechas de los arqueros enemigos (fx_root.gd) con el modelo de flecha de verdad
		_swapped = true
		main.fx._arrow_mesh = RM.arrow_mesh_z()
		main.fx._arrow_mat = null
	sync(w)
	if main.hero != null:
		pose_hero(main.hero.model, w.P, w.T)
	reticle.visible = main.ui == null or not main.ui.blocks_game()
	reticle.pull = Prj.pull(w.P)
	reticle.bow = Prj.bow_in_hand(w.P) and w.P.dead <= 0
	reticle.queue_redraw()


## Vuelos y objetos caídos → nodos (también lo llaman los tests y las capturas).
func sync(w) -> void:
	var seen := {}
	for f in Prj.flights(w):
		seen[f.id] = true
		var n: Node3D = fly_nodes.get(f.id)
		if n == null:
			n = _holder(String(f.item))
			add_child(n)
			fly_nodes[f.id] = n
		n.transform = flight_transform(f)
	for id in fly_nodes.keys():
		if not seen.has(id):
			fly_nodes[id].queue_free()
			fly_nodes.erase(id)
	seen.clear()
	var near = Prj.near_drop(w)
	for d in Prj.drops(w):
		seen[d.id] = true
		var e: Dictionary = drop_nodes.get(d.id, {})
		if e.is_empty() or e.mode != d.mode:
			if not e.is_empty():
				e.root.queue_free()
			e = _lay(d)
			drop_nodes[d.id] = e
		_place(w, d, e)
		if e.ring != null:
			var hi: bool = near != null and near.id == d.id
			e.ring.material_override = _ring_hi if hi else _ring_mat
			var k := 1.0 + 0.08 * sin(_clock * 4.0 + float(d.pos.x))
			e.ring.scale = Vector3(e.rs * k, 1.0, e.rs * k)
	for id in drop_nodes.keys():
		if not seen.has(id):
			drop_nodes[id].root.queue_free()
			drop_nodes.erase(id)


## Un pivote en el punto de equilibrio con el modelo dentro.
func _holder(item: String) -> Node3D:
	var pivot := Node3D.new()
	var model := RM.build(item)
	var s := RM.scale_of(item)
	model.scale = Vector3.ONE * s
	model.position = Vector3(0.0, -RM.balance(item) * s, 0.0)
	pivot.add_child(model)
	return pivot


## De punta a lo largo del vuelo; lo que gira, de punta a cabo alrededor del eje lateral.
static func flight_transform(f: Dictionary) -> Transform3D:
	var v: Vector3 = f.vel
	var h := v.normalized() if v.length() > 1e-4 else Vector3.FORWARD
	var right := h.cross(Vector3.UP)
	if right.length() < 1e-3:
		right = Vector3.RIGHT
	right = right.normalized()
	var upp := right.cross(h).normalized()
	var turn := Basis(upp, h, upp.cross(h))
	if float(f.spin) != 0.0 and not RM.flies_point_first(String(f.item)):
		turn = Basis(right, -float(f.ang)) * turn
	return Transform3D(turn, f.pos)


func _lay(d: Dictionary) -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	var item := String(d.item)
	var model := RM.build(item)
	root.add_child(model)
	var e := {"root": root, "model": model, "ring": null, "rs": 1.0, "mode": d.mode, "item": item}
	if d.mode != "ent":
		var ring := MeshInstance3D.new()
		ring.mesh = _ring_mesh
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.material_override = _ring_mat
		root.add_child(ring)
		e.ring = ring
		e.rs = 0.35 if item == "flechas" else (0.9 if d.mode == "flat" else 0.6)
	return e


func _place(w, d: Dictionary, e: Dictionary) -> void:
	var item := String(d.item)
	var s := RM.scale_of(item)
	var p: Vector3 = d.pos
	var ang := float(d.ang)
	var along := Vector3(sin(ang), 0.0, cos(ang))
	var model: Node3D = e.model
	if e.ring != null:
		# el aro sigue la pendiente (si no, en cuesta queda medio enterrado)
		var gy: float = Terrain.ground(p.x, p.z)
		var nrm := Vector3(Terrain.ground(p.x - 0.4, p.z) - Terrain.ground(p.x + 0.4, p.z), 0.8, Terrain.ground(p.x, p.z - 0.4) - Terrain.ground(p.x, p.z + 0.4)).normalized()
		var bx := Vector3.RIGHT - nrm * nrm.x
		var bas := Basis(bx.normalized(), nrm, bx.normalized().cross(nrm))
		if absf(p.y - gy) > 0.3: # sobre un tejado, un suelo de piedra…: plano
			e.ring.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, p.y + 0.04, p.z))
		else:
			e.ring.transform = Transform3D(bas, Vector3(p.x, gy + 0.06, p.z))
	match String(d.mode):
		"ground":
			var tilt := float(d.tilt)
			var axis := (along * cos(tilt) + Vector3.DOWN * sin(tilt)).normalized()
			var depth := 0.12 if item == "flechas" else 0.16
			model.transform = strike(item, p + axis * depth * s, axis, along.cross(Vector3.UP), Vector3.UP)
		"flat":
			var flat := Basis(along.cross(Vector3.UP), along, Vector3.UP)
			model.transform = Transform3D(flat.scaled(Vector3.ONE * s), p - along * RM.balance(item) * s + Vector3(0, 0.035, 0))
		"ent":
			var o = w.find_ent(String(d.ent))
			if o == null:
				return
			var rot := float(o.get("rot_y", 0.0))
			var a := ang + rot
			var tilt := float(d.tilt)
			var dir := Vector3(sin(a) * cos(tilt), -sin(tilt), cos(a) * cos(tilt)).normalized()
			var tip: Vector3 = o.pos + (d.lp as Vector3).rotated(Vector3.UP, rot) + dir * 0.18 # clavada dentro del cuerpo
			model.transform = strike(item, tip, dir, dir.cross(Vector3.UP), Vector3.UP)


## Dónde va el modelo para que su punta esté en `tip`, entrando a lo largo de `axis`, con las caras
## hacia `side` y el mango del lado `up` (Oathless world_items.gd _strike), a la escala del objeto.
static func strike(item: String, tip: Vector3, axis: Vector3, side: Vector3, up: Vector3) -> Transform3D:
	var into := RM.bite(item)
	var model := Basis(into, Vector3.BACK, into.cross(Vector3.BACK))
	if side.length() < 1e-3:
		side = Vector3.RIGHT
	side = (side - axis * side.dot(axis)).normalized()
	if axis.cross(side).dot(up) < 0.0:
		side = -side
	var world := Basis(axis, side, axis.cross(side))
	var turn := world * model.transposed()
	var s := RM.scale_of(item)
	return Transform3D(turn.scaled(Vector3.ONE * s), tip - turn * (RM.point(item) * s))


# ======================================================================= postura del héroe
const BOW_GRIP_BODY := Vector3(0.22, 0.42, 0.38) # mano del arco (brazo derecho del modelo, lado +X), espacio del cuerpo
const PIVOT_BODY := Vector3(0.0, 0.4, 0.0)
const HAND := Vector3(0.0, -0.34, 0.02) # hero_model w_hand.position
const IDLE_ARM := Vector3(-0.3, 0.0, 0.16)
const IDLE_BOW := Vector3(0.8, 0.0, -0.1)
const DRAW_TWIST := -0.45 # el hombro del arco hacia delante, el de la cuerda hacia atrás
const BOW_CANT := -0.22 # la pala de arriba un poco hacia fuera (se lee mejor desde la cámara de hombro)


## Arco en la mano (siempre visible en la mano del arco; tensado: brazos, cuerda y flecha) y el lanzamiento.
func pose_hero(hm, P, _t: float) -> void:
	if hm == null or hm.body == null:
		return
	var alive: bool = P.dead <= 0 and String(P.cap) == ""
	var bow: bool = alive and Prj.bow_in_hand(P) and hm.w_hand != null and hm.w_hand.get_child_count() > 0
	var pl := Prj.pull(P) if bow else -1.0
	var bow_node: Node3D = hm.w_hand.get_child(0) if bow else null
	if bow and not (bow_node is Node3D and bow_node.get_child_count() >= 6):
		bow = false
	if bow:
		hm.w_hand.visible = true
		if hm.w_back != null:
			hm.w_back.visible = false
		if pl >= 0.0:
			_draw_pose(hm, P, bow_node, pl)
			_posed = true
			return
		RM.bend_bow(bow_node, 0.0, false)
		_unpose(hm)
		# en reposo: el brazo algo adelantado y separado del cuerpo, el arco inclinado con la pala de arriba
		# hacia delante (se ve por fuera de la túnica). Suma a la animación de hero_model (paso, carrera).
		hm.arm_r.rotation.x += IDLE_ARM.x
		hm.arm_r.rotation.z += IDLE_ARM.z
		hm.w_hand.position = HAND
		hm.w_hand.rotation = IDLE_BOW
	else:
		_unpose(hm)
	if alive and float(P.thr_t) > 0.0 and not _clip_throw(hm):
		var k := 1.0 - float(P.thr_t) / Prj.THROW_ANIM
		var e := 1.0 - pow(1.0 - clampf(k * 1.4, 0.0, 1.0), 3.0)
		hm.arm_r.rotation.x = lerpf(-2.9, -0.75, e)
		hm.arm_r.rotation.z = lerpf(-0.25, 0.1, e)
		hm.body.rotation.y = lerpf(0.45, -0.3, e)
		hm.body.rotation.x = lerpf(-0.1, 0.25, e)
		hm.arm_l.rotation.x = lerpf(-1.2, -0.3, e)


## The throw is the keyed OverhandThrow clip on the VRM hero (hero_clips.gd); the procedural arm swing only for
## the other models.
func _clip_throw(hm) -> bool:
	return hm != null and hm.get("vrm") != null and load("res://scripts/game/hero_clips.gd").lib() != null \
		and load("res://scripts/game/hero_clips.gd").lib().has_animation("throw")


func _unpose(hm) -> void:
	if not _posed:
		return
	_posed = false
	hm.arm_l.rotation.y = 0.0
	hm.arm_r.rotation.y = 0.0
	if hm.w_hand != null:
		hm.w_hand.position = HAND
		hm.w_hand.rotation.y = 0.0
		hm.w_hand.rotation.z = 0.0


## Tensando: la mano del arco extendida hacia donde se apunta (con la inclinación de la cámara), la otra
## llevando la cuerda hasta la mejilla.
func _draw_pose(hm, P, bow_node: Node3D, pl: float) -> void:
	var pitch := clampf(float(P.pitch), -0.9, 0.9)
	var tilt := Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, BOW_CANT)
	# el torso girado de lado; las metas (empuñadura, culatín) se calculan mirando al frente y se pasan al
	# espacio del torso girado, así la flecha sigue apuntando adonde mira la cámara
	var k := minf(1.0, pl * 3.0 + 0.4)
	var twist := DRAW_TWIST * k
	hm.body.rotation = Vector3(0.0, twist, 0.0)
	var un := Basis(Vector3.UP, -twist)
	var grip: Vector3 = PIVOT_BODY + tilt * (BOW_GRIP_BODY - PIVOT_BODY)
	var draw := lerpf(RM.BOW_BRACE, RM.BOW_FULL_DRAW, pl)
	RM.bend_bow(bow_node, draw, true)
	var nock: Vector3 = grip + tilt * Vector3(0.0, RM.ARROW_REST.y / RM.HERO_SCALE, -draw / RM.HERO_SCALE)
	grip = un * grip
	nock = un * nock
	var sb: Vector3 = hm.arm_r.position
	var sd: Vector3 = hm.arm_l.position
	hm.arm_r.transform = Transform3D(OK.along(sb - grip), sb)
	hm.arm_l.transform = Transform3D(OK.along(sd - nock), sd)
	hm.w_hand.transform = hm.arm_r.transform.affine_inverse() * Transform3D(un * tilt, grip)


# ======================================================================= retícula
class Reticle:
	extends Control
	var pull := -1.0
	var bow := false

	func _draw() -> void:
		if not bow:
			return
		var c := size * 0.5
		var col := Color(1, 0.92, 0.7, 0.85)
		if pull < 0.0:
			draw_circle(c, 2.0, Color(1, 1, 1, 0.55))
			return
		var gap := lerpf(28.0, 5.0, pull)
		var full := pull >= 0.999
		if full:
			col = Color(1.0, 0.8, 0.3, 1.0)
		for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			draw_line(c + d * gap, c + d * (gap + 10.0), Color(0, 0, 0, 0.5), 4.0)
			draw_line(c + d * gap, c + d * (gap + 10.0), col, 2.0)
		draw_circle(c, 1.6, col)
		draw_arc(c, 22.0, -PI * 0.5, -PI * 0.5 + TAU * pull, 40, Color(0, 0, 0, 0.45), 4.0)
		draw_arc(c, 22.0, -PI * 0.5, -PI * 0.5 + TAU * pull, 40, col, 2.0)
