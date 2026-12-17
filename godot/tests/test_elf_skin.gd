## El aspecto de elfo del jugador (elf_skin.gd): se pone y se quita, anima los estados y lleva las armas del juego.
extends RefCounted

const ES := preload("res://scripts/game/elf_skin.gd")
const HC := preload("res://scripts/game/hero_clips.gd")
const HeroVisual := preload("res://scripts/game/hero_visual.gd")


func run(t) -> void:
	t.ok(ES.available(), "está el modelo del elfo")
	var before: String = ES.choice()
	var helm: bool = ES.helmet
	var hv = HeroVisual.new()
	t.tree.root.add_child(hv)
	var P := {"eq": {"arma": "espada", "baculo": "aprendiz"}, "hand": "arma"}
	ES.set_choice("negro", false)
	ES.helmet = true
	var st := {"hs": 0.0, "ground": true, "drawn": true}
	ES.sync(hv, P, st, 0.03)
	var n = hv.get_node_or_null("ElfSkin")
	t.ok(n != null and not hv.model.g.visible, "el elfo sustituye al héroe")
	if n != null:
		for a in ["idle", "walk", "jog", "run", "guard", "block", "sw_slash", "sw_slash_b", "sw_over", "sw_thrust", "sw_heavy", "sw_block", "attack", "attack2", "attack3", "hit", "death"]:
			t.ok(n.ap.has_animation(a), "clip " + a)
		t.eq(n.cur, "idle", "quieto")
		for c in [[{"hs": 2.0}, "walk"], [{"hs": 8.0}, "sh/run_sword"], [{"guard": true}, "sw_block"], [{"dead": true, "dead_t": 1.0}, "death"],
				[{"atk": {"t": 0.2, "dur": 0.9, "wu": 0.4, "rl": 0.2, "rc": 0.3, "side": 1, "big": false}}, "sw_slash"], [{"ride": "caballo"}, "idle"]]:
			var s: Dictionary = st.duplicate()
			s.merge(c[0], true)
			ES.sync(hv, P, s, 0.03)
			t.eq(n.cur, c[1], "estado " + str(c[0].keys()))
		var run_st: Dictionary = st.duplicate()
		run_st.hs = 9.0
		ES.sync(hv, P, run_st, 0.03)
		t.ok(String(n.cur).begins_with("sh/run_") if n.shared else n.cur == "run", "corriendo: la carrera de guerrero del héroe (%s)" % n.cur)
		t.eq(n._lids.size(), 2, "dos párpados")
		var arm := n.model.find_child("elf_armor", true, false) as MeshInstance3D
		var legs := {}
		for k in arm.skin.get_bind_count():
			var bn := String(arm.skin.get_bind_name(k))
			if bn == "":
				bn = n.skel.get_bone_name(arm.skin.get_bind_bone(k))
			if bn.begins_with("Thigh"):
				legs[k] = true
		var on_leg := 0
		for si in arm.mesh.get_surface_count(): # la armadura nueva (elfo_hy) trae una superficie por pieza
			var ar := arm.mesh.surface_get_arrays(si)
			for k in (ar[Mesh.ARRAY_BONES] as PackedInt32Array).size():
				if (ar[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array)[k] > 0.9 and legs.has((ar[Mesh.ARRAY_BONES] as PackedInt32Array)[k]):
					on_leg += 1
		t.ok(on_leg > 500, "los quijotes de la armadura van con el muslo")
		# envainar y sacar la espada: el clip entero, quieto, y el golpe lo corta
		var sh: Dictionary = st.duplicate()
		sh.drawn = false
		ES.sync(hv, P, sh, 0.03)
		t.eq(n.cur, "draw", "envaina con el clip de sacar")
		for i in 60:
			ES.sync(hv, P, sh, 0.03)
		t.eq(n._dr_dir, 0, "acaba de envainar")
		ES.sync(hv, P, st, 0.03)
		t.eq(n.cur, "draw", "saca la espada")
		var sw: Dictionary = st.duplicate()
		sw.atk = {"t": 0.2, "dur": 0.9, "wu": 0.4, "rl": 0.2, "rc": 0.3, "side": 1, "big": false}
		ES.sync(hv, P, sw, 0.03)
		t.eq(n._dr_dir, 0, "un golpe corta el sacar")
		t.ok(absf(n.model.position.z) < 1.0, "el tajo no lanza al elfo")
		for i in 90: # parpadeo: algún momento con el párpado a la vista
			n._blink_in = 0.0
			ES.sync(hv, P, st, 0.03)
			if n._lids[0].visible:
				break
		t.ok(n._lids[0].visible, "parpadea")
		P.eq.arma = "hacha"
		ES.sync(hv, P, st, 0.03)
		t.ok(not n._gear.is_empty(), "el hacha en la mano")
		t.ok(n.model.find_children("elf_sword*", "MeshInstance3D", true, false).all(func(m): return not m.visible), "sin su espada con el hacha")
		hv.model.first_person = true
		ES.sync(hv, P, st, 0.03)
		t.ok(n.visible and not hv.model.g.visible, "en primera persona, los brazos del elfo")
		var prev_pose: Quaternion = n.skel.get_bone_pose_rotation(n._bone("Hips"))
		for speed in [1.5, 2.4, 4.0, 6.0, 10.0, 12.5]:
			var gait: Dictionary = st.duplicate()
			gait.hs = speed
			ES.sync(hv, P, gait, 1.0 / 60.0)
			var gait_pose: Quaternion = n.skel.get_bone_pose_rotation(n._bone("Hips"))
			t.ok(prev_pose.angle_to(gait_pose) < 0.25, "el fundido locomotor evita un salto de pose al cambiar velocidad %.1f" % speed)
			if String(n.cur).begins_with("sh/run_"): # carreras del héroe (shared_anim): un ciclo por cada metros por ciclo del elfo
				var rc := String(n.cur).trim_prefix("sh/")
				t.near(n.ap.speed_scale, HC.run_rate(speed, rc, ES.SH_RUN_K) / HC._len(rc) * n.ap.current_animation_length, 1e-3, "carrera compartida a %.1f m/s: ritmo por distancia" % speed)
				prev_pose = gait_pose
				continue
			var stride_speed: float = {"walk": ES.WALK, "stride": ES.WALK, "jog": ES.JOG, "run": ES.RUN, "sprint": ES.SPRINT, "sprint_all": ES.SPRINT, "sprint_free_all": ES.SPRINT}[n.cur] * n.ap.speed_scale * ES.SCALE
			if speed != 2.4: # 2,4 m/s cae en el tramo bajo del trote cazador (elf_run.gd), que no baja de 0,6×: algo de deslizamiento aceptado
				t.near(stride_speed, speed, 0.05, "cadencia del elfo acompasa %.1f m/s sin limitar la carrera" % speed)
			prev_pose = gait_pose
		for helm_on in [true, false]:
			ES.helmet = helm_on
			for move in [{"hs": 5.0, "ground": true}, {"hs": 10.0, "ground": true, "sprint": true},
					{"hs": 6.0, "ground": false, "vy": 6.0}, {"hs": 1.5, "ground": true, "sneak": true}]:
				var fp: Dictionary = st.duplicate()
				fp.merge(move, true)
				ES.sync(hv, P, fp, 1.0 / 60.0)
				var hidden: Array = n.model.find_children("*", "MeshInstance3D", true, false).filter(func(m): return ["elf_body_armored", "elf_body_helm", "elf_helm", "elf_hair", "elf_scalp"].any(func(p): return String(m.name).begins_with(p)))
				t.ok(not hidden.is_empty() and hidden.all(func(m): return not m.visible), "cara, pelo y yelmo ocultos en primera persona: " + str(move))
		hv.model.first_person = false
	ES.set_choice("oro", false)
	ES.sync(hv, P, st, 0.03)
	t.eq(hv.get_node("ElfSkin").skin, "oro", "cambia de color")
	ES.set_choice("", false)
	ES.sync(hv, P, st, 0.03)
	t.ok(hv.get_node_or_null("ElfSkin") == null and hv.model.g.visible, "vuelve el héroe")
	t.eq(ES.SKINS.size(), 4, "héroe y tres elfos")
	ES.set_choice(before, false)
	ES.helmet = helm
	t.tree.root.remove_child(hv)
	hv.free()
	t.finished = true
