## Single entry point of the 2D interface (CanvasLayer): HUD (hud.gd) + inventory (ui_inv.gd) + quest
## dialog (#quest, Maestra Ilia) + admin console (#adm) + start/pause screen (#start).
## Ports mundo.html: openQuest/closeQuest/turnIn click handler (~1676-1680, 1792), openAdm/closeAdm/
## renderAdmB/#admin Enter (~1258-1264), the keydown routing for open panels (~1822-1827), pause()/
## startGame() (~1843-1845) and the #start card markup (~199-224).
## Wiring (main.gd): ui = UiRoot.new(); add_child(ui); ui.setup(self)
##   _input(e): if ui.handle_input(e): get_viewport().set_input_as_handled()
##   _process: ui.refresh(world, _prompt(), dt)   (instead of hud.refresh)
## Window state lives in the World: w.ui_open + meta "ui" ("" | "inv" | "quest" | "adm"), as interact.gd
## does for open_inv/open_quest, so a panel opened by the sim (E on Ilia / forja / mesa arcana) shows here.
## The start card is now a full-screen main menu (main_menu.gd, not in the reference) built inside `start`;
## settings (gráficos/controles/sonido) live in `settings` (settings.gd, user://ajustes.cfg).
## Not ported: "Volver a la arena" link, touch buttons.
extends CanvasLayer

const MainMenu := preload("res://scripts/game/main_menu.gd")
const Settings := preload("res://scripts/game/settings.gd")
const UpdateCheck := preload("res://scripts/game/update_check.gd")
const LanDiscovery := preload("res://scripts/net/lan_discovery.gd")
const SavedRooms := preload("res://scripts/net/saved_rooms.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Interact := preload("res://scripts/sim/interact.gd")
const Admin := preload("res://scripts/sim/admin.gd")
const Weather := preload("res://scripts/sim/weather.gd")
const Hud := preload("res://scripts/game/hud.gd")
const UiInv := preload("res://scripts/game/ui_inv.gd")
const Kit := preload("res://scripts/game/ui_kit.gd")
const Radial := preload("res://scripts/game/radial_menu.gd")

const TXT := Color("#f1ece4")
const START_LI := [
	"[color=#ffe08a][b]W[/b][/color][color=#ffe08a][b]A[/b][/color][color=#ffe08a][b]S[/b][/color][color=#ffe08a][b]D[/b][/color] moverse · andas; [color=#ffe08a][b]Mayús[/b][/color] mantener: [b]correr[/b] (salta obstáculos, trepa paredes y salta huecos solo) · [color=#ffe08a][b]Espacio[/b][/color] saltar, dos veces doble salto, tres veces [b]volar[/b] (o [color=#ffe08a][b]G[/b][/color]) · [color=#ffe08a][b]Z[/b][/color] agacharse · [color=#ffe08a][b]C[/b][/color] impulso",
	"Volando: mira hacia donde quieres ir · [color=#ffe08a][b]Espacio[/b][/color] subir · [color=#ffe08a][b]Mayús[/b][/color] turbo · [color=#ffe08a][b]Z[/b][/color] bajar · doble [color=#ffe08a][b]Espacio[/b][/color] para soltarte. Volar gasta maná.",
	"Clic izquierdo: atacar (con espada, [b]tajo[/b]; [b]mantén[/b] el clic para un golpe potente; rueda arriba [b]golpe descendente[/b], rueda abajo [b]estocada[/b]; otro golpe durante el anterior encadena un [b]combo[/b]; [color=#ffe08a][b]Q[/b][/color] [b]finta[/b]) · [color=#ffe08a][b]F[/b][/color]: golpe potente con espada, escudo con báculo · [color=#ffe08a][b]X[/b][/color]: cambiar entre [b]arma[/b] y [b]báculo[/b] · [color=#ffe08a][b]V[/b][/color]: cámara",
	"[b]Duelo:[/b] mantén el [color=#ffe08a][b]clic derecho[/b][/color] (o [color=#ffe08a][b]Ctrl[/b][/color]) para la [b]guardia[/b]: subida justo antes del golpe es una [b]parada[/b] (sin daño; al instante, [b]parada perfecta[/b]) y abre un [b]contraataque[/b]; mantenida [b]bloquea[/b] (sin daño) gastando estamina, y sin estamina la guardia se rompe. [color=#ffe08a][b]Alt[/b][/color] o botón central: [b]patada[/b] (rompe la guardia y aturde). Un [color=#ff4a3a][b]![/b][/color] rojo avisa de que un enemigo va a golpear: los espadachines también fintan, paran y contraatacan.",
	"[b]La magia solo funciona con el báculo en la mano.[/b] Con él: [color=#ffe08a][b]1[/b][/color]–[color=#ffe08a][b]8[/b][/color], [color=#ffe08a][b]Q[/b][/color] o rueda cambian el elemento · clic: [b]bola[/b] (10 de maná) · clic derecho: [b]ataque poderoso[/b] (3 s, 33) · [color=#ffe08a][b]R[/b][/color]: [b]ulti[/b] (10 s, todo el maná) · [color=#ffe08a][b]F[/b][/color]: [b]escudo[/b] (2 s, 20). Mientras cargas andas despacio y un golpe lo interrumpe. Cada arma (katana, dagas, espada, lanza, hacha, mandoble) tiene sus propios golpes. Fabrica más en la forja.",
	"[color=#ffe08a][b]E[/b][/color] talar, picar, recoger, beber y usar la hoguera · [color=#ffe08a][b]Y[/b][/color] comer · [color=#ffe08a][b]T[/b][/color] poción · [color=#ffe08a][b]I[/b][/color] mochila · [color=#ffe08a][b]L[/b][/color] clase y atributos · [color=#ffe08a][b]B[/b][/color] construir",
	"Vigila el hambre y la sed. Los lobos atacan, los jabalíes se defienden y de noche salen espectros. Junto a una hoguera estás a salvo.",
	"[b]Domar:[/b] debilita un lobo, jabalí, ciervo u oso (menos del 40 % de vida) y pulsa [color=#ffe08a][b]E[/b][/color] con su comida. Te seguirá y luchará contigo. [color=#ffe08a][b]H[/b][/color] montar o bajar.",
	"[b]Aldea[/b] [color=#ffd84a]⌂[/color]: habla con la Maestra Ilia para recibir misiones. Usa su forja para fabricar bastones, armaduras y botas con hierro y oro.",
	"[b]Biomas:[/b] praderas, desierto con escorpiones y tundra helada con osos. Hay cofres en las ruinas, lluvia, nieve y tormentas.",
	"[b]Jefes[/b] [color=#ff7a5a]☠[/color]: el Lobo Alfa, el Titán de Magma y el Wyvern de Tormenta, que vuela sobre la tundra.",
	"[b]Enemigos armados:[/b] luchan en corro, se cubren, esquivan y te rodean si son más; si son menos, algunos huyen y vuelven con ayuda o tocan el [b]cuerno de guerra[/b] (acuden refuerzos y se da la alarma). Pueden dejarte [b]inconsciente[/b] y arrastrarte a una celda: mantén [color=#ffe08a][b]E[/b][/color] en la puerta para forzarla. Solo te notan si te ven u oyen: mantén [color=#ffe08a][b]Mayús[/b][/color] para [b]agacharte / sigilo[/b] ([color=#ffe08a][b]N[/b][/color] alterna); un golpe por la espalda a un enemigo desprevenido es un [b]ataque furtivo[/b]. Los tajos potentes pueden [b]cortar miembros[/b] (Opciones → Desmembramiento).",
	"[b]Reino goblin[/b] [color=#9adf3a]⚔[/color]: campamentos con empalizada, torres con arqueros y trampas. Si te ven dan la alarma, cierran la puerta y al final sale el Rey goblin. Escóndete en el bosque o huye por los túneles ([color=#ffe08a][b]E[/b][/color]).",
	"[b]Niveles y rarezas:[/b] cada criatura tiene nivel y rareza (de común a única). [b]Hechizos:[/b] consigue esencias, fabrícalos en la mesa arcana de la aldea y fusiónalos con tu arma desde la mochila. [color=#ffe08a][b]º[/b][/color] o [color=#ffe08a][b]F2[/b][/color]: consola de administrador.",
]

var main = null
var w = null
var hud
var inv
var blocker: Control
var quest: PanelContainer
var q_greet: Label
var q_title: Label
var q_desc: Label
var q_prog: Label
var q_rew: Label
var q_foot: Label
var q_done: Button
var adm: PanelContainer
var adm_log: RichTextLabel
var adm_input: LineEdit
var adm_btns: HFlowContainer
var start: ColorRect
var menu: Control # main_menu.gd (fills `start`)
var play_btn: Button
var name_input: LineEdit
var load_label: Label
var coop_row: Control # menu buttons "Crear sala" + "Unirse a una partida" (hidden after start)
var code_input: LineEdit
var join_box: VBoxContainer # join menu (the menu's "unirse" section)
var lan_list: VBoxContainer
var saved_list: VBoxContainer
var room_name_input: LineEdit
var lan: Node # lan_discovery.gd
var upnp: Node # upnp_port.gd: opens the room port on the host's router (Internet code)
var upnp_enabled := true # tests/headless: false (no network)
var saved = SavedRooms.new()
var _lan_key := ""
var _saved_key := ""
var _join_name := ""
var emblem: Control
var update_row: Control # "Nueva versión disponible" + Descargar banner (update_check.gd)
var update_label: Label
var update_url := ""
var version_label: Label
var updater: Node
var update_popup: ConfirmationDialog
var net_label: Label
var room_label: Label
var _joining := false
## "Daño entre amigos" on the Crear sala screen (default off); copied to coop.friendly_fire when hosting.
var friendly_fire := false
var settings: Dictionary = Settings.defaults() # settings.gd values; main.gd reads fov/mouse/view_dist
var settings_path := Settings.PATH
var fps_label: Label
var _fps_t := 0.0
var _gfx_applied := false
var started := false
var radial # menú radial del HUD nuevo (Tab), radial_menu.gd
var mouse_free := false # what refresh() last asked of Input.mouse_mode
var pin_free := false # F1: keep the cursor free (to reach other windows) until F1 again
var _adm_n := -1
var _adm_bkey := ""
var _q_key := ""
var _tip_t := -1.0
var _duel_tip_t := -1.0 # not in the reference: shows the duel controls (duel.gd) once, after the flight tip


func _init() -> void:
	layer = 5
	hud = Hud.new()
	add_child(hud)
	blocker = Control.new() # canvas clicks do nothing while a panel is open (mousedown: if(uiOpen)return)
	blocker.set_anchors_preset(Control.PRESET_FULL_RECT)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	blocker.visible = false
	add_child(blocker)
	inv = UiInv.new()
	inv.visible = false
	inv.close_requested.connect(close_panels)
	add_child(inv)
	radial = Radial.new()
	radial.chosen.connect(_radial_pick)
	radial.closed.connect(_radial_closed)
	add_child(radial)
	_build_quest()
	_build_adm()
	_build_start()


## setup(main): keeps the scene (for saves) and shows the start card (skipped in headless runs unless asked).
func setup(m, show_start: bool = DisplayServer.get_name() != "headless") -> void:
	main = m
	if m != null and m.get("world") != null:
		w = m.world
	start.visible = show_start
	started = not show_start
	if lan == null:
		lan = LanDiscovery.new()
		add_child(lan)
	if upnp == null:
		upnp = load("res://scripts/net/upnp_port.gd").new()
		upnp.done.connect(_on_upnp)
		add_child(upnp)
	upnp_enabled = show_start
	saved.path = SavedRooms.PATH if show_start else "user://salas-headless.json"
	saved.load_list()
	settings_path = Settings.PATH if show_start else "user://ajustes-headless.cfg"
	settings = Settings.load_from(settings_path)
	if show_start: # window/FPS cap/volume; graphics wait for main's camera (refresh)
		Settings.apply_window(settings)
		Settings.apply_audio(settings)
	menu.sync_options(settings)
	fps_label.visible = bool(settings.show_fps)
	if show_start and updater == null and not OS.get_cmdline_user_args().has("--valle"):
		updater = UpdateCheck.new()
		add_child(updater)
		updater.update_available.connect(show_update)
		updater.update_downloading.connect(func(v: String):
			update_label.text = "Descargando la actualización v%s…" % v
			update_row.visible = true)
		updater.update_ready.connect(show_update_ready)
		updater.start.call_deferred() # HTTPRequest needs to be inside the tree
		UpdateCheck.mark_boot_ok() # the menu appeared: a loaded update pack works


## Shows the new-version notice on the start card (from update_check.gd, or tests).
func show_update(version: String, url: String) -> void:
	update_url = url
	update_label.text = "Nueva versión disponible: v%s (tienes la v%s)" % [version, UpdateCheck.current_version()]
	update_row.visible = true
	# hard-to-miss popup on top of the menu (the banner alone went unnoticed)
	if update_popup == null:
		update_popup = ConfirmationDialog.new()
		update_popup.name = "update_popup"
		update_popup.title = "Nueva versión"
		update_popup.ok_button_text = "Descargar"
		update_popup.cancel_button_text = "Más tarde"
		add_child(update_popup)
	for c in update_popup.confirmed.get_connections():
		update_popup.confirmed.disconnect(c.callable)
	update_popup.title = "Nueva versión"
	update_popup.ok_button_text = "Descargar"
	update_popup.cancel_button_text = "Más tarde"
	update_popup.confirmed.connect(func(): OS.shell_open(update_url))
	update_popup.dialog_text = "Hay una versión nueva de Arena Elemental: v%s (tienes la v%s).\n\nDescárgala y descomprímela encima de la anterior. Tu partida se conserva." % [version, UpdateCheck.current_version()]
	if is_inside_tree() and DisplayServer.get_name() != "headless":
		update_popup.popup_centered(Vector2i(460, 0))


## The update pack is downloaded (update_check.gd → boot.gd applies it on the next start).
func show_update_ready(version: String) -> void:
	update_url = ""
	update_label.text = "Actualización v%s lista: se aplicará al reiniciar" % version
	update_row.visible = true
	if update_popup == null:
		update_popup = ConfirmationDialog.new()
		update_popup.name = "update_popup"
		add_child(update_popup)
	for c in update_popup.confirmed.get_connections():
		update_popup.confirmed.disconnect(c.callable)
	update_popup.title = "Actualización lista"
	update_popup.ok_button_text = "Reiniciar ahora"
	update_popup.cancel_button_text = "Más tarde"
	update_popup.dialog_text = "Se ha descargado Arena Elemental v%s.\nReinicia el juego para usarla (o se aplicará la próxima vez que lo abras). Tu partida se conserva." % version
	update_popup.confirmed.connect(restart_now)
	if w != null and w.playing:
		w.msg("Actualización v%s descargada: se aplicará al reiniciar" % version)
	elif is_inside_tree() and DisplayServer.get_name() != "headless":
		update_popup.popup_centered(Vector2i(460, 0))


## "Reiniciar ahora": save, leave the room and start again (boot.gd loads the new pack).
func restart_now() -> void:
	if main != null and main.get("saves_enabled") and w != null and w.generated:
		load("res://scripts/sim/save_game.gd").save(w)
	var c = _coop()
	if c != null and c.has_method("leave_room"):
		c.leave_room()
	if DisplayServer.get_name() == "headless":
		return
	OS.set_restart_on_exit(true, OS.get_cmdline_args())
	get_tree().quit()


# ---------------- panels ----------------
func _panel(width: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.offset_left = -width / 2
	p.offset_right = width / 2
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	var ps := StyleBoxEmpty.new() # marco «crónica» (hud_style.gd): cuero, doble filete, filigrana y estrella
	ps.content_margin_left = 30
	ps.content_margin_right = 30
	ps.content_margin_top = 24
	ps.content_margin_bottom = 22
	p.add_theme_stylebox_override("panel", ps)
	var St = load("res://scripts/game/hud_style.gd")
	St.frame(p, 0.0, 14.0)
	p.theme = Theme.new()
	p.theme.default_font = St.font()
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.visible = false
	add_child(p)
	return p


func _wrap(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _build_quest() -> void:
	quest = _panel(620)
	quest.name = "quest"
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	quest.add_child(v)
	var qn := Kit.label("Maestra Ilia", 24, Color("#e8c477"), true)
	qn.add_theme_font_override("font", load("res://scripts/game/hud_style.gd").title_font())
	qn.uppercase = true
	v.add_child(qn)
	q_greet = _wrap(Kit.label("", 15, Color("#d8cdb4")))
	v.add_child(q_greet)
	q_title = Kit.label("", 15, Color("#e9c46a"), true)
	v.add_child(q_title)
	q_desc = _wrap(Kit.label("", 15))
	v.add_child(q_desc)
	q_prog = Kit.label("", 15)
	v.add_child(q_prog)
	q_rew = _wrap(Kit.label("", 15))
	v.add_child(q_rew)
	q_foot = Kit.label("", 13, Color("#aaa59c"))
	v.add_child(q_foot)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	q_done = Kit.button("Entregar misión", Color("#e9c46a"), Color("#e9c46a"), Color("#1b1407"), 15, 44)
	q_done.name = "qdone"
	q_done.pressed.connect(func(): Interact.quest_turn_in(w); _q_key = "")
	row.add_child(q_done)
	var qc := Kit.button("Cerrar", Color("#3a2b1a"), Color("#6b5434"), TXT, 15, 44)
	qc.name = "qclose"
	qc.pressed.connect(close_panels)
	row.add_child(qc)


func _build_adm() -> void:
	adm = _panel(640)
	adm.name = "adm"
	adm.anchor_top = 0.0
	adm.anchor_bottom = 0.0
	adm.offset_top = 24
	adm.grow_vertical = Control.GROW_DIRECTION_END
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	adm.add_child(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var t := Kit.label("Consola de administrador", 17, Color("#e8c477"), true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	h.add_child(Kit.label("º / F2", 12, Color("#8a7ca4")))
	var x := Kit.button("✕", Color("#2a2e38"), Color("#363a46"), TXT, 14, 34)
	x.custom_minimum_size.x = 34
	x.name = "admX"
	x.pressed.connect(close_panels)
	h.add_child(x)
	v.add_child(h)
	var lp := PanelContainer.new()
	lp.add_theme_stylebox_override("panel", Kit.box(Color("#07050c"), Color("#2a2040"), 8, 1, 8))
	lp.custom_minimum_size.y = 240
	v.add_child(lp)
	adm_log = RichTextLabel.new()
	adm_log.name = "admlog"
	adm_log.bbcode_enabled = true
	adm_log.scroll_following = true
	adm_log.selection_enabled = true
	adm_log.add_theme_font_size_override("normal_font_size", 13)
	adm_log.add_theme_color_override("default_color", Color("#d8d0e8"))
	lp.add_child(adm_log)
	adm_input = LineEdit.new()
	adm_input.name = "admin"
	adm_input.placeholder_text = "Escribe un comando: /help"
	adm_input.custom_minimum_size.y = 44
	adm_input.add_theme_stylebox_override("normal", Kit.box(Color("#0f1115"), Color("#363a46"), 10, 1, 10))
	adm_input.text_submitted.connect(submit_cmd)
	v.add_child(adm_input)
	adm_btns = HFlowContainer.new()
	adm_btns.add_theme_constant_override("h_separation", 6)
	adm_btns.add_theme_constant_override("v_separation", 6)
	v.add_child(adm_btns)


func _build_start() -> void:
	start = ColorRect.new()
	start.name = "start"
	start.color = Color(1, 1, 1, 1) # vignette shader: see-through centre over the orbiting world
	var vm := ShaderMaterial.new()
	vm.shader = preload("res://scripts/game/menu_camera.gd").vignette_shader()
	start.material = vm
	start.set_anchors_preset(Control.PRESET_FULL_RECT)
	start.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(start)
	menu = MainMenu.new() # full-screen main menu (main_menu.gd): the nodes below are its widgets
	menu.build(self, START_LI)
	start.add_child(menu)
	menu.section_changed.connect(_on_section)
	emblem = menu.emblem
	name_input = menu.name_input
	play_btn = menu.play_btn
	play_btn.pressed.connect(menu.play_pressed) # cinemática de entrada (menu_cinematic.gd) o directo en pausa
	coop_row = menu.coop_row
	join_box = menu.join_box
	lan_list = menu.lan_list
	saved_list = menu.saved_list
	code_input = menu.code_input
	room_name_input = menu.room_name_input
	net_label = menu.net_label
	load_label = menu.load_label
	update_row = menu.update_row
	update_label = menu.update_label
	version_label = menu.version_label
	room_label = Kit.label("", 12, Color("#9ae8a8"))
	room_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	room_label.position = Vector2(-260, 64)
	room_label.size = Vector2(250, 60)
	room_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(room_label)
	fps_label = Kit.label("", 13, Color("#9ae8a8"))
	fps_label.name = "fps"
	fps_label.position = Vector2(8, 4)
	fps_label.visible = false
	add_child(fps_label)


# ---------------- open / close ----------------
static func ui(w_) -> String:
	return Interact.ui(w_)


func open_inv() -> void:
	Interact.open_inv(w)
	inv.refresh_inv(w)


## P: the Mascotas tab, with the pet you aim at chosen and the enemy you aim at kept for «Atacar mi objetivo».
func open_pets(origin: Vector3, fwd: Vector3) -> void:
	var PO = load("res://scripts/sim/pet_orders.gd")
	var o = PO.aim_pet(w, origin, fwd)
	if o != null:
		w.set_meta("pet_sel", String(o.id))
	var e = PO.aim_enemy(w, fwd)
	w.set_meta("pet_aim", String(e.id) if e != null else "")
	w.set_meta("iv_tab", "pets")
	open_inv()
	_sync_panels()


## Admin: P.adm always exists in the reference (P.adm={god:false,…}, mundo.html 952), so the console is
## always available; this only refuses when a World has no adm state.
func adm_enabled() -> bool:
	return w != null and w.P.get("adm") != null


## function openAdm()
func open_adm() -> void:
	if not adm_enabled():
		return
	w.ui_open = true
	w.set_meta("ui", "adm")
	_render_adm_b()
	if Admin.log_lines(w).is_empty():
		Admin.adm_log(w, "Escribe /help para ver todos los comandos", "#b8a8d8")
	_render_adm_log()
	if adm_input.is_inside_tree():
		adm_input.call_deferred("grab_focus")


## Tab en el HUD nuevo: abre el anillo (si no hay otro panel). Las teclas I, K, L y P siguen abriendo sus pestañas.
func open_radial() -> void:
	if w == null or not w.playing or w.ui_open:
		return
	w.ui_open = true
	w.set_meta("ui", "radial")
	radial.player_name = my_name()
	radial.open()
	load("res://scripts/audio/sfx.gd").ui("radial_open")
	_sync_panels()


## El anillo se cerró (Esc, Tab o clic derecho; con una elección, _radial_pick sigue).
func _radial_closed() -> void:
	if w != null and ui(w) == "radial":
		Interact.close_ui(w)
		_sync_panels()


## Cada segmento abre el panel que ya existía: Inventario/Equipo/Fabricación/Habilidades/Personaje son pestañas de ui_inv.gd.
func _radial_pick(id: String) -> void:
	match id:
		"inv", "equipo":
			w.set_meta("iv_tab", "bag")
			inv.fil = "eq" if id == "equipo" else "all"
			open_inv()
		"hab":
			w.set_meta("iv_tab", "hab")
			open_inv()
		"fab":
			w.set_meta("iv_tab", "craft")
			open_inv()
		"pj":
			w.set_meta("iv_tab", "atr")
			open_inv()
		"mision":
			Interact.open_quest(w)
		"mapa":
			w.ui_open = true
			w.set_meta("ui", "map")
		"ajustes":
			pause()
			menu.show_section("opciones")
	_sync_panels()


## closeInv / closeQuest / closeAdm
func close_panels() -> void:
	if w == null:
		return
	Interact.close_ui(w)
	if adm_input.has_focus():
		adm_input.release_focus()
	_sync_panels()


## #admin Enter: runCmd(value); value=''; renderAdmB()
func submit_cmd(text: String) -> void:
	Admin.run_cmd(w, text)
	adm_input.text = ""
	_render_adm_b()
	_render_adm_log()


func run_adm_button(cmd: String) -> void:
	Admin.run_cmd(w, "/" + cmd)
	_render_adm_b()
	_render_adm_log()


## function renderAdmB()
func adm_buttons(w_) -> Array:
	var P = w_.P
	var dm: float = P.adm.dm
	var wx_on: bool = Weather.state(w_).on
	var night: bool = w_.is_night()
	return [["unlockall", "★ Desbloquear todo"], ["god", "Invulnerable: %s" % ("sí" if P.adm.god else "no")], ["ai " + ("on" if P.adm.noai else "off"), "IA: %s" % ("apagada" if P.adm.noai else "encendida")],
		["dmg %d" % (1 if dm >= 10 else (10 if dm >= 2 else 2)), "Daño ×" + Admin.js_num(dm)], ["weather " + ("clear" if wx_on else "storm"), "Quitar lluvia" if wx_on else "Tormenta"],
		["time " + ("day" if night else "night"), "Hacer de día" if night else "Hacer de noche"], ["invasion", "Invasión goblin"], ["testarena", "Arena de pruebas"], ["heal", "Curar"],
		["clear mobs", "Limpiar criaturas"], ["giveall", "Todos los objetos"], ["fusion test", "Probar fusión"], ["build unlockall", "Gratis: %s" % ("sí" if P.adm.free else "no")]] + WX_BUTTONS


## Clima realista: un botón por cada tiempo (weather.gd force)
const WX_BUTTONS := [["weather clear", "Clima: despejado"], ["weather drizzle", "Llovizna"], ["weather rain", "Lluvia"],
	["weather storm", "Tormenta eléctrica"], ["weather hail", "Granizo"], ["weather tornado", "Tornado"],
	["weather sleet", "Aguanieve"], ["weather fog", "Niebla"], ["weather wind", "Viento fuerte"], ["weather heat", "Calor extremo"],
	["weather snow", "Nieve"], ["weather blizzard", "Ventisca"], ["weather sand", "Tormenta de arena"], ["weather aurora", "Aurora boreal"]]


func _render_adm_b() -> void:
	var b := adm_buttons(w)
	var key := str(b)
	if key == _adm_bkey:
		return
	_adm_bkey = key
	Kit.clear(adm_btns)
	for e in b:
		var bt := Kit.button(e[1], Color("#231a36"), Color("#4a3a66"), TXT, 12, 32)
		bt.name = "cmd_" + String(e[0]).replace(" ", "_")
		bt.pressed.connect(run_adm_button.bind(e[0]))
		adm_btns.add_child(bt)


func _render_adm_log() -> void:
	var L: Array = Admin.log_lines(w)
	var key := L.size()
	if key == _adm_n and key < 120:
		return
	_adm_n = key
	var parts: Array = []
	for l in L:
		var t := String(l.t).replace("[", "[lb]")
		parts.append("[color=%s]%s[/color]" % [l.c, t] if l.c != null else t)
	adm_log.text = "\n".join(PackedStringArray(parts))


func adm_log_text() -> String:
	return adm_log.get_parsed_text()


func _fill_quest() -> void:
	var q: Dictionary = Interact.quest_view(w)
	var key := str(q)
	if key == _q_key:
		return
	_q_key = key
	(quest.get_child(0).get_child(0) as Label).text = String(q.get("who", "Maestra Ilia")) # the dungeon bounty board too
	q_greet.text = q.greet
	q_title.text = q.t
	q_desc.text = q.d
	q_prog.text = q.progress
	q_rew.text = q.reward
	q_foot.text = q.footer
	q_done.visible = q.can_turn_in


func quest_text() -> String:
	return "\n".join(PackedStringArray([q_greet.text, q_title.text, q_desc.text, q_prog.text, q_rew.text, q_foot.text]))


## function pause(): playing=false, start card shown with "Continuar", save()
func pause() -> void:
	if w == null:
		return
	w.playing = false
	start.visible = true
	load("res://scripts/audio/sfx.gd").ui("ui_open") # scripts/audio/sfx.gd
	var c = _coop()
	menu.set_paused(true, c != null and c.role() == "host")
	name_input.visible = false
	if main != null and main.get("saves_enabled") and w.generated:
		load("res://scripts/sim/save_game.gd").save(w)


## Saves the game now (pause menu «Guardar partida», F5). False when saving is off or the world is not ready.
func save_now() -> bool:
	if w == null or main == null or not main.get("saves_enabled") or not w.generated:
		return false
	return bool(load("res://scripts/sim/save_game.gd").save(w)) # like pause(): every player keeps their own save


func _coop():
	return main.get("coop") if main != null else null


## hostRoom(): needs the generated world (main creates coop when the world is ready)
func host_room() -> void:
	var c = _coop()
	if c == null:
		net_label.text = "Cargando el mundo…"
		return
	c.name = my_name()
	if "friendly_fire" in c: # coop.gd reads it for the welcome `ff` field (pvp.gd)
		c.friendly_fire = friendly_fire
	if c.host_room() == OK:
		lan.start_announcing(_room_info)
		menu.show_room_code(String(c.net.code)) # code + Copiar + "Entrar al mundo"
		if upnp_enabled:
			menu.show_internet("", "Abriendo el puerto en tu router para jugar por Internet…")
			upnp.open(int(String(c.net.code).get_slice(":", 1)))
	net_label.text = c.net_msg


## upnp_port.gd answered: Internet code (or advice) in the room card.
func _on_upnp(r: Dictionary) -> void:
	var c = _coop()
	if c == null or c.role() != "host":
		upnp.close()
		return
	var v6: String = c.net.global_ipv6() if not r.get("ok", false) else ""
	if v6 != "": # no IPv4 port, but this PC has a public IPv6: friends with IPv6 can still come in
		menu.show_internet(c.net.format_code(v6, int(String(c.net.code).get_slice(":", 1))),
			upnp.message(r) + " Prueba este código IPv6 si tu amigo también tiene IPv6.")
	else:
		menu.show_internet(String(r.get("code", "")), upnp.message(r))
	if r.get("ok", false) and w != null:
		w.msg("Código para amigos lejos: " + String(r.code))


## What the host announces on the home network (lan_discovery.gd)
func _room_info() -> Dictionary:
	var c = _coop()
	if c == null or c.role() != "host":
		return {}
	var port := int(String(c.net.code).get_slice(":", 1))
	return {"name": "Mundo de %s" % my_name(), "port": port, "n": 1 + c.net.conns.size(), "max": 4,
		"v": UpdateCheck.current_version()}


## Opens/closes the join menu (the menu's "Unirse a una partida" section); it listens for open worlds
## while open.
func show_join(on: bool) -> void:
	if on:
		if menu.section != "unirse":
			menu.show_section("unirse") # → _on_section → _join_opened
		else:
			_join_opened()
	elif menu.section == "unirse":
		menu.show_section("inicio") # → _on_section stops listening
	else:
		lan.stop_listening()


func _join_opened() -> void:
	if not lan.start_listening():
		net_label.text = "No se pueden buscar partidas en tu red (puerto %d ocupado). Escribe la IP abajo." % LanDiscovery.PORT
	_lan_key = "?"
	_saved_key = "?"
	_render_join()


func _on_section(old: String, new: String) -> void:
	if new == "unirse":
		_join_opened()
	elif old == "unirse":
		lan.stop_listening()


## Join a listed room
func join_to(addr: String, room_name: String = "") -> void:
	code_input.text = addr
	_join_name = room_name
	join_room()


## "Guardar": the typed IP:PUERTO with its optional name
func save_room() -> void:
	var a := SavedRooms.norm_addr(code_input.text)
	if a.length() < 4:
		net_label.text = "Escribe el código de la sala."
		return
	saved.add(a, room_name_input.text)
	saved.save_list()
	_saved_key = "?"
	_render_join()
	net_label.text = "Sala guardada."


func _row(text: String, addr: String, room_name: String, can_remove: bool) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 8)
	var l := Kit.label(text, 13)
	l.custom_minimum_size = Vector2(330, 0)
	l.clip_text = true
	r.add_child(l)
	var b := Kit.button("Unirse", Color("#e9c46a"), Color(0, 0, 0, 0), Color("#e9c46a"), 13, 30)
	b.pressed.connect(join_to.bind(addr, room_name))
	r.add_child(b)
	if can_remove:
		var x := Kit.button("✕", Color("#2a2e38"), Color("#363a46"), Color("#f1ece4"), 13, 30)
		x.tooltip_text = "Quitar de la lista"
		x.pressed.connect(func():
			saved.remove(addr)
			saved.save_list()
			_saved_key = "?"
			_render_join())
		r.add_child(x)
	return r


## Rebuilds the two lists when their contents change.
func _render_join() -> void:
	if join_box == null or not join_box.visible:
		return
	var rooms: Array = lan.rooms()
	var lk := str(rooms.map(func(r): return [r.name, r.ip, r.port, r.n, r.max]))
	if lk != _lan_key:
		_lan_key = lk
		for ch in lan_list.get_children():
			ch.queue_free()
		if rooms.is_empty():
			lan_list.add_child(Kit.label("Buscando partidas en tu red…", 12, Color("#aaa59c")))
		for r in rooms:
			var addr := "%s:%d" % [r.ip, r.port]
			var t := "%s · %d/%d jugadores · %s" % [r.name, r.n, r.max, addr]
			if r.v != "" and r.v != UpdateCheck.current_version():
				t += " · v" + r.v
			lan_list.add_child(_row(t, addr, r.name, false))
	var sk := str(saved.list)
	if sk != _saved_key:
		_saved_key = sk
		for ch in saved_list.get_children():
			ch.queue_free()
		if saved.list.is_empty():
			saved_list.add_child(Kit.label("Ninguna todavía: al unirte a una sala se guarda aquí.", 12, Color("#aaa59c")))
		for it in saved.list:
			var t2: String = it.addr if it.name == it.addr else "%s · %s" % [it.name, it.addr]
			saved_list.add_child(_row(t2, it.addr, it.name, true))


## joinRoom(): 'Conectando…'; the game starts when the host's welcome arrives
func join_room() -> void:
	var c = _coop()
	if c == null:
		net_label.text = "Cargando el mundo…"
		return
	c.name = my_name()
	if _join_name == "":
		_join_name = room_name_input.text.strip_edges()
	_joining = c.join_room(code_input.text) == OK
	net_label.text = c.net_msg


## function startGame()
func start_game() -> void:
	if menu.section == "unirse":
		menu.show_section("inicio") # stops LAN listening
	start.visible = false
	coop_row.visible = false
	load("res://scripts/audio/sfx.gd").ui("ui_close") # scripts/audio/sfx.gd
	name_input.visible = false # .card.on .pre{display:none}
	if w != null:
		w.playing = true
	var first := not started
	if first:
		load("res://scripts/audio/sfx.gd").ui("world_enter") # inicio de sesión en el mundo
	started = true
	if w != null and first:
		w.msg(hud.place_name(w))
		if w.P.cls == "": # la clase se elige al empezar (definitiva)
			w.msg("Elige tu clase: pulsa L")
		if not w.has_meta("tip_shown"):
			w.set_meta("tip_shown", 1)
			_tip_t = 2.6


## "Salir": same path as closing the window (main.gd saves and leaves the room), then quit.
func quit_game() -> void:
	if is_inside_tree():
		get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
		get_tree().quit()


# ---------------- settings (settings.gd) ----------------
## Changes one setting from the Opciones screen: applies it, saves user://ajustes.cfg, syncs the controls.
func set_setting(key: String, value) -> void:
	if key == "quality":
		Settings.with_quality(settings, String(value))
	else:
		settings[key] = value
		if Settings.PRESETS.alta.has(key):
			settings.quality = Settings.detect_quality(settings)
	settings = Settings.sanitize(settings)
	apply_settings()
	Settings.save_to(settings, settings_path)
	menu.sync_options(settings)


func reset_settings() -> void:
	settings = Settings.defaults()
	apply_settings()
	Settings.save_to(settings, settings_path)
	menu.sync_options(settings)


## Applies everything to main's nodes (camera/sun/environment may not exist yet: refresh retries).
func apply_settings() -> void:
	var headless := DisplayServer.get_name() == "headless"
	if main != null:
		Settings.apply_graphics(settings, get_viewport() if is_inside_tree() else null, main.get("sun"), main.get("env"), main.get("cam"), not headless)
		_gfx_applied = main.get("cam") != null
	Settings.apply_window(settings, not headless)
	Settings.apply_audio(settings)
	fps_label.visible = bool(settings.show_fps)
	load("res://scripts/game/settings.gd").show_texts = bool(settings.get("show_texts", false)) # Opciones → Mostrar nombres y diálogos
	load("res://scripts/game/settings.gd").hud_style = String(settings.get("hud_style", "nuevo")) # Opciones → Estilo de HUD
	if hud != null:
		hud.set_style(String(settings.get("hud_style", "nuevo")))
	load("res://scripts/sim/dismember.gd").enabled = bool(settings.get("gore", true)) # Opciones → Desmembramiento
	load("res://scripts/sim/world.gd").unseen = bool(settings.get("unseen", false)) # Opciones → Los enemigos no me ven


## const myName=()=>($('#nm').value.trim()||'Explorador').slice(0,14)
func my_name() -> String:
	var n := name_input.text.strip_edges()
	return (n if n != "" else "Explorador").substr(0, 14)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		Kit.flush()


# ---------------- input ----------------
## Keyboard routing of the reference's keydown handler for the UI. Returns true when the UI consumed
## the event. Mouse events are left to the GUI (panels and the blocker stop clicks reaching the game).
func handle_input(e: InputEvent) -> bool:
	if w == null or not (e is InputEventKey) or not e.pressed:
		return false
	var k: int = e.physical_keycode if e.physical_keycode != 0 else e.keycode
	if start.visible:
		# keys do nothing on the menu (if(!playing)return), except typing in any of its text fields;
		# Esc leaves a field, then goes back to «inicio», then resumes a paused game
		var le := focused_line_edit()
		if le != null:
			if k == KEY_ESCAPE:
				le.release_focus()
				return true
			return false
		if menu.menu_key(k, e.echo): # pantalla «Personajes» (character_select.gd): flechas, Intro y Esc
			return true
		if k == KEY_ESCAPE and not e.echo:
			if not menu.back() and started:
				start_game()
		return true
	match ui(w):
		"radial":
			if (k == KEY_ESCAPE or k == KEY_TAB) and not e.echo:
				radial.close()
			return true
		"map":
			if k == KEY_ESCAPE or (k == KEY_TAB and not e.echo):
				close_panels()
			return true
		"adm":
			if k == KEY_ESCAPE or k == KEY_QUOTELEFT or k == KEY_F2:
				close_panels()
				return true
			return false # the LineEdit gets the typing
		"quest":
			if k == KEY_ESCAPE or (k == KEY_E and not e.echo):
				close_panels()
			return true
		"inv":
			if k == KEY_ESCAPE or ((k == KEY_I or k == KEY_TAB or k == KEY_K or k == KEY_L or k == KEY_P) and not e.echo):
				close_panels()
			elif k >= KEY_1 and k <= KEY_6 and not e.echo: # Mascotas: órdenes 1-6 (pet_orders.gd)
				inv.pet_key(k - KEY_1)
			return true
	if not w.playing or e.echo:
		return false
	if (k == KEY_K or k == KEY_L) and w.bm.get("on", false):
		return false # build mode: K = hire builders, L free (builders.gd)
	if k == KEY_TAB and hud.new_style: # HUD nuevo: Tab abre el menú radial
		open_radial()
		return true
	if k == KEY_I or k == KEY_TAB or k == KEY_K or k == KEY_L:
		if k == KEY_K: # K: árbol de habilidades (skills.gd)
			w.set_meta("iv_tab", "hab")
		if k == KEY_L: # L: atributos y clase (attributes.gd)
			w.set_meta("iv_tab", "atr")
		open_inv()
		_sync_panels()
		return true
	if k == KEY_QUOTELEFT or k == KEY_F2 or k == KEY_SLASH or k == KEY_KP_DIVIDE:
		open_adm()
		_sync_panels()
		return true
	if k == KEY_ESCAPE: # pointer lock lost → pause()
		pause()
		return true
	return false


## The LineEdit that has keyboard focus (menu name/room code/room name, console…), or null.
func focused_line_edit() -> LineEdit:
	if not is_inside_tree():
		return null
	var f := get_viewport().gui_get_focus_owner()
	return f as LineEdit if f is LineEdit else null


## true while the game must not read movement keys (reference: keys.clear() on open, playing=false on pause)
func blocks_game() -> bool:
	return w != null and (w.ui_open or start.visible or not w.playing)


# ---------------- per frame ----------------
func _sync_panels() -> void:
	var u := ui(w)
	if u != "" and not w.ui_open:
		w.ui_open = true
	if radial.is_open and u != "radial": # otro panel (o la muerte) se llevó el foco: el anillo se quita sin avisar
		radial.is_open = false
		radial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inv.visible = u == "inv"
	quest.visible = u == "quest"
	adm.visible = u == "adm"
	blocker.visible = u != ""
	if inv.visible:
		inv.update(w)
	if quest.visible:
		_fill_quest()
	else:
		_q_key = ""
	if adm.visible:
		_render_adm_b()
		_render_adm_log()


func refresh(w_, prompt: String, dt: float = -1.0) -> void:
	Kit.flush()
	w = w_
	if dt < 0:
		dt = get_process_delta_time()
	if not _gfx_applied and main != null and main.get("cam") != null:
		apply_settings()
	if fps_label.visible:
		_fps_t -= dt
		if _fps_t <= 0:
			_fps_t = 0.25
			fps_label.text = "%d FPS" % Engine.get_frames_per_second()
	if start.visible:
		w.playing = false
		_render_join()
		menu.set_ready(bool(w.generated))
		var c = _coop()
		if c != null:
			if _joining and c.welcomed:
				_joining = false
				saved.add(code_input.text, _join_name)
				saved.save_list()
				_join_name = ""
				lan.stop_listening()
				start_game()
			if c.net_msg != "":
				net_label.text = c.net_msg
	var cr = _coop()
	room_label.text = (cr.room_hud() + cr.quality_hud()) if cr != null else "" # quality: ping / conexión inestable
	room_label.visible = not (hud != null and hud.new_style) # en el estilo nuevo no hay texto suelto de la sala
	_sync_panels()
	if _tip_t > 0:
		_tip_t -= dt
		if _tip_t <= 0:
			w.msg("Con Botas de levitación o el Hechizo de vuelo: salta tres veces (Espacio) para volar")
			_duel_tip_t = 4.0
	if _duel_tip_t > 0:
		_duel_tip_t -= dt
		if _duel_tip_t <= 0:
			w.msg("Espada con ratón: clic = tajo · rueda arriba = golpe descendente · rueda abajo = estocada · Q = finta · mantener clic = golpe potente · clic derecho = guardia · botón central = patada")
	hud.player_name = my_name()
	hud.ui_open = w.ui_open
	if radial != null and w != null and w.P != null:
		radial.focus = w.P.pos # el anillo se centra en el héroe (radial_menu.gd)
	hud.refresh(w, prompt, dt)
	var want_free: bool = w.ui_open or start.visible or pin_free
	if want_free != mouse_free:
		mouse_free = want_free
		if DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if want_free else Input.MOUSE_MODE_CAPTURED
