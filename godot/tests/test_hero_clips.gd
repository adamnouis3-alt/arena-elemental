## Which keyframed clip the anime hero plays (hero_clips.gd pick / swing). Headless, no rendering.
extends RefCounted

const HC := preload("res://scripts/game/hero_clips.gd")


func run(h) -> void:
	h.ok(HC.lib() != null, "hero_clips.res loads")
	h.eq(HC.STYLE, "pack", "sword look: the free-pack clips (user choice)")
	for nm in ["climb_wall", "tk_sigilo", "tk_ejec", "sword_combo", "jab", "throw"]:
		h.ok(HC.lib().has_animation(nm), "clip %s baked" % nm)
	h.eq(HC.pick({"hs": 0.0})[0], "idle_relaxed", "standing unarmed: the relaxed idle (hero_moves.py)")
	# transiciones de marcha: se conserva el pie adelantado, no la fracción del ciclo (STEP_PHASE)
	h.near(HC.step_phase("jog", HC.STEP_PHASE.jog, HC.RUN_FREE), HC.STEP_PHASE[HC.RUN_FREE], 0.001, "trote -> carrera: mismo pie delante")
	h.near(HC.step_phase(HC.RUN_FREE, 0.5, HC.RUN_SWORD), fposmod(0.5 - 0.842 + 0.846, 1.0), 0.001, "carrera -> espada con su desfase")
	h.near(HC.step_phase("walk", 0.3, "walk"), 0.3, 0.001, "mismo ciclo, misma fase")
	# andar y trotar a la velocidad que recorre su pie (sin patinar)
	h.near(float(HC.pick({"hs": 2.0})[1]), 2.0 / HC.WALK_V, 0.01, "andar: cadencia por la zancada medida")
	h.near(float(HC.pick({"hs": 3.5})[1]), 3.5 / HC.JOG_V, 0.01, "trotar: cadencia por la zancada medida")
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
	# weight: the windup hangs at the top, the blade is fastest at the blow, then brakes
	h.ok(HC.ease_windup(0.5) > 0.75, "windup drawn back early, then held (%.2f at half time)" % HC.ease_windup(0.5))
	var dv := func(u: float) -> float: return (HC.ease_release(u + 0.02, 0.4) - HC.ease_release(u - 0.02, 0.4)) / 0.04
	h.ok(dv.call(0.39) > dv.call(0.1) * 3.0 and dv.call(0.39) > dv.call(0.9) * 3.0, "release: fastest at the blow")
	h.ok(absf(HC.ease_release(0.4 - 0.0001, 0.4) - HC.ease_release(0.4 + 0.0001, 0.4)) < 0.001, "release curve continuous at the blow")
	# the greatsword: two hands on the hilt (the keyed longsword set)
	var M := {"w": "mandoble", "ty": "sl", "side": 1, "t": 0.1, "wu": 0.8, "rl": 0.4, "rc": 0.6, "big": false}
	h.eq(HC.pick({"atk": M})[0], "atk_sl_a", "greatsword slash: the pack swing (both hands by IK)")
	M.ty = "ov"
	h.eq(HC.pick({"atk": M})[0], "sword_attack", "greatsword overhead: the pack overhead")
	h.eq(HC.pick({"guard": true, "gw": "mandoble"})[0], "sword_block", "greatsword guard: the pack guard")
	h.ok(HC.TWO_HANDED.has("mandoble") and HC.TWO_HANDED.has("lanza") and HC.TWO_HANDED.has("katana"), "two-handed: greatsword, spear, katana")
	h.eq(HC.pick({"drawn": true, "gw": "mandoble", "hs": 0.0})[0], "armed_idle", "greatsword drawn: the ready stance")
	h.eq(HC.pick({"guard": true, "gw": "espada"})[0], "sword_block", "one-handed swords keep the free-pack guard")
	# a feint winds the swing back instead of dropping it
	var inst = HC.new()
	var F := A.duplicate()
	F.t = 0.3
	inst._feint_clip({"atk": F})
	var fe: Array = inst._feint_clip({"feint": 0.5})
	h.ok(String(fe[0]) == HC.swing(F)[0] and absf(float(fe[2]) - HC.swing(F)[2] * 0.5) < 0.001, "feint: the swing winds back to guard")
	h.eq(inst._feint_clip({"feint": -1.0})[0], "", "after the feint: nothing")
	A.w = "lanza"
	h.eq(HC.pick({"atk": A})[0], "atk_sl_b", "spear slash: the pack swing")
	h.eq(HC.pick({"guard": true, "gw": "lanza"})[0], "sword_block", "spear guard")
	A.w = "hacha"
	h.eq(HC.pick({"atk": A})[0], "atk_sl_b", "axe backhand: the pack swing")
	A.w = "daga"
	h.eq(HC.pick({"atk": A})[0], "atk_sl_b", "dagger slash: the pack swing, faster (melee.gd)")
	A.w = "katana"
	h.eq(HC.pick({"atk": A})[0], "atk_sl_b", "katana backhand: the pack swing")
	A.w = "elfica"
	h.eq(HC.pick({"atk": A})[0], "atk_sl_b", "elven blade: the free-pack sword clips")
	# each weapon its own mix of the pack clips
	var K := A.duplicate()
	K.side = 1
	K.w = "katana"
	h.eq(HC.swing(K)[0], "sword_combo", "katana: the combo's second cut")
	K.t = 0.0
	h.ok(absf(HC.swing(K)[2] * HC.lib().get_animation("sword_combo").length - 0.42) < 0.01, "a combo blow starts mid-clip")
	K.w = "hacha"
	h.eq(HC.swing(K)[0], "sword_combo", "axe: the combo's heavy third blow")
	K.ty = "pk"
	h.eq(HC.swing(K)[0], "punch", "axe thrust: a shove")
	K.w = "daga"
	h.eq(HC.swing(K)[0], "jab", "dagger thrust: a quick jab")
	K.w = "lanza"
	h.eq(HC.swing(K)[0], "sword_dash", "spear thrust: the lunge")
	h.ok(float(HC.pick({"guard": true, "gw": "espada", "grd_t": 0.0})[2]) < float(HC.pick({"guard": true, "gw": "espada", "grd_t": 1.0})[2]), "the guard rises, not snaps")
	h.ok(HC.fp_rest({"gw": "espada"})[0] == "sword_block" and HC.fp_rest({"gw": "puno"})[0] == "", "first person at rest: the guard holds the blade in view")
	A.w = "puno"
	h.eq(HC.pick({"atk": A})[0], "atk_hook", "fists: a hook for a slash")
	A.ty = "pk"
	h.eq(HC.pick({"atk": A})[0], "jab", "fists: the jab for a thrust")
	A.ty = "ov"
	h.eq(HC.pick({"atk": A})[0], "punch", "fists: the cross for an overhead")
	A.ty = "sl"
	A.w = "arco"
	h.eq(HC.pick({"atk": A})[0], "", "bow bash stays procedural")
	h.eq(HC.pick({"hurt": 0.6, "gw": "puno", "hs": 0.0}), ["hit", 1.0, 0.4], "struck: the hit reaction, bare hands too")
	h.eq(HC.combat({"hurt": 0.6, "gw": "espada", "hs": 5.0})[0], "hit", "struck while running: on the upper body")
	h.eq(HC.pick({"hurt": 0.6, "hurt_head": true, "gw": "espada"})[0], "hit_head", "struck: sometimes the head snaps back")
	h.eq(HC.pick({"hurt": 0.6, "kb": 0.8, "gw": "espada"})[0], "knockback", "thrown back by a heavy blow")
	h.eq(HC.pick({"thr": 0.5, "gw": "espada"})[0], "throw", "throwing a javelin: the overhand throw")
	h.eq(HC.pick({"cast": true, "castp": 0.5})[0], "", "casting: the legs stay procedural")
	h.eq(HC.combat({"cast": true, "castp": 0.5}), ["spell_shoot", 1.0, 0.5], "casting: the spell thrown forward on the arms")
	h.ok(HC._overlay_ok({"cast": true}), "the arms layer plays while casting")
	h.eq(HC.pick({"hurt": 0.6, "guard": true, "gw": "espada"})[0], "sword_block", "struck in the guard: the guard holds")
	h.eq(HC.pick({"guard": true, "gw": "espada"})[0], "sword_block", "sword guard")
	h.eq(HC.pick({"pry": 0.8, "gw": "espada"})[0], "sword_block", "parry: the blade beats the blow aside (sword_block)")
	h.eq(HC.pick({"drawn": true, "gw": "espada", "hs": 0.0})[0], "armed_idle", "sword drawn, standing: the ready stance")
	h.eq(HC.combat({"drawn": true, "gw": "katana", "hs": 5.0})[0], "armed_idle", "katana drawn, running: the ready stance over the arms")
	# carreras de guerrero (hero_moves.py): libre, katana (katana y daga) y espada (el resto de hojas y armas de asta)
	h.eq(HC.pick({"drawn": true, "gw": "katana", "hs": 5.0})[0], "run_katana", "katana desenvainada: carrera de katana")
	h.eq(HC.pick({"drawn": true, "gw": "daga", "hs": 5.0})[0], "run_katana", "daga: carrera de katana")
	h.eq(HC.pick({"drawn": true, "gw": "espada", "hs": 5.0})[0], "run_sword", "espada desenvainada: carrera de espada")
	h.eq(HC.pick({"drawn": true, "gw": "mandoble", "hs": 5.0})[0], "run_sword", "mandoble: carrera de espada")
	h.eq(HC.pick({"drawn": false, "gw": "katana", "hs": 5.0})[0], "run_warrior", "katana envainada: carrera libre")
	h.eq(HC.pick({"hs": 5.4})[0], "run_warrior", "sin arma: carrera libre")
	h.eq(HC.pick({"drawn": true, "gw": "baculo", "hs": 6.0})[0], "run_warrior", "báculo en la mano: carrera libre")
	h.eq(HC.pick({"hs": 13.0})[0], "run_warrior", "esprint: la misma carrera mezclada con su esprint")
	h.ok(not HC.lib().has_animation("run_unarmed_ninja") and not HC.lib().has_animation("run_sword_anime"), "sin carrera ninja ni de espadachín")
	# cada estilo: dos ciclos mezclados por velocidad, la fase avanza por distancia (pies sin resbalar)
	for rc in HC.RUN_PAIRS:
		var fc: String = HC.RUN_PAIRS[rc]
		h.ok(HC.lib().has_animation(fc), fc + " horneado")
		h.near(HC._len(fc), 0.5, 0.02, fc + ": 4 pasos por segundo a velocidad 1")
		for nm in [rc, fc]:
			var ra: Animation = HC.lib().get_animation(nm)
			h.ok(ra != null and ra.loop_mode == Animation.LOOP_LINEAR, nm + ": bucle")
		var L := HC._len(rc)
		for hs in [5.4, 8.0, 13.0]:
			var dd: Vector2 = HC.RUN_D[rc]
			var d := lerpf(dd.x, dd.y, HC.run_mix(hs, rc))
			h.near(HC.run_rate(hs, rc) / L * d, hs, 1e-4, "%s a %.1f m/s: un ciclo por cada %.2f m recorridos" % [rc, hs, d])
		var c5 := HC.run_rate(5.5, rc) / L
		var c13 := HC.run_rate(13.0, rc) / L
		h.ok(c13 > c5 and c13 / c5 < 13.0 / 5.5, rc + ": más deprisa, más zancadas por segundo, pero sobre todo más largas")
	h.near(HC.run_mix(5.5), 0.0, 1e-6, "a paso de carrera: la carrera")
	h.near(HC.run_mix(12.5), 1.0, 1e-6, "al esprintar: el esprint")
	h.near(float(HC.pick({"drawn": true, "gw": "espada", "hs": 6.0})[1]), HC.run_rate(6.0, "run_sword"), 1e-6, "espada: tasa por distancia")
	h.eq(HC.pick({"hs": 3.5})[0], "jog", "a 3,5 m/s: el trote del paquete, no pasos de gigante")
	h.eq(HC.pick({"hs": 2.0})[0], "walk", "andando: el paso del paquete")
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
	# mounting: the climb onto the saddle, played backwards to get off
	h.ok(HC.lib().has_animation("mount_on"), "clip mount_on baked")
	h.eq(HC.pick({"tkd": "montar", "tkp": 0.3}), ["mount_on", 1.0, 0.3], "mounting plays the climb")
	h.eq(HC.pick({"tkd": "desmontar", "tkp": 0.3}), ["mount_on", 1.0, 0.7], "dismounting plays it backwards")
	# the kick: a keyed front kick by its progress, a two-handed guard stays on the arms
	h.ok(HC.lib().has_animation("kick"), "clip kick baked")
	h.eq(HC.pick({"kick": 0.43, "gw": "espada"}), ["kick", 1.0, 0.43], "kick plays by its progress")
	h.eq(HC.pick({"kick": -1.0, "stun": true})[0], "", "reeling stays procedural")
	h.eq(HC.combat({"kick": 0.4, "drawn": true, "gw": "mandoble"})[0], "armed_idle", "greatsword kick: the stance stays on the arms")
	var ka: Animation = HC.lib().get_animation("kick")
	h.ok(absf(ka.length - 0.7) < 0.01, "kick clip lasts duel.gd KICK_DUR")
	# the weapon stays in hand until sheathed (M)
	var HV := load("res://scripts/game/hero_visual.gd")
	var P = load("res://scripts/sim/player_state.gd").new()
	P.eq.arma = "espada"
	P.hand = "arma"
	h.ok(HV.held_drawn(P), "sword in hand: drawn, even when not attacking")
	P.set_meta("sheathed", true)
	h.ok(not HV.held_drawn(P), "sheathed: on the back")
	P.remove_meta("sheathed")
	P.hand = "baculo"
	h.ok(not HV.held_drawn(P), "staff in hand: the sword stays on the back")
	P.hand = "arma"
	P.eq.arma = null
	h.ok(not HV.held_drawn(P), "no weapon: nothing drawn")
	h.ok(not HV.held_drawn({"eq": {"arma": "espada"}, "hand": "arma"}), "a plain dictionary is not a player")
	_air(h)
	_swap_two_hand(h)
	h.finished = true


## Combate en vuelo: clips aéreos propios (no los de tierra), golpe del clip donde melee.gd pone el impacto, combo
## de tres encadenado y vuelta al vuelo al terminar.
func _air(h) -> void:
	for nm in ["idle_relaxed", "armed_idle", "air_slash_h", "air_slash_up", "air_slash_down", "air_spin360", "air_lunge",
			"air_heavy_flip", "air_combo3"]:
		h.ok(HC.lib().has_animation(nm), "clip %s baked" % nm)
	var A := {"w": "katana", "ty": "sl", "side": 1, "t": 0.1, "wu": 0.4, "rl": 0.23, "rc": 0.32, "big": false, "n": 1, "cb": false}
	var st := {"fly": true, "atk": A, "hs": 6.0, "gw": "katana", "ground": false}
	h.eq(HC.pick(st)[0], "air_slash_h", "flying slash: the horizontal air cut")
	A.side = -1
	A.n = 2
	h.eq(HC.pick(st)[0], "air_slash_up", "flying slash from the other side: rising diagonal")
	A.ty = "ov"
	A.n = 3
	h.eq(HC.pick(st)[0], "air_slash_down", "flying overhead: descending diagonal")
	A.ty = "pk"
	A.n = 4
	h.eq(HC.pick(st)[0], "air_lunge", "flying stab: the forward lunge")
	A.ty = "sl"
	A.big = true
	A.n = 6
	h.eq(HC.pick(st)[0], "air_heavy_flip", "flying heavy: the flip")
	A.n = 7
	h.eq(HC.pick(st)[0], "air_spin360", "the next flying heavy: the 360° spin")
	A.big = false
	A.side = 1
	A.n = 8
	h.eq(HC.pick(st)[0], "air_slash_h", "a fresh flying slash")
	var seen := []
	for i in 3: # chained blows walk through the three-hit combo
		A.n = 9 + i
		A.cb = true
		A.t = 0.0
		var c := HC.pick(st)
		seen.append([c[0], snappedf(float(c[2]) * HC.lib().get_animation("air_combo3").length, 0.01)])
	h.eq([seen[0][0], seen[1][0], seen[2][0]], ["air_combo3", "air_combo3", "air_combo3"], "chained flying blows: the three-hit combo")
	h.ok(seen[0][1] < seen[1][1] and seen[1][1] != seen[2][1], "each chained blow starts its own part of the combo %s" % [seen])
	# el golpe del clip (0,55 del tramo amago → golpe) cae en el impacto de melee.gd
	A.cb = false
	A.n = 20
	A.t = A.wu + A.rl * float(HC.HIT_AT.sl)
	var ln: float = HC.lib().get_animation("air_slash_h").length
	var ct: float = HC.pick(st)[2] * ln
	h.ok(absf(ct - (0.30 + 0.55 * 0.22)) < 0.02, "air slash: the blow lands on the clip's contact frame (%.2f s)" % ct)
	# sin ataque vuelve al vuelo; puños en vuelo no usan los clips de katana
	h.ok(String(HC.pick({"fly": true, "hs": 6.0, "gw": "katana"})[0]).begins_with("fly_"), "after the air attack: back to the flight clips")
	var F := A.duplicate()
	F.w = "puno"
	h.ok(not String(HC.pick({"fly": true, "atk": F, "hs": 6.0})[0]).begins_with("air_"), "fists in the air: not the katana air set")
	# en tierra el ataque sigue con sus clips de siempre
	A.n = 30
	h.ok(not String(HC.pick({"atk": A, "hs": 0.0, "gw": "katana"})[0]).begins_with("air_"), "on the ground: the ground swings")
	h.eq(HC.combat({"drawn": true, "gw": "katana"})[0], "armed_idle", "katana drawn: its own combat stance")
	h.ok(HC.ONE_HAND_CLIPS.has("armed_idle"), "the katana stance leaves the left hand free (no reach behind the body)")


## De un arma a dos manos a una de una mano: el brazo izquierdo suelta el mango poco a poco (antes daba error y se cortaba).
func _swap_two_hand(h) -> void:
	var sk := Skeleton3D.new()
	var hc = HC.new()
	var up := -1
	for b in [["LeftShoulder", Vector3(.05, 1.4, 0)], ["LeftUpperArm", Vector3(.12, 0, 0)], ["LeftLowerArm", Vector3(.27, 0, 0)], ["LeftHand", Vector3(.25, 0, 0)]]:
		var i := sk.add_bone(b[0])
		sk.set_bone_parent(i, up)
		sk.set_bone_rest(i, Transform3D(Basis(), b[1]))
		hc._bi[b[0]] = i
		up = i
	var arma := Node3D.new()
	sk.add_child(arma)
	(Engine.get_main_loop() as SceneTree).root.add_child(sk)
	arma.position = Vector3(.1, 1.2, .3)
	hc._dt = 1.0
	var giro := func(gw: String) -> float:
		sk.reset_bone_poses()
		hc._gw = gw
		hc._two_hand({"w_hand": arma}, sk, 1.0)
		return sk.get_bone_pose_rotation(hc._bi.LeftUpperArm).angle_to(sk.get_bone_rest(hc._bi.LeftUpperArm).basis.get_rotation_quaternion())
	var a: float = giro.call("mandoble")
	hc._dt = 0.02
	var b: float = giro.call("espada")
	h.ok(a > 0.05, "mandoble: la mano izquierda va al mango (%.2f rad)" % a)
	h.ok(b > 0.02, "de mandoble a espada: la mano izquierda aún está soltando el mango (%.2f rad)" % b)
	h.near(hc._th_gap, HC.TWO_HANDED.mandoble, 1e-6, "guarda la separación del mandoble mientras suelta")
	hc._dt = 1.0
	h.near(giro.call("espada"), 0.0, 1e-4, "espada: brazo izquierdo libre")
	sk.queue_free()
