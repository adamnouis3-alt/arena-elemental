## Which keyframed clip the anime hero plays (hero_clips.gd pick / swing). Headless, no rendering.
extends RefCounted

const HC := preload("res://scripts/game/hero_clips.gd")


func run(h) -> void:
	h.ok(HC.lib() != null, "hero_clips.res loads")
	h.eq(HC.STYLE, "pack", "sword look: the free-pack clips (user choice)")
	for nm in ["climb_wall", "tk_sigilo", "tk_ejec", "c_guard", "c_sl_a", "c_sl_b", "c_ov", "c_pk", "c_block", "c_parry"]:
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
	var ln: float = HC.lib().get_animation("atk_sl_b").length
	var p0: float = HC.swing(A)[2] * ln
	A.t = 0.6
	var p1: float = HC.swing(A)[2] * ln
	h.ok(absf(p0 - 0.22) < 0.01 and absf(p1 - 0.36) < 0.01, "release maps onto the strike frames (%.2f..%.2f s)" % [p0, p1])
	A.w = "lanza"
	h.eq(HC.pick({"atk": A})[0], "", "spears keep the procedural swing")
	h.eq(HC.pick({"guard": true, "gw": "espada"})[0], "sword_block", "sword guard")
	h.eq(HC.pick({"pry": 0.8, "gw": "espada"})[0], "", "parry knock-back stays procedural")
	h.eq(HC.pick({"drawn": true, "gw": "katana", "hs": 0.0})[0], "idle", "blade drawn, standing: idle")
	h.eq(HC.pick({"drawn": true, "gw": "katana", "hs": 5.0})[0], "jog", "blade drawn, running: jog")
	A.w = "espada"
	h.eq(HC.combat({"atk": A, "hs": 5.0})[0], "atk_sl_b", "a swing while running plays on the upper body")
	h.ok(not HC._overlay_ok({"climb": true}), "no sword layer while climbing")
	h.eq(HC.pick({"guard": true, "gw": "puno"})[0], "", "fists keep the procedural guard")
	h.eq(HC.pick({"ride": "caballo", "hs": 5.0})[0], "", "riding stays procedural")
	# duel footwork: guard or swing on the move, by the direction relative to the facing
	for nm in ["fw_fwd", "fw_back", "fw_side_l", "fw_side_r"]:
		var a: Animation = HC.lib().get_animation(nm)
		var arms := 0
		for i in a.get_track_count():
			if String(a.track_get_path(i)).contains("Arm") or String(a.track_get_path(i)).contains("Spine"):
				arms += 1
		h.ok(a.get_track_count() > 4 and arms == 0, "%s: legs and hips only (%d tracks)" % [nm, a.get_track_count()])
	var G := {"guard": true, "gw": "espada", "hs": 2.5}
	G.mv = Vector2(2.5, 0.0)
	h.eq(HC.pick(G)[0], "fw_fwd", "guard, stepping in")
	G.mv = Vector2(-2.5, 0.3)
	h.eq(HC.pick(G)[0], "fw_back", "guard, backing off")
	G.mv = Vector2(0.4, 2.5)
	h.eq(HC.pick(G)[0], "fw_side_l", "guard, sidestep to the left")
	G.mv = Vector2(0.4, -2.5)
	h.eq(HC.pick(G)[0], "fw_side_r", "guard, sidestep to the right")
	h.eq(HC.combat(G)[0], "sword_block", "the sword guard stays on the upper body while stepping")
	G.gw = "lanza"
	h.eq(HC.pick(G)[0], "fw_side_r", "any weapon gets the footwork (arms stay procedural)")
	A.t = 0.0
	h.eq(HC.pick({"atk": A, "hs": 3.0, "mv": Vector2(-3.0, 0.0)})[0], "fw_back", "swinging while backing off")
	h.eq(HC.pick({"guard": true, "gw": "espada", "hs": 0.2, "mv": Vector2(0.2, 0.0)})[0], "sword_block", "guard standing still: whole-body guard")
	h.eq(HC.pick({"drawn": true, "gw": "espada", "hs": 2.0, "mv": Vector2(0.0, 2.0)})[0], "walk", "blade drawn, no guard: normal walk")
	h.eq(HC.pick({"guard": true, "gw": "espada", "hs": 2.5, "mv": Vector2(0, 2.5), "sneak": true})[0], "crouch_walk", "sneaking keeps the crouch")
	h.finished = true
