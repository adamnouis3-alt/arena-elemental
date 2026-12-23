## HUD (mundo.html "HUD" ~1871-1921 + the #bars/#boss/#alarm/#compass/#clock/#hot/#spell/#prompt/#msg/
## #hurt/#qt/#res/#build markup and CSS at the top of the file). Drawn with Control nodes.
## refresh(w, prompt[, dt]) is called every frame. Pure text helpers (place_name, clock_text, boss_info,
## alarm_info, qt_text, res_text) are static so tests can assert them without a scene.
## Side effects kept from the reference's hud(): place change → msg(place), lair warning msg
## ("<boss> · nivel recomendado N", L.warned), camp.found when the player is < 120 m (campVis uses the
## camera position; the player position is used here). The dusk/dawn message is weather.gd's.
## Not ported: co-op #room line, touch layout, CSS transitions/animations (alarm .hot pulse is a colour swap).
extends CanvasLayer

const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Weather := preload("res://scripts/sim/weather.gd")
const JS := preload("res://scripts/core/jsmath.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Duel := preload("res://scripts/sim/duel.gd")
const Inv := preload("res://scripts/sim/inventory_ops.gd")
const Building := preload("res://scripts/sim/building.gd")
const Kit := preload("res://scripts/game/ui_kit.gd")
const St := preload("res://scripts/game/hud_style.gd")
const Minimap := preload("res://scripts/game/hud_minimap.gd")
const Tiers := preload("res://scripts/data/weapon_tiers.gd")

const CP := ["N", "NE", "E", "SE", "S", "SO", "O", "NO"]
const TXT := Color("#f1ece4")

var bars := {}
var bars_bg: Panel # marco detrás de las barras (estilo anime)
var bars_box: VBoxContainer
var pname: Label
var lvl_label: Label
var res_box: VBoxContainer # avisos de objetos conseguidos (se desvanecen); el inventario completo está en el menú I
var boss_box: VBoxContainer
var boss_name: Label
var boss_bar: ProgressBar
var alarm_box: VBoxContainer
var alarm_name: Label
var alarm_bar: ProgressBar
var compass: Control
var cp_labels: Array = []
var lair_labels: Array = []
var camp_labels: Array = []
var dng_labels: Array = [] # dungeons, treasure, bounty board (dungeon_sim.gd marks)
var vil_label: Label
var clock: Label
var clock_place: Label
var wx_label: Label # clima realista: "Lluvia · 12 °C" bajo el lugar
var cross: Panel
var spell_label: Label
var spell_small: Label
var spell_box: HBoxContainer
var prompt_panel: PanelContainer
var prompt_label: Label
var hot_box: HBoxContainer
var slots: Array = [] # [{panel, cd}]
var build_panel: PanelContainer
var build_label: RichTextLabel
var msg_label: Label
var hurt: TextureRect
## capture.gd: the screen dims while knocked out / dragged, with «Inconsciente…»; «Sigilo» while sneaking
var ko_dim: ColorRect
var ko_label: Label
var sneak_label: Label
var quest_label: RichTextLabel
var skin # hud_skin.gd: piezas del estilo nuevo (equipo)
var new_style := true # Opciones → Estilo de HUD (Nuevo / Clásico)
var player_name := "Explorador"
var ui_open := false # set by ui_root: hides #qt while a panel is open
var _msg_key := ""
var _msg_t := 0.0
var _msg_a := 0.0
var _place := ""
var _clock_s := 0.0
# ---- HUD de fantasía oscura (hud_style.gd): minimapa, paneles con marco, armas equipadas, misiones
var minimap: Control
var name_plate: Control
var bar_txt := {} # hp / mp / xp → Label con «actual / máximo»
var _bar_k := {}
var weap_panel: Control
var weap_rows: VBoxContainer
var _weap_k := ""
var quest_panel: Control
var quest_box: VBoxContainer
var quest_title: Label
var _quest_k := ""
var info_panel: Control
var info_box: HBoxContainer
var info_icon: TextureRect
var info_time: Label
var info_place: Label
var hot_frame: Control
var place_panel: Control
var quest_next: VBoxContainer
var quest_n_title: Label
var quest_n_desc: Label
var quest_n_prog: Label
var quest_sep: Control
var quest_min: Button
var quest_folded := false
var compass_deco: Control
var _mm_n := 0
const W_COL := 300.0 # ancho de la columna izquierda
const SLOT := 60.0
const MM := 196.0 # diámetro del minimapa
const QW := 340.0 # ancho del panel de misiones


func _init() -> void:
	layer = 1
	_build_bars()
	_build_center()
	_build_right()
	_build_bottom()
	skin = load("res://scripts/game/hud_skin.gd").new()
	add_child(skin)
	set_style("nuevo")


# ---------------- construction ----------------
func _anchor_top_center(c: Control, top: float, width: float) -> void:
	c.anchor_left = 0.5
	c.anchor_right = 0.5
	c.offset_left = -width / 2
	c.offset_right = width / 2
	c.offset_top = top


func _build_bars() -> void:
	# minimapa circular arriba a la izquierda
	minimap = Minimap.new()
	minimap.name = "minimapa"
	minimap.position = Vector2(18, 12)
	minimap.size = Vector2(MM, MM)
	minimap.set_font(St.font(true))
	add_child(minimap)
	name_plate = Control.new() # el nombre lo guarda pname (pruebas, guardado); en pantalla no hace falta
	name_plate.visible = false
	add_child(name_plate)
	pname = Kit.label("Explorador", 14, St.TXT, true)
	name_plate.add_child(pname)
	bars_bg = Panel.new() # sin marco: las barras van sueltas bajo el minimapa, como en la referencia
	bars_bg.name = "marco_barras"
	bars_bg.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	bars_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bars_bg)
	var box := VBoxContainer.new()
	box.position = Vector2(20, 12 + MM + 16)
	box.add_theme_constant_override("separation", 9)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	bars_box = box
	lvl_label = Kit.label("Nv 1", 14, St.TXT, true)
	St.restyle(lvl_label, 14, St.TXT)
	# salud y maná: icono y barra gruesa con «actual / máximo» dentro; experiencia: «EXP», barra con el nivel
	# dentro y el tanto por ciento a la derecha
	for spec in [["hp", "salud", "#e8344f", "#ff5a6e"], ["mp", "mana", "#2f6dff", "#6fa2ff"], ["xp", "", "#7fb3d4", "#a2c1d4"]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(row)
		var lead: Control
		if spec[0] == "xp":
			lead = St.label("EXP", 13, St.DIM, true)
			lead.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		else:
			lead = St.icon_rect(spec[1], Color(spec[3]), 26)
		lead.custom_minimum_size = Vector2(30, 22)
		lead.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(lead)
		var bw := 214 if spec[0] == "xp" else 256
		var pb := Kit.bar(20 if spec[0] != "xp" else 18, Color(spec[2]), bw)
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pb.name = spec[0]
		row.add_child(pb)
		bars[spec[0]] = pb
		var inner: Label = lvl_label if spec[0] == "xp" else St.label("", 13, Color.WHITE, true)
		inner.set_anchors_preset(Control.PRESET_FULL_RECT)
		inner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		inner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		inner.add_theme_constant_override("outline_size", 5)
		inner.add_theme_color_override("font_outline_color", Color(0.07, 0.051, 0.028, 0.95))
		pb.add_child(inner)
		if spec[0] == "xp":
			var pc := St.label("", 13, St.TXT, true)
			pc.custom_minimum_size.x = 36
			pc.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(pc)
			bar_txt.xp = pc
		else:
			bar_txt[spec[0]] = inner
	var small := HBoxContainer.new() # aguante, comida y agua: fila fina
	small.add_theme_constant_override("separation", 6)
	small.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(small)
	var lead2 := Control.new()
	lead2.custom_minimum_size = Vector2(32, 0)
	lead2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	small.add_child(lead2)
	for spec in [["st", "aguante", "#e6c05a"], ["fd", "comida", "#ff9a3a"], ["wt", "agua", "#36c6e8"]]:
		small.add_child(St.icon_rect(spec[1], Color(spec[2]), 13))
		var pb := Kit.bar(6, Color(spec[2]), 64)
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pb.name = spec[0]
		small.add_child(pb)
		bars[spec[0]] = pb
	# el orden de bars es el de la referencia (las pruebas lo comprueban)
	var ordered := {}
	for k in ["hp", "mp", "st", "fd", "wt", "xp"]:
		ordered[k] = bars[k]
	bars = ordered
	res_box = VBoxContainer.new()
	res_box.name = "avisos_objetos"
	res_box.custom_minimum_size = Vector2(W_COL, 0)
	res_box.add_theme_constant_override("separation", 3)
	res_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(res_box)
	_build_weapons()


## Armas equipadas: columna de casillas numeradas a la izquierda; la de la mano (principal) con borde dorado.
## Orden: principal, secundaria (X la cambia) y la mejor de la mochila (reserva). Se rehace al cambiar el equipo.
func _build_weapons() -> void:
	weap_panel = Control.new()
	weap_panel.name = "armas"
	weap_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(weap_panel)
	weap_rows = VBoxContainer.new()
	weap_rows.add_theme_constant_override("separation", 12)
	weap_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weap_panel.add_child(weap_rows)


func _build_center() -> void:
	# #compass
	compass = Control.new()
	_anchor_top_center(compass, 12, 420)
	compass.offset_bottom = 12 + 26
	compass.clip_contents = true
	compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(compass)
	compass.offset_bottom = 12 + 30
	# cinta: placa de puntas en ángulo con filete dorado; fuera, dos alas doradas (otro nodo: la brújula recorta)
	compass_deco = Control.new()
	compass_deco.name = "cinta"
	_anchor_top_center(compass_deco, 12, 420 + 2 * 110)
	compass_deco.offset_bottom = 12 + 30
	compass_deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	compass_deco.draw.connect(_draw_compass_deco)
	add_child(compass_deco)
	move_child(compass_deco, compass.get_index())
	for c in CP:
		var l := Kit.label(c, 13 if c.length() > 1 else 15, TXT * Color(1, 1, 1, 0.78 if c.length() > 1 else 1.0), true)
		St.restyle(l)
		l.position.y = 5 if c.length() > 1 else 3
		compass.add_child(l)
		cp_labels.append(l)
	vil_label = Kit.label("", 13, Color("#ffe08a"), true)
	St.restyle(vil_label)
	vil_label.position.y = 6
	compass.add_child(vil_label)
	# #boss
	boss_box = VBoxContainer.new()
	_anchor_top_center(boss_box, 46, 460)
	boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_box.visible = false
	add_child(boss_box)
	boss_name = Kit.label("", 18, Color("#ffe9e0"), true)
	boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Kit.outline(boss_name, 6, Color(0.25, 0.02, 0.08, 0.95)) # contorno rojo oscuro: jefe
	boss_box.add_child(boss_name)
	boss_bar = Kit.bar(14, Color("#ff3b4e"))
	boss_box.add_child(boss_bar)
	# #alarm
	alarm_box = VBoxContainer.new()
	_anchor_top_center(alarm_box, 92, 380)
	alarm_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	alarm_box.visible = false
	add_child(alarm_box)
	alarm_name = Kit.label("", 14, Color("#ffb070"), true)
	alarm_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	alarm_box.add_child(alarm_name)
	alarm_bar = Kit.bar(9, Color("#ff7a1d"))
	alarm_box.add_child(alarm_bar)
	# #build
	build_panel = PanelContainer.new()
	_anchor_top_center(build_panel, 64, 900)
	build_panel.add_theme_stylebox_override("panel", Kit.panel(Kit.A_BG, 12, 8))
	build_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Kit.ornate(build_panel, 12, false)
	build_panel.visible = false
	add_child(build_panel)
	build_label = RichTextLabel.new()
	build_label.bbcode_enabled = true
	build_label.fit_content = true
	build_label.scroll_active = false
	build_label.add_theme_font_size_override("normal_font_size", 13)
	build_label.add_theme_constant_override("outline_size", 3)
	build_label.add_theme_color_override("font_outline_color", Kit.A_INK)
	build_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	build_panel.add_child(build_label)
	# #cross
	cross = Panel.new()
	cross.anchor_left = 0.5
	cross.anchor_right = 0.5
	cross.anchor_top = 0.5
	cross.anchor_bottom = 0.5
	cross.offset_left = -9
	cross.offset_right = 9
	cross.offset_top = -9
	cross.offset_bottom = 9
	var crs := Kit.box(Color(0, 0, 0, 0), Color(1, 1, 1, 0.9), 9, 2, 0)
	crs.shadow_color = Color(Kit.A_INK, 0.5) # sombra oscura: la mira se ve también sobre cielo claro
	crs.shadow_size = 2
	cross.add_theme_stylebox_override("panel", crs)
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cross)
	var dot := Panel.new()
	dot.position = Vector2(7, 7)
	dot.size = Vector2(4, 4)
	dot.add_theme_stylebox_override("panel", Kit.box(Color.WHITE, Color(0, 0, 0, 0), 2, 0, 0))
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cross.add_child(dot)
	# #msg
	msg_label = Kit.label("", 30, Color("#fff6e0"), true)
	Kit.outline(msg_label, 8)
	msg_label.anchor_left = 0.05
	msg_label.anchor_right = 0.95
	msg_label.anchor_top = 0.22
	msg_label.anchor_bottom = 0.22
	msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg_label.modulate.a = 0.0
	St.restyle(msg_label, 30, Color("#fff3dc"))
	add_child(msg_label)
	# #hurt: radial-gradient(ellipse at center, transparent 45%, rgba(190,20,20,.8))
	hurt = TextureRect.new()
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(0.745, 0.078, 0.078, 0), Color(0.745, 0.078, 0.078, 0), Color(0.745, 0.078, 0.078, 0.8)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.2, 0.5)
	gt.width = 256
	gt.height = 256
	hurt.texture = gt
	hurt.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hurt.stretch_mode = TextureRect.STRETCH_SCALE
	hurt.anchor_right = 1.0
	hurt.anchor_bottom = 1.0
	hurt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hurt.modulate.a = 0.0
	add_child(hurt)
	move_child(hurt, 0)
	ko_dim = ColorRect.new()
	ko_dim.color = Color(0.044, 0.034, 0.022, 0.0)
	ko_dim.anchor_right = 1.0
	ko_dim.anchor_bottom = 1.0
	ko_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ko_dim)
	move_child(ko_dim, 1)
	ko_label = Kit.label("Inconsciente…", 30, Color("#c8d0e8"), true)
	ko_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ko_label.anchor_left = 0.0
	ko_label.anchor_right = 1.0
	ko_label.anchor_top = 0.42
	ko_label.anchor_bottom = 0.42
	ko_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ko_label.visible = false
	add_child(ko_label)
	sneak_label = Kit.label("Sigilo", 15, Color("#a8d8a0"), true)
	sneak_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sneak_label.anchor_left = 0.0
	sneak_label.anchor_right = 1.0
	sneak_label.anchor_top = 0.7
	sneak_label.anchor_bottom = 0.7
	sneak_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sneak_label.visible = false
	add_child(sneak_label)


func _build_right() -> void:
	# arriba a la derecha: placa de la hora (luna o sol) y debajo la del lugar; clock y clock_place guardan
	# el texto de siempre (pruebas, otros sistemas)
	info_panel = Control.new()
	info_panel.name = "hora"
	info_panel.anchor_left = 1.0
	info_panel.anchor_right = 1.0
	info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	St.plate(info_panel)
	add_child(info_panel)
	info_box = HBoxContainer.new()
	info_box.position = Vector2(22, 3)
	info_box.add_theme_constant_override("separation", 8)
	info_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_panel.add_child(info_box)
	info_icon = St.icon_rect("luna", Color("#fceac6"), 22)
	info_box.add_child(info_icon)
	info_time = St.label("", 19, St.TXT, true)
	info_box.add_child(info_time)
	place_panel = Control.new()
	place_panel.name = "lugar"
	place_panel.anchor_left = 1.0
	place_panel.anchor_right = 1.0
	place_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	St.plate(place_panel)
	add_child(place_panel)
	var pb := HBoxContainer.new()
	pb.position = Vector2(20, 5)
	pb.add_theme_constant_override("separation", 10)
	pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	place_panel.add_child(pb)
	pb.add_child(St.icon_rect("luna", Color("#94bcd4"), 24))
	info_place = St.label("", 18, St.TXT, true)
	pb.add_child(info_place)
	var cbox := VBoxContainer.new()
	cbox.visible = false
	cbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cbox)
	clock = Kit.label("", 15, TXT, true)
	cbox.add_child(clock)
	clock_place = Kit.label("", 14, TXT)
	cbox.add_child(clock_place)
	wx_label = Kit.label("", 13, TXT) # clima (weather.gd hud_text)
	Kit.outline(wx_label, 4)
	wx_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	wx_label.anchor_left = 1.0
	wx_label.anchor_right = 1.0
	wx_label.offset_left = -260
	wx_label.offset_right = -20
	wx_label.offset_top = 84
	wx_label.offset_bottom = 103
	add_child(wx_label)
	# panel de misiones: emblema, título y botón de plegar; la misión actual (dorada, con su progreso) y la
	# siguiente de la historia, separadas por una línea
	quest_panel = St.panel(Vector2(QW, 120), 52)
	quest_panel.name = "misiones"
	quest_panel.anchor_left = 1.0
	quest_panel.anchor_right = 1.0
	quest_panel.offset_left = -QW - 16
	quest_panel.offset_right = -16
	add_child(quest_panel)
	var em := Control.new() # emblema: rombo dorado con el libro dentro, montado sobre el borde izquierdo
	em.position = Vector2(-10, 4)
	em.size = Vector2(44, 44)
	em.mouse_filter = Control.MOUSE_FILTER_IGNORE
	em.draw.connect(func():
		var c := Vector2(22, 22)
		var pts := PackedVector2Array([c + Vector2(0, -21), c + Vector2(21, 0), c + Vector2(0, 21), c + Vector2(-21, 0)])
		em.draw_colored_polygon(pts, Color(0.158, 0.117, 0.071, 1.0))
		pts.append(pts[0])
		em.draw_polyline(pts, St.GOLD, 1.6, true)
		var inn := PackedVector2Array([c + Vector2(0, -16), c + Vector2(16, 0), c + Vector2(0, 16), c + Vector2(-16, 0), c + Vector2(0, -16)])
		em.draw_polyline(inn, Color(St.GOLD, 0.4), 1.0, true))
	quest_panel.add_child(em)
	var ei := St.icon_rect("libro", St.GOLD, 22)
	ei.position = Vector2(11, 15)
	ei.size = Vector2(22, 22)
	em.add_child(ei)
	var qt := St.label("Misiones", 23, St.TXT, true)
	qt.position = Vector2(44, 9)
	quest_panel.add_child(qt)
	quest_min = Button.new()
	quest_min.name = "plegar_misiones"
	quest_min.text = "−"
	quest_min.focus_mode = Control.FOCUS_NONE
	quest_min.tooltip_text = "Plegar / desplegar"
	quest_min.anchor_left = 1.0
	quest_min.anchor_right = 1.0
	quest_min.offset_left = -42
	quest_min.offset_right = -16
	quest_min.offset_top = 14
	quest_min.offset_bottom = 40
	quest_min.add_theme_font_override("font", St.font(true))
	quest_min.add_theme_font_size_override("font_size", 16)
	quest_min.add_theme_color_override("font_color", St.TXT)
	for st in ["normal", "hover", "pressed"]:
		quest_min.add_theme_stylebox_override(st, Kit.box(Color(0.104, 0.078, 0.048, 0.9) if st != "hover" else Color(0.314, 0.237, 0.149, 0.95), St.GOLD, 4, 1, 0))
	quest_min.pressed.connect(func():
		quest_folded = not quest_folded
		quest_min.text = "+" if quest_folded else "−")
	quest_panel.add_child(quest_min)
	quest_box = VBoxContainer.new()
	quest_box.position = Vector2(16, 64)
	quest_box.custom_minimum_size = Vector2(QW - 32, 0)
	quest_box.add_theme_constant_override("separation", 10)
	quest_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quest_panel.add_child(quest_box)
	var cur := HBoxContainer.new()
	cur.add_theme_constant_override("separation", 10)
	cur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quest_box.add_child(cur)
	var d1 := St.icon_rect("rombo_g", St.GOLD, 22)
	d1.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	cur.add_child(d1)
	var cv := VBoxContainer.new()
	cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cv.add_theme_constant_override("separation", 2)
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cur.add_child(cv)
	quest_title = St.label("", 18, Color("#ffcf5a"), true)
	cv.add_child(quest_title)
	# #qt: la tarea de ahora y su progreso a la derecha
	quest_label = RichTextLabel.new()
	quest_label.bbcode_enabled = true
	quest_label.fit_content = true
	quest_label.scroll_active = false
	quest_label.custom_minimum_size = Vector2(QW - 64, 0)
	quest_label.add_theme_font_override("normal_font", St.font(false))
	quest_label.add_theme_font_override("bold_font", St.font(true))
	quest_label.add_theme_font_size_override("normal_font_size", 14)
	quest_label.add_theme_font_size_override("bold_font_size", 14)
	quest_label.add_theme_color_override("default_color", St.TXT)
	quest_label.add_theme_constant_override("outline_size", 4)
	quest_label.add_theme_color_override("font_outline_color", St.INK)
	quest_label.add_theme_constant_override("line_separation", 4)
	quest_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(quest_label)
	quest_sep = Control.new()
	quest_sep.custom_minimum_size = Vector2(QW - 32, 1)
	quest_sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quest_sep.draw.connect(func():
		var w2 := quest_sep.size.x
		quest_sep.draw_polyline_colors(PackedVector2Array([Vector2(0, 0), Vector2(w2 * 0.5, 0), Vector2(w2, 0)]),
			PackedColorArray([Color(St.GOLD, 0.05), Color(St.GOLD, 0.45), Color(St.GOLD, 0.05)]), 1.0))
	quest_box.add_child(quest_sep)
	var nx := HBoxContainer.new()
	nx.add_theme_constant_override("separation", 10)
	nx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quest_box.add_child(nx)
	var d2 := St.icon_rect("rombo_g", Color("#9abed4"), 22)
	d2.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	nx.add_child(d2)
	quest_next = VBoxContainer.new()
	quest_next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quest_next.add_theme_constant_override("separation", 2)
	quest_next.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nx.add_child(quest_next)
	quest_n_title = St.label("", 17, St.TXT, true)
	quest_next.add_child(quest_n_title)
	quest_n_desc = St.label("", 14, St.DIM)
	quest_n_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	quest_n_desc.custom_minimum_size.x = QW - 64
	quest_next.add_child(quest_n_desc)
	quest_n_prog = St.label("", 14, St.TXT, true)
	quest_n_prog.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	quest_next.add_child(quest_n_prog)


func _build_bottom() -> void:
	# #hot: 8 casillas (una por elemento, magic_data.gd) con su tecla debajo y dos alas doradas a los lados
	var wing := 74.0
	var fw := 8 * SLOT + 7 * 12 + 2 * wing
	hot_frame = Control.new()
	hot_frame.name = "barra_habilidades"
	hot_frame.anchor_left = 0.5
	hot_frame.anchor_right = 0.5
	hot_frame.anchor_top = 1.0
	hot_frame.anchor_bottom = 1.0
	hot_frame.offset_left = -fw / 2.0
	hot_frame.offset_right = fw / 2.0
	hot_frame.offset_top = -12 - SLOT - 22
	hot_frame.offset_bottom = -12
	hot_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hot_frame.draw.connect(_draw_hot_wings)
	add_child(hot_frame)
	hot_box = HBoxContainer.new()
	hot_box.position = Vector2(wing, 0)
	hot_box.add_theme_constant_override("separation", 12)
	hot_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hot_frame.add_child(hot_box)
	var Magic = load("res://scripts/data/magic_data.gd")
	var KEYS: Array = Magic.ELEMS
	var EL: Dictionary = Magic.EL
	for i in KEYS.size():
		var k: String = KEYS[i]
		var col := Color(EL[k].c)
		var p := Panel.new()
		p.custom_minimum_size = Vector2(SLOT, SLOT + 22)
		p.clip_contents = false
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		hot_box.add_child(p)
		var face := Panel.new() # la casilla: fondo oscuro con resplandor del elemento y borde (_style_slots)
		face.name = "cara"
		face.position = Vector2.ZERO
		face.size = Vector2(SLOT, SLOT)
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(face)
		var glow := TextureRect.new()
		glow.texture = St.glow_tex()
		glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		glow.stretch_mode = TextureRect.STRETCH_SCALE
		glow.position = Vector2(4, 4)
		glow.size = Vector2(SLOT - 8, SLOT - 8)
		glow.modulate = Color(col, 0.55)
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.add_child(glow)
		var ic := St.icon_rect(k, col.lightened(0.25), 36)
		ic.position = Vector2((SLOT - 36) / 2.0, (SLOT - 36) / 2.0)
		ic.size = Vector2(36, 36)
		face.add_child(ic)
		var nl := Kit.label(String(EL[k].n), 11, TXT, true) # el nombre lo dice la línea de hechizo de arriba
		nl.visible = false
		p.add_child(nl)
		var cd := Panel.new() # sombra de carga / enfriamiento
		var cds := Kit.box(Color(0.052, 0.038, 0.021, 0.62), Color(0, 0, 0, 0), 0, 0, 0)
		cds.corner_radius_bottom_left = 8
		cds.corner_radius_bottom_right = 8
		cd.add_theme_stylebox_override("panel", cds)
		cd.anchor_left = 0
		cd.anchor_right = 1
		cd.anchor_top = 1
		cd.anchor_bottom = 1
		cd.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.add_child(cd)
		var key := Panel.new() # tecla: plaquita oscura con filete dorado bajo la casilla
		key.position = Vector2(SLOT / 2.0 - 12, SLOT - 4)
		key.size = Vector2(24, 24)
		var ks := Kit.box(Color(0.096, 0.071, 0.042, 0.97), Color(St.GOLD, 0.85), 4, 1, 0)
		key.add_theme_stylebox_override("panel", ks)
		key.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(key)
		var kl := St.label(str(i + 1), 14, St.TXT, true)
		kl.set_anchors_preset(Control.PRESET_FULL_RECT)
		kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		kl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		key.add_child(kl)
		slots.append({"panel": face, "cd": cd, "name": nl, "col": col})
	_style_slots(-1)
	# #spell
	spell_box = HBoxContainer.new()
	spell_box.anchor_left = 0.5
	spell_box.anchor_right = 0.5
	spell_box.anchor_top = 1.0
	spell_box.anchor_bottom = 1.0
	spell_box.offset_left = -400
	spell_box.offset_right = 400
	spell_box.offset_top = -12 - SLOT - 22 - 34
	spell_box.offset_bottom = -12 - SLOT - 22 - 10
	spell_box.alignment = BoxContainer.ALIGNMENT_CENTER
	spell_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(spell_box)
	spell_label = Kit.label("", 15, TXT, true)
	spell_box.add_child(spell_label)
	St.restyle(spell_label, 15)
	spell_small = Kit.label("", 14, TXT)
	St.restyle(spell_small, 14)
	Kit.outline(spell_small, 4)
	spell_box.add_child(spell_small)
	# #prompt
	prompt_panel = PanelContainer.new()
	prompt_panel.anchor_left = 0.5
	prompt_panel.anchor_right = 0.5
	prompt_panel.anchor_top = 1.0
	prompt_panel.anchor_bottom = 1.0
	prompt_panel.offset_top = -160 - 32
	prompt_panel.offset_bottom = -160
	prompt_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var pst := Kit.panel(Kit.A_BG, 12, 6)
	pst.content_margin_left = 14
	pst.content_margin_right = 14
	prompt_panel.add_theme_stylebox_override("panel", pst)
	prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_panel.visible = false
	add_child(prompt_panel)
	prompt_label = Kit.label("", 15, TXT, true)
	St.restyle(prompt_label, 15)
	prompt_panel.add_child(prompt_label)


func _style_slots(sel: int) -> void:
	for i in slots.size():
		var on := i == sel
		var c: Color = slots[i].col
		# casilla oscura con borde del color de su elemento; la elegida: borde dorado grueso y halo del elemento
		var sb := Kit.box(Color(0.096, 0.071, 0.042, 0.94).lerp(c.darkened(0.55), 0.35 if on else 0.12), St.GOLD if on else Color(c.lerp(St.GOLD, 0.35), 0.7), 9, 2 if on else 1, 0)
		sb.shadow_color = Color(c, 0.6) if on else Color(0, 0, 0, 0.4)
		sb.shadow_size = 14 if on else 4
		slots[i].panel.add_theme_stylebox_override("panel", sb)
		slots[i].name.add_theme_color_override("font_color", Color.WHITE if on else TXT * Color(1, 1, 1, 0.85))
		slots[i].on = on


## Estilo de HUD: "nuevo" enciende hud_skin.gd y esconde las piezas que reemplaza (se mantienen aviso, jefe, alarma,
## noticias, indicaciones y construcción); "clasico" deja el HUD de fantasía oscura (minimapa, armas, misiones).
func set_style(st: String) -> void:
	new_style = st != "clasico"
	skin.visible = new_style
	var up := 20.0 if new_style else 0.0 # el texto del hechizo y el aviso suben sobre la barra nueva
	spell_box.offset_top = -84 - 22 - up
	spell_box.offset_bottom = -84 - up
	prompt_panel.offset_top = -116 - 32 - up
	prompt_panel.offset_bottom = -116 - up
	if not new_style:
		for pb in bars:
			bars[pb].visible = true
		for n in [compass, hot_box, quest_label, clock, clock_place, wx_label]:
			n.visible = true
		bars_box.position = Vector2(20, 12 + MM + 16)


## Cada fotograma en estilo nuevo: apaga lo que ya dibuja el skin (también las piezas del HUD de fantasía oscura)
## y le pasa los datos.
func _apply_new(w, hi: Dictionary, cdp: float) -> void:
	var Sp = load("res://scripts/sim/spells.gd")
	for n in [bars_bg, compass, hot_box, quest_label, clock, clock_place, wx_label, pname.get_parent(), minimap, weap_panel,
			hot_frame, info_panel, compass_deco, place_panel, quest_panel, bars_box, spell_box, msg_label, ko_label,
			sneak_label, boss_box, alarm_box, cross]:
		n.visible = false # el skin dibuja barras, misiones, minimapa y armas: nada del HUD de fantasía oscura encima
	# recursos (comida, agua…) justo debajo de las barras del skin
	res_box.position = Vector2(24, skin.bars_bottom() + 14) * skin.k
	var P = w.P
	skin.update(w, cdp, Sp.charge_frac(P) if P.chan != null else -1.0, float(hi.opacity), String(w.get_meta("ui", "")) == "map")


# ---------------- reference text helpers ----------------
## function placeName()
static func place_name(w) -> String:
	var P = w.P
	var x: float = P.pos.x
	var z: float = P.pos.z
	var d := JS.hypot(x, z)
	var h := Terrain.ground(x, z)
	if Terrain.valley:
		var region: String=preload("res://landscape/trail_plan.gd").zone(Vector2(x,z))
		if region!="": return region
		var gate=preload("res://landscape/valley_portal.gd")
		if gate.enabled() and Vector2(x,z).distance_to(gate.SITE)<gate.RING_R+3.: return "La Puerta · Planta 1"
		var lake=preload("res://landscape/valley_lake.gd")
		var at:=Vector2(x,z)
		if lake.enabled() and lake.BOUNDS.has_point(at) and lake.shape(at)<1.17:
			return "Lago del Aliso · Planta 1"
		var coast=preload("res://landscape/valley_coast.gd")
		if coast.enabled() and z>422. and z<578. and x>coast.shoreline(z)-20.: return "Playa de Levante · Planta 1"
		if h<.30: return "Vado del Pinar"
		if z< -460.: return "Cresta norte · Planta 1"
		if x< -225.: return "Risco oeste · Planta 1"
		if x>300.: return "Pradera oriental · Planta 1"
		return "El Valle de la Puerta · Planta 1"
	if d < Terrain.PLAZA + 4:
		return "Santuario de los Elementos" + ("" if Terrain.planta == 1 else " · planta %d" % Terrain.planta)
	var dn: String = load("res://scripts/sim/dungeon_sim.gd").place_name(w, P.pos) # mazmorras (dungeon_sim.gd)
	if dn != "":
		return dn
	var mk: String = load("res://scripts/sim/civs.gd").place_name(w, x, z) # mercados y territorios
	if mk != "":
		return mk
	var lm := Landmarks.name_at(w, x, z)
	if lm != "":
		return lm
	for L in w.lairs:
		if JS.hypot(L.x - x, L.z - z) < 34:
			return "Guarida: " + String(Ref.mob(L.k).n)
	for f in w.fires:
		if JS.hypot(f.x - x, f.z - z) < 12:
			return "Campamento"
	for r in w.ruins:
		if JS.hypot(r.x - x, r.z - z) < 16:
			return "Ruinas antiguas"
	for c in w.camps:
		if JS.hypot(c.x - x, c.z - z) < float(c.R) + 8:
			return "%s · nivel %d" % [c.n, int(c.lvl)]
	var V = w.village
	if V != null and JS.hypot(V.x - x, V.z - z) < 20:
		return "Aldea de Ilia"
	if Terrain.planta == 2: # ciudades de los clanes (plantas/planta2.gd)
		var rn: String = Terrain.Planta2.region_name(x, z)
		if rn != "":
			return rn
	var bi := Terrain.biome(x, z)
	if h < 0.5:
		return "Lago"
	if h > 40:
		return "Cumbres nevadas"
	if bi == "desierto":
		return "Desierto de Ámbar"
	if bi == "tundra":
		return "Tundra helada"
	if h > 18:
		return "Montañas"
	return "Bosque" if w.cols.blocked(x, z, 4) else "Praderas"


## tod=(dayT%1)*24 → "HH:MM ☀|☾"
static func clock_text(w) -> String:
	var tod: float = fmod(w.day_t, 1.0) * 24
	var hh := int(floor(tod))
	var mm := int(floor((tod - hh) * 60))
	return "%02d:%02d %s" % [hh, mm, "☾" if w.is_night() else "☀"]


## #boss: nearest qualifying boss / goblin king (the last match in ents order wins, as in the reference)
static func boss_info(w):
	var P = w.P
	var bo = null
	for o in w.ents:
		if not (o.boss or o.kind == "gob_rey") or o.dead or o.gone:
			continue
		var d := JS.hypot(o.pos.x - P.pos.x, o.pos.z - P.pos.z)
		if o.boss:
			if d < 50 and (o.hp < o.max or d < 34) and not (o.kind == "zorro_nueve_colas" and not o.fight and o.hp >= o.max):
				bo = o
		elif d < 40 and (o.hp < o.max or int(o.pose) == 1 or float(o.angry) > 0):
			bo = o
	if bo == null:
		return null
	var n: String
	if bo.boss:
		n = Combat.mob_name(bo)
	else:
		n = "%s · Nv %d · %s" % [Combat.mob_name(bo), int(bo.lvl), Ref.t("RARS")[int(bo.rar)].n]
	return {"text": n, "pct": maxf(0, float(bo.hp) / float(bo.max) * 100)}


## #alarm: nearest camp with alarm > 0 within 80 m
static func alarm_info(w):
	var P = w.P
	var ca = null
	var bd := 80.0
	for c in w.camps:
		var d := JS.hypot(c.x - P.pos.x, c.z - P.pos.z)
		if float(c.get("alarm", 0)) > 0 and d < bd:
			bd = d
			ca = c
	if ca == null:
		return null
	var a: float = ca.alarm
	var tail := " · ¡el rey ha salido!" if a >= 100 else (" · puertas cerradas" if a >= 40 else "")
	return {"text": "⚠ Alarma · %s (Nv %d)%s" % [ca.n, int(ca.lvl), tail], "pct": a, "hot": a >= 60}


## #qt quest tracker (plain text: title line, then description/progress)
static func qt_text(w) -> String:
	var Q = Combat.cur_quest(w)
	if Q == null:
		return ""
	var P = w.P
	return String(Q.t) + "\n" + ("¡Hecho! Vuelve con la Maestra Ilia ⌂" if P.q.done else "%s\n%d/%d" % [Q.d, int(P.q.n), int(Q.n)])


## renderRes(): [[name, count, colour]] of owned items in ITEMS order
static func res_rows(P) -> Array:
	var out: Array = []
	var IT: Dictionary = Ref.t("ITEMS")
	for k in IT:
		var n := int(P.inv.get(k, 0))
		if n > 0:
			out.append([String(IT[k].n), n, String(IT[k].c)])
	return out


static func res_text(P) -> String:
	var a: Array = []
	for r in res_rows(P):
		a.append("%s %d" % [r[0], r[1]])
	return "  ".join(a)


## hurt vignette opacity: min(1, hurtT*1.6 + (hp<25&&dead<=0 ? .3+.15*sin(now/200) : 0))
static func hurt_alpha(P, now_ms: float) -> float:
	return minf(1.0, P.hurt_t * 1.6 + (0.3 + 0.15 * sin(now_ms / 200.0) if P.hp < 25 and P.dead <= 0 else 0.0))


# ---------------- per frame ----------------
func refresh(w, prompt: String, dt: float = -1.0) -> void:
	if dt < 0:
		dt = get_process_delta_time()
	var P = w.P
	var playing: bool = w.playing
	var radial_open: bool = String(w.get_meta("ui", "")) == "radial" # anillo abierto: se tapan los textos de detrás
	bars.hp.value = P.hp / P.mhp()
	bars.mp.value = P.mp / P.mmp()
	bars.st.value = P.st / P.mst()
	var st_col := Color.WHITE
	if P.grd:
		st_col = Color("#fff48c") if float(P.grd_t) <= Duel.parry_window(P) else Color("#e6a825")
	elif P.stun > 0:
		st_col = Color("#ff6a4a")
	elif P.grd_lock > 0:
		st_col = Color("#7c8594")
	bars.st.modulate = st_col # parry / held block / stunned / whiff lock
	bars.fd.value = P.food / 100.0
	bars.wt.value = P.water / 100.0
	bars.xp.value = float(P.xp) / P.xp_need(P.lvl)
	lvl_label.text = "Nv %d" % P.lvl
	pname.text = player_name
	_compass(w)
	# #qt
	_quests(w)
	quest_label.visible = playing and not ui_open
	quest_panel.visible = quest_label.visible and quest_title.text != ""
	# #boss
	var bo = boss_info(w)
	boss_box.visible = bo != null and playing and not new_style # en el nuevo va el jefe dibujado en hud_skin
	if bo != null:
		boss_name.text = bo.text
		boss_bar.value = bo.pct / 100.0
	# #alarm
	var al = alarm_info(w)
	alarm_box.visible = al != null and playing and not new_style # en el nuevo va la alarma dibujada en hud_skin
	if al != null:
		alarm_name.text = al.text
		alarm_bar.value = al.pct / 100.0
		alarm_name.add_theme_color_override("font_color", Color("#ff4a2a") if al.hot and fmod(Time.get_ticks_msec() / 500.0, 2.0) >= 1.0 else Color("#ffb070"))
	# hotbar cooldown shading + renderHot
	# sombra de cada casilla: la del elemento elegido muestra lo que falta de carga; todas, el enfriamiento
	# del poderoso (compartido por los 8 elementos)
	var Sp = load("res://scripts/sim/spells.gd")
	var cdp: float = minf(1.0, float(P.cd.get("poderoso", 0.0)))
	for i in slots.size():
		var f: float = cdp
		if P.chan != null and i == int(P.el):
			f = 1.0 - Sp.charge_frac(P)
		slots[i].cd.offset_top = -SLOT * f
	var hi: Dictionary = Inv.hot_info(w)
	if int(hi.sel) != _sel_slot():
		_style_slots(int(hi.sel))
	hot_box.modulate.a = hi.opacity
	spell_label.text = hi.title
	spell_small.text = hi.sub
	# clock + place
	var pn := place_name(w)
	_place = pn # the place only shows under the clock (no centre-screen announcement)
	clock.text = clock_text(w)
	clock_place.text = pn
	_info(w, pn)
	if wx_label != null: wx_label.text = Weather.hud_text(w.get_meta("wx_out") if w.has_meta("wx_out") else {})
	hurt.modulate.a = hurt_alpha(P, Time.get_ticks_msec())
	var ko: bool = String(P.cap) == "ko" or String(P.cap) == "drag"
	ko_dim.color.a = JS.lerp_js(ko_dim.color.a, 0.72 if ko else 0.0, minf(1.0, dt * 3.0))
	ko_label.visible = ko and playing and not new_style
	if ko:
		ko_label.text = "Inconsciente…" + ("\nte arrastran a su prisión" if String(P.cap) == "drag" else "")
	sneak_label.visible = bool(P.sneak) and playing and not ko and not radial_open and not new_style
	prompt_label.text = prompt
	prompt_panel.visible = prompt != "" and playing and not radial_open
	spell_box.visible = not radial_open and not new_style # la línea del arma estorba dentro del anillo
	msg_label.visible = not radial_open and not new_style # «Elige tu clase: pulsa L» y demás avisos del centro
	cross.visible = not radial_open and not new_style # la mira tampoco pinta nada en el menú
	if playing:
		_render_res(P)
	else:
		_inv_owner = 0 # en el menú o cargando: al entrar se toma lo que haya sin anunciarlo
	_render_build(w)
	_msg(w, dt)
	_bar_texts(P)
	_weapons(w)
	_mm_n += 1
	minimap.visible = playing
	if playing:
		minimap.update(w)
	# columna izquierda: barras bajo el minimapa, debajo las armas y los recursos
	bars_bg.visible = false
	bars_box.visible = playing
	weap_panel.position = Vector2(20, bars_box.position.y + bars_box.size.y + 22)
	weap_panel.size = weap_rows.size
	weap_panel.visible = playing and weap_rows.get_child_count() > 0
	res_box.position = Vector2(20, weap_panel.position.y + (weap_panel.size.y + 12 if weap_panel.visible else 0.0))
	compass_deco.visible = compass.visible
	hot_frame.visible = playing
	info_panel.visible = playing
	place_panel.visible = playing
	if new_style:
		_apply_new(w, hi, cdp)


## Textos de las barras: «actual / máximo» dentro de salud y maná; el tanto por ciento de experiencia a la derecha
## (solo cuando cambian: rehacer un Label cuesta).
func _bar_texts(P) -> void:
	var vals := {"hp": "%d / %d" % [int(ceil(P.hp)), int(P.mhp())], "mp": "%d / %d" % [int(P.mp), int(P.mmp())],
		"xp": "%d%%" % int(floor(100.0 * minf(1.0, float(P.xp) / maxf(1.0, float(P.xp_need(P.lvl))))))}
	for k in vals:
		if _bar_k.get(k, "") != vals[k]:
			_bar_k[k] = vals[k]
			bar_txt[k].text = vals[k]


## Misiones: la actual (título dorado, tarea y progreso) y, tras una línea, la siguiente de la historia.
func _quests(w) -> void:
	var Q = Combat.cur_quest(w)
	var P = w.P
	var k := "" if Q == null else "%s|%s|%d|%s|%d" % [Q.t, Q.d, int(P.q.n), str(P.q.done), int(P.q.i)]
	if k == _quest_k:
		return
	_quest_k = k
	if Q == null:
		quest_title.text = ""
		quest_label.text = ""
		return
	quest_title.text = String(Q.t)
	if P.q.done:
		quest_label.text = "[color=#ffd98a]¡Hecho! Vuelve con la Maestra Ilia ⌂[/color]"
	else:
		quest_label.text = "%s\n[right][b]%d / %d[/b][/right]" % [String(Q.d), int(P.q.n), int(Q.n)]
	var QS: Array = Ref.t("QUESTS")
	var j := int(P.q.i) + 1
	var has_next := j < QS.size()
	quest_sep.visible = has_next
	quest_next.get_parent().visible = has_next
	if has_next:
		quest_n_title.text = String(QS[j].t)
		quest_n_desc.text = String(QS[j].d)
		quest_n_prog.text = "0 / %d" % int(QS[j].n) if int(QS[j].get("n", 0)) > 0 else ""


## Arriba a la derecha: placa de la hora (luna o sol) y debajo la del lugar; el panel de misiones va debajo.
func _info(w, place: String) -> void:
	var t := clock.text.substr(0, 5)
	if info_time.text != t:
		info_time.text = t
	var night: bool = w.is_night()
	if not info_icon.has_meta("night") or info_icon.get_meta("night") != night:
		info_icon.set_meta("night", night)
		info_icon.texture = St.ico("luna" if night else "luz", Color("#fceac6") if night else Color("#ffd98a"), 44)
	if info_place.text != place:
		info_place.text = place
	var tw: float = info_box.get_combined_minimum_size().x + 44.0
	info_panel.offset_left = -tw - 16.0
	info_panel.offset_right = -16.0
	info_panel.offset_top = 10.0
	info_panel.offset_bottom = 42.0
	var pw: float = info_place.get_combined_minimum_size().x + 34.0 + 64.0
	place_panel.offset_left = -pw - 16.0
	place_panel.offset_right = -16.0
	place_panel.offset_top = 48.0
	place_panel.offset_bottom = 84.0
	quest_panel.offset_top = 104.0
	quest_box.visible = not quest_folded
	var qh: float = (quest_box.position.y + quest_box.size.y + 16.0) if not quest_folded else 56.0
	quest_panel.offset_bottom = 104.0 + qh


## Armas: principal (en la mano), secundaria (la otra equipada) y reserva (la mejor de la mochila).
func _weapons(w) -> void:
	var P = w.P
	var a = P.eq.get("arma")
	var b = P.eq.get("baculo")
	var res := ""
	var best := -1
	for k in P.inv:
		if int(P.inv[k]) <= 0 or k == a or k == b:
			continue
		if Ref.wpn(String(k)).is_empty() and not (Ref.t("STF") as Dictionary).has(k):
			continue
		var tr := Tiers.tier(k)
		if tr > best:
			best = tr
			res = String(k)
	var in_staff: bool = P.hand == "baculo"
	var first = b if in_staff else a
	var second = a if in_staff else b
	var key := "%s|%s|%s" % [first, second, res]
	if key == _weap_k:
		return
	_weap_k = key
	Kit.clear(weap_rows)
	var list: Array = []
	if first != null:
		list.append([String(first), "Principal (en la mano)", true])
	if second != null:
		list.append([String(second), "Secundaria · X para cambiar", false])
	if res != "":
		list.append([res, "Reserva (en la mochila)", false])
	for i in list.size():
		weap_rows.add_child(_weap_row(list[i][0], list[i][1], list[i][2], i + 1))


## Una casilla de arma: número a la izquierda y el icono dentro de un cuadro con el color de su rango;
## la principal, con borde dorado y halo.
func _weap_row(id: String, sub: String, main_w: bool, n: int = 1) -> Control:
	var S := 72.0
	var row := Control.new()
	row.custom_minimum_size = Vector2(S + 30, S)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_meta("item", id)
	row.tooltip_text = Ref.item_name(id) + " · " + sub
	var nb := Panel.new()
	nb.position = Vector2(0, 6)
	nb.size = Vector2(22, 24)
	nb.add_theme_stylebox_override("panel", Kit.box(Color(0.096, 0.071, 0.042, 0.95), Color(St.GOLD, 0.8), 3, 1, 0))
	nb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(nb)
	var nl := St.label(str(n), 14, St.TXT, true)
	nl.set_anchors_preset(Control.PRESET_FULL_RECT)
	nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nb.add_child(nl)
	var tr := clampi(Tiers.tier(id), 0, Kit.RB.size() - 1)
	var ib := Panel.new()
	ib.position = Vector2(28, 0)
	ib.size = Vector2(S, S)
	ib.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ibs := Kit.box(Color(0.114, 0.085, 0.052, 0.9), St.GOLD if main_w else Color(St.GOLD, 0.35), 6, 2 if main_w else 1, 0)
	ibs.shadow_color = Color(St.GOLD, 0.35) if main_w else Color(0, 0, 0, 0.4)
	ibs.shadow_size = 8 if main_w else 3
	ib.add_theme_stylebox_override("panel", ibs)
	row.add_child(ib)
	var glow := TextureRect.new()
	glow.texture = St.glow_tex()
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.position = Vector2(4, 4)
	glow.size = Vector2(S - 8, S - 8)
	glow.modulate = Color(Kit.RB[tr].lightened(0.2) if tr > 0 else St.VIOLET, 0.5 if main_w else 0.3)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ib.add_child(glow)
	var ic := Kit.icon_rect(Kit.ico(id, 96), 54)
	ic.position = Vector2((S - 54) / 2.0, (S - 54) / 2.0)
	ic.size = Vector2(54, 54)
	ib.add_child(ic)
	return row


## Adornos de la barra de habilidades: a cada lado una punta de flecha dorada con un rombo y una línea que se
## desvanece hacia fuera.
func _draw_hot_wings() -> void:
	var s := hot_frame.size
	var y := SLOT * 0.5
	for sx in [-1.0, 1.0]:
		var x0: float = 66.0 if sx < 0 else s.x - 66.0 # junto a la primera / última casilla
		var tip := Vector2(x0 - sx * 2.0, y)
		var back := tip - Vector2(sx * 22.0, 0)
		var chev := PackedVector2Array([back + Vector2(0, -16), tip, back + Vector2(0, 16)])
		hot_frame.draw_polyline(chev, St.GOLD, 2.0, true)
		var chev2 := PackedVector2Array([back + Vector2(-sx * 6.0, -10), tip - Vector2(sx * 8.0, 0), back + Vector2(-sx * 6.0, 10)])
		hot_frame.draw_polyline(chev2, Color(St.GOLD, 0.55), 1.2, true)
		St._diamond(hot_frame, back - Vector2(sx * 10.0, 0), 5.0, St.GOLD)
		St._diamond(hot_frame, back - Vector2(sx * 10.0, 0), 2.2, Color(0.14, 0.103, 0.061))
		var l0 := back - Vector2(sx * 16.0, 0)
		var l1 := Vector2(4.0 if sx < 0 else s.x - 4.0, y)
		hot_frame.draw_polyline_colors(PackedVector2Array([l0, l1]), PackedColorArray([Color(St.GOLD, 0.9), Color(St.GOLD, 0.0)]), 1.4, true)


## Alas de la brújula: líneas doradas que salen de los extremos de la cinta y un rombo; la cinta, una placa de
## puntas en ángulo.
func _draw_compass_deco() -> void:
	var s := compass_deco.size
	var y := s.y * 0.5
	var x0 := 110.0
	var x1 := s.x - 110.0
	var pts := PackedVector2Array([Vector2(x0, 0), Vector2(x1, 0), Vector2(x1 + 12, y), Vector2(x1, s.y), Vector2(x0, s.y), Vector2(x0 - 12, y)])
	compass_deco.draw_colored_polygon(pts, Color(0.104, 0.078, 0.048, 0.8))
	pts.append(pts[0])
	compass_deco.draw_polyline(pts, Color(St.GOLD, 0.85), 1.3, true)
	for sx in [-1.0, 1.0]:
		var e := Vector2(x0 - 12 if sx < 0 else x1 + 12, y)
		var far := Vector2(6.0 if sx < 0 else s.x - 6.0, y)
		compass_deco.draw_polyline_colors(PackedVector2Array([e, far]), PackedColorArray([Color(St.GOLD, 0.9), Color(St.GOLD, 0.0)]), 1.2, true)
		St._diamond(compass_deco, e + Vector2(sx * 26.0, 0), 4.0, St.GOLD)
		St._diamond(compass_deco, e + Vector2(sx * 26.0, 0), 1.6, Color(0.14, 0.103, 0.061))


func _sel_slot() -> int:
	for i in slots.size():
		if slots[i].get("on", false):
			return i
	return -1


## msg(t): show, opacity 1, msgT=2.4; when it runs out the CSS fades it over .6 s
func _msg(w, dt: float) -> void:
	var key := "%d|%s|%s" % [w.msgs.size(), w.msgs[0] if w.msgs.size() else "", w.last_msg()]
	if key != _msg_key:
		_msg_key = key
		if w.msgs.size():
			msg_label.text = w.last_msg()
			_msg_t = 2.4
			_msg_a = 1.0
	if _msg_t > 0:
		_msg_t -= dt
	else:
		_msg_a = maxf(0.0, _msg_a - dt / 0.6)
	msg_label.modulate.a = _msg_a


## Avisos de objetos: la pantalla no lista el inventario. Solo cuando sube la cantidad de un objeto aparece
## «+N Nombre (total)» bajo las barras, se queda NOTICE_HOLD s y se desvanece en NOTICE_FADE s. Si vuelve a
## subir mientras se ve, el mismo aviso suma y se reinicia. Al cargar o cambiar de jugador no se avisa de nada.
const NOTICE_HOLD := 2.6
const NOTICE_FADE := 0.8
const NOTICE_MAX := 5
var _inv_prev := {}
var _inv_owner := 0
var notices := {} # id -> {row, label, gained, tween}


func _render_res(P) -> void:
	var IT: Dictionary = Ref.t("ITEMS")
	var first: bool = _inv_owner != P.get_instance_id()
	_inv_owner = int(P.get_instance_id())
	for k in IT:
		var n := int(P.inv.get(k, 0))
		var before := int(_inv_prev.get(k, n if first else 0))
		if n > before and not first:
			_notice(String(k), n - before, n, IT[k])
		_inv_prev[k] = n


func _notice(id: String, gained: int, total: int, it: Dictionary) -> void:
	var e: Dictionary = notices.get(id, {})
	if e.is_empty() or not is_instance_valid(e.row):
		while notices.size() >= NOTICE_MAX: # el más antiguo deja sitio
			var old: String = notices.keys()[0]
			if is_instance_valid(notices[old].row):
				notices[old].row.queue_free()
			notices.erase(old)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 5)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(9, 9)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.add_theme_stylebox_override("panel", Kit.box(Color(String(it.c)), Color(0, 0, 0, 0), 5, 0, 0))
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(dot)
		var lb := Kit.label("", 14, TXT, true)
		hb.add_child(lb)
		res_box.add_child(hb)
		e = {"row": hb, "label": lb, "gained": 0, "tween": null}
		notices[id] = e
	e.gained = int(e.gained) + gained
	(e.label as Label).text = "+%d %s (%d)" % [int(e.gained), String(it.n), total]
	if e.tween != null and (e.tween as Tween).is_valid():
		(e.tween as Tween).kill()
	var row: Control = e.row
	row.modulate.a = 1.0
	var tw := row.create_tween()
	tw.tween_interval(NOTICE_HOLD)
	tw.tween_property(row, "modulate:a", 0.0, NOTICE_FADE)
	tw.tween_callback(func():
		row.queue_free()
		if notices.get(id, {}).get("row") == row:
			notices.erase(id))
	e.tween = tw


## renderBuild(): "1 Hoguera (5 madera, 3 piedra)" chips + key hints, shown while bm.on
func _render_build(w) -> void:
	var on: bool = Building.bm(w).on
	var extra: String = load("res://scripts/sim/builders.gd").hud_text(w) # plano / constructores
	build_panel.visible = on or extra != ""
	if not on:
		if extra != "":
			build_label.text = "[center]%s[/center]" % extra
		return
	var parts: Array = []
	for r in Building.build_rows(w):
		var s := "%d %s [font_size=11](%s)[/font_size]" % [r.i + 1, r.n, r.need_txt]
		if r.sel:
			s = "[bgcolor=#e9c46a38][color=#ffffff]%s[/color][/bgcolor]" % s
		if not r.can:
			s = "[color=#f1ece480]%s[/color]" % s
		parts.append(s)
	build_label.text = "[center]%s\n%s%s[/center]" % ["   ".join(parts), Building.HINT_KEYS, ("\n" + extra) if extra != "" else ""]


func build_text(w) -> String:
	_render_build(w)
	return build_label.get_parsed_text()


## Compass: cardinal points, lairs (☠ d m), village (⌂ d m), found camps (⚔ d m)
## Compass marks move every frame; their distance texts and colours change only every CP_TXT frames and only
## when they differ (setting a Label's text or a theme override every frame re-shaped ~40 labels: 5 ms a frame).
const CP_TXT := 6
var _cp_n := 0


func _cp_set(l: Label, t: String, col = null) -> void:
	if l.text != t:
		l.text = t
	if col != null and (not l.has_meta("cpc") or l.get_meta("cpc") != col):
		l.set_meta("cpc", col)
		l.add_theme_color_override("font_color", col)


func _compass(w) -> void:
	var P = w.P
	_cp_n += 1
	var upd := _cp_n % CP_TXT == 1
	var hd := atan2(sin(P.yaw), -cos(P.yaw))
	var cw: float = compass.size.x if compass.size.x > 0 else 420.0
	for i in cp_labels.size():
		var r := JS.wrap_a(i * PI / 4 - hd)
		_place_mark(cp_labels[i], cw, r, absf(r) < 1.25)
	while lair_labels.size() < w.lairs.size():
		var l := Kit.label("", 12, Color("#ff7a5a"), true)
		l.position.y = 5
		compass.add_child(l)
		lair_labels.append(l)
	for i in lair_labels.size():
		var l: Label = lair_labels[i]
		if i >= w.lairs.size():
			l.visible = false
			continue
		var L = w.lairs[i]
		var dx: float = L.x - P.pos.x
		var dz: float = L.z - P.pos.z
		var d := JS.hypot(dx, dz)
		var r := JS.wrap_a(atan2(dx, -dz) - hd)
		if upd or l.text == "":
			_cp_set(l, "☠ %d m" % int(JS.js_round(d)))
		_place_mark(l, cw, r, absf(r) < 1.25 and d > 20)
		if d < 60 and not L.get("warned", false):
			L.warned = true
			var M := Ref.mob(L.k)
			w.msg("%s · nivel recomendado %d" % [M.n, int(M.get("lvl", 1))])
		elif d > 100:
			L.warned = false
	var V = w.village
	if V != null:
		var dx: float = V.x - P.pos.x
		var dz: float = V.z - P.pos.z
		var d := JS.hypot(dx, dz)
		var r := JS.wrap_a(atan2(dx, -dz) - hd)
		if upd or vil_label.text == "":
			_cp_set(vil_label, "⌂ %d m" % int(JS.js_round(d)))
		_place_mark(vil_label, cw, r, absf(r) < 1.25 and d > 22)
	else:
		vil_label.visible = false
	while camp_labels.size() < w.camps.size():
		var l := Kit.label("", 12, Color("#9adf3a"), true)
		l.position.y = 5
		compass.add_child(l)
		camp_labels.append(l)
	for i in camp_labels.size():
		var l: Label = camp_labels[i]
		if i >= w.camps.size():
			l.visible = false
			continue
		var c = w.camps[i]
		var dx: float = c.x - P.pos.x
		var dz: float = c.z - P.pos.z
		var d := JS.hypot(dx, dz)
		if d < 120: # campVis: if(d<120)c.found=true (camera distance in the reference)
			c.found = true
		var r := JS.wrap_a(atan2(dx, -dz) - hd)
		if upd or l.text == "":
			var ct := "⚔ %d m" % int(JS.js_round(d))
			var tag = load("res://scripts/sim/race_wars.gd").owner_tag(w, i) if w.has_meta("rw") else null # conquered camps (race_wars.gd)
			if tag is Array and tag.size() == 2:
				_cp_set(l, ct + String(tag[0]), Color(String(tag[1])) if String(tag[0]) != "" else Color("#9adf3a"))
			else:
				_cp_set(l, ct)
		_place_mark(l, cw, r, c.get("found", false) and absf(r) < 1.25 and d > 30)
	var mk: Array = load("res://scripts/sim/dungeon_sim.gd").marks(w) # [x, z, symbol, colour, min distance]
	while dng_labels.size() < mk.size():
		var l := Kit.label("", 12, Color("#abc4d4"), true)
		l.position.y = 5
		compass.add_child(l)
		dng_labels.append(l)
	for i in dng_labels.size():
		var l: Label = dng_labels[i]
		if i >= mk.size():
			l.visible = false
			continue
		var m: Array = mk[i]
		var dx: float = float(m[0]) - P.pos.x
		var dz: float = float(m[1]) - P.pos.z
		var d := JS.hypot(dx, dz)
		var r := JS.wrap_a(atan2(dx, -dz) - hd)
		if upd or l.text == "":
			_cp_set(l, "%s %d m" % [m[2], int(JS.js_round(d))], Color(String(m[3])))
		_place_mark(l, cw, r, absf(r) < 1.25 and d > float(m[4]))


func _place_mark(l: Label, cw: float, r: float, vis: bool) -> void:
	l.visible = vis
	if vis:
		var lw: float = l.get_minimum_size().x
		l.position.x = cw / 2 + r * cw / 2.2 - lw / 2
