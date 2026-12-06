## Which keyframed clip the anime hero plays (hero_clips.gd pick / swing). Headless, no rendering.
extends RefCounted

const HC := preload("res://scripts/game/hero_clips.gd")


func run(h) -> void:
	h.ok(HC.lib() != null, "hero_clips.res loads")
	for nm in ["climb_wall", "tk_sigilo", "tk_ejec", "c_guard", "c_sl_a", "c_sl_b", "c_ov", "c_pk", "c_block", "c_parry"]:
		h.ok(HC.lib().has_animation(nm), "clip %s baked" % nm)
	h.eq(HC.pick({"hs": 0.0})[0], "idle", "standing: idle")
	h.eq(HC.pick({"hs": 1.0, "climb": true})[0], "climb_wall", "steep slope: hand over hand")
	h.eq(HC.pick({"fr": "climb", "mantle": 0.3})[0], "climb_wall", "tall climb: hand over hand first")
	h.eq(HC.pick({"fr": "climb", "mantle": 0.9})[0], "climb_up", "tall climb: over the top at the end")
	h.eq(HC.pick({"tkd": "sigilo", "tkp": 0.5}), ["tk_sigilo", 1.0, 0.5], "stealth kill by its progress")
	h.eq(HC.pick({"tkd": "ejec", "tkp": 0.2})[0], "tk_ejec", "execution clip")
	var A := {"w": "espada", "ty": "sl", "side": 1, "t": 0.0, "wu": 0.4, "rl": 0.2, "rc": 0.3, "big": false}
	h.eq(HC.pick({"atk": A})[0], "c_sl_a", "slash from one side")
	A.side = -1
	h.eq(HC.pick({"atk": A})[0], "c_sl_b", "the next slash from the other side")
	A.ty = "ov"
	h.eq(HC.pick({"atk": A})[0], "c_ov", "overhead")
	A.ty = "pk"
	h.eq(HC.pick({"atk": A})[0], "c_pk", "stab")
	A.ty = "sl"
	A.big = true
	h.eq(HC.pick({"atk": A})[0], "c_sl_b", "heavy: the slash, slower")
	A.big = false
	# the blow (end of the windup .. end of the release) lands on the clip's fastest frames
	A.t = 0.4
	var p0: float = HC.swing(A)[2]
	A.t = 0.6
	var p1: float = HC.swing(A)[2]
	h.ok(absf(p0 - HC.W_END) < 0.01 and absf(p1 - HC.R_END) < 0.01, "release maps onto the strike frames (%.2f..%.2f s)" % [p0, p1])
	A.w = "lanza"
	h.eq(HC.pick({"atk": A})[0], "", "spears keep the procedural swing")
	h.eq(HC.pick({"guard": true, "gw": "espada"})[0], "c_block", "sword guard")
	h.eq(HC.pick({"pry": 0.8, "gw": "espada"})[0], "c_parry", "parry knock-back")
	h.eq(HC.pick({"drawn": true, "gw": "katana", "hs": 0.0})[0], "c_guard", "blade drawn, standing: ready stance")
	h.eq(HC.pick({"drawn": true, "gw": "katana", "hs": 5.0})[0], "jog", "blade drawn, running: the legs run (the stance goes on the upper body)")
	A.w = "espada"
	h.eq(HC.combat({"atk": A, "hs": 5.0})[0], "c_sl_b", "a swing while running plays on the upper body")
	h.ok(not HC._overlay_ok({"climb": true}), "no sword layer while climbing")
	h.eq(HC.pick({"guard": true, "gw": "puno"})[0], "", "fists keep the procedural guard")
	h.eq(HC.pick({"ride": "caballo", "hs": 5.0})[0], "", "riding stays procedural")
	h.finished = true
