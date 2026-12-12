## Combat.hit_target on every kind of target (players, pets, creatures / NPCs). Headless.
## A territorial beast (creature_roles.gd) can pick a villager or a humanoid NPC as its target; its blow used to
## treat that creature as a player (q.local) and stop the frame's creature update with a script error.
extends RefCounted

const Terrain := preload("res://scripts/world/terrain.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const BrainsT := preload("res://tests/test_npc_brains.gd")


func run(h) -> void:
	var spot: Vector2 = BrainsT.new()._flat(70)
	var w = World.new()
	w.spawning = false
	w.P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	var o: Dictionary = Mobs.mk_mob(w, "gob_gue", spot.x + 3.0, spot.y, null, {"lvl": 5, "rar": 0})
	var hp0 := float(o.hp)
	var r := Combat.hit_target(w, o, 6.0, 1.0, 0.0)
	h.eq(r, "", "a creature target: no guard outcome")
	h.ok(float(o.hp) < hp0, "a creature target takes the blow (%.1f -> %.1f)" % [hp0, float(o.hp)])
	var me: Dictionary = w.plist()[0]
	var php := float(w.P.hp)
	Combat.hit_target(w, me, 6.0, 1.0, 0.0)
	h.ok(float(w.P.hp) < php, "the local player still takes the blow")
	h.finished = true
