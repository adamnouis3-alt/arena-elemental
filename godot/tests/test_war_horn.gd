## Cuernos de guerra (war_horn.gd): cada raza tiene el suyo, se ve al tocar y se guarda al terminar.
extends RefCounted

const WarHorn := preload("res://scripts/game/war_horn.gd")
const CV := preload("res://scripts/game/creature_visual.gd")
const HORNERS := ["gob_gue", "gob_rey", "orco", "orco_arq", "elfo_gue", "delfo_gue", "enano_gue", "enano_rey", "guardia_colina", "caballero_colina"]


func run(h) -> void:
	var sizes := {}
	for race in WarHorn.RACES:
		var horn := WarHorn.build(race)
		var mesh := (horn.get_node("Cuerno") as MeshInstance3D).mesh
		h.ok(mesh.get_surface_count() == 1 and mesh.get_aabb().size.length() > 0.2, "%s: tiene malla" % race)
		sizes[str(mesh.get_aabb().size.snapped(Vector3.ONE * 0.01))] = true
		horn.free()
	h.ok(sizes.size() == WarHorn.RACES.size(), "cada raza tiene un cuerno distinto")
	for k in HORNERS:
		var cv = CV.new()
		h.tree.root.add_child(cv)
		cv.setup(k)
		var o := {"kind": k, "id": "t_" + k, "af": 8, "hp": 100.0, "atk": 0.0, "flash": 0.0}
		for i in 20:
			cv.anim(o, 0.0, i * 0.05, 0.05)
		h.ok(cv.horn_prop != null and cv.horn_prop.visible, "%s: se ve el cuerno al tocar" % k)
		if cv.horn_prop != null:
			var at: Vector3 = cv.horn_prop.position
			h.ok(at.y > 0.8 and at.y < 2.2 and at.z > 0.0, "%s: boquilla a la altura de la boca (%s)" % [k, str(at.snapped(Vector3.ONE * 0.01))])
		o.af = 0
		for i in 20:
			cv.anim(o, 0.0, 1.0 + i * 0.05, 0.05)
		h.ok(cv.horn_prop == null or not cv.horn_prop.visible, "%s: lo guarda después" % k)
		cv.free()
	var cv = CV.new()
	h.tree.root.add_child(cv)
	cv.setup("jinete_espectral")
	cv.anim({"kind": "jinete_espectral", "id": "t_esp", "af": 8, "hp": 100.0}, 0.0, 0.0, 0.05)
	h.ok(cv.horn_prop == null, "el jinete espectral no lleva cuerno")
	cv.free()
	# /cuerno: uno de cada raza delante, tocando
	var w = load("res://scripts/sim/world.gd").new()
	w.generate()
	load("res://scripts/sim/admin.gd").run_cmd(w, "/cuerno")
	var blowing: Array = w.ents.filter(func(o): return int(o.get("af", 0)) == 8)
	h.ok(blowing.size() == WarHorn.RACES.size() + 1, "/cuerno pone uno por raza y el caballero (%d)" % blowing.size())
	load("res://scripts/sim/admin.gd").run_cmd(w, "/cuerno enano")
	h.ok(w.ents.filter(func(o): return int(o.get("af", 0)) == 8).size() == 1, "/cuerno enano pone solo al enano")
	h.finished = true
