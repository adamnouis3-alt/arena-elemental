## Primera persona y paso del héroe: la cabeza no entra en cámara y la fase de zancada sigue la distancia.
extends RefCounted

const HeroVisual := preload("res://scripts/game/hero_visual.gd")
const HeroModel := preload("res://scripts/game/hero_model.gd")


func run(h) -> void:
	var hv := HeroVisual.new()
	h.tree.root.add_child(hv)
	hv.model.set_first_person(true)
	var head: Node3D = hv.model.head_p
	for state in [{"hs": 2.5, "ground": true}, {"hs": 7.5, "ground": true}, {"hs": 11.0, "ground": true, "sprint": true},
			{"hs": 5.0, "ground": false, "vy": 6.0}, {"hs": 1.5, "ground": true, "sneak": true}]:
		hv.model.anim(state, 1.0)
		var meshes: Array = head.find_children("*", "GeometryInstance3D", true, false)
		h.ok(not meshes.is_empty() and meshes.all(func(m): return m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY),
			"cabeza fuera de cámara durante el movimiento: " + str(state))
	for speed in [2.5, 7.5]:
		var planted := 0.59 * HeroModel.stride_amp(speed) * HeroModel.stride_rate(speed)
		h.near(planted, speed, 0.01, "el pie apoyado acompasa la velocidad %.1f m/s" % speed)
	h.tree.root.remove_child(hv)
	hv.free()
	h.finished = true
