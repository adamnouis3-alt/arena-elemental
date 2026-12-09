## Orcos y goblins con los clips de combate de la Universal Animation Library (elf_motion.gd, bake_elf_clips.gd
## -- models=...): paso según la velocidad y tajos al atacar. (Antes iba en test_elf_ai.gd, con los elfos viejos.)
extends RefCounted

const CreatureVisual := preload("res://scripts/game/creature_visual.gd")


func run(h) -> void:
	_foes(h)
	h.finished = true


## Orcos y goblins: los mismos clips de combate (bake_elf_clips.gd -- models=...), tajos al atacar.
func _foes(h) -> void:
	for k in ["orco_gue", "orco_rey", "gob_gue", "gob_rey"]: # orco_jefe: orco con esqueleto (test_orc_rig.gd)
		var v = CreatureVisual.new()
		h.tree.root.add_child(v)
		v.setup(k)
		h.ok(v.has_meta("elf_ual") and v.anim_player.has_animation("ual/sword_a"), "%s: UAL fighting clips" % k)
		var o := {"id": "t", "kind": k, "hp": 10, "max": 10}
		v.anim(o, 1.4, 0.0, 0.05)
		h.eq(String(v.anim_player.current_animation), "ual/walk", "%s: walks" % k)
		o.atk = 10.0
		v.anim(o, 0.0, 0.0, 0.05)
		h.ok(String(v.anim_player.current_animation).begins_with("ual/sword"), "%s: swings (%s)" % [k, v.anim_player.current_animation])
		v.free()
