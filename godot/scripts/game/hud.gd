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
const JS := preload("res://scripts/core/jsmath.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const Combat := preload("res://scripts/sim/combat.gd")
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
var res_box: HFlowContainer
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
var player_name := "Explorador"
var ui_open := false # set by ui_root: hides #qt while a panel is open
var _msg_key := ""
var _msg_t := 0.0
var _msg_a := 0.0
var _place := ""
var _res_key := ""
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
var _mm_n := 0
const W_COL := 300.0 # ancho de la columna izquierda
const SLOT := 56.0


func _init() -> void:
	layer = 1
	_build_bars()
	_build_center()
	_build_right()
	_build_bottom()


# ---------------- construction ----------------
func _anchor_top_center(c: Control, top: float, width: float) -> void:
	c.anchor_left = 0.5
	c.anchor_right = 0.5
	c.offset_left = -width / 2
	c.offset_right = width / 2
	c.offset_top = top


func _build_bars() -> void:
	# minimapa circular arriba a la izquierda, con la placa del nombre debajo
	minimap = Minimap.new()
	minimap.name = "minimapa"
	minimap.position = Vector2(16 + (W_COL - 176) / 2.0, 10)
	minimap.size = Vector2(176, 176)
	minimap.set_font(St.font(true))
	add_child(minimap)
	name_plate = St.panel(Vector2(150, 26))
	name_plate.position = minimap.position + Vector2(13, 166)
	add_child(name_plate)
	pname = Kit.label("Explorador", 14, St.TXT, true)
	St.restyle(pname, 14, St.GOLD)
	pname.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pname.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pname.set_anchors_preset(Control.PRESET_FULL_RECT)
	name_plate.add_child(pname)
	# panel de barras: salud, maná y experiencia grandes; aguante, comida y agua en una fila fina debajo
	bars_bg = Panel.new() # el marco (St.frame) sigue a la caja de barras
	bars_bg.name = "marco_barras"
	bars_bg.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	bars_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	St.frame(bars_bg)
	add_child(bars_bg)
	var box := VBoxContainer.new()
	box.position = Vector2(16 + 14, 206)
	box.custom_minimum_size = Vector2(W_COL - 28, 0)
	box.add_theme_constant_override("separation", 3)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	bars_box = box
	lvl_label = Kit.label("Nv 1", 14, St.GOLD, true)
	St.restyle(lvl_label, 14, St.GOLD)
	var big := [["hp", "salud", "Salud", "#e8344f", 11], ["mp", "mana", "Maná", "#3f7fff", 11], ["xp", "exp", "", "#9b5cff", 8]]
	for spec in big:
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 6)
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(head)
		head.add_child(St.icon_rect(spec[1], Color(spec[3]).lightened(0.15), 18))
		if spec[0] == "xp":
			head.add_child(lvl_label)
		else:
			head.add_child(St.label(spec[2], 14, St.TXT, true))
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_child(sp)
		var vt := St.label("", 13, St.TXT if spec[0] != "xp" else Color("#b9a8ff"))
		head.add_child(vt)
		bar_txt[spec[0]] = vt
		var pb := Kit.bar(spec[4], Color(spec[3]), int(W_COL - 28))
		pb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		pb.name = spec[0]
		box.add_child(pb)
		bars[spec[0]] = pb
		if spec[0] == "mp":
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(0, 1)
			box.add_child(gap)
	var small := HBoxContainer.new()
	small.add_theme_constant_override("separation", 6)
	small.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(small)
	for spec in [["st", "aguante", "#e6c05a"], ["fd", "comida", "#ff9a3a"], ["wt", "agua", "#36c6e8"]]:
		small.add_child(St.icon_rect(spec[1], Color(spec[2]), 13))
		var pb := Kit.bar(6, Color(spec[2]), 70)
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pb.name = spec[0]
		small.add_child(pb)
		bars[spec[0]] = pb
	# el orden de bars es el de la referencia (las pruebas lo comprueban)
	var ordered := {}
	for k in ["hp", "mp", "st", "fd", "wt", "xp"]:
		ordered[k] = bars[k]
	bars = ordered
	res_box = HFlowContainer.new()
	res_box.custom_minimum_size = Vector2(W_COL, 0)
	res_box.add_theme_constant_override("h_separation", 10)
	res_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(res_box)
	_build_weapons()


## Panel «Armas Equipadas»: el arma en la mano (principal), la otra equipada (secundaria, X la cambia) y la mejor
## de la mochila (reserva). Se rehace solo cuando cambia el equipo.
func _build_weapons() -> void:
	weap_panel = St.panel(Vector2(W_COL, 40), 38)
	weap_panel.name = "armas"
	add_child(weap_panel)
	var head := HBoxContainer.new()
	head.position = Vector2(14, 8)
	head.add_theme_constant_override("separation", 8)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weap_panel.add_child(head)
	head.add_child(St.icon_rect("espadas", St.GOLD, 22))
	head.add_child(St.label("Armas Equipadas", 17, St.GOLD, true))
	weap_rows = VBoxContainer.new()
	weap_rows.position = Vector2(10, 46)
	weap_rows.custom_minimum_size = Vector2(W_COL - 20, 0)
	weap_rows.add_theme_constant_override("separation", 6)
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
	var cbg := Panel.new() # cinta translúcida azul-violeta con borde dorado detrás de la brújula
	cbg.name = "cinta"
	cbg.set_anchors_preset(Control.PRESET_FULL_RECT)
	cbg.add_theme_stylebox_override("panel", Kit.box(Color(Kit.A_BG, 0.72), Color(Kit.A_GOLD, 0.45), 13, 1, 0))
	cbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	compass.add_child(cbg)
	var line := ColorRect.new()
	line.color = Color(Kit.A_GOLD, 0.45)
	line.anchor_right = 1.0
	line.anchor_top = 1.0
	line.anchor_bottom = 1.0
	line.offset_top = -1
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	compass.add_child(line)
	for c in CP:
		var l := Kit.label(c, 11 if c.length() > 1 else 14, TXT * Color(1, 1, 1, 0.7 if c.length() > 1 else 1.0), true)
		l.position.y = 5 if c.length() > 1 else 2
		compass.add_child(l)
		cp_labels.append(l)
	vil_label = Kit.label("", 12, Color("#ffe08a"), true)
	vil_label.position.y = 5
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
	ko_dim.color = Color(0.02, 0.02, 0.05, 0.0)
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
	# hora y lugar: placa pequeña arriba a la derecha (clock y clock_place guardan el texto de siempre)
	info_panel = St.panel(Vector2(300, 34))
	info_panel.name = "hora_lugar"
	info_panel.anchor_left = 1.0
	info_panel.anchor_right = 1.0
	add_child(info_panel)
	info_box = HBoxContainer.new()
	info_box.position = Vector2(14, 4)
	info_box.add_theme_constant_override("separation", 8)
	info_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_panel.add_child(info_box)
	info_icon = St.icon_rect("luna", Color("#d8d0ff"), 20)
	info_box.add_child(info_icon)
	info_time = St.label("", 16, St.TXT, true)
	info_box.add_child(info_time)
	info_box.add_child(St.label("✦", 12, St.GOLD))
	info_place = St.label("", 15, St.TXT)
	info_box.add_child(info_place)
	var cbox := VBoxContainer.new() # textos de siempre (pruebas, otros sistemas); no se ven
	cbox.visible = false
	cbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cbox)
	clock = Kit.label("", 15, TXT, true)
	cbox.add_child(clock)
	clock_place = Kit.label("", 14, TXT)
	cbox.add_child(clock_place)
	# panel de misiones
	quest_panel = St.panel(Vector2(320, 120), 46)
	quest_panel.name = "misiones"
	quest_panel.anchor_left = 1.0
	quest_panel.anchor_right = 1.0
	quest_panel.offset_left = -320 - 16
	quest_panel.offset_right = -16
	quest_panel.offset_top = 132
	add_child(quest_panel)
	var qh := HBoxContainer.new()
	qh.position = Vector2(16, 9)
	qh.add_theme_constant_override("separation", 10)
	qh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quest_panel.add_child(qh)
	qh.add_child(St.icon_rect("libro", St.GOLD, 26))
	qh.add_child(St.label("Misiones", 20, St.TXT, true))
	quest_box = VBoxContainer.new()
	quest_box.position = Vector2(16, 56)
	quest_box.custom_minimum_size = Vector2(320 - 32, 0)
	quest_box.add_theme_constant_override("separation", 6)
	quest_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quest_panel.add_child(quest_box)
	var tr := HBoxContainer.new()
	tr.add_theme_constant_override("separation", 8)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quest_box.add_child(tr)
	tr.add_child(St.icon_rect("mision", St.GOLD, 22))
	quest_title = St.label("", 17, Color("#ffd98a"), true)
	tr.add_child(quest_title)
	# #qt: la lista de tareas (rombo, texto y progreso a la derecha)
	quest_label = RichTextLabel.new()
	quest_label.bbcode_enabled = true
	quest_label.fit_content = true
	quest_label.scroll_active = false
	quest_label.custom_minimum_size = Vector2(320 - 32, 0)
	quest_label.add_theme_font_override("normal_font", St.font(false))
	quest_label.add_theme_font_override("bold_font", St.font(true))
	quest_label.add_theme_font_size_override("normal_font_size", 14)
	quest_label.add_theme_font_size_override("bold_font_size", 14)
	quest_label.add_theme_color_override("default_color", St.TXT)
	quest_label.add_theme_constant_override("outline_size", 4)
	quest_label.add_theme_color_override("font_outline_color", St.INK)
	quest_label.add_theme_constant_override("table_h_separation", 8)
	quest_label.add_theme_constant_override("line_separation", 5)
	quest_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quest_box.add_child(quest_label)


func _build_bottom() -> void:
	# #hot: barra con marco y 8 casillas (una por elemento, magic_data.gd) con su número encima
	var fw := 8 * SLOT + 7 * 10 + 2 * 34
	hot_frame = Control.new()
	hot_frame.name = "barra_habilidades"
	hot_frame.anchor_left = 0.5
	hot_frame.anchor_right = 0.5
	hot_frame.anchor_top = 1.0
	hot_frame.anchor_bottom = 1.0
	hot_frame.offset_left = -fw / 2.0
	hot_frame.offset_right = fw / 2.0
	hot_frame.offset_top = -14 - SLOT - 26
	hot_frame.offset_bottom = -14
	hot_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	St.frame(hot_frame, 0.0, 14.0)
	hot_frame.draw.connect(_draw_hot_wings)
	add_child(hot_frame)
	hot_box = HBoxContainer.new()
	hot_box.position = Vector2(34, 16)
	hot_box.add_theme_constant_override("separation", 10)
	hot_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hot_frame.add_child(hot_box)
	var Magic = load("res://scripts/data/magic_data.gd")
	var KEYS: Array = Magic.ELEMS
	var EL: Dictionary = Magic.EL
	for i in KEYS.size():
		var k: String = KEYS[i]
		var p := Panel.new()
		p.custom_minimum_size = Vector2(SLOT, SLOT)
		p.clip_contents = false # sin recorte: el halo de la casilla elegida se ve fuera del borde
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hot_box.add_child(p)
		var ic := St.icon_rect(k, Color(EL[k].c).lightened(0.1), 34)
		ic.position = Vector2((SLOT - 34) / 2.0, (SLOT - 34) / 2.0)
		ic.size = Vector2(34, 34)
		p.add_child(ic)
		var nl := Kit.label(String(EL[k].n), 11, TXT, true) # el nombre lo dice la línea de hechizo de arriba
		nl.visible = false
		p.add_child(nl)
		var cd := Panel.new() # sombra de carga / enfriamiento
		var cds := Kit.box(Color(0.02, 0.0, 0.06, 0.62), Color(0, 0, 0, 0), 0, 0, 0)
		cds.corner_radius_bottom_left = 8
		cds.corner_radius_bottom_right = 8
		cd.add_theme_stylebox_override("panel", cds)
		cd.anchor_left = 0
		cd.anchor_right = 1
		cd.anchor_top = 1
		cd.anchor_bottom = 1
		cd.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(cd)
		var badge := Control.new() # número de la tecla: rombo oscuro con filete dorado sobre el borde de arriba
		badge.position = Vector2(SLOT / 2.0 - 10, -15)
		badge.size = Vector2(20, 20)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var num := str(i + 1)
		badge.draw.connect(func():
			var c := Vector2(10, 10)
			var pts := PackedVector2Array([c + Vector2(0, -10), c + Vector2(10, 0), c + Vector2(0, 10), c + Vector2(-10, 0)])
			badge.draw_colored_polygon(pts, Color(0.08, 0.05, 0.16, 0.98))
			pts.append(pts[0])
			badge.draw_polyline(pts, St.GOLD, 1.2, true)
			var f := St.font(true)
			var ts := f.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
			badge.draw_string(f, c + Vector2(-ts.x / 2.0, 4.5), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, St.TXT))
		p.add_child(badge)
		slots.append({"panel": p, "cd": cd, "name": nl, "col": Color(EL[k].c)})
	_style_slots(-1)
	# #spell
	spell_box = HBoxContainer.new()
	spell_box.anchor_left = 0.5
	spell_box.anchor_right = 0.5
	spell_box.anchor_top = 1.0
	spell_box.anchor_bottom = 1.0
	spell_box.offset_left = -400
	spell_box.offset_right = 400
	spell_box.offset_top = -14 - SLOT - 26 - 30
	spell_box.offset_bottom = -14 - SLOT - 26 - 8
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
	prompt_panel.offset_top = -150 - 32
	prompt_panel.offset_bottom = -150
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
		# casilla redondeada con el borde del color de su elemento; la elegida: fondo teñido, borde dorado
		# grueso y halo del elemento
		# casilla oscura con borde del color de su elemento; la elegida: fondo teñido, borde dorado y halo
		var sb := Kit.box(c.darkened(0.6) * Color(1, 1, 1, 0.85) if on else Color(0.06, 0.045, 0.13, 0.92), St.GOLD if on else Color(c.darkened(0.15), 0.8), 8, 2 if on else 1, 0)
		sb.shadow_color = Color(c, 0.55) if on else Color(0, 0, 0, 0.35)
		sb.shadow_size = 12 if on else 3
		slots[i].panel.add_theme_stylebox_override("panel", sb)
		slots[i].name.add_theme_color_override("font_color", Color.WHITE if on else TXT * Color(1, 1, 1, 0.85))
		slots[i].on = on


# ---------------- reference text helpers ----------------
## function placeName()
static func place_name(w) -> String:
	var P = w.P
	var x: float = P.pos.x
	var z: float = P.pos.z
	var d := JS.hypot(x, z)
	var h := Terrain.ground(x, z)
	if d < Terrain.PLAZA + 4:
		return "Santuario de los Elementos"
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
	if Landmarks.dark_k(w, x, z) > 0.5: # zone of the Torre Oscura (landmarks.gd), an overlay on the biomes
		return Landmarks.ZONE_NAME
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
			if d < 50 and (o.hp < o.max or d < 34):
				bo = o
		elif d < 40 and (o.hp < o.max or int(o.pose) == 1 or float(o.angry) > 0):
			bo = o
	if bo == null:
		return null
	var n: String
	if bo.boss:
		n = String(Ref.mob(bo.kind).n)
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
	bars.hp.value = P.hp / P.mhp()
	bars.mp.value = P.mp / P.mmp()
	bars.st.value = P.st / P.mst()
	bars.st.modulate = Color("#ffd23a") if P.grd else (Color("#ff6a4a") if P.stun > 0 else Color.WHITE) # guard / stunned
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
	boss_box.visible = bo != null and playing
	if bo != null:
		boss_name.text = bo.text
		boss_bar.value = bo.pct / 100.0
	# #alarm
	var al = alarm_info(w)
	alarm_box.visible = al != null and playing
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
	hurt.modulate.a = hurt_alpha(P, Time.get_ticks_msec())
	var ko: bool = String(P.cap) == "ko" or String(P.cap) == "drag"
	ko_dim.color.a = JS.lerp_js(ko_dim.color.a, 0.72 if ko else 0.0, minf(1.0, dt * 3.0))
	ko_label.visible = ko and playing
	if ko:
		ko_label.text = "Inconsciente…" + ("\nte arrastran a su prisión" if String(P.cap) == "drag" else "")
	sneak_label.visible = bool(P.sneak) and playing and not ko
	prompt_label.text = prompt
	prompt_panel.visible = prompt != "" and playing
	_render_res(P)
	_render_build(w)
	_msg(w, dt)
	_bar_texts(P)
	_weapons(w)
	_mm_n += 1
	minimap.visible = playing
	name_plate.visible = playing
	if playing:
		minimap.update(w)
	# columna izquierda: el marco sigue a la caja de barras, debajo las armas y los recursos
	bars_bg.position = bars_box.position - Vector2(14, 12)
	bars_bg.size = Vector2(W_COL, bars_box.size.y + 24)
	bars_bg.visible = playing # en el menú de inicio no tapa el emblema
	weap_panel.position = Vector2(16, bars_bg.position.y + bars_bg.size.y + 10)
	weap_panel.size.y = weap_rows.position.y + weap_rows.size.y + 12
	weap_panel.visible = playing and weap_rows.get_child_count() > 0
	res_box.position = Vector2(20, weap_panel.position.y + (weap_panel.size.y + 8 if weap_panel.visible else 0.0))
	hot_frame.visible = playing
	info_panel.visible = playing


## Textos «actual / máximo» de salud, maná y experiencia (solo cuando cambian: rehacer un Label cuesta).
func _bar_texts(P) -> void:
	var vals := {"hp": "%d / %d" % [int(ceil(P.hp)), int(P.mhp())], "mp": "%d / %d" % [int(P.mp), int(P.mmp())],
		"xp": "EXP %d / %d" % [int(P.xp), int(P.xp_need(P.lvl))]}
	for k in vals:
		if _bar_k.get(k, "") != vals[k]:
			_bar_k[k] = vals[k]
			bar_txt[k].text = vals[k]


## Misiones: título de la actual y sus tareas (la de ahora con su progreso; las dos siguientes de la historia,
## apagadas, para ver lo que viene).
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
	var rows: Array = []
	if P.q.done:
		rows.append(["[color=#ffd98a]◆[/color]", "[color=#ffd98a]¡Hecho! Vuelve con la Maestra Ilia ⌂[/color]", ""])
	else:
		rows.append(["[color=#e9c77a]◇[/color]", String(Q.d), "[color=#ffd98a]%d / %d[/color]" % [int(P.q.n), int(Q.n)]])
	var QS: Array = Ref.t("QUESTS")
	for j in range(int(P.q.i) + 1, mini(int(P.q.i) + 3, QS.size())):
		rows.append(["[color=#7d7398]◇[/color]", "[color=#a89cc0]%s[/color]" % String(QS[j].d), ""])
	var t := "[table=3]"
	for r in rows:
		t += "[cell]%s[/cell][cell expand=1]%s[/cell][cell][right]%s[/right][/cell]" % r
	quest_label.text = t + "[/table]"


## Placa de arriba a la derecha: luna o sol, la hora y el lugar.
func _info(w, place: String) -> void:
	var t := clock.text.substr(0, 5)
	if info_time.text != t:
		info_time.text = t
	var night: bool = w.is_night()
	if not info_icon.has_meta("night") or info_icon.get_meta("night") != night:
		info_icon.set_meta("night", night)
		info_icon.texture = St.ico("luna" if night else "luz", Color("#d8d0ff") if night else Color("#ffd98a"), 40)
	if info_place.text != place:
		info_place.text = place
	var wdt: float = info_box.get_combined_minimum_size().x + 28.0
	info_panel.offset_left = -wdt - 16.0
	info_panel.offset_right = -16.0
	info_panel.offset_top = 12.0
	info_panel.offset_bottom = 46.0
	quest_panel.offset_top = 58.0
	quest_panel.offset_bottom = 58.0 + quest_box.position.y + quest_box.size.y + 14.0


## Panel de armas: principal (en la mano), secundaria (la otra equipada) y reserva (la mejor de la mochila).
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
		list.append([String(first), "Principal", true])
	if second != null:
		list.append([String(second), "Secundaria · X", false])
	if res != "":
		list.append([res, "Reserva", false])
	for it in list:
		weap_rows.add_child(_weap_row(it[0], it[1], it[2]))


func _weap_row(id: String, sub: String, main_w: bool) -> Control:
	var row := Panel.new()
	row.custom_minimum_size = Vector2(W_COL - 20, 48)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := Kit.box(Color(0.32, 0.16, 0.62, 0.55) if main_w else Color(0.06, 0.045, 0.13, 0.7), St.GOLD if main_w else Color(St.GOLD, 0.25), 6, 1, 0)
	if main_w:
		sb.shadow_color = Color(St.VIOLET, 0.35)
		sb.shadow_size = 6
	row.add_theme_stylebox_override("panel", sb)
	var tr := clampi(Tiers.tier(id), 0, Kit.RB.size() - 1)
	var ib := Panel.new()
	ib.position = Vector2(5, 4)
	ib.size = Vector2(40, 40)
	ib.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ibs := Kit.box(Color(0.04, 0.03, 0.09, 0.9), Kit.RB[tr].lightened(0.2), 5, 1, 0)
	ibs.shadow_color = Color(Kit.RB[tr], 0.45)
	ibs.shadow_size = 4
	ib.add_theme_stylebox_override("panel", ibs)
	row.add_child(ib)
	var ic := Kit.icon_rect(Kit.ico(id, 64), 34)
	ic.position = Vector2(3, 3)
	ic.size = Vector2(34, 34)
	ib.add_child(ic)
	var nm := St.label(Ref.item_name(id), 15, Color.WHITE if main_w else St.TXT, true)
	nm.position = Vector2(54, 4)
	row.add_child(nm)
	var sl := St.label("✦ " + sub, 12, St.DIM)
	sl.position = Vector2(56, 25)
	row.add_child(sl)
	return row


## Alas de la barra de habilidades: dos volutas doradas a cada lado.
func _draw_hot_wings() -> void:
	var s := hot_frame.size
	var y := s.y * 0.5
	for sx in [-1.0, 1.0]:
		var x0 := 6.0 if sx < 0 else s.x - 6.0
		var pts := PackedVector2Array()
		for i in 13:
			var u := i / 12.0
			pts.append(Vector2(x0 - sx * (u * 20.0), y - sin(u * PI) * 14.0 + u * 2.0))
		hot_frame.draw_polyline(pts, Color(St.GOLD, 0.8), 1.3, true)
		var pts2 := PackedVector2Array()
		for i in 13:
			var u := i / 12.0
			pts2.append(Vector2(x0 - sx * (u * 20.0), y + sin(u * PI) * 14.0 - u * 2.0))
		hot_frame.draw_polyline(pts2, Color(St.GOLD, 0.8), 1.3, true)
		St._diamond(hot_frame, Vector2(x0 - sx * 22.0, y), 3.5, St.GOLD)
		hot_frame.draw_circle(Vector2(x0 - sx * 10.0, y), 3.0, Color(St.VIOLET, 0.8))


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


func _render_res(P) -> void:
	var k := res_text(P)
	if k == _res_key:
		return
	_res_key = k
	Kit.clear(res_box)
	for r in res_rows(P):
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 4)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(9, 9)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.add_theme_stylebox_override("panel", Kit.box(Color(r[2]), Color(0, 0, 0, 0), 5, 0, 0))
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(dot)
		hb.add_child(Kit.label("%s %d" % [r[0], r[1]], 13, TXT, true))
		res_box.add_child(hb)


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
		var l := Kit.label("", 12, Color("#e0a0ff"), true)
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
