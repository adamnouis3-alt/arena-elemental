## El aspecto de elfo del jugador (elf_skin.gd): se pone y se quita, anima los estados y lleva las armas del juego.
extends RefCounted

const ES := preload("res://scripts/game/elf_skin.gd")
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
		for a in ["idle", "walk", "jog", "run", "guard", "block", "attack", "attack2", "attack3", "hit", "death"]:
			t.ok(n.ap.has_animation(a), "clip " + a)
		t.eq(n.cur, "idle", "quieto")
		for c in [[{"hs": 1.5}, "walk"], [{"hs": 9.0}, "run"], [{"guard": true}, "guard"], [{"dead": true, "dead_t": 1.0}, "death"],
				[{"atk": {"t": 0.2, "dur": 0.9, "wu": 0.4, "rl": 0.2, "rc": 0.3, "side": 1, "big": false}}, "attack"], [{"ride": "caballo"}, "idle"]]:
			var s: Dictionary = st.duplicate()
			s.merge(c[0], true)
			ES.sync(hv, P, s, 0.03)
			t.eq(n.cur, c[1], "estado " + str(c[0].keys()))
		t.eq(n._lids.size(), 2, "dos párpados")
		t.eq(n.skel.get_children().filter(func(c): return c is BoneAttachment3D and String(c.bone_name).begins_with("Thigh")).size(), 4, "láminas del muslo (placa y ribete en cada pierna)")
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
		t.ok(n.model.find_children("elf_hair*", "MeshInstance3D", true, false).all(func(m): return not m.visible), "sin pelo ni yelmo delante del ojo")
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
