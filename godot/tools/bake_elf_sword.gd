## Empaqueta en assets/anim/elf_sword.res los clips de espada a una mano de la Universal Animation Library de Quaternius (CC0) ya
## pasados al esqueleto del elfo (tools/bake_lab_ual.gd los deja en ~/models/pipeline/ual_lab/ual_lab.res). Los carga elf_skin.gd.
##   <godot> --headless --path . --script res://tools/bake_elf_sword.gd
extends SceneTree

const LAB := "/home/yss/models/pipeline/ual_lab/ual_lab.res"
const OUT := "res://assets/anim/elf_sword.res"
## nombre del laboratorio -> nombre en el juego
const CLIPS := {"w_att": "sw_slash", "w_sl_b": "sw_slash_b", "w_c4": "sw_over", "w_h2f": "sw_thrust", "w_h5": "sw_heavy", "w_block": "sw_block"}

func _initialize() -> void:
	var lab := load(LAB) as AnimationLibrary
	var lib := AnimationLibrary.new()
	for k in CLIPS:
		var a := (lab.get_animation(k) as Animation).duplicate() as Animation
		a.loop_mode = Animation.LOOP_NONE
		lib.add_animation(CLIPS[k], a)
		print("clip ", CLIPS[k], " ", a.length, " s, ", a.get_track_count(), " pistas")
	print("guardado ", ResourceSaver.save(lib, OUT))
	quit()
