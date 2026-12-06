## Which keyframed clip the anime hero plays (hero_clips.gd pick / swing). Headless, no rendering.
extends RefCounted

const HC := preload("res://scripts/game/hero_clips.gd")


func run(h) -> void:
	h.ok(HC.lib() != null, "hero_clips.res loads")
	for nm in ["climb_wall", "tk_sigilo", "tk_ejec", "atk_sl_a", "atk_sl_b", "sword_attack", "sword_dash", "sword_c", "sword_block"]:
		h.ok(HC.lib().has_animation(nm), "clip %s baked" % nm)
	h.eq(HC.pick({"hs": 0.0})[0], "idle", "standing: idle")
	h.eq(HC.pick({"hs": 1.0, "climb": true})[0], "climb_wall", "steep slope: hand over hand")
	h.eq(HC.pick({"fr": "climb", "mantle": 0.3})[0], "climb_wall", "tall climb: hand over hand first")
	h.eq(HC.pick({"fr": "climb", "mantle": 0.9})[0], "climb_up", "tall climb: over the top at the end")
	h.eq(HC.pick({"tkd": "sigilo", "tkp": 0.5}), ["tk_sigilo", 1.0, 0.5], "stealth kill by its progress")
	h.eq(HC.pick({"tkd": "ejec", "tkp": 0.2})[0], "tk_ejec", "execution clip")
	var A := {"w": "espada", "ty": "sl", "side": 1, "t": 0.0, "wu": 0.4, "rl": 0.2, "rc": 0.3, "big": false}
	h.eq(HC.pick({"atk": A})[0], "atk_sl_a", "slash from one side")
	A.side = -1
	h.eq(HC.pick({"atk": A})[0], "atk_sl_b", "the next slash from the other side")
	A.ty = "ov"
	h.eq(HC.pick({"atk": A})[0], "sword_attack", "overhead")
	A.ty = "pk"
	h.eq(HC.pick({"atk": A})[0], "sword_dash", "stab")
	A.ty = "sl"
	A.big = true
	h.eq(HC.pick({"atk": A})[0], "sword_c", "heavy")
	A.big = false
	# the blow (end of the windup .. end of the release) lands on the clip's fastest frames
	A.t = 0.4
	var p0: float = HC.swing(A)[2] * HC.lib().get_animation("atk_sl_b").length
	A.t = 0.6
	var p1: float = HC.swing(A)[2] * HC.lib().get_animation("atk_sl_b").length
	h.ok(absf(p0 - 0.22) < 0.01 and absf(p1 - 0.36) < 0.01, "release maps onto the strike frames (%.2f..%.2f s)" % [p0, p1])
	A.w = "lanza"
	h.eq(HC.pick({"atk": A})[0], "", "spears keep the procedural swing")
	h.eq(HC.pick({"guard": true, "gw": "espada"})[0], "sword_block", "sword guard")
	h.eq(HC.pick({"guard": true, "gw": "puno"})[0], "", "fists keep the procedural guard")
	h.eq(HC.pick({"ride": "caballo", "hs": 5.0})[0], "", "riding stays procedural")
	h.finished = true
