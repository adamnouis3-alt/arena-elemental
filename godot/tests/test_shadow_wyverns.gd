## Los emisarios de la Torre montan wyverns grises, patrullan en altura y caen al perder la montura.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const CivsGen := preload("res://scripts/world/civs_gen.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const SW := preload("res://scripts/sim/shadow_wyverns.gd")
const SR := preload("res://scripts/sim/shadow_riders.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")


func run(h) -> void:
	var w = World.new(World.WORLD_SEED, true)
	CivsGen.generate(w)
	Landmarks.place(w)
	w.spawning = true
	var pair: Array = SW.spawn_pair(w, 0.4)
	h.eq(pair.size(), 2, "sale el wyvern y su jinete")
	if pair.size() < 2:
		h.finished = true
		return
	var wy: Dictionary = pair[0]
	var r: Dictionary = pair[1]
	h.eq(String(wy.kind), "wyvern_gris", "usa el wyvern existente")
	h.ok(SR.is_rider_kind(String(r.kind)) and String(r.get("swr", "")) == String(wy.id), "el caballero espectral va montado")
	var p0: Vector3 = wy.pos
	SW.tick(w, 1.0)
	h.ok(wy.pos.y > w.ground_at(wy.pos.x, wy.pos.z, wy.pos.y) + 20.0, "la patrulla vuela sobre la Torre")
	h.ok(wy.pos.distance_to(p0) > 1.0 and r.pos.distance_to(SW.seat_pos(wy)) < 0.01, "el wyvern recorre el cielo con el jinete en la silla")
	wy.sra = 0.0
	SW.tick(w, 1.0)
	h.ok(wy.has("srtarget") and wy.has("srwarn") and w.msgs.any(func(m): return String(m).contains("prepara una incursión")), "avisa y prepara una incursión con enfriamiento")
	wy.hp = 0.0
	Mobs.remove_ent(w, wy)
	h.ok(not wy.get("swy", false) and not r.has("swr") and not r.has("srd") and float(r.y) > 20.0, "al morir el wyvern, el jinete cae desde el cielo")
	h.ok(w.msgs.any(func(m): return String(m).contains("cae del wyvern")), "la caída se anuncia")
	h.finished = true
