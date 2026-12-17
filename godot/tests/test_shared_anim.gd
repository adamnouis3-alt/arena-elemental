## Animación compartida (shared_anim.gd): los clips del héroe llevados por retargeting al esqueleto del elfo, y el elfo
## del jugador usándolos para saltar, caer, aterrizar, rodar y volar.
extends RefCounted

const SA := preload("res://scripts/game/shared_anim.gd")
const ES := preload("res://scripts/game/elf_skin.gd")
const HeroVisual := preload("res://scripts/game/hero_visual.gd")


func run(t) -> void:
	retarget_tests(t)
	# elf_tests(t): el elfo de armadura se quitó del plantel; la elfa del vestido es elf_preview/avatar.gd
	t.finished = true


func retarget_tests(t) -> void:
	var m: Node3D = load(ES.PATH).instantiate()
	t.tree.root.add_child(m)
	var ap: AnimationPlayer = m.find_children("*", "AnimationPlayer", true, false)[0]
	var sk: Skeleton3D = m.find_children("*", "Skeleton3D", true, false)[0]
	t.eq(SA.ensure(ap, sk, "no_existe"), "", "sin clip, nada")
	var nm := SA.ensure(ap, sk, "jump_land")
	t.eq(nm, "sh/jump_land", "el clip convertido en la biblioteca sh")
	t.ok(ap.has_animation(nm), "está en el AnimationPlayer")
	var a: Animation = ap.get_animation(nm)
	var src: Animation = SA.lib().get_animation("jump_land")
	t.near(a.length, src.length, 0.001, "misma duración que el original")
	# un segundo cuerpo del mismo esqueleto reutiliza la conversión (no se duplica el clip)
	var m2: Node3D = load(ES.PATH).instantiate()
	t.tree.root.add_child(m2)
	var ap2: AnimationPlayer = m2.find_children("*", "AnimationPlayer", true, false)[0]
	SA.ensure(ap2, m2.find_children("*", "Skeleton3D", true, false)[0], "jump_land")
	t.ok(ap2.get_animation("sh/jump_land") == a, "la misma Animation en caché para los dos")
	# la pose: aterrizaje agachado (cadera baja, rodillas por delante), pies bajo el cuerpo y brazos como el héroe
	ap.play(nm)
	ap.seek(0.35 * a.length, true)
	var hips := _g(sk, "Hips")
	var rest_hips := sk.get_bone_global_rest(sk.find_bone("Hips")).origin
	t.ok(hips.origin.y < rest_hips.y - 0.15, "se agacha al aterrizar (cadera %.2f, reposo %.2f)" % [hips.origin.y, rest_hips.y])
	for side in ["L", "R"]:
		var foot := _g(sk, "Foot." + side).origin
		t.ok(foot.y < hips.origin.y - 0.2, "pie %s bajo la cadera" % side)
		var hand := _g(sk, "Hand." + side).origin
		t.ok(hand.y > foot.y + 0.3, "mano %s por encima del pie" % side)
	# los dos pies a los lados que tocan (izquierda del elfo, a su izquierda)
	var fx := _g(sk, "Foot.L").origin.x - _g(sk, "Foot.R").origin.x
	var tx := _g(sk, "Thigh.L").origin.x - _g(sk, "Thigh.R").origin.x
	t.ok(fx * tx > 0.0, "sin cruzar los lados (pies %.2f, muslos %.2f)" % [fx, tx])
	# rodilla y codo auxiliares: la mitad del giro de la espinilla y del antebrazo (como en los clips del elfo)
	for pr in [["KneeHelp.L", "Shin.L"], ["ElbowHelp.R", "Forearm.R"]]:
		var a0 := _delta(sk, pr[0]).get_angle()
		var a1 := _delta(sk, pr[1]).get_angle()
		t.ok(a1 > 0.2 and absf(a0 - a1 * 0.5) < 0.08, "%s gira la mitad que %s (%.2f / %.2f)" % [pr[0], pr[1], a0, a1])
	# la capa no queda tiesa siguiendo al pecho: su último hueso por debajo del primero
	t.ok(_g(sk, "CapeC6").origin.y < _g(sk, "CapeC1").origin.y, "la capa cuelga")
	# voltereta: en mitad del giro la cabeza queda por debajo de la cadera
	var rn := SA.ensure(ap, sk, "roll")
	ap.play(rn)
	var low := 99.0
	for i in 20:
		ap.seek(ap.get_animation(rn).length * i / 20.0, true)
		low = minf(low, _g(sk, "Head").origin.y - _g(sk, "Hips").origin.y)
	t.ok(low < 0.0, "la voltereta da la vuelta (cabeza - cadera = %.2f)" % low)
	m.queue_free()
	m2.queue_free()


func elf_tests(t) -> void:
	var before: String = ES.choice()
	var hv = HeroVisual.new()
	t.tree.root.add_child(hv)
	var P := {"eq": {"arma": "espada", "baculo": "aprendiz"}, "hand": "arma"}
	ES.set_choice("oro", false)
	var st := {"hs": 0.0, "ground": true, "drawn": false}
	ES.sync(hv, P, st, 0.03)
	var n = hv.get_node_or_null("ElfSkin")
	t.ok(n != null, "el elfo del jugador")
	if n == null:
		return
	for c in ES.SHARED_WARM:
		t.ok(n.ap.has_animation("sh/" + c), "convertido al construir: " + c)
	var cases := [
		[{"ground": false, "vy": 6.0}, "sh/jump_start"],
		[{"ground": false, "vy": -4.0}, "sh/jump_loop"],
		[{"roll": 0.4}, "sh/roll"],
		[{"ground": false, "fly": true, "hs": 0.5, "fto": 9.0, "fh": 20.0}, "sh/fly_hover"],
		[{"ground": false, "fly": true, "hs": 9.0, "fto": 9.0, "fh": 20.0}, "sh/fly_cruise"],
		[{"ground": false, "fly": true, "hs": 0.0, "fto": 0.3, "fh": 1.0}, "sh/fly_takeoff"],
		[{"hs": 3.0}, "jog"],
	]
	for c in cases:
		var s: Dictionary = st.duplicate()
		s.merge(c[0], true)
		for i in 3:
			ES.sync(hv, P, s, 0.03)
		t.eq(n.cur, c[1], "estado " + str(c[0]))
	# trote -> carrera: la carrera empieza con el mismo pie delante, no desde 0
	var jg: Dictionary = st.duplicate()
	jg.hs = 4.0
	for i in 10:
		ES.sync(hv, P, jg, 0.03)
	var ph0: float = n.ap.current_animation_position / n.ap.current_animation_length
	jg.hs = 9.0
	ES.sync(hv, P, jg, 0.0)
	t.ok(String(n.cur).begins_with("sh/run_"), "pasa a la carrera del héroe (shared_anim)")
	var ph1: float = n.ap.current_animation_position / n.ap.current_animation_length
	t.near(ph1, fposmod(ph0 - ES.STEP_PHASE.jog + float(ES.STEP_PHASE.get(n.cur, 0.0)), 1.0), 0.02, "con el mismo pie delante (%.2f -> %.2f)" % [ph0, ph1])
	# aterrizaje: cae, toca suelo quieto -> jump_land; al andar lo deja
	var air: Dictionary = st.duplicate()
	air.merge({"ground": false, "vy": -6.0}, true)
	ES.sync(hv, P, air, 0.03)
	var land: Dictionary = st.duplicate()
	land.land = 0.8
	ES.sync(hv, P, land, 0.03)
	ES.sync(hv, P, land, 0.03)
	t.eq(n.cur, "sh/jump_land", "aterriza con el clip del héroe")
	var walk: Dictionary = st.duplicate()
	walk.hs = 1.2
	ES.sync(hv, P, walk, 0.03)
	t.eq(n.cur, "walk", "andar corta el aterrizaje")
	t.eq(n._land_t, -1.0, "y el reloj del aterrizaje")
	# en vuelo, el giro alabea el cuerpo
	var fl: Dictionary = st.duplicate()
	fl.merge({"ground": false, "fly": true, "hs": 9.0, "fto": 9.0, "fh": 20.0, "turn": 1.5}, true)
	for i in 30:
		ES.sync(hv, P, fl, 0.03)
	t.ok(absf(n._fly_tilt.y) > 0.2, "alabea al girar en vuelo (%.2f)" % n._fly_tilt.y)
	ES.set_choice(before, false)
	ES.sync(hv, P, st, 0.03)
	hv.queue_free()


func _delta(sk: Skeleton3D, bn: String) -> Quaternion:
	var i := sk.find_bone(bn)
	return sk.get_bone_pose_rotation(i) * sk.get_bone_rest(i).basis.get_rotation_quaternion().inverse()


func _g(sk: Skeleton3D, bn: String) -> Transform3D:
	# pose global a mano: sin ventana get_bone_global_pose no siempre está al día
	var i := sk.find_bone(bn)
	var x := sk.get_bone_pose(i)
	var p := sk.get_bone_parent(i)
	while p >= 0:
		x = sk.get_bone_pose(p) * x
		p = sk.get_bone_parent(p)
	return x
