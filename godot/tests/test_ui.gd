## 2D interface (ui_root.gd + hud.gd + ui_inv.gd): texts and click/key routing, headless.
## Layout, colours, icons and fonts are NOT verifiable here (dummy renderer): only node state and strings.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const UiRoot := preload("res://scripts/game/ui_root.gd")
const Hud := preload("res://scripts/game/hud.gd")
const Kit := preload("res://scripts/game/ui_kit.gd")
const Interact := preload("res://scripts/sim/interact.gd")
const Building := preload("res://scripts/sim/building.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Combat := preload("res://scripts/sim/combat.gd")

const DT := 0.016


func key(k: int, echo := false) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = true
	e.echo = echo
	return e


func btn(ui, nm: String) -> Button:
	return ui.find_child(nm, true, false) as Button


func run(h) -> void:
	var w = World.new()
	w.spawning = false
	var P = w.P
	var ui = UiRoot.new()
	h.tree.root.add_child(ui)
	ui.setup(null, false)
	ui.w = w
	ui.refresh(w, "", DT)
	var hud = ui.hud

	# ---- bars / level / name
	P.hp = 50.0
	P.food = 30.0
	ui.refresh(w, "", DT)
	h.near(hud.bars.hp.value, 0.5, 1e-9, "vida bar = hp/MHP")
	h.near(hud.bars.fd.value, 0.3, 1e-9, "comida bar = food/100")
	h.eq(hud.lvl_label.text, "Nv 1", "#plv 'Nv 1'")
	h.eq(hud.pname.text, "Explorador", "#pname default 'Explorador'")
	h.eq(hud.bars.keys(), ["hp", "mp", "st", "fd", "wt", "xp"], "six bars in reference order")

	# ---- clock
	w.day_t = 0.5
	h.eq(Hud.clock_text(w), "12:00 ☀", "clock noon")
	w.day_t = 0.0
	h.eq(Hud.clock_text(w), "00:00 ☾", "clock midnight is night")
	w.day_t = 0.3
	h.eq(Hud.clock_text(w), "07:11 ☀", "clock dayT .3 → 07:11 (JS float floor)")
	ui.refresh(w, "", DT)
	h.eq(hud.clock.text, "07:11 ☀", "#clock label")
	h.eq(hud.clock_place.text, "Santuario de los Elementos", "#clock small = placeName at spawn")
	h.ok(not hud.clock.visible, "#clock oculto en el estilo nuevo (el skin dibuja el reloj)")
	h.ok(not hud.clock_place.visible, "#clock_place oculto en el estilo nuevo")

	# ---- placeName
	w.village = {"x": 300.0, "z": 300.0}
	P.pos = Vector3(305, 0, 300)
	h.eq(Hud.place_name(w), "Aldea de Ilia", "placeName village < 20 m")
	w.camps = [{"i": 0, "x": 330.0, "z": 300.0, "R": 14.0, "n": "Campamento goblin", "lvl": 8, "alarm": 0.0}]
	P.pos = Vector3(325, 0, 300)
	h.eq(Hud.place_name(w), "Campamento goblin · nivel 8", "placeName camp '<n> · nivel <lvl>'")
	w.fires = [{"x": 330.0, "y": 0.0, "z": 305.0}]
	h.eq(Hud.place_name(w), "Campamento", "placeName fire < 12 m wins over camp")
	w.fires = []
	var msgs0: int = w.msgs.size()
	ui.refresh(w, "", DT)
	h.eq(w.msgs.size(), msgs0, "place change: no centre-screen message")
	h.eq(hud.clock_place.text, "Campamento goblin · nivel 8", "place change shows under the clock")

	# ---- alarm bar
	h.eq(Hud.alarm_info(w), null, "no alarm bar at alarm 0")
	w.camps[0].alarm = 50.0
	ui.refresh(w, "", DT)
	h.eq(Hud.alarm_info(w).text, "⚠ Alarma · Campamento goblin (Nv 8) · puertas cerradas", "alarm ≥40 text")
	h.ok(not hud.alarm_box.visible, "#alarm box oculto en el estilo nuevo (va el jefe/alarma en hud_skin)")
	h.eq(hud.alarm_name.text, "⚠ Alarma · Campamento goblin (Nv 8) · puertas cerradas", "#alarmn label")
	h.near(hud.alarm_bar.value, 0.5, 1e-9, "alarm bar width = alarm %")
	w.camps[0].alarm = 100.0
	h.eq(Hud.alarm_info(w).text, "⚠ Alarma · Campamento goblin (Nv 8) · ¡el rey ha salido!", "alarm 100 text")
	h.eq(Hud.alarm_info(w).hot, true, "alarm ≥60 → .hot")
	w.camps[0].alarm = 20.0
	h.eq(Hud.alarm_info(w).text, "⚠ Alarma · Campamento goblin (Nv 8)", "alarm <40 no suffix")
	P.pos = Vector3(330 + 85, 0, 300)
	h.eq(Hud.alarm_info(w), null, "camp ≥80 m away → no alarm bar")
	ui.refresh(w, "", DT)
	h.ok(not hud.alarm_box.visible, "#alarm hidden")

	# ---- boss bar
	w.camps = []
	w.village = null
	P.pos = Vector3(0, 2.35, 8)
	var alfa = Mobs.mk_mob(w, "alfa", 0.0, 30.0)
	ui.refresh(w, "", DT)
	h.eq(Hud.boss_info(w).text, "Lobo Alfa", "boss within 34 m shows MOB name")
	h.ok(not hud.boss_box.visible, "#boss box oculto en el estilo nuevo (va en hud_skin)")
	alfa.hp = alfa.max / 2.0
	ui.refresh(w, "", DT)
	h.near(hud.boss_bar.value, 0.5, 1e-9, "boss bar = hp/max")
	alfa.pos = Vector3(0, 0, 8 + 45)
	alfa.hp = alfa.max
	h.eq(Hud.boss_info(w), null, "boss 45 m away at full hp → hidden")
	alfa.hp = alfa.max - 1
	h.eq(Hud.boss_info(w).text, "Lobo Alfa", "boss < 50 m and hurt → shown")
	w.ents.clear()
	var rey = Mobs.mk_mob(w, "gob_rey", 0.0, 20.0, null, {"lvl": 30, "rar": 6})
	h.eq(Hud.boss_info(w), null, "calm king at full hp → hidden")
	rey.angry = 5.0
	h.eq(Hud.boss_info(w).text, "Rey goblin · Nv 30 · " + String(Ref.t("RARS")[6].n), "angry king: '<name> · Nv L · <rareza>'")
	w.ents.clear()

	# ---- hurt vignette, prompt, message, resources, quest tracker
	P.hp = 100.0
	P.hurt_t = 0.5
	h.near(Hud.hurt_alpha(P, 0.0), 0.8, 1e-9, "hurt opacity = hurtT*1.6")
	P.hurt_t = 0.0
	P.hp = 10.0
	h.near(Hud.hurt_alpha(P, 0.0), 0.3, 1e-9, "low hp pulse base .3")
	P.hp = 100.0
	ui.refresh(w, "[E] Talar árbol", DT)
	h.ok(hud.prompt_panel.visible, "#prompt shown")
	h.eq(hud.prompt_label.text, "[E] Talar árbol", "#prompt text")
	ui.refresh(w, "", DT)
	h.ok(not hud.prompt_panel.visible, "#prompt hidden when empty")
	w.msg("Hola")
	ui.refresh(w, "", DT)
	h.eq(hud.msg_label.text, "Hola", "#msg text")
	h.ok(not hud.msg_label.visible, "#msg oculto en el estilo nuevo")
	h.ok(not hud.cross.visible, "#cross oculto en el estilo nuevo")
	h.near(hud.msg_label.modulate.a, 1.0, 1e-9, "#msg opacity 1")
	ui.refresh(w, "", 2.5)
	ui.refresh(w, "", 0.7)
	h.near(hud.msg_label.modulate.a, 0.0, 1e-9, "#msg faded after 2.4 s + .6 s")
	P.inv.madera = 3
	P.inv.piedra = 2
	h.eq(Hud.res_text(P), "Madera 3  Piedra 2", "renderRes: owned items with counts in ITEMS order")
	# la pantalla no lista el inventario: solo avisa de lo conseguido (lo que ya había al cargar no se anuncia)
	for c in hud.res_box.get_children():
		c.free()
	hud.notices.clear()
	hud._inv_owner = 0 # como recién cargado
	ui.refresh(w, "", DT)
	h.eq(hud.res_box.get_child_count(), 0, "no inventory list on screen; existing items are not announced")
	P.inv.madera = 5
	ui.refresh(w, "", DT)
	h.eq(hud.notices.size(), 1, "picking up wood shows one notice")
	h.eq(String(hud.notices.madera.label.text), "+2 Madera (5)", "notice: gained, name and total")
	P.inv.madera = 6
	ui.refresh(w, "", DT)
	h.eq(String(hud.notices.madera.label.text), "+3 Madera (6)", "a second pickup adds to the same notice")
	h.eq(hud.notices.size(), 1, "still one notice")
	P.inv.madera = 3
	ui.refresh(w, "", DT)
	h.eq(String(hud.notices.madera.label.text), "+3 Madera (6)", "spending items shows nothing")
	h.eq(Hud.qt_text(w), "Primeros pasos\nRecoge 10 de madera talando árboles.\n0/10", "#qt text")

	# ---- hotbar / spell line
	P.hand = "arma"
	ui.refresh(w, "", DT)
	h.eq(hud.spell_label.text, "⚔ Katana", "#spell weapon title")
	h.ok(not hud.spell_box.visible, "#spell_box oculto en el estilo nuevo")
	h.eq(hud.spell_small.text, "· Tajo horizontal veloz · potente: corte con embestida · X: báculo (magia)", "#spell weapon sub")
	h.near(hud.hot_box.modulate.a, 0.4, 1e-6, "#hot opacity .4 without staff in hand")
	P.hand = "baculo"
	P.el = 1
	load("res://scripts/sim/grimoire.gd").unlock_all(P) # todos los hechizos y núcleos (grimoire.gd)
	ui.refresh(w, "", DT)
	h.eq(hud.spell_label.text, "Rayo", "#spell staff: nombre del elemento")
	h.eq(hud.spell_small.text, "· clic: Bola de rayo 10 · clic dcho: Descarga del cielo 33 · R: Tormenta eléctrica 100 · F: Escudo arcano 20 · X: arma", "#spell staff sub")
	h.eq(hud._sel_slot(), 1, "slot 2 (rayo) marked on")
	h.eq(hud.slots.size(), 8, "8 casillas de elemento")
	P.hand = "arma"
	# HUD de fantasía oscura (estilo «clásico» en Opciones): minimapa, armas equipadas, misiones, hora y lugar
	hud.set_style("clasico")
	ui.refresh(w, "", DT)
	h.ok(hud.minimap != null and hud.minimap.visible, "minimapa circular arriba a la izquierda")
	var wr: Array = hud.weap_rows.get_children()
	h.ok(wr.size() >= 2, "armas equipadas: principal y secundaria")
	h.eq(String(wr[0].get_meta("item")), String(P.eq.arma), "el arma en la mano va la primera")
	P.hand = "baculo"
	ui.refresh(w, "", DT)
	h.eq(String(hud.weap_rows.get_child(0).get_meta("item")), String(P.eq.baculo), "con el báculo en la mano, el báculo es la principal")
	P.hand = "arma"
	ui.refresh(w, "", DT)
	h.eq(hud.quest_title.text, String(Combat.cur_quest(w).t), "panel de misiones: título de la misión actual")
	h.ok(hud.quest_label.get_parsed_text().contains("%d / %d" % [int(P.q.n), int(Combat.cur_quest(w).n)]), "panel de misiones: progreso de la tarea")
	h.eq(hud.info_time.text, hud.clock.text.substr(0, 5), "placa de hora: HH:MM")
	h.eq(hud.info_place.text, hud.clock_place.text, "placa de hora: el lugar")
	h.near(hud.bars.hp.value, P.hp / P.mhp(), 1e-9, "salud: barra")
	h.eq(hud.bar_txt.hp.text, "%d / %d" % [int(ceil(P.hp)), int(P.mhp())], "salud: actual / máximo")

	# ---- build bar
	Building.toggle_build(w)
	ui.refresh(w, "", DT)
	h.ok(hud.build_panel.visible, "#build shown in build mode")
	var bt: String = hud.build_text(w)
	h.ok(bt.contains("1 Hoguera (5 madera, 3 piedra)"), "renderBuild row 1")
	h.ok(bt.contains(Building.HINT_KEYS), "renderBuild key hints")
	Building.toggle_build(w)
	ui.refresh(w, "", DT)
	h.ok(not hud.build_panel.visible, "#build hidden after B")

	# ---- inventory: open with I, equip, unequip, craft, close with Esc
	h.eq(ui.handle_input(key(KEY_I)), true, "I consumed")
	ui.refresh(w, "", DT)
	h.eq(Interact.ui(w), "inv", "meta ui = inv")
	h.eq(w.ui_open, true, "w.ui_open while inventory open")
	h.ok(ui.inv.visible, "#inv visible")
	h.eq(ui.mouse_free, true, "mouse released while a panel is open")
	h.ok(ui.blocks_game(), "game input blocked while panel open")
	h.ok(btn(ui, "tab_bag").text.begins_with("Inventario"), "pestaña Inventario (la mochila)")
	h.eq(btn(ui, "tab_build").text, "Construcción", "Construcción tab without count")
	P.inv.espada = 1
	ui.refresh(w, "", DT)
	var cell := btn(ui, "cell_espada")
	h.ok(cell != null, "bag cell for espada")
	cell.pressed.emit()
	h.eq(ui.inv.sel, "espada", "click selects the item")
	h.ok(ui.inv.detail_text.contains("Espada larga"), "detail title")
	h.ok(ui.inv.detail_text.contains("Daño 27") and ui.inv.detail_text.contains("Alcance 2.9 m") and ui.inv.detail_text.contains("1.8 golpes/s") and ui.inv.detail_text.contains("Estamina 8"), "weapon chips (WPN espada)")
	h.ok(ui.inv.detail_text.contains("Ahora llevas: Katana"), "'Ahora llevas' line")
	var use := btn(ui, "use_espada")
	h.ok(use != null and use.text == "Equipar", "Equipar button")
	use.pressed.emit()
	h.eq(P.eq.arma, "espada", "Equipar → P.eq.arma")
	h.eq(int(P.inv.espada), 0, "espada left the bag")
	h.eq(int(P.inv.katana), 1, "old katana back to the bag")
	h.eq(w.last_msg(), "Equipado: Espada larga", "equip message")
	var dlab := ui.find_child("v_Daño", true, false) as Label
	h.eq(dlab.text, "27", "stats row Daño follows the weapon")
	btn(ui, "uneq_arma").pressed.emit()
	h.eq(P.eq.arma, null, "Quitar → slot empty")
	h.eq(int(P.inv.espada), 1, "unequipped item back in the bag")
	h.eq((ui.find_child("eqs_arma", true, false).find_child("name", true, false) as Label).text, "Puños", "empty weapon slot shows Puños")
	btn(ui, "fil_mat").pressed.emit()
	h.eq(ui.inv.fil, "mat", "filter Materiales")
	h.ok(btn(ui, "cell_madera") != null and btn(ui, "cell_espada") == null, "filter keeps only materials")
	btn(ui, "tab_craft").pressed.emit()
	h.eq(String(w.get_meta("iv_tab")), "craft", "tab Fabricar")
	h.eq(btn(ui, "craft_0").disabled, true, "poción recipe disabled without materials")
	P.inv.bayas = 3
	P.inv.cristal = 1
	ui.refresh(w, "", DT)
	h.eq(btn(ui, "tab_craft").text, "Fabricar  3", "Fabricar tab count: poción + elixir + flechas (madera+piedra, no station) craftable (okR)")
	h.eq(btn(ui, "craft_0").disabled, false, "poción recipe enabled")
	btn(ui, "craft_0").pressed.emit()
	h.eq(int(P.inv.pocion), 1, "Fabricar → +1 poción")
	h.eq(int(P.inv.bayas), 0, "materials paid")
	btn(ui, "tab_pets").pressed.emit()
	h.eq(btn(ui, "tab_pets").text, "Mascotas  0/1", "Mascotas tab count")
	# pantalla de Equipo: equipo puesto, ficha del objeto con Comparar y Equipar; Misiones y Mapa
	P.inv.espada = 1
	btn(ui, "tab_eq").pressed.emit()
	h.eq(String(w.get_meta("iv_tab")), "eq", "pestaña Equipo")
	h.ok(btn(ui, "eqr_arma") != null and btn(ui, "eqr_botas") != null, "Equipo: una fila por ranura")
	h.ok(ui.inv.find_child("retrato", true, false) != null, "Equipo: retrato del héroe")
	ui.inv.select("espada")
	h.ok(not btn(ui, "eq_compare").disabled, "Comparar disponible con un arma elegida")
	btn(ui, "eq_compare").pressed.emit()
	h.ok(ui.inv.compare, "Comparar activa la comparación")
	var arma_antes = P.eq.arma
	btn(ui, "eq_equip").pressed.emit()
	h.eq(String(P.eq.arma), "espada", "Equipar pone la espada")
	h.eq(int(P.inv.get(String(arma_antes), 0)) >= 1 if arma_antes else true, true, "la de antes vuelve a la mochila")
	h.ok(btn(ui, "eq_equip").disabled, "Equipar se apaga cuando ya la llevas")
	btn(ui, "tab_quest").pressed.emit()
	h.eq(String(w.get_meta("iv_tab")), "quest", "pestaña Misiones")
	btn(ui, "tab_map").pressed.emit()
	h.eq(String(w.get_meta("iv_tab")), "map", "pestaña Mapa")
	btn(ui, "tab_bag").pressed.emit()
	h.eq(ui.handle_input(key(KEY_W)), true, "other keys swallowed while inventory open")
	h.eq(ui.handle_input(key(KEY_ESCAPE)), true, "Esc consumed")
	ui.refresh(w, "", DT)
	h.eq(Interact.ui(w), "", "Esc closes inventory")
	h.eq(w.ui_open, false, "w.ui_open false after close")
	h.ok(not ui.inv.visible, "#inv hidden")
	h.eq(ui.mouse_free, false, "mouse recaptured after close")
	hud.set_style("clasico") # en el HUD nuevo Tab abre el anillo radial (test_hud_new.gd)
	ui.handle_input(key(KEY_TAB))
	h.eq(Interact.ui(w), "inv", "Tab opens inventory")
	ui.handle_input(key(KEY_TAB, true))
	h.eq(Interact.ui(w), "inv", "repeat Tab does not close")
	ui.handle_input(key(KEY_I))
	h.eq(Interact.ui(w), "", "I closes inventory")

	# ---- quest dialog
	Interact.open_quest(w)
	ui.refresh(w, "", DT)
	h.ok(ui.quest.visible, "#quest visible after interact.open_quest")
	var qt: String = ui.quest_text()
	h.ok(qt.contains("«Bienvenida, aprendiz."), "greeting for the first quest")
	h.ok(qt.contains("Primeros pasos") and qt.contains("Progreso: 0/10"), "quest title + progress")
	h.ok(qt.contains("Recompensa: 60 XP · 2 poción de vida"), "reward line")
	h.ok(qt.contains("Misión 1 de 13"), "footer")
	h.ok(not ui.q_done.visible, "Entregar hidden while not done")
	ui.handle_input(key(KEY_E))
	ui.refresh(w, "", DT)
	h.eq(Interact.ui(w), "", "E closes the quest window")
	P.q.n = 10
	P.q.done = true
	Interact.open_quest(w)
	ui.refresh(w, "", DT)
	h.ok(ui.q_done.visible, "Entregar shown when done")
	h.ok(ui.quest_text().contains("¡Lo has conseguido!"), "done greeting")
	ui.q_done.pressed.emit()
	ui.refresh(w, "", DT)
	h.eq(int(P.q.i), 1, "turn in → next quest")
	h.ok(ui.quest_text().contains("Un fuego para el campamento"), "window re-opened on the next quest")
	btn(ui, "qclose").pressed.emit()
	ui.refresh(w, "", DT)
	h.eq(Interact.ui(w), "", "Cerrar closes")

	# ---- admin console
	h.eq(ui.handle_input(key(KEY_QUOTELEFT)), true, "º/` opens the console")
	ui.refresh(w, "", DT)
	h.eq(Interact.ui(w), "adm", "meta ui = adm")
	h.ok(ui.adm.visible and w.ui_open, "#adm visible, ui_open")
	h.ok(ui.adm_log_text().contains("Escribe /help para ver todos los comandos"), "first-open hint in the log")
	h.eq(ui.handle_input(key(KEY_I)), false, "typing keys go to the input field")
	h.eq(Interact.ui(w), "adm", "I does not close the console")
	ui.adm_input.text_submitted.emit("/god")
	h.eq(P.adm.god, true, "/god via the input field")
	h.ok(ui.adm_log_text().contains("> /god") and ui.adm_log_text().contains("Invulnerabilidad activada"), "command echo + output in the log")
	h.eq(ui.adm_input.text, "", "input cleared after Enter")
	h.eq(btn(ui, "cmd_god").text, "Invulnerable: sí", "renderAdmB god button")
	P.hp = 5.0
	btn(ui, "cmd_heal").pressed.emit()
	h.eq(P.hp, P.mhp(), "Curar button runs /heal")
	ui.submit_cmd("level 5")
	h.eq(int(P.lvl), 5, "/level 5")
	h.eq(btn(ui, "cmd_dmg_2").text, "Daño ×1", "dmg button label")
	ui.handle_input(key(KEY_F2))
	ui.refresh(w, "", DT)
	h.eq(Interact.ui(w), "", "F2 closes the console")
	ui.handle_input(key(KEY_F2))
	h.eq(Interact.ui(w), "adm", "F2 opens the console")
	ui.handle_input(key(KEY_ESCAPE))
	h.eq(Interact.ui(w), "", "Esc closes the console")

	# ---- pause / main menu (main_menu.gd inside #start; more in test_menu.gd)
	h.eq(ui.handle_input(key(KEY_ESCAPE)), true, "Esc with no panel → pause")
	ui.refresh(w, "", DT)
	h.eq(w.playing, false, "paused: playing=false")
	h.ok(ui.start.visible, "#start shown")
	h.eq(ui.play_btn.text, "Continuar", "play button says Continuar")
	h.eq(ui.mouse_free, true, "mouse free on the start card")
	h.eq(ui.handle_input(key(KEY_I)), true, "keys swallowed while paused")
	h.eq(Interact.ui(w), "", "I does nothing while paused")
	h.eq(ui.menu.section, "inicio", "pause opens the menu on inicio")
	h.ok(not ui.coop_row.visible, "solo pause: no Crear sala / Unirse")
	# typing in the room-code field (bug: only the name field received keys); it lives in «Unirse»
	ui.menu.show_section("unirse")
	ui.code_input.grab_focus()
	h.ok(ui.code_input.has_focus(), "room-code field focused")
	h.eq(ui.handle_input(key(KEY_1)), false, "digits reach the room-code field")
	h.eq(ui.handle_input(key(KEY_PERIOD)), false, "'.' reaches the room-code field")
	ui.code_input.release_focus()
	ui.menu.show_section("inicio")
	ui.name_input.grab_focus()
	h.eq(ui.handle_input(key(KEY_A)), false, "letters reach the name field")
	ui.name_input.release_focus()
	ui.play_btn.pressed.emit()
	ui.refresh(w, "", DT)
	h.eq(w.playing, true, "Continuar resumes")
	h.ok(not ui.start.visible, "#start hidden")

	# ---- update notice (update_check.gd; not in the reference)
	var UC = load("res://scripts/game/update_check.gd")
	h.eq(UC.parse("godot-v0.1.3"), [0, 1, 3], "parse godot-v tag")
	h.eq(UC.parse("v1.2"), [1, 2, 0], "parse short tag")
	h.eq(UC.parse("godot-vbeta"), [], "bad tag → []")
	h.ok(UC.is_newer("godot-v0.1.10", "0.1.9"), "0.1.10 > 0.1.9 (numeric, not text)")
	h.ok(UC.is_newer("godot-v0.2.0", "0.1.9"), "0.2.0 > 0.1.9")
	h.ok(not UC.is_newer("godot-v0.1.3", "0.1.3"), "same version is not newer")
	h.ok(not UC.is_newer("godot-v0.1.2", "0.1.3"), "older release is not newer")
	var body := JSON.stringify({"tag_name": "godot-v0.2.0", "html_url": "https://github.com/x/y/releases/tag/godot-v0.2.0", "draft": false, "prerelease": false})
	h.eq(UC.check_response(body, "0.1.3"), {"version": "0.2.0", "url": "https://github.com/x/y/releases/tag/godot-v0.2.0"}, "newer release → version + page")
	h.eq(UC.check_response(body, "0.2.0"), {}, "up to date → no notice")
	h.eq(UC.check_response(JSON.stringify({"tag_name": "v9.0", "html_url": "u"}), "0.1.3"), {}, "non-Godot tag ignored")
	h.eq(UC.check_response("not json", "0.1.3"), {}, "bad body ignored")
	h.ok(UC.parse(UC.current_version()).size() == 3, "project has application/config/version")
	h.ok(not ui.update_row.visible, "no update notice by default")
	h.ok(ui.menu.is_ancestor_of(ui.update_row) and ui.menu.is_ancestor_of(ui.version_label), "version + update banner are on the menu")
	h.eq(ui.version_label.text, "v" + UC.current_version(), "start card shows the version")
	ui.show_update("0.2.0", "https://example.invalid/r")
	h.ok(ui.update_row.visible, "update notice shown")
	h.ok(ui.update_label.text.begins_with("Nueva versión disponible: v0.2.0"), "notice text")
	h.eq(ui.update_url, "https://example.invalid/r", "Descargar opens the release page")
	h.ok(ui.update_popup != null and ui.update_popup.ok_button_text == "Descargar", "big update popup built (Descargar / Más tarde)")
	h.ok(ui.update_popup.dialog_text.contains("v0.2.0"), "popup names the new version")
	h.eq(ui.updater, null, "no network check in headless runs")

	# ---- icons rasterise (texture exists; how it looks is not checked)
	h.ok(Kit.ico("katana") != null, "SVG icon rasterised (katana)")
	h.ok(Kit.ico_s("sword", "#ffffff1c") != null, "SVG icon with #rrggbbaa colour")

	ui.get_parent().remove_child(ui)
	ui.free()
	Kit.clear_cache()
	h.finished = true
