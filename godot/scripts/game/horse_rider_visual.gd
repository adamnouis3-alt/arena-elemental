## Postura de montar para jinetes humanos y élficos sobre caballos.
extends RefCounted

const RiderLegs := preload("res://scripts/game/rider_legs.gd")


static func pose(v: Node3D, o: Dictionary, dt: float) -> void:
	var sk := v.find_child("Skeleton3D", true, false) as Skeleton3D
	if sk == null: # cuerpo procedural (soldados y guardias): piernas abiertas a los lados del barril
		var legs = v.get("legs")
		if legs is Array:
			for i in (legs as Array).size():
				var sd := -1.0 if i == 0 else 1.0
				(legs[i] as Node3D).rotation = Vector3(-0.5, 0.0, sd * 0.45)
		v.rotation.x = lerpf(v.rotation.x, -0.08, minf(1.0, dt * 5.0))
		return
	var d: Dictionary = v.get_meta("horse_rider", {})
	if d.is_empty():
		var leg := sk.find_bone("Thigh.L")
		if leg < 0:
			return
		var mod := RiderLegs.new()
		mod.body = v
		mod.blade = Vector3.ZERO
		if v.has_meta("dwarf_glb") or String(v.get("kind")).ends_with("_colina"):
			mod.reins = 1 # la derecha lleva el arma
		sk.add_child(mod)
		d = {"mod": mod}
		v.set_meta("horse_rider", d)
	(d.mod as RiderLegs).drive(false, false, float(o.get("mv", 0.0)), dt)
