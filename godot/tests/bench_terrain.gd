## Timing probe for terrain evaluation:  ./godot-check --script res://tests/bench_terrain.gd
extends SceneTree
const Terrain := preload("res://scripts/world/terrain.gd")
func _init() -> void:
	var t0 := Time.get_ticks_usec()
	var s := 0.0
	for i in 4000:
		s += Terrain.height(i * 0.13 - 260.0, i * 0.11 - 200.0)
	var us := (Time.get_ticks_usec() - t0) / 4000.0
	print("H(): %.1f us/sample; 257^2 grid ~ %.1f s" % [us, us * 257 * 257 / 1e6])
	quit()
