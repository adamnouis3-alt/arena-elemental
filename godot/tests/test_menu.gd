## Main menu (main_menu.gd inside ui_root's `start`), settings (settings.gd), news (menu_news.gd), mailbox
## (menu_mail.gd) and the Play cinematic (menu_cinematic.gd). Headless: only node state, strings and files are
## checked. How it looks (backdrop shader, hover/fade tweens) is NOT verifiable here: tools/shot_menu.gd captures it.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const UiRoot := preload("res://scripts/game/ui_root.gd")
const MainMenu := preload("res://scripts/game/main_menu.gd")
const MenuEmblem := preload("res://scripts/game/menu_emblem.gd")
const Settings := preload("res://scripts/game/settings.gd")
const UpdateCheck := preload("res://scripts/game/update_check.gd")

const DT := 0.016
const CFG_TEST := "user://ajustes-test.cfg"
const MAIL_STATE_TEST := "user://correo-test.cfg"
const MenuNews := preload("res://scripts/game/menu_news.gd")
const MenuMail := preload("res://scripts/game/menu_mail.gd")
const St := preload("res://scripts/game/menu_style.gd")

const FAKE_COOP := """extends RefCounted
var name := ""
var friendly_fire := false
var net_msg := ""
var welcomed := false
var hosted := 0
var net = {"code": "192.168.1.5:24680", "conns": {}}
var _role := "solo"
func role() -> String:
	return _role
func host_room() -> int:
	hosted += 1
	_role = "host"
	return OK
func room_hud() -> String:
	return "Sala " + String(net.code) if _role == "host" else ""
"""
const FAKE_MAIN := """extends RefCounted
var coop = null
var world = null
var saves_enabled := false
"""


func key(k: int, echo := false) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = true
	e.echo = echo
	return e


func _script(src: String) -> GDScript:
	var s := GDScript.new()
	s.source_code = src
	s.reload()
	return s


func run(h) -> void:
	settings_tests(h)
	apply_tests(h)
	var w = World.new()
	w.spawning = false
	var ui = UiRoot.new()
	h.tree.root.add_child(ui)
	ui.setup(null, false)
	ui.w = w
	ui.saved.list = []
	structure_tests(h, ui)
	look_tests(h, ui)
	section_tests(h, ui, w)
	ready_tests(h, ui, w)
	create_tests(h, ui, w)
	pause_tests(h, ui, w)
	typing_tests(h, ui, w)
	ui_settings_tests(h, ui)
	news_mail_tests(h, ui)
	cinematic_tests(h, ui, w)
	var cred = ui.find_child("credits", true, false)
	h.ok(cred != null and String(cred.text).contains("Godot") and not String(cred.text).contains("OpenStreetMap"), "home section shows the credits line (no castle data credit since the castle was removed)")
	ui.main = null
	ui.lan.stop_announcing()
	ui.get_parent().remove_child(ui)
	ui.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://ajustes-headless.cfg"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://salas-headless.json"))
	h.finished = true


func structure_tests(h, ui) -> void:
	var m = ui.menu
	h.ok(m != null and m.get_script() == MainMenu, "main_menu.gd instance")
	h.ok(m.get_parent() == ui.start, "menu fills the start ColorRect (start.visible still toggles it)")
	h.ok(ui.start.material is ShaderMaterial, "vignette shader kept on start")
	h.ok(m.emblem != null and m.emblem.get_script() == MenuEmblem, "animated emblem in the menu")
	h.eq(ui.emblem, m.emblem, "ui.emblem = menu emblem")
	h.eq(ui.play_btn.text, "Jugar", "Jugar")
	h.eq(m.nav.crear.text, "Crear sala", "Crear sala")
	h.eq(m.nav.unirse.text, "Unirse a una partida", "Unirse a una partida")
	h.eq(m.nav.opciones.text, "Opciones", "Opciones")
	h.eq(m.nav.salir.text, "Salir", "Salir")
	h.eq(ui.name_input.placeholder_text, "Tu nombre", "name field kept")
	h.eq(ui.version_label.text, "v" + UpdateCheck.current_version(), "version label")
	h.ok(not ui.update_row.visible, "no update banner by default")
	ui.show_update("9.9.9", "https://example.invalid/r")
	h.ok(ui.update_row.visible and ui.update_label.text.begins_with("Nueva versión disponible: v9.9.9"), "update banner")
	ui.update_row.visible = false
	h.eq(m.SECTIONS, ["inicio", "inicio_guia", "crear", "unirse", "opciones", "noticia", "correo"], "content sections")
	h.eq(m.nav.continuar.text, "Continuar partida", "Continuar partida")
	h.ok(m.news != null and m.news.get_script() == MenuNews, "news panel (left)")
	h.ok(m.mail != null and m.mail.get_script() == MenuMail, "mail panel (right)")
	for k in ["guia", "amigos", "campana", "ajustes"]:
		h.ok(m.quick_btns.has(k), "quick access: " + k)
	h.ok(m.profile != null and m.name_input.get_parent() == m.profile, "name field in the profile plate")
	for s in m.SECTIONS:
		h.ok(m.panels.has(s) and m.pages.has(s), "section %s built" % s)
	h.eq(ui.join_box, m.pages.unirse, "join_box = the Unirse section")
	h.ok(ui.code_input != null and ui.room_name_input != null and ui.lan_list != null and ui.saved_list != null, "join widgets exposed with their old names")
	h.ok(_texts(m.pages.unirse).contains("Partidas públicas"), "Unirse section titled Partidas públicas")
	h.ok(_texts(m.pages.unirse).contains("la lista pública por Internet necesitará un servidor"), "honest note about Internet listing")
	h.ok(m.find_child("gallery", true, false) == null, "no screenshot gallery any more")
	h.ok(m.pages.inicio_guia.find_child("how_to", true, false) != null, "how-to-play text in the guide section")
	h.ok(m.cinematic_enabled == false, "no cinematic in headless runs")
	var labels := _texts(m.pages.opciones)
	for t in ["Gráficos", "Controles", "Sonido", "Calidad", "Sombras", "Escala de resolución", "Antialiasing (MSAA)", "Resplandor",
			"Distancia de visión", "Pantalla completa", "Límite de FPS", "Campo de visión", "Mostrar FPS",
			"Sensibilidad del ratón", "Invertir eje Y", "Volumen general"]:
		h.ok(labels.contains(t) or _button_texts(m.pages.opciones).has(t), "Opciones has '%s'" % t)
	h.ok(labels.contains("Consola de administrador") and labels.contains("Esquivar"), "read-only key list")


## Presentation contract (the look itself is not checkable headless): states and structure only.
func look_tests(h, ui) -> void:
	var m = ui.menu
	h.ok(m.get_child(0).name == "menu_backdrop", "animated backdrop behind the menu")
	h.ok((m.backdrop.rect.material as ShaderMaterial).shader.code.contains("eye_k"), "backdrop shader with the dragon eyes")
	# suelo encantado en 3D (menu_stage.gd): altar, menhires, cristales y hierba en su propio mundo 3D
	var st = m.backdrop.stage
	h.ok(st != null and st.vp.own_world_3d and st.vp.transparent_bg, "3D ground in its own transparent SubViewport")
	h.ok(st.root3d.get_node_or_null("altar") != null and st.root3d.get_node_or_null("hierba") != null, "altar and grass in the 3D ground")
	h.eq(st.root3d.find_children("menhir_*", "", false, false).size(), 8, "eight standing stones")
	h.eq(st.crystals.size(), 6, "six floating crystals")
	var nt := true
	for gi in st.root3d.find_children("*", "GeometryInstance3D", true, false):
		nt = nt and gi.has_meta("no_toon")
	h.ok(nt, "the style converter leaves the menu ground alone (no_toon)")
	m.backdrop.circle_at = Vector2(0.5, 0.9)
	h.near(st.target_y, 0.9, 1e-6, "circle position reaches the 3D camera")
	m.backdrop.set_param("dive", 0.5)
	h.near(m.backdrop.get_param("dive"), 0.5, 1e-6, "dive goes to the 3D ground")
	m.backdrop.set_param("circle_k", 2.0)
	h.near(st.glow, 2.0, 1e-6, "circle_k drives the altar glow")
	m.reset_after_cinematic()
	h.near(st.dive, 0.0, 1e-6, "dive reset after the cinematic")
	h.near(st.glow, 1.0, 1e-6, "glow reset after the cinematic")
	h.ok((m.backdrop.rect.material as ShaderMaterial).shader.code.contains("uniform vec2 look"), "dragon pupils follow the mouse (look)")
	h.ok(m.theme is Theme, "menu-wide Theme for fields, lists, sliders and toggles")
	var keys = m.find_child("keys", true, false)
	h.ok(keys != null and keys.get_child_count() == m.KEYS.size(), "controls table: one row per KEYS entry")
	m.show_section("opciones")
	h.ok(m.nav.opciones.selected and not m.nav.crear.selected, "selected nav button = current section")
	h.ok(m.panels.opciones.visible and not m.panels.inicio.visible, "section visibility switches at once (tween is cosmetic)")
	h.ok(m._margin.visible and not m.center_col.visible and not m.news.visible, "a section opens the centre panel over the home")
	m.show_section("inicio")
	h.ok(not m.nav.opciones.selected, "accent bar cleared on inicio")
	h.ok(not m._margin.visible and m.center_col.visible, "home: logo and buttons back")
	m.room_box.visible = true
	h.ok(m.find_child("room_card", true, false).visible, "room card follows room_box")
	m.room_box.visible = false
	h.ok(not m.find_child("room_card", true, false).visible, "…and hides with it")
	var r := HBoxContainer.new() # what ui_root._row builds
	var l := Label.new()
	l.custom_minimum_size.x = 330
	r.add_child(l)
	var b := Button.new()
	b.text = "Unirse"
	r.add_child(b)
	ui.lan_list.add_child(r)
	h.eq(l.size_flags_horizontal, Control.SIZE_EXPAND_FILL, "room row name stretches (buttons aligned right)")
	ui.lan_list.remove_child(r)
	r.free()
	ui.start.visible = true
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_DPAD_DOWN
	pad.pressed = true
	m._input(pad)
	h.ok(m.pad_mode and m.play_btn.focus_mode == Control.FOCUS_ALL, "controller input makes the nav focusable")
	h.ok(m.play_btn.has_focus(), "…and focuses Jugar (visible focus ring)")
	m.play_btn.release_focus()
	m.pad_mode = false
	for k in m.nav:
		m.nav[k].focus_mode = Control.FOCUS_NONE
	ui.start.visible = false


func section_tests(h, ui, w) -> void:
	var m = ui.menu
	ui.start.visible = true
	ui.started = false # first launch (headless setup() starts "already playing")
	h.eq(m.section, "inicio", "starts on inicio")
	h.ok(m.panels.inicio.visible and not m.panels.crear.visible, "only inicio visible")
	m.nav.crear.pressed.emit()
	h.eq(m.section, "crear", "Crear sala → crear section")
	h.ok(m.panels.crear.visible and not m.panels.inicio.visible, "crear panel shown, inicio hidden")
	m.nav.opciones.pressed.emit()
	h.eq(m.section, "opciones", "Opciones → opciones section")
	m.show_opt_tab("controles")
	h.ok(m.opt_pages.controles.visible and not m.opt_pages.graficos.visible, "Controles tab")
	m.show_opt_tab("sonido")
	h.ok(m.opt_pages.sonido.visible and not m.opt_pages.controles.visible, "Sonido tab")
	m.show_opt_tab("graficos")
	m.nav.unirse.pressed.emit()
	h.eq(m.section, "unirse", "Unirse a una partida → unirse section")
	h.ok(ui.join_box.visible, "join_box visible")
	h.eq(ui.handle_input(key(KEY_ESCAPE)), true, "Esc consumed in the menu")
	h.eq(m.section, "inicio", "Esc goes back to inicio")
	h.ok(not ui.join_box.visible, "join_box hidden after Esc")
	h.ok(not ui.lan.listening, "leaving Unirse stops LAN listening")
	h.eq(ui.handle_input(key(KEY_ESCAPE)), true, "Esc on inicio before playing: consumed")
	h.ok(ui.start.visible, "…and the menu stays (nothing to resume)")
	ui.show_join(true)
	h.eq(m.section, "unirse", "show_join(true) opens the section")
	ui.show_join(false)
	h.eq(m.section, "inicio", "show_join(false) closes it")


func ready_tests(h, ui, w) -> void:
	var m = ui.menu
	w.generated = false
	ui.refresh(w, "", DT)
	h.ok(not ui.play_btn.disabled, "Jugar stays enabled while the world loads (the cinematic waits for the load)")
	ui.play_btn.pressed.emit()
	h.ok(ui.start.visible and not w.playing, "…but without the cinematic it does not start an unloaded world")
	h.ok(m.host_btn.disabled, "Crear sala disabled while the world loads")
	h.eq(ui.load_label.text, "Cargando el mundo…", "loading label")
	h.eq(w.playing, false, "menu keeps the sim paused")
	w.generated = true
	ui.refresh(w, "", DT)
	h.ok(not ui.play_btn.disabled and not m.host_btn.disabled, "enabled once generated")
	h.ok(not m.spinner.visible, "loading spinner hidden once loaded")
	h.eq(ui.load_label.text, "", "loading label cleared")


func create_tests(h, ui, w) -> void:
	var m = ui.menu
	h.eq(ui.friendly_fire, false, "friendly_fire off by default")
	m.ff_check.button_pressed = true
	h.eq(ui.friendly_fire, true, "Daño entre amigos toggle sets ui.friendly_fire")
	m.ff_check.button_pressed = false
	h.eq(ui.friendly_fire, false, "…and clears it")
	ui.host_room()
	h.eq(ui.net_label.text, "Cargando el mundo…", "Crear sala without a world")
	# with a fake coop/main
	var fm = _script(FAKE_MAIN).new()
	var fc = _script(FAKE_COOP).new()
	fm.coop = fc
	fm.world = w
	ui.main = fm
	m.ff_check.button_pressed = true
	m.nav.crear.pressed.emit()
	m.host_btn.pressed.emit()
	h.eq(fc.hosted, 1, "Crear sala calls coop.host_room()")
	h.eq(fc.friendly_fire, true, "friendly_fire copied to coop before hosting")
	h.ok(m.room_box.visible and not m.host_btn.visible, "room code shown after creating")
	h.eq(m.room_code_label.text, "192.168.1.5:24680", "room code = coop.net.code")
	h.ok(m.ff_check.disabled, "friendly fire locked once the room exists")
	h.ok(ui.start.visible, "menu stays so the code can be copied")
	m.copy_btn.pressed.emit()
	h.eq(m.copy_btn.text, "¡Copiado!", "Copiar feedback")
	var enter := m.find_child("enter_world", true, false) as Button
	h.ok(enter != null, "Entrar al mundo button")
	enter.pressed.emit()
	h.ok(not ui.start.visible and w.playing, "Entrar al mundo starts the game")
	ui.handle_input(key(KEY_ESCAPE))
	h.ok(ui.start.visible, "host pause")
	h.ok(ui.coop_row.visible and m.nav.crear.visible and m.nav.crear.text == "Tu sala", "host pause shows «Tu sala»")
	h.ok(not m.nav.unirse.visible, "no Unirse while paused")
	ui.start_game()
	ui.lan.stop_announcing()
	ui.main = null
	m.hosting = false
	m.room_box.visible = false
	m.host_btn.visible = true
	m.ff_check.disabled = false
	m.ff_check.button_pressed = false


func pause_tests(h, ui, w) -> void:
	var m = ui.menu
	ui.start_game()
	h.ok(not ui.start.visible and w.playing, "playing")
	h.eq(ui.handle_input(key(KEY_ESCAPE)), true, "Esc pauses")
	ui.refresh(w, "", DT)
	h.ok(ui.start.visible and not w.playing, "pause shows the menu")
	h.eq(ui.play_btn.text, "Continuar", "Jugar → Continuar on pause")
	h.ok(not ui.coop_row.visible, "co-op buttons hidden when paused solo")
	h.ok(m.nav.opciones.visible and m.nav.salir.visible, "Opciones / Salir on pause")
	m.nav.opciones.pressed.emit()
	ui.handle_input(key(KEY_ESCAPE))
	h.eq(m.section, "inicio", "Esc in Opciones → inicio")
	h.ok(ui.start.visible, "still paused")
	ui.handle_input(key(KEY_ESCAPE))
	h.ok(not ui.start.visible and w.playing, "Esc on inicio resumes")
	ui.handle_input(key(KEY_ESCAPE))
	ui.play_btn.pressed.emit()
	h.ok(not ui.start.visible and w.playing, "Continuar resumes")


func typing_tests(h, ui, w) -> void:
	var m = ui.menu
	ui.handle_input(key(KEY_ESCAPE)) # pause
	m.show_section("unirse")
	ui.code_input.grab_focus()
	h.ok(ui.focused_line_edit() == ui.code_input, "focused_line_edit finds the room code field")
	h.eq(ui.handle_input(key(KEY_A)), false, "letters reach the room-code field")
	h.eq(ui.handle_input(key(KEY_PERIOD)), false, "'.' reaches the room-code field")
	h.eq(ui.handle_input(key(KEY_I)), false, "I (inventory key) reaches the field too")
	h.eq(ui.handle_input(key(KEY_ESCAPE)), true, "Esc in a field is consumed")
	h.ok(not ui.code_input.has_focus(), "…and leaves the field")
	h.eq(m.section, "unirse", "…without leaving the section")
	ui.room_name_input.grab_focus()
	h.eq(ui.handle_input(key(KEY_W)), false, "typing reaches the room-name field")
	ui.room_name_input.release_focus()
	h.eq(ui.handle_input(key(KEY_W)), true, "without a focused field keys are swallowed")
	ui.start_game()


func settings_tests(h) -> void:
	var d := Settings.defaults()
	h.eq(String(d.quality), "alta", "default quality Alta")
	h.eq(Settings.detect_quality(d), "alta", "defaults match the Alta preset")
	h.eq(Settings.preset("baja"), {"shadows": 0, "render_scale": 0.75, "msaa": 0, "glow": false, "view_dist": 0.6}, "Baja preset")
	h.eq(Settings.preset("media"), {"shadows": 1, "render_scale": 0.9, "msaa": 0, "glow": false, "view_dist": 0.8}, "Media preset")
	h.eq(Settings.preset("alta"), {"shadows": 2, "render_scale": 1.0, "msaa": 1, "glow": true, "view_dist": 1.0}, "Alta preset")
	h.eq(Settings.preset("ultra"), {"shadows": 3, "render_scale": 1.0, "msaa": 2, "glow": true, "view_dist": 1.25}, "Ultra preset")
	h.eq(Settings.preset("nope"), {}, "unknown preset")
	var u := Settings.with_quality(Settings.defaults(), "ultra")
	h.eq(Settings.shadow_atlas(u), 8192, "Ultra shadow atlas 8192")
	h.eq(Settings.msaa_mode(u), Viewport.MSAA_4X, "Ultra MSAA 4x")
	h.near(Settings.cam_far(u), 1125.0, 1e-6, "Ultra view distance → camera far 1125")
	var b := Settings.with_quality(Settings.defaults(), "baja")
	h.eq(Settings.shadow_atlas(b), 0, "Baja: no shadows")
	h.eq(Settings.msaa_mode(b), Viewport.MSAA_DISABLED, "Baja: no MSAA")
	h.near(Settings.cam_far(b), 540.0, 1e-6, "Baja far 540")
	h.eq(Settings.shadow_atlas(Settings.with_quality(Settings.defaults(), "media")), 2048, "Media atlas 2048")
	b.glow = true
	h.eq(Settings.detect_quality(b), Settings.CUSTOM, "edited preset → personalizada")
	var bad := Settings.sanitize({"render_scale": 7.0, "msaa": 9, "fov": 10, "max_fps": 77, "volume": "x", "quality": "épica", "mouse_sens": 0.0, "glow": "si"})
	h.near(float(bad.render_scale), 1.0, 1e-9, "render scale clamped")
	h.eq(int(bad.msaa), 3, "msaa clamped")
	h.near(float(bad.fov), 50.0, 1e-9, "fov clamped")
	h.eq(int(bad.max_fps), 0, "unknown FPS cap → no cap")
	h.near(float(bad.volume), 1.0, 1e-9, "bad type → default")
	h.near(float(bad.mouse_sens), 0.2, 1e-9, "sensitivity clamped")
	h.eq(bad.glow, true, "bad bool → default")
	h.eq(String(bad.quality), Settings.detect_quality(bad), "unknown quality re-detected")
	# round trip
	var s := Settings.with_quality(Settings.defaults(), "media")
	s.fullscreen = true
	s.vsync = false
	s.max_fps = 144
	s.fov = 75.0
	s.show_fps = true
	s.mouse_sens = 1.75
	s.invert_y = true
	s.volume = 0.4
	h.ok(Settings.save_to(s, CFG_TEST), "settings saved")
	var cf := ConfigFile.new()
	h.eq(cf.load(CFG_TEST), OK, "file is a ConfigFile")
	h.eq(cf.get_value("controles", "invert_y"), true, "sections graficos/controles/sonido")
	h.near(float(cf.get_value("sonido", "volume")), 0.4, 1e-9, "sonido/volume")
	var l := Settings.load_from(CFG_TEST)
	h.eq(l, s, "load = what was saved")
	var f := FileAccess.open(CFG_TEST, FileAccess.WRITE)
	f.store_string("[[[roto")
	f = null
	h.eq(Settings.load_from(CFG_TEST), Settings.defaults(), "corrupt file → defaults")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG_TEST))
	h.eq(Settings.load_from(CFG_TEST), Settings.defaults(), "missing file → defaults")
	# derived values
	var wv := Settings.window_values(s)
	h.eq(int(wv.mode), DisplayServer.WINDOW_MODE_FULLSCREEN, "fullscreen → window mode")
	h.eq(int(wv.vsync), DisplayServer.VSYNC_DISABLED, "vsync off")
	h.eq(int(wv.max_fps), 144, "FPS cap")
	h.eq(Settings.mouse_scale(s), Vector2(1.75, -1.75), "mouse scale with inverted Y")
	h.eq(Settings.mouse_scale(Settings.defaults()), Vector2(1, 1), "default mouse scale")
	h.near(Settings.volume_db(1.0), 0.0, 1e-6, "volume 1 → 0 dB")
	h.near(Settings.volume_db(0.5), linear_to_db(0.5), 1e-6, "volume .5 → -6 dB")
	h.near(Settings.volume_db(0.0), -80.0, 1e-6, "volume 0 → silent")


func apply_tests(h) -> void:
	var vp := SubViewport.new()
	var sun := DirectionalLight3D.new()
	var env := Environment.new()
	var cam := Camera3D.new()
	Settings.apply_graphics(Settings.with_quality(Settings.defaults(), "ultra"), vp, sun, env, cam, false)
	h.near(vp.scaling_3d_scale, 1.0, 1e-6, "Ultra render scale 1")
	h.eq(vp.msaa_3d, Viewport.MSAA_4X, "Ultra MSAA 4x applied")
	h.eq(sun.shadow_enabled, true, "Ultra shadows on")
	h.eq(env.glow_enabled, true, "Ultra glow on")
	h.near(cam.far, 1125.0, 1e-3, "Ultra camera far")
	Settings.apply_graphics(Settings.with_quality(Settings.defaults(), "baja"), vp, sun, env, cam, false)
	h.near(vp.scaling_3d_scale, 0.75, 1e-6, "Baja render scale .75")
	h.eq(vp.msaa_3d, Viewport.MSAA_DISABLED, "Baja MSAA off")
	h.eq(sun.shadow_enabled, false, "Baja shadows off")
	h.eq(env.glow_enabled, false, "Baja glow off")
	h.near(cam.far, 540.0, 1e-3, "Baja camera far")
	Settings.apply_graphics(Settings.defaults(), null, null, null, null, false) # nulls are skipped
	h.ok(true, "apply with null nodes does not crash")
	vp.free()
	sun.free()
	cam.free()
	var old_db := AudioServer.get_bus_volume_db(0)
	var old_mute := AudioServer.is_bus_mute(0)
	var s := Settings.defaults()
	s.volume = 0.5
	Settings.apply_audio(s)
	h.near(AudioServer.get_bus_volume_db(0), linear_to_db(0.5), 1e-3, "master bus volume")
	s.volume = 0.0
	Settings.apply_audio(s)
	h.ok(AudioServer.is_bus_mute(0), "volume 0 mutes the master bus")
	AudioServer.set_bus_volume_db(0, old_db)
	AudioServer.set_bus_mute(0, old_mute)
	s.max_fps = 60
	Settings.apply_window(s, false)
	h.eq(Engine.max_fps, 60, "FPS cap applied (window untouched headless)")
	Engine.max_fps = 0


func ui_settings_tests(h, ui) -> void:
	var m = ui.menu
	h.eq(ui.settings_path, "user://ajustes-headless.cfg", "headless runs never touch the player's ajustes.cfg")
	ui.set_setting("quality", "baja")
	h.near(float(ui.settings.render_scale), 0.75, 1e-9, "preset Baja → render scale")
	h.eq(int(ui.settings.shadows), 0, "preset Baja → no shadows")
	h.eq((m.opt_ctrls.quality as OptionButton).selected, 0, "quality control shows Baja")
	h.near((m.opt_ctrls.render_scale as HSlider).value, 75.0, 1e-6, "render-scale slider follows the preset")
	h.eq((m.opt_ctrls.shadows as OptionButton).selected, 0, "shadows control follows the preset")
	h.eq(Settings.load_from(ui.settings_path).quality, "baja", "saved to the settings file")
	ui.set_setting("glow", true)
	h.eq(String(ui.settings.quality), Settings.CUSTOM, "changing one value → personalizada")
	h.eq((m.opt_ctrls.quality as OptionButton).selected, 4, "quality control shows Personalizada")
	(m.opt_ctrls.quality as OptionButton).item_selected.emit(3)
	h.eq(String(ui.settings.quality), "ultra", "picking Ultra in the control")
	(m.opt_ctrls.mouse_sens as HSlider).value = 150
	h.near(float(ui.settings.mouse_sens), 1.5, 1e-9, "sensitivity slider (150 %) → 1.5")
	(m.opt_ctrls.invert_y as CheckButton).button_pressed = true
	h.eq(ui.settings.invert_y, true, "Invertir eje Y")
	(m.opt_ctrls.fov as HSlider).value = 80
	h.near(float(ui.settings.fov), 80.0, 1e-9, "FOV slider")
	(m.opt_ctrls.volume as HSlider).value = 30
	h.near(float(ui.settings.volume), 0.3, 1e-9, "volume slider")
	(m.opt_ctrls.max_fps as OptionButton).item_selected.emit(2)
	h.eq(int(ui.settings.max_fps), 60, "FPS cap option 60")
	h.eq(Engine.max_fps, 60, "FPS cap applied")
	(m.opt_ctrls.show_fps as CheckButton).button_pressed = true
	h.ok(ui.fps_label.visible, "Mostrar FPS shows the counter")
	ui.refresh(ui.w, "", 1.0)
	h.ok(ui.fps_label.text.ends_with("FPS"), "FPS label text")
	# el estilo gráfico clásico se quitó: no hay opción y un ajuste antiguo «clasico» vuelve al normal
	h.ok(not m.opt_ctrls.has("estilo") and m.find_child("estilo_ayuda", true, false) == null, "no graphics style option any more")
	var old := Settings.defaults()
	old.estilo = "clasico"
	h.eq(String(Settings.sanitize(old).estilo), "anime", "an old «clasico» setting loads as the normal style")
	var loaded := Settings.load_from(ui.settings_path)
	h.eq(loaded, ui.settings, "every change is saved")
	ui.reset_settings()
	h.eq(ui.settings, Settings.defaults(), "Restablecer → defaults")
	h.ok(not ui.fps_label.visible, "FPS hidden again")
	h.eq(Engine.max_fps, 0, "FPS cap cleared")
	h.eq((m.opt_ctrls.quality as OptionButton).selected, 2, "controls back to Alta")
	AudioServer.set_bus_volume_db(0, 0.0)
	AudioServer.set_bus_mute(0, false)


func news_mail_tests(h, ui) -> void:
	var m = ui.menu
	# noticias: del JSON, más recientes primero; destacadas en el carrusel, el resto en filas
	var nw = m.news
	h.ok(nw.load_entries(MenuNews.PATH) >= 4, "news read from data/menu/noticias.json")
	h.ok(nw.featured.size() >= 2 and nw.dots.get_child_count() == nw.featured.size(), "featured carousel with one dot each")
	h.ok(nw.rows.get_child_count() >= 1 and nw.rows.get_child_count() <= MenuNews.MAX_ROWS, "other news as rows")
	var fechas: Array = nw.entries.map(func(e): return String(e.fecha))
	var sorted := fechas.duplicate()
	sorted.sort()
	sorted.reverse()
	h.eq(fechas, sorted, "newest first")
	nw.show_featured(1)
	h.eq(nw.feat_title.text, String(nw.featured[1].titulo), "dot → featured 2")
	nw.show_featured(nw.featured.size())
	h.eq(nw.feat_idx, 0, "carousel wraps around")
	var tests: Array = nw.entries.filter(func(e): return bool(e.get("prueba", false)))
	h.ok(not tests.is_empty() and String(tests[0].tipo) == "evento", "the only event is a test entry (no invented events)")
	m.open_news(nw.entries[0])
	h.eq(m.section, "noticia", "a news item opens its page")
	h.ok(_texts(m.pages.noticia).contains(String(nw.entries[0].titulo)), "…with its title")
	m.show_section("inicio")
	h.eq(nw.load_entries("res://no-existe.json"), 0, "missing file: empty panel, no error")
	nw.load_entries(MenuNews.PATH)
	# correo: categorías, sin leer, reclamar (los de prueba no entregan nada)
	var ml = m.mail
	DirAccess.remove_absolute(ProjectSettings.globalize_path(MAIL_STATE_TEST))
	h.ok(ml.load_entries(MenuMail.PATH, MAIL_STATE_TEST) >= 4, "mail read from data/menu/correo.json")
	h.ok(ml.entries.all(func(e): return bool(e.get("prueba", false))), "every message is marked as test data")
	var all_unread: int = ml.unread()
	h.eq(all_unread, ml.entries.size(), "all unread at first")
	h.ok(ml.tabs.recibidos.text.begins_with("Recibidos (") , "tab shows its unread count")
	ml.show_cat("recompensas")
	var rw: Dictionary = ml.in_cat("recompensas")[0]
	h.ok(ml.has_reward(rw) and ml.can_claim(rw), "reward message can be claimed")
	m.open_mail(rw)
	h.eq(m.section, "correo", "opening a message shows the mailbox page")
	h.ok(ml.is_read(String(rw.id)) and ml.unread() == all_unread - 1, "opened → read")
	var P = ui.w.P
	var before: Dictionary = P.inv.duplicate(true) if P.get("inv") != null else {}
	var res: String = ml.claim(rw, ui.w)
	h.ok(res.contains("prueba"), "test reward: says it is test data")
	h.ok(not ml.can_claim(rw) and ml.is_claimed(String(rw.id)), "…and is marked claimed")
	if P.get("inv") != null:
		h.eq(P.inv, before, "test reward gives nothing")
	var cfg := ConfigFile.new()
	h.eq(cfg.load(MAIL_STATE_TEST), OK, "read / claimed saved")
	h.ok(bool(cfg.get_value("reclamado", String(rw.id), false)), "claimed in the cfg")
	ml.load_entries(MenuMail.PATH, MAIL_STATE_TEST)
	h.ok(ml.is_read(String(rw.id)) and not ml.can_claim(rw), "state survives a reload")
	m.show_section("inicio")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(MAIL_STATE_TEST))
	ml.load_entries(MenuMail.PATH)
	h.eq(St.rel_date("2026-12-09", "2026-12-09"), "Hoy", "Hoy")
	h.eq(St.rel_date("2026-12-08", "2026-12-09"), "Ayer", "Ayer")
	h.eq(St.rel_date("2026-12-06", "2026-12-09"), "Hace 3 d", "Hace 3 d")
	h.eq(St.rel_date("2026-11-01", "2026-12-09"), "01/11/2026", "older: the date")


## La cinemática con una carga simulada: espera a que termine, no entra antes de MIN_TIME y entra sola después.
func cinematic_tests(h, ui, w) -> void:
	var m = ui.menu
	w.generated = false
	w.playing = false
	ui.start.visible = true
	m.set_paused(false, false) # portada (no la pausa)
	m.cinematic_enabled = true
	m.play_pressed()
	var c = m.cine
	h.ok(c != null and c.get_parent() == ui, "Jugar starts the cinematic (its veil lives outside `start`)")
	c._process(5.0)
	h.ok(ui.start.visible and c.progress < 1.0, "still loading: keeps waiting (no fake progress)")
	c._process(5.0)
	h.ok(ui.start.visible, "past MIN_TIME but not loaded: still waiting")
	h.ok(c.status.text.begins_with("Entrando en el mundo"), "real loading status shown")
	w.generated = true
	c._process(0.1)
	h.ok(not ui.start.visible and w.playing, "load done → enters the world")
	h.eq(m.emblem.modulate.a, 1.0, "menu reset for the pause menu")
	c.free()
	m.cine = null
	m.cinematic_enabled = false
	ui.pause()


func _texts(n: Node) -> String:
	var out := []
	for l in n.find_children("*", "Label", true, false):
		out.append((l as Label).text)
	return "\n".join(PackedStringArray(out))


func _button_texts(n: Node) -> Array:
	var out := []
	for b in n.find_children("*", "Button", true, false):
		out.append((b as Button).text)
	return out
