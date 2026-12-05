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
## Not ported: co-op controls on the start card (name/code inputs, Crear sala, Unirse), "Volver a la
## arena" link, touch buttons.
extends CanvasLayer

const Ref := preload("res://scripts/data/ref_data.gd")
const Interact := preload("res://scripts/sim/interact.gd")
const Admin := preload("res://scripts/sim/admin.gd")
const Weather := preload("res://scripts/sim/weather.gd")
const Hud := preload("res://scripts/game/hud.gd")
const UiInv := preload("res://scripts/game/ui_inv.gd")
const Kit := preload("res://scripts/game/ui_kit.gd")

const TXT := Color("#f1ece4")
const START_LI := [
	"[color=#ffe08a][b]W[/b][/color][color=#ffe08a][b]A[/b][/color][color=#ffe08a][b]S[/b][/color][color=#ffe08a][b]D[/b][/color] moverse · [color=#ffe08a][b]Mayús[/b][/color] correr · [color=#ffe08a][b]C[/b][/color] impulso · [color=#ffe08a][b]Espacio[/b][/color] saltar: dos veces doble salto, tres veces [b]volar[/b] (o [color=#ffe08a][b]G[/b][/color])",
	"Volando: mira hacia donde quieres ir · [color=#ffe08a][b]Espacio[/b][/color] subir · [color=#ffe08a][b]Z[/b][/color] bajar · [color=#ffe08a][b]Mayús[/b][/color] turbo · doble [color=#ffe08a][b]Espacio[/b][/color] para soltarte. Volar gasta maná.",
	"Clic izquierdo: atacar · clic derecho o [color=#ffe08a][b]F[/b][/color]: ataque potente · [color=#ffe08a][b]X[/b][/color]: cambiar entre [b]arma[/b] y [b]báculo[/b] · [color=#ffe08a][b]V[/b][/color]: cámara",
	"[b]La magia solo funciona con el báculo en la mano.[/b] Con él: [color=#ffe08a][b]1[/b][/color]–[color=#ffe08a][b]6[/b][/color], [color=#ffe08a][b]Q[/b][/color] o rueda cambian el elemento. Cada arma (katana, dagas, espada, lanza, hacha, mandoble) tiene sus propios golpes. Fabrica más en la forja.",
	"[color=#ffe08a][b]E[/b][/color] talar, picar, recoger, beber y usar la hoguera · [color=#ffe08a][b]R[/b][/color] comer · [color=#ffe08a][b]T[/b][/color] poción · [color=#ffe08a][b]I[/b][/color] mochila · [color=#ffe08a][b]B[/b][/color] construir",
	"Vigila el hambre y la sed. Los lobos atacan, los jabalíes se defienden y de noche salen espectros. Junto a una hoguera estás a salvo.",
	"[b]Domar:[/b] debilita un lobo, jabalí, ciervo u oso (menos del 40 % de vida) y pulsa [color=#ffe08a][b]E[/b][/color] con su comida. Te seguirá y luchará contigo. [color=#ffe08a][b]H[/b][/color] montar o bajar.",
	"[b]Aldea[/b] [color=#ffd84a]⌂[/color]: habla con la Maestra Ilia para recibir misiones. Usa su forja para fabricar bastones, armaduras y botas con hierro y oro.",
	"[b]Biomas:[/b] praderas, desierto con escorpiones y tundra helada con osos. Hay cofres en las ruinas, lluvia, nieve y tormentas.",
	"[b]Jefes[/b] [color=#ff7a5a]☠[/color]: el Lobo Alfa, el Titán de Magma y el Wyvern de Tormenta, que vuela sobre la tundra.",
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
var play_btn: Button
var name_input: LineEdit
var load_label: Label
var coop_row: Control # "Crear sala cooperativa" + code input + "Unirse a una sala" (hidden after start)
var code_input: LineEdit
var net_label: Label
var room_label: Label
var _joining := false
var started := false
var mouse_free := false # what refresh() last asked of Input.mouse_mode
var _adm_n := -1
var _adm_bkey := ""
var _q_key := ""
var _tip_t := -1.0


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
	p.add_theme_stylebox_override("panel", Kit.box(Color("#1f2229"), Color("#363a46"), 16, 1, 20))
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
	v.add_child(Kit.label("Maestra Ilia", 26, TXT, true))
	q_greet = _wrap(Kit.label("", 15, Color("#c8b8ff")))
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
	var qc := Kit.button("Cerrar", Color("#2a2e38"), Color("#363a46"), TXT, 15, 44)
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
	adm.add_theme_stylebox_override("panel", Kit.box(Color(14 / 255.0, 10 / 255.0, 24 / 255.0, 0.95), Color("#6a4c96"), 16, 1, 14))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	adm.add_child(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var t := Kit.label("Consola de administrador", 17, Color("#d8b8ff"), true)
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
	start.color = Color(5 / 255.0, 6 / 255.0, 10 / 255.0, 0.8)
	start.set_anchors_preset(Control.PRESET_FULL_RECT)
	start.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(start)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	start.add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Kit.box(Color("#1f2229"), Color("#363a46"), 16, 1, 24))
	card.custom_minimum_size.x = 600
	center.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)
	v.add_child(Kit.label("Mundo Elemental", 34, TXT, true))
	v.add_child(_wrap(Kit.label("Explora, sobrevive y lucha en un mundo abierto. Recoge recursos, construye tu campamento y vuela con el poder del viento. Juega solo o con hasta 3 amigos.", 15)))
	var ul := RichTextLabel.new()
	ul.bbcode_enabled = true
	ul.fit_content = true
	ul.scroll_active = false
	ul.add_theme_font_size_override("normal_font_size", 14)
	ul.add_theme_font_size_override("bold_font_size", 14)
	ul.text = "\n".join(PackedStringArray(START_LI.map(func(s): return "•  " + s)))
	v.add_child(ul)
	name_input = LineEdit.new()
	name_input.placeholder_text = "Tu nombre"
	name_input.max_length = 14
	name_input.custom_minimum_size = Vector2(260, 44)
	name_input.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(name_input)
	play_btn = Kit.button("Jugar solo", Color("#e9c46a"), Color("#e9c46a"), Color("#1b1407"), 15, 44)
	play_btn.name = "play"
	play_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	play_btn.pressed.connect(start_game)
	v.add_child(play_btn)
	# co-op (#host / #code / #join, mundo.html 213-214). The room code is the host's "IP:puerto"
	# (ENet replaces PeerJS: see MIGRATION.md decisions).
	coop_row = VBoxContainer.new()
	var host_btn := Kit.button("Crear sala cooperativa", Color("#e9c46a"), Color(0, 0, 0, 0), Color("#e9c46a"), 14, 40)
	host_btn.name = "host"
	host_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	host_btn.pressed.connect(host_room)
	coop_row.add_child(host_btn)
	var jr := HBoxContainer.new()
	code_input = LineEdit.new()
	code_input.placeholder_text = "IP:PUERTO"
	code_input.custom_minimum_size = Vector2(200, 40)
	code_input.text_submitted.connect(func(_t): join_room())
	jr.add_child(code_input)
	var join_btn := Kit.button("Unirse a una sala", Color("#e9c46a"), Color(0, 0, 0, 0), Color("#e9c46a"), 14, 40)
	join_btn.name = "join"
	join_btn.pressed.connect(join_room)
	jr.add_child(join_btn)
	coop_row.add_child(jr)
	v.add_child(coop_row)
	net_label = Kit.label("", 13, Color("#ffb070"))
	v.add_child(net_label)
	load_label = Kit.label("Cargando el mundo…", 13, Color("#aaa59c"))
	v.add_child(load_label)
	room_label = Kit.label("", 12, Color("#9ae8a8"))
	room_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	room_label.position = Vector2(-260, 64)
	room_label.size = Vector2(250, 60)
	room_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(room_label)


# ---------------- open / close ----------------
static func ui(w_) -> String:
	return Interact.ui(w_)


func open_inv() -> void:
	Interact.open_inv(w)
	inv.refresh_inv(w)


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
		["clear mobs", "Limpiar criaturas"], ["giveall", "Todos los objetos"], ["fusion test", "Probar fusión"], ["build unlockall", "Gratis: %s" % ("sí" if P.adm.free else "no")]]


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
	play_btn.text = "Continuar"
	name_input.visible = false
	if main != null and main.get("saves_enabled") and w.generated:
		load("res://scripts/sim/save_game.gd").save(w)


func _coop():
	return main.get("coop") if main != null else null


## hostRoom(): needs the generated world (main creates coop when the world is ready)
func host_room() -> void:
	var c = _coop()
	if c == null:
		net_label.text = "Cargando el mundo…"
		return
	c.name = my_name()
	if c.host_room() == OK:
		start_game()
	net_label.text = c.net_msg


## joinRoom(): 'Conectando…'; the game starts when the host's welcome arrives
func join_room() -> void:
	var c = _coop()
	if c == null:
		net_label.text = "Cargando el mundo…"
		return
	c.name = my_name()
	_joining = c.join_room(code_input.text) == OK
	net_label.text = c.net_msg


## function startGame()
func start_game() -> void:
	start.visible = false
	coop_row.visible = false
	name_input.visible = false # .card.on .pre{display:none}
	if w != null:
		w.playing = true
	var first := not started
	started = true
	if w != null and first:
		w.msg(hud.place_name(w))
		if not w.has_meta("tip_shown"):
			w.set_meta("tip_shown", 1)
			_tip_t = 2.6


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
		# keys do nothing on the start card (if(!playing)return), except typing in its fields (name, room code)
		return not (name_input.has_focus() or code_input.has_focus())
	match ui(w):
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
			if k == KEY_ESCAPE or ((k == KEY_I or k == KEY_TAB) and not e.echo):
				close_panels()
			return true
	if not w.playing or e.echo:
		return false
	if k == KEY_I or k == KEY_TAB:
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


## true while the game must not read movement keys (reference: keys.clear() on open, playing=false on pause)
func blocks_game() -> bool:
	return w != null and (w.ui_open or start.visible or not w.playing)


# ---------------- per frame ----------------
func _sync_panels() -> void:
	var u := ui(w)
	if u != "" and not w.ui_open:
		w.ui_open = true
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
	if start.visible:
		w.playing = false
		load_label.text = "" if w.generated else "Cargando el mundo…"
		var c = _coop()
		if c != null:
			if _joining and c.welcomed:
				_joining = false
				start_game()
			if c.net_msg != "":
				net_label.text = c.net_msg
	var cr = _coop()
	room_label.text = cr.room_hud() if cr != null else ""
	_sync_panels()
	if _tip_t > 0:
		_tip_t -= dt
		if _tip_t <= 0:
			w.msg("Salta tres veces (Espacio) para volar")
	hud.player_name = my_name()
	hud.ui_open = w.ui_open
	hud.refresh(w, prompt, dt)
	var want_free: bool = w.ui_open or start.visible
	if want_free != mouse_free:
		mouse_free = want_free
		if DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if want_free else Input.MOUSE_MODE_CAPTURED
