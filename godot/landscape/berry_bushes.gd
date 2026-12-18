## Arbustos con bayas del valle (petición del usuario). Se registran en world.bushes, así que el juego los trata como
## los de siempre: E recoge 3 bayas, el arbusto desaparece y rebrota a los 120 s (interact.gd), y las criaturas
## pueden esconderse en ellos. Aquí solo se colocan (en racimos, sobre todo cerca del agua y del camino de salida) y se
## dibujan; sync() los oculta o muestra según w.bushes[i].removed. Sustituye a los arbustos de la generación del
## mundo viejo, que no tienen que ver con el relieve del valle.
extends Node3D

const Land := preload("res://landscape/valley_data.gd")
const CLUSTERS_NEAR := 46 # alrededor del punto de partida
const CLUSTERS_FAR := 70 # por todo el valle
const PER_CLUSTER := [3, 6]

var world
var _seen := {}
var _first := 0


static func _h(i: int, salt: int) -> float:
	return float(absi(("%d#%d" % [i, salt]).hash()) % 10007) / 10007.0


func install(w, origin: Vector3) -> void:
	world = w
	for b in w.bushes: # los del mundo viejo no valen aquí
		if b.get("col") != null:
			b.col.off = true
	w.bushes.clear()
	var n_far := 0
	var tries := 0
	var centers: Array[Vector2] = []
	while centers.size() < CLUSTERS_NEAR + CLUSTERS_FAR and tries < 6000:
		tries += 1
		var near := centers.size() < CLUSTERS_NEAR
		var x: float
		var z: float
		if near:
			var a := _h(tries, 1) * TAU
			var r := 14.0 + _h(tries, 2) * 240.0
			x = origin.x + sin(a) * r
			z = origin.z + cos(a) * r
		else:
			x = (_h(tries, 3) - 0.5) * 1500.0
			z = (_h(tries, 4) - 0.5) * 1300.0
		if _ok(x, z):
			centers.append(Vector2(x, z))
	var idx := 0
	for c in centers:
		var cnt: int = int(PER_CLUSTER[0]) + int(_h(idx + 7, 5) * (int(PER_CLUSTER[1]) - int(PER_CLUSTER[0]) + 1))
		for k in cnt:
			var a := _h(idx * 13 + k, 6) * TAU
			var r := 1.2 + _h(idx * 13 + k, 7) * 5.5
			var x := c.x + sin(a) * r
			var z := c.y + cos(a) * r
			if not _ok(x, z):
				continue
			var h := Land.ground(x, z)
			var i: int = w.bushes.size()
			var b := {"x": x, "z": z, "h": h, "removed": false, "i": i, "rot": _h(i, 8) * TAU, "s": 0.6 + _h(i, 9) * 0.4,
				"c": Color(0.16 + _h(i, 10) * 0.08, 0.34 + _h(i, 11) * 0.1, 0.12).srgb_to_linear()}
			var berries: Array = []
			for q in 6:
				var ba := _h(i * 7 + q, 12) * TAU
				var u := 0.2 + _h(i * 7 + q, 13) * 0.7
				berries.append(Vector3(x + cos(ba) * 0.98 * b.s * cos(u), h + 0.7 * b.s + sin(u) * 0.75 * b.s, z + sin(ba) * 0.98 * b.s * cos(u)))
			b.berries = berries
			b.col = w.cols.add_col(x, z, 0.6, "bush", i, true)
			w.bushes.append(b)
		idx += 1
	_build()


func _ok(x: float, z: float) -> bool:
	if absf(x) > Land.HALF_X - 30.0 or absf(z) > Land.HALF_Z - 30.0:
		return false
	var g := Land.ground(x, z)
	if g < Land.WATER_LEVEL + 0.7 or g > 150.0:
		return false
	var s := maxf(absf(Land.ground(x + 2.0, z) - g), absf(Land.ground(x, z + 2.0) - g)) / 2.0
	if s >= 0.45:
		return false
	# ni en los caminos (canal 1 del terreno), con margen a los lados, ni en el anillo de La Puerta
	for o in [Vector2.ZERO, Vector2(2.5, 0), Vector2(-2.5, 0), Vector2(0, 2.5), Vector2(0, -2.5)]:
		if Land.raw(x + o.x, z + o.y, 1) > 0.08:
			return false
	return Vector2(x, z).distance_to(Vector2(7.5, 380.0)) > 11.0


const Cards := preload("res://landscape/bush_cards.gd")
const SECTOR := 48.0 # lotes de MultiMesh por sector: se recortan por separado
const NEAR_END := 42.0 # tarjetas completas y sombra hasta aquí
const FAR_END := 165.0 # versión ligera, sin sombra
const PROTOTYPES := 4
const GRID := 4.0 # rejilla de consulta (interacción y escondite)
const ACTOR_R := 0.35
const RUSTLE_DECAY := 2.4

var _batches: Array[Dictionary] = [] # {near: MultiMeshInstance3D, far: ..., ids: PackedInt32Array}
var _slot := {} # índice de arbusto -> [lote, instancia]
var _active := {} # índice -> {push: Vector2, rustle: float, target: Vector2}
var _prev := {} # id del actor -> Vector3 (velocidad aproximada)
var _hidden_msg := false
var _sound_t := {}
var _clock := 0.0
var extra_actors: Callable # ganado del valle: [id, pos, radio] (valley_livestock.gd actors)

## Radio de la mata en el suelo (escala de la instancia × radio del modelo).
static func reach(b: Dictionary) -> float:
	return float(b.s) * 1.12 * Cards.RADIUS


func _build() -> void:
	var near_mesh: Array[ArrayMesh] = []
	var far_mesh: Array[ArrayMesh] = []
	for k in PROTOTYPES:
		near_mesh.append(Cards.build(5501 + k * 97, true, true))
		far_mesh.append(Cards.build(5501 + k * 97, true, false))
	var mat := Cards.material()
	# Rejilla para la interacción y para saber si alguien está metido en la maleza (bush_cover.gd).
	var grid := {}
	var sectors := {}
	for i in world.bushes.size():
		var b: Dictionary = world.bushes[i]
		var key := Vector3i(floori(float(b.x) / SECTOR), floori(float(b.z) / SECTOR), i % PROTOTYPES)
		if not sectors.has(key): sectors[key] = PackedInt32Array()
		sectors[key].append(i)
		var r := reach(b)
		for gx in range(floori((float(b.x) - r) / GRID), floori((float(b.x) + r) / GRID) + 1):
			for gz in range(floori((float(b.z) - r) / GRID), floori((float(b.z) + r) / GRID) + 1):
				var gk := Vector2i(gx, gz)
				if not grid.has(gk): grid[gk] = PackedInt32Array()
				grid[gk].append(i)
	world.set_meta("bush_grid", {"cell": GRID, "cells": grid})
	for key: Vector3i in sectors:
		var ids: PackedInt32Array = sectors[key]
		var anchor := Vector3.ZERO
		for i in ids: anchor += Vector3(float(world.bushes[i].x), float(world.bushes[i].h), float(world.bushes[i].z))
		anchor /= float(ids.size())
		var batch := {"ids": ids, "anchor": anchor}
		for lod in 2:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = near_mesh[key.z] if lod == 0 else far_mesh[key.z]
			mm.instance_count = ids.size()
			var n := MultiMeshInstance3D.new()
			n.name = "Arbustos_%d_%d_%d_%s" % [key.x, key.y, key.z, "cerca" if lod == 0 else "lejos"]
			n.position = anchor
			n.multimesh = mm
			n.material_override = mat
			n.visibility_range_begin = 0.0 if lod == 0 else NEAR_END - 4.0
			n.visibility_range_end = NEAR_END if lod == 0 else FAR_END
			n.visibility_range_end_margin = 4.0
			n.visibility_range_begin_margin = 0.0 if lod == 0 else 4.0
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.set_meta("no_toon", true)
			n.set_meta("no_outline", true)
			add_child(n)
			batch["near" if lod == 0 else "far"] = n
		_batches.append(batch)
		for j in ids.size():
			var i := ids[j]
			_slot[i] = [_batches.size() - 1, j]
			var b: Dictionary = world.bushes[i]
			b.node = null
			_place(i)
			_write(i, Vector4(0, 0, 0, 0.0 if b.removed else 1.0))
		# Margen para el vaivén y el empuje: sin esto la mata desaparece por los bordes al doblarse.
		var bounds: AABB = batch.near.multimesh.get_aabb().grow(0.6)
		batch.near.multimesh.custom_aabb = bounds
		batch.far.multimesh.custom_aabb = bounds
	print("VALLE_ARBUSTOS_BAYAS matas=", world.bushes.size(), " lotes=", _batches.size() * 2, " tarjetas_cerca=", near_mesh[0].surface_get_array_len(0) / 6)


func _place(i: int) -> void:
	var b: Dictionary = world.bushes[i]
	var s: Array = _slot[i]
	var batch: Dictionary = _batches[s[0]]
	var sc := float(b.s) * 1.12
	var basis := Basis(Vector3.UP, float(b.rot)).scaled(Vector3(sc, sc * (0.9 + 0.2 * _h(i, 14)), sc))
	var t := Transform3D(basis, Vector3(float(b.x), float(b.h) - 0.05, float(b.z)) - batch.anchor)
	batch.near.multimesh.set_instance_transform(s[1], t)
	batch.far.multimesh.set_instance_transform(s[1], t)


func _write(i: int, c: Vector4) -> void:
	var s: Array = _slot[i]
	var batch: Dictionary = _batches[s[0]]
	var col := Color(c.x, c.y, c.z, c.w)
	batch.near.multimesh.set_instance_custom_data(s[1], col)
	batch.far.multimesh.set_instance_custom_data(s[1], col)


## Las matas recogidas siguen en pie, pero sin bayas; al rebrotar vuelven a tenerlas.
func sync() -> void:
	for i in world.bushes.size():
		var rm: bool = world.bushes[i].removed
		if rm == _seen.get(i, false):
			continue
		_seen[i] = rm
		if not _active.has(i):
			_write(i, Vector4(0, 0, 0, 0.0 if rm else 1.0))


## Quien entra en una mata la abre (empuje), la sacude y suena; al salir vuelve a su sitio con un temblor.
## Solo se escriben las instancias tocadas: el resto no cuesta nada.
func tick(dt: float) -> void:
	_clock += dt
	if world == null or world.bushes.is_empty():
		return
	var cells: Dictionary = world.get_meta("bush_grid").cells
	var P = world.P
	var actors: Array = []
	if P != null and not P.fly and P.dead <= 0.0:
		actors.append(["jugador", P.pos, 0.3])
	var near := 0
	for o: Dictionary in world.ents:
		if near >= 24: break
		var q: Vector3 = o.pos
		if P != null and absf(q.x - P.pos.x) + absf(q.z - P.pos.z) > 60.0: continue
		if float(o.get("hp", 1.0)) <= 0.0 or float(o.get("y", 0.0)) > 1.5: continue
		actors.append([o.id, q, clampf(float(o.get("r", 0.5)), 0.25, 1.2)])
		near += 1
	if extra_actors.is_valid():
		actors.append_array(extra_actors.call())
	var touched := {}
	for a: Array in actors:
		var pos: Vector3 = a[1]
		var speed := 0.0
		if _prev.has(a[0]):
			speed = Vector2(pos.x - _prev[a[0]].x, pos.z - _prev[a[0]].z).length() / maxf(dt, 0.001)
		_prev[a[0]] = pos
		var ids = cells.get(Vector2i(floori(pos.x / GRID), floori(pos.z / GRID)))
		if ids == null: continue
		for i: int in ids:
			var b: Dictionary = world.bushes[i]
			var d := Vector2(float(b.x) - pos.x, float(b.z) - pos.z)
			var r := reach(b) + float(a[2])
			var dist := d.length()
			if dist >= r or absf(pos.y - float(b.h)) > 2.0: continue
			var k := 1.0 - dist / r
			var dir := d / maxf(dist, 0.05)
			var e: Dictionary = _active.get(i, {"push": Vector2.ZERO, "rustle": 0.0, "target": Vector2.ZERO})
			# Empuja lejos de quien entra (las ramas se abren a su paso).
			e.target = (e.target if touched.has(i) else Vector2.ZERO) + dir * minf(1.0, k * 1.6)
			e.rustle = maxf(float(e.rustle), clampf(speed * 0.22, 0.15, 1.0))
			_active[i] = e
			touched[i] = true
			if speed > 0.8 and _clock - float(_sound_t.get(i, -9.0)) > 0.55 and a[0] == "jugador":
				_sound_t[i] = _clock
				load("res://scripts/audio/sfx.gd").play(world, "step_grass", Vector3(float(b.x), float(b.h) + 0.5, float(b.z)), {"pitch": 0.72 + 0.1 * _h(i, 15), "db": 3.0})
	var done: Array = []
	for i: int in _active:
		var e: Dictionary = _active[i]
		if not touched.has(i):
			e.target = Vector2.ZERO
		e.push = (e.push as Vector2).lerp(e.target, 1.0 - exp(-dt * (9.0 if touched.has(i) else 3.5)))
		e.rustle = float(e.rustle) * exp(-dt * RUSTLE_DECAY)
		var berries := 0.0 if world.bushes[i].removed else 1.0
		if not touched.has(i) and e.rustle < 0.01 and (e.push as Vector2).length() < 0.01:
			_write(i, Vector4(0, 0, 0, berries))
			done.append(i)
			continue
		_write(i, Vector4(e.push.x, e.push.y, e.rustle, berries))
	for i in done:
		_active.erase(i)
	# Aviso de escondite: agachado dentro de una mata (bush_cover.gd lo usan lobos, osos y trasgos).
	if P != null:
		var hid: bool = P.sneak and load("res://scripts/sim/bush_cover.gd").inside(world, P.pos)
		if hid != _hidden_msg:
			_hidden_msg = hid
			if hid: world.msg("Oculto entre los arbustos")
