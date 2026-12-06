## Scene layer of builders.gd: translucent bluish blueprint pieces, the plan preview (one piece or a whole
## house template, red where it cannot go), the piece under construction rising and turning solid, and a
## cart at each building site. main.gd adds one node and calls sync(world) every frame.
extends Node3D

const BuildVisual := preload("res://scripts/game/build_visual.gd")
const Builders := preload("res://scripts/sim/builders.gd")
const Building := preload("res://scripts/sim/building.gd")

const C_PLAN := Color(0.42, 0.7, 1.0, 0.32)
const C_JOB := Color(0.55, 0.82, 1.0, 0.42)
const C_BAD := Color(1.0, 0.35, 0.35, 0.4)

var bp_nodes := {} # id -> {pivot, mats, job}
var prev_nodes: Array = []
var prev_key := ""
var carts := {} # job id -> Node3D


static func _tint(n: Node, c: Color, mats: Array) -> void:
	for ch in n.get_children():
		if ch is Light3D:
			ch.queue_free()
			continue
		if ch is MeshInstance3D:
			var src = (ch as MeshInstance3D).material_override
			var m := StandardMaterial3D.new()
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.albedo_color = c
			if src is StandardMaterial3D:
				m.set_meta("solid", (src as StandardMaterial3D).albedo_color)
			(ch as MeshInstance3D).material_override = m
			(ch as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mats.append(m)
		_tint(ch, c, mats)


## Piece node wrapped in a pivot at its base so it can rise (scale.y) from the ground.
static func make_piece(q: Dictionary, c: Color) -> Dictionary:
	var pivot := Node3D.new()
	pivot.position = Vector3(float(q.x), float(q.y), float(q.z))
	var n := BuildVisual.make({"type": q.type, "x": float(q.x), "y": float(q.y), "z": float(q.z), "r": int(q.r)})
	n.position = -pivot.position
	pivot.add_child(n)
	var mats: Array = []
	_tint(n, c, mats)
	return {"pivot": pivot, "mats": mats, "job": ""}


static func make_cart() -> Node3D:
	var g := Node3D.new()
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("#7a5230")
	var bed := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.4, 0.45, 2.2)
	bed.mesh = bm
	bed.material_override = wood
	bed.position.y = 0.75
	g.add_child(bed)
	var load_m := StandardMaterial3D.new()
	load_m.albedo_color = Color("#a8743e")
	for i in 3: # planks
		var p := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.3, 0.18, 2.0)
		p.mesh = pm
		p.material_override = load_m
		p.position = Vector3(-0.4 + i * 0.4, 1.07, 0)
		g.add_child(p)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("#8a8590")
	var s := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.5, 0.35, 0.5)
	s.mesh = sm
	s.material_override = stone
	s.position = Vector3(0.2, 1.3, 0.5)
	g.add_child(s)
	for sx in [-0.78, 0.78]:
		for sz in [-0.7, 0.7]:
			var wh := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.38
			cm.bottom_radius = 0.38
			cm.height = 0.1
			cm.radial_segments = 10
			wh.mesh = cm
			wh.material_override = wood
			wh.rotation.z = PI / 2
			wh.position = Vector3(sx, 0.38, sz)
			g.add_child(wh)
	var shaft := MeshInstance3D.new()
	var shm := BoxMesh.new()
	shm.size = Vector3(0.08, 0.08, 1.4)
	shaft.mesh = shm
	shaft.material_override = wood
	shaft.position = Vector3(0, 0.6, 1.7)
	g.add_child(shaft)
	return g


func sync(w) -> void:
	var B: Dictionary = Builders.bps(w)
	for id in bp_nodes.keys():
		if not B.has(id):
			bp_nodes[id].pivot.queue_free()
			bp_nodes.erase(id)
	for id in B:
		var b: Dictionary = B[id]
		var e = bp_nodes.get(id)
		var want: String = String(b.job)
		if e != null and e.job != want:
			e.pivot.queue_free()
			e = null
		if e == null:
			e = make_piece(b, C_PLAN if want == "" else C_JOB)
			e.job = want
			add_child(e.pivot)
			bp_nodes[id] = e
		(e.pivot as Node3D).scale = Vector3.ONE
	# pieces under construction: rise from 15 % and turn from blue to their own colour
	var seen := {}
	for j in Builders.jobs(w):
		seen[j.id] = true
		if j.st != "leave" and int(j.i) < (j.ids as Array).size():
			var e = bp_nodes.get(String(j.ids[int(j.i)]))
			if e != null:
				var p: float = clampf(float(j.prog), 0.0, 1.0)
				(e.pivot as Node3D).scale = Vector3(1, 0.15 + 0.85 * p, 1)
				for m in e.mats:
					var sc: Color = m.get_meta("solid", C_JOB)
					var c := C_JOB.lerp(Color(sc.r, sc.g, sc.b, 1.0), 0.25 + 0.6 * p)
					c.a = 0.45 + 0.5 * p
					m.albedo_color = c
		var cart = carts.get(j.id)
		if cart == null:
			cart = make_cart()
			add_child(cart)
			carts[j.id] = cart
		var cx: float = float(j.cx)
		var cz: float = float(j.cz)
		cart.position = Vector3(cx, w.ground_at(cx, cz, 1e3), cz)
		cart.rotation.y = atan2(float(j.x) - cx, float(j.z) - cz)
	for id in carts.keys():
		if not seen.has(id):
			carts[id].queue_free()
			carts.erase(id)
	# plan preview
	var pv: Array = Building.bm(w).get("pt", []) if Building.bm(w).on else []
	var key := ""
	for t in pv:
		key += "%s%.2f,%.2f,%.2f,%d,%s;" % [t.type, t.x, t.y, t.z, t.r, t.ok]
	if key != prev_key:
		prev_key = key
		for n in prev_nodes:
			n.queue_free()
		prev_nodes.clear()
		var all_ok := pv.all(func(t): return t.ok)
		for t in pv:
			var e := make_piece(t, C_PLAN.lerp(Color(0.6, 0.85, 1, 0.5), 0.5) if all_ok else (C_BAD if not t.ok else Color(1, 0.6, 0.5, 0.3)))
			add_child(e.pivot)
			prev_nodes.append(e.pivot)
