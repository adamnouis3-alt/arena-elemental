## Capturas para revisar el aspecto (no es un test). Abre la escena principal con ventana real (OpenGL),
## espera a que el mundo esté generado, empieza la partida y guarda PNG desde varias vistas.
## Uso (desde godot/):
##   Godot_v4.7.2-stable_win64_console.exe --path . --script res://tools/shot.gd -- out=C:/ruta/carpeta [views=all|hero|wide|...] [estilo=anime|clasico]
## Vistas: hero (detrás del héroe), face (de frente, cerca), wide (paisaje), mobs (criaturas alrededor),
## spell (lanza bola y poderoso), camp (campamento goblin), tower (Torre Oscura), menu (pantalla de inicio).
extends SceneTree

var out := "user://shots"
var views: Array = ["menu", "hero", "face", "wide", "mobs", "spell", "camp", "tower"]
var estilo := ""
var main: Node = null
var _t := 0
var _step := 0
var _i := 0
var _wait := 0
var _fx_hold := 0 # vistas fx_*: frames que faltan antes de la captura


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
		elif a.begins_with("views="):
			var v := a.substr(6)
			if v != "all":
				views = Array(v.split(","))
		elif a.begins_with("estilo="):
			estilo = a.substr(7)
	DirAccess.make_dir_recursive_absolute(out)
	if estilo != "": # el ajuste se lee de user://ajustes.cfg al montar la interfaz
		pass # se aplica en _setup sin tocar user://ajustes.cfg
	main = load("res://scenes/main.tscn").instantiate()
	main.saves_enabled = false # partida nueva: no lee ni escribe la partida guardada del jugador
	root.add_child(main)
	root.size = Vector2i(1600, 900)


func _process(_dt: float) -> bool:
	_t += 1
	if _t > 60 * 120:
		print("SHOT: tiempo agotado")
		return true
	match _step:
		0: # esperar a que el mundo y el terreno estén listos
			if main.world != null and main.world.generated and main.terrain_node != null and main.props != null:
				_step = 1
				_wait = 30
		1:
			_wait -= 1
			if _wait <= 0:
				if _i >= views.size():
					print("SHOT: hecho")
					return true
				_setup(String(views[_i]))
				_wait = 45
				_step = 2
		2:
			_wait -= 1
			_hold(String(views[_i]))
			if _wait <= 0:
				var img := root.get_texture().get_image()
				var p := out.path_join("%s.png" % views[_i])
				img.save_png(p)
				print("SHOT: ", p)
				_i += 1
				_step = 1
				_wait = 1
	return false


func _setup(v: String) -> void:
	var w = main.world
	var ui = main.ui
	if root.has_node("ShotCam"): # la vista anterior era «face»
		root.get_node("ShotCam").queue_free()
		main.cam.make_current()
	for cl in root.find_children("*", "CanvasLayer", true, false): # la vista armas_* oculta el HUD
		cl.visible = true
	if v == "menu":
		return
	if _ui_menu(ui, v): # vistas de interfaz sobre el menú (bloque propio al final)
		return
	if ui.start.visible:
		ui.start_game()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	w.P.adm.god = true
	load("res://scripts/sim/admin.gd").run_cmd(w, "/time day")
	if v == "face":
		var c := Camera3D.new()
		c.name = "ShotCam"
		c.fov = 40
		root.add_child(c)
		c.make_current()
	if v in ["pj_cara", "pj_cuerpo", "pj_espalda", "pj_maga", "pj_frente", "pj_lado", "pj_cara_frente", "pj_cara_lado"]: # vistas de personajes (retrato, cuerpo, espalda, Ilia; frente/lado de cuerpo y cara como una hoja de referencia)
		if root.has_node("ShotCam"): # la anterior se libera al final del fotograma: que no robe el nombre
			root.get_node("ShotCam").name = "ShotCamVieja"
		var c2 := Camera3D.new()
		c2.name = "ShotCam"
		c2.fov = 30
		root.add_child(c2)
		c2.make_current()
	match v:
		"wide":
			w.P.yaw = 2.4
			w.P.pitch = 0.05
		"mobs":
			var Admin = load("res://scripts/sim/admin.gd")
			Admin.run_cmd(w, "/spawn lobo 2")
			Admin.run_cmd(w, "/spawn goblin 2")
			Admin.run_cmd(w, "/spawn jabali 1")
		"spell":
			w.P.hand = "baculo"
			w.P.mp = 999
			var Sp = load("res://scripts/sim/spells.gd")
			Sp.cast(w, 0)
		"camp":
			load("res://scripts/sim/admin.gd").run_cmd(w, "/tp goblin_camp")
		"tower":
			load("res://scripts/sim/admin.gd").run_cmd(w, "/tp torre")
		"noche", "atardecer": # naturaleza: cielo de noche / ocaso (vista ancha)
			w.P.yaw = 2.4
			w.P.pitch = 0.12
			if v == "noche":
				load("res://scripts/sim/admin.gd").run_cmd(w, "/time night")
			else:
				w.day_t = 0.73
		"arboles": # naturaleza: árboles, rocas y agua de cerca (cámara propia junto al primer árbol de hoja ancha)
			var best = null
			for t in w.trees:
				if t.k and not t.removed and Vector2(t.x, t.z).length() > 45 and (best == null or Vector2(t.x, t.z).length() < Vector2(best.x, best.z).length()):
					best = t
			if best != null:
				var c := Camera3D.new()
				c.name = "ShotCam"
				c.fov = 55
				root.add_child(c)
				c.make_current()
				var tp := Vector3(best.x, best.h, best.z)
				c.global_position = tp + Vector3(7, 3.5, 7)
				c.look_at(tp + Vector3(0, 3, 0))
				w.P.pos = tp + Vector3(9, 0, 9)
		"agua": # naturaleza: orilla (primer punto de costa en espiral desde el centro)
			var T = load("res://scripts/world/terrain.gd")
			var found := Vector3.ZERO
			for i in 4000:
				var a := i * 0.37
				var rr := 40.0 + i * 0.12
				var x := sin(a) * rr
				var z := cos(a) * rr
				if absf(T.height(x, z) - 0.6) < 0.25 and T.height(x + 8, z) > 1.5 != (T.height(x - 8, z) > 1.5):
					found = Vector3(x, 0, z)
					break
			var c := Camera3D.new()
			c.name = "ShotCam"
			c.fov = 60
			root.add_child(c)
			c.make_current()
			var land := 1.0 if T.height(found.x + 8, found.z) > 1.5 else -1.0
			c.global_position = found + Vector3(land * 9, 5, 2)
			c.look_at(found + Vector3(-land * 6, 0, 0))
			w.P.pos = found + Vector3(land * 12, T.height(found.x + land * 12, found.z), 0)
		"bestiario1", "bestiario2", "bestiario3", "bestiario4", "bestiario5", "bestiario6":
			# bestiario (agente de criaturas): fila de criaturas quietas delante de una cámara propia
			if main.has_node("Bestiario"):
				main.get_node("Bestiario").free()
			var B := Node3D.new()
			B.name = "Bestiario"
			main.add_child(B)
			var rows := {
				"bestiario1": [["lobo", 2.2], ["oso", 3.0], ["jabali", 2.0], ["ciervo", 2.2], ["alfa", 5.0]],
				"bestiario2": [["arana", 2.6], ["escorpion", 2.4], ["golem", 2.2], ["espectro", 2.0], ["caballero_espectral", 2.0], ["titan", 5.5]],
				"bestiario3": [["gob_gue", 1.2], ["gob_exp", 1.2], ["gob_arq", 1.3], ["gob_cha", 1.3], ["gob_esc", 1.3], ["gob_rey", 1.4]],
				"bestiario4": [["orco_gue", 1.5], ["orco_cha", 1.5], ["elfo_arq", 1.4], ["elfo_cha", 1.4], ["delfo_gue", 1.4], ["enano_gue", 1.3], ["enano_rey", 1.4], ["enano_cha", 1.3]],
				"bestiario5": [["lobo", 1.6], ["gob_gue", 0.9], ["enano_gue", 0.9], ["gob_cha", 0.9]],
				"bestiario6": [["wyvern", 9.0], ["orco_rey", 2.0], ["elfo_rey", 1.6], ["delfo_rey", 1.6]],
			}
			var row: Array = rows[v]
			var tot := 0.0
			for e in row:
				tot += float(e[1])
			var f := Vector3(sin(w.P.face), 0, cos(w.P.face))
			var side := Vector3(f.z, 0, -f.x)
			var d := tot * (0.75 if v == "bestiario5" else 1.0) + 1.0
			var base: Vector3 = w.P.pos + f * (d + 2.5)
			var CV = load("res://scripts/game/creature_visual.gd")
			var OV = load("res://scripts/game/mob_overlay.gd")
			var x := -tot / 2.0
			var i := 0
			for e in row:
				x += float(e[1]) / 2.0
				var p: Vector3 = base + side * x
				p.y = load("res://scripts/world/terrain.gd").ground(p.x, p.z)
				var cv = CV.new()
				cv.setup(String(e[0]), 3.0)
				B.add_child(cv)
				cv.position = p
				cv.rotation.y = atan2(-f.x, -f.z) + 0.5 # de frente a la cámara, algo girada
				var o := {"kind": String(e[0]), "id": 9000 + i, "lvl": 12 + i * 7, "rar": i % 5, "hp": 30.0 + i * 10, "max": 100.0,
					"col": "#e04848", "bar_t": 1.0, "tame": false, "dead": false, "boss": false, "pos": p, "posture": 40.0}
				var ov = OV.new()
				ov.setup(o)
				B.add_child(ov)
				ov.position = p
				ov.update(o, p)
				x += float(e[1]) / 2.0
				i += 1
			var c := Camera3D.new()
			c.name = "ShotCam"
			c.fov = 40
			root.add_child(c)
			c.make_current()
			var mid: Vector3 = base
			mid.y = load("res://scripts/world/terrain.gd").ground(mid.x, mid.z)
			var hgt := 1.0 if v == "bestiario5" else 1.4
			c.global_position = mid - f * d + Vector3(0, hgt + d * 0.15, 0)
			c.look_at(mid + Vector3(0, hgt * 0.9, 0))
			B.set_meta("cam", [c.global_position, mid + Vector3(0, hgt * 0.9, 0)])
	_armas_setup(w, v) # vistas de armas por rareza (bloque propio al final)
	_edif_setup(w, v) # vistas de edificios (bloque propio al final)
	_ui_setup(w, ui, v) # vistas de interfaz (bloque propio al final)
	_fx_setup(w, v) # vistas de efectos de magia (bloque propio al final)


func _hold(v: String) -> void:
	var w = main.world
	match v:
		"face": # cámara delante del héroe mirándole a la cara
			var P = w.P
			var f := Vector3(sin(P.face), 0, cos(P.face))
			var c: Camera3D = root.get_node("ShotCam")
			c.global_position = P.pos + f * 3.2 + Vector3(0, 1.5, 0)
			c.look_at(P.pos + Vector3(0, 1.1, 0))
		"pj_maga": # Maestra Ilia (mage_model.gd) en la aldea
			var npc: Node3D = main.props.npc
			if npc != null:
				var nf := npc.global_transform.basis.z
				var c: Camera3D = root.get_node("ShotCam")
				c.global_position = npc.global_position + nf * 3.2 + Vector3(0.8, 1.4, 0)
				c.look_at(npc.global_position + Vector3(0, 1.0, 0))
				w.P.pos = npc.global_position + Vector3(6, 0, 6)
		"pj_cara", "pj_cuerpo", "pj_espalda", "pj_frente", "pj_lado", "pj_cara_frente", "pj_cara_lado": # vistas de personajes
			var P = w.P
			var f := Vector3(sin(P.face), 0, cos(P.face))
			var sd := Vector3(f.z, 0, -f.x)
			var c: Camera3D = root.get_node("ShotCam")
			match v:
				"pj_cara":
					c.global_position = P.pos + f * 1.5 + sd * 0.35 + Vector3(0, 1.55, 0)
					c.look_at(P.pos + Vector3(0, 1.48, 0))
				"pj_cuerpo":
					c.global_position = P.pos + f * 4.2 + sd * 1.6 + Vector3(0, 1.3, 0)
					c.look_at(P.pos + Vector3(0, 0.95, 0))
				"pj_espalda":
					c.global_position = P.pos - f * 4.0 + sd * 1.2 + Vector3(0, 1.5, 0)
					c.look_at(P.pos + Vector3(0, 0.95, 0))
				"pj_frente": # cuerpo entero de frente, recto
					c.global_position = P.pos + f * 4.4 + Vector3(0, 0.95, 0)
					c.look_at(P.pos + Vector3(0, 0.9, 0))
				"pj_lado": # cuerpo entero de perfil
					c.global_position = P.pos + sd * 4.4 + Vector3(0, 0.95, 0)
					c.look_at(P.pos + Vector3(0, 0.9, 0))
				"pj_cara_frente": # cabeza de frente, como la hoja de referencia
					c.global_position = P.pos + f * 1.3 + Vector3(0, 1.5, 0)
					c.look_at(P.pos + Vector3(0, 1.5, 0))
				"pj_cara_lado": # cabeza de perfil
					c.global_position = P.pos + sd * 1.3 + Vector3(0, 1.5, 0)
					c.look_at(P.pos + Vector3(0, 1.5, 0))

		"spell":
			if _wait == 30:
				w.P.mp = 999
				load("res://scripts/sim/spells.gd").cast(w, 0)
	_edif_hold(w, v)
	_fx_hold_step(v)


# ---------------- vistas de armas por rareza ----------------
## armas_<base> (armas_katana, armas_espada…): las 6 rarezas en fila, de Normal (arriba) a Mítico (abajo), de
## noche y flotando en el cielo. arma_mano_<id>: el héroe con esa arma en la mano (vista de cuerpo).
func _armas_setup(w, v: String) -> void:
	if v.begins_with("arma_mano_"):
		var id := v.substr(10)
		w.P.inv[id] = int(w.P.inv.get(id, 0)) + 1
		load("res://scripts/sim/inventory_ops.gd").equip(w, id)
		w.P.hand = "arma"
		_edif_cam = []
		if root.has_node("ShotCam"):
			root.get_node("ShotCam").name = "ShotCamVieja"
		var cm := Camera3D.new()
		cm.name = "ShotCam"
		cm.fov = 30
		root.add_child(cm)
		cm.make_current()
		var P = w.P
		var f := Vector3(sin(P.face), 0, cos(P.face))
		var sd := Vector3(f.z, 0, -f.x)
		cm.global_position = P.pos + f * 2.4 + sd * 1.0 + Vector3(0, 1.2, 0)
		cm.look_at(P.pos + Vector3(0, 0.95, 0))
		return
	if not v.begins_with("armas_"):
		return
	var base := v.substr(6)
	load("res://scripts/sim/admin.gd").run_cmd(w, "/time night")
	if main.has_node("Armeria"):
		main.get_node("Armeria").free()
	var A := Node3D.new()
	A.name = "Armeria"
	main.add_child(A)
	var HM = load("res://scripts/game/hero_model.gd")
	var WT = load("res://scripts/data/weapon_tiers.gd")
	for cl in root.find_children("*", "CanvasLayer", true, false): # sin HUD: solo las armas
		cl.visible = false
	var ctr: Vector3 = w.P.pos + Vector3(0, 40, 0)
	var long := {"daga": 0.4, "katana": 0.95, "espada": 0.9, "lanza": 1.6, "hacha": 1.1, "mandoble": 1.3}
	var L: float = long.get(base, 1.0)
	var S := 1.7 / L # todas ocupan lo mismo en la imagen
	for r in 6:
		var g: Node3D = HM.w_mesh(WT.id_of(base, r))
		A.add_child(g)
		g.scale = Vector3.ONE * S
		g.global_position = ctr + Vector3(-0.75, (2.5 - r) * 0.36, 0)
		g.rotation = Vector3(0, 0, -PI / 2) # hoja hacia la derecha
	var lt := OmniLight3D.new() # luz de estudio delante de la fila
	lt.light_energy = 2.0
	lt.omni_range = 8.0
	A.add_child(lt)
	lt.global_position = ctr + Vector3(0.5, 1.0, 2.2)
	if root.has_node("ShotCam"):
		root.get_node("ShotCam").name = "ShotCamVieja"
	var c := Camera3D.new()
	c.name = "ShotCam"
	c.fov = 40
	root.add_child(c)
	c.make_current()
	c.global_position = ctr + Vector3(0, 0, 3.0)
	c.look_at(ctr)
	_edif_cam = []


# ---------------- vistas de edificios y poblados (agente de edificios) ----------------
## orcos, elfos, elfos_oscuros, enanos (territorios), mercado, torre_lejos, torre_dentro, colina, construir.
var _edif_cam: Array = [] # [ojo, objetivo] de la cámara fija de la vista


func _edif_setup(w, v: String) -> void:
	var Admin = load("res://scripts/sim/admin.gd")
	var Lm = load("res://scripts/world/landmarks.gd")
	var Tr = load("res://scripts/world/terrain.gd")
	_edif_cam = []
	match v:
		"orcos", "elfos", "elfos_oscuros", "enanos", "goblins":
			var civ: String = {"orcos": "orco", "elfos": "elfo", "elfos_oscuros": "delfo", "enanos": "enano", "goblins": ""}[v]
			for c in w.camps:
				if String(c.get("civ", "")) == civ:
					var R: float = c.R
					var d := Vector3(sin(c.ga), 0, cos(c.ga))
					var ctr := Vector3(c.x, Tr.height(c.x, c.z), c.z)
					Admin.run_cmd(w, "/tp %f %f" % [ctr.x + d.x * (R + 8), ctr.z + d.z * (R + 8)])
					var e := ctr + d.rotated(Vector3.UP, 0.5) * (R + 14) + Vector3(0, R * 0.55 + 6, 0)
					_edif_cam = [e, ctr + Vector3(0, 2, 0)]
					break
		"mercado":
			var ms: Array = w.get_meta("markets", [])
			if not ms.is_empty():
				var m: Dictionary = ms[0]
				var ctr := Vector3(m.x, Tr.height(m.x, m.z), m.z)
				Admin.run_cmd(w, "/tp mercado")
				_edif_cam = [ctr + Vector3(float(m.R) * 0.55, 9, float(m.R) * 0.85), ctr + Vector3(0, 1.5, 0)]
		"torre_lejos", "colina":
			var L: Dictionary = Lm.tower(w) if v == "torre_lejos" else Lm.town(w)
			if not L.is_empty():
				var fm: Vector2 = Lm.TOWER_FOOT_M if v == "torre_lejos" else Lm.TOWN_FOOT_M
				var foot: Vector2 = Lm.to_world(L, fm.x, fm.y)
				var ctr := Vector3(L.x, float(L.y), L.z)
				var d := Vector3(foot.x - ctr.x, 0, foot.y - ctr.z).normalized()
				Admin.run_cmd(w, "/tp %f %f" % [foot.x + d.x * 10, foot.y + d.z * 10])
				if v == "torre_lejos":
					_edif_cam = [ctr + d.rotated(Vector3.UP, 0.35) * 95 + Vector3(0, 30, 0), ctr + Vector3(0, 28, 0)]
				else:
					_edif_cam = [ctr + d.rotated(Vector3.UP, 0.3) * 80 + Vector3(0, 38, 0), ctr + Vector3(0, 8, 0)]
		"torre_dentro":
			var L: Dictionary = Lm.tower(w)
			if not L.is_empty() and L.has("interior"):
				var I: Dictionary = L.interior
				var b := Basis(Vector3.UP, float(I.rot))
				var o := Vector3(I.x, float(I.y0), I.z)
				Admin.run_cmd(w, "/tp %f %f" % [I.x, I.z])
				w.P.pos = o + Vector3(0, 0.3, 0)
				w.P.vel = Vector3.ZERO
				_edif_cam = [o + b * Vector3(0, 7, 9), o + b * Vector3(0, 2.5, -6)]
		"construir":
			var BV = load("res://scripts/game/build_visual.gd")
			var p: Vector3 = w.P.pos
			var x0 := roundf(p.x / 3) * 3 + 6
			var z0 := roundf(p.z / 3) * 3
			var y0: float = Tr.height(x0, z0) + 0.1
			for q in [{"type": "suelo", "x": x0, "z": z0, "r": 0}, {"type": "suelo", "x": x0 + 3, "z": z0, "r": 0},
					{"type": "pared", "x": x0, "z": z0, "r": 2}, {"type": "muro", "x": x0 + 3, "z": z0, "r": 2},
					{"type": "pared", "x": x0 + 3, "z": z0, "r": 1}, {"type": "rampa", "x": x0 - 3, "z": z0 + 3, "r": 1},
					{"type": "forja", "x": x0, "z": z0 + 1, "r": 0}, {"type": "hoguera", "x": x0 + 3, "z": z0 + 4, "r": 0}]:
				q.y = y0
				main.add_child(BV.make(q))
			_edif_cam = [Vector3(x0 + 1.5, y0 + 5.5, z0 + 11), Vector3(x0 + 1.5, y0 + 1.2, z0)]
	if not _edif_cam.is_empty():
		if root.has_node("ShotCam"): # la de la vista anterior sigue en el árbol hasta el final del fotograma
			var old := root.get_node("ShotCam")
			root.remove_child(old)
			old.queue_free()
		var c := Camera3D.new()
		c.name = "ShotCam"
		c.fov = 60
		root.add_child(c)
		c.make_current()


func _edif_hold(_w, _v: String) -> void:
	if _edif_cam.is_empty() or not root.has_node("ShotCam"):
		return
	var c: Camera3D = root.get_node("ShotCam")
	c.global_position = _edif_cam[0]
	c.look_at(_edif_cam[1])


# ---------------- vistas de interfaz (agente de interfaz) ----------------
## opciones (menú → Opciones), menu720 / menu1080 (menú a 1280×720 / 1920×1080), inventario (mochila abierta),
## hud720 (HUD a 1280×720 con el báculo en mano y un aviso). Las de menú van antes de las de partida.
func _ui_menu(ui, v: String) -> bool:
	match v:
		"opciones":
			ui.menu.show_section("opciones")
			return true
		"menu720", "menu1080":
			root.size = Vector2i(1280, 720) if v == "menu720" else Vector2i(1920, 1080)
			ui.menu.show_section("inicio")
			return true
	return false


func _ui_setup(w, ui, v: String) -> void:
	match v:
		"inventario":
			load("res://scripts/sim/admin.gd").run_cmd(w, "/giveall")
			ui.open_inv()
		"hud720":
			ui.close_panels()
			root.size = Vector2i(1280, 720)
			w.P.hand = "baculo"
			w.P.hp = w.P.mhp() * 0.62
			w.P.mp = w.P.mmp() * 0.4
			w.msg("Praderas del Alba")


# ---------------- vistas de efectos de magia (agente de efectos) ----------------
## fx_<tipo>_<elemento>[_<frames>]: tipo bola, poderoso, ulti, escudo o carga (poderoso a medio cargar). Se salta
## casi toda la carga y se captura <frames> fotogramas después de lanzar.
func _fx_setup(w, v: String) -> void:
	if not v.begins_with("fx_"):
		return
	var a := v.split("_")
	var tipos := ["bola", "poderoso", "ulti", "escudo", "carga"]
	var ti: int = maxi(0, tipos.find(a[1])) if a.size() > 1 else 0
	var Magic = load("res://scripts/data/magic_data.gd")
	var e: String = a[2] if a.size() > 2 else "fuego"
	var P = w.P
	if not w.has_meta("fx_shot_tp"): # a la pradera, fuera del santuario (suelo claro): mirando hacia fuera
		w.set_meta("fx_shot_tp", true)
		load("res://scripts/sim/admin.gd").run_cmd(w, "/tp 52 40")
		P.yaw = atan2(52.0, 40.0)
		P.face = P.yaw
	P.hand = "baculo"
	P.mp = 999
	P.el = maxi(0, Magic.ELEMS.find(e))
	P.chan = null
	for k in P.cd.keys():
		P.cd[k] = 0.0
	P.pitch = 0.32 if ti == 2 else 0.18
	var Sp = load("res://scripts/sim/spells.gd")
	Sp.cast(w, 1 if ti == 4 else ti)
	if P.chan != null and ti != 4:
		P.chan.t = float(P.chan.dur) - 0.05
	_fx_hold = int(a[3]) if a.size() > 3 else [6, 30, 70, 50, 100][ti]


func _fx_hold_step(v: String) -> void:
	if v.begins_with("fx_") and _fx_hold > 0:
		_fx_hold -= 1
		_wait = 1
