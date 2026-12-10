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
var skin # hud_skin.gd: piezas del estilo nuevo
var new_style := true # Opciones → Estilo de HUD (Nuevo / Clásico)
var player_name := "Explorador"
var ui_open := false # set by ui_root: hides #qt while a panel is open
var _msg_key := ""
var _msg_t := 0.0
var _msg_a := 0.0
var _place := ""
var _res_key := ""
var _clock_s := 0.0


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
	# marco de RPG anime detrás del nombre y las barras (se ajusta al tamaño de la caja en refresh)
	bars_bg = Panel.new()
	bars_bg.name = "marco_barras"
	bars_bg.add_theme_stylebox_override("panel", Kit.panel(Color(Kit.A_BG, 0.8), 14, 0))
	bars_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Kit.ornate(bars_bg, 14)
	add_child(bars_bg)
	var box := VBoxContainer.new()
	box.position = Vector2(24, 20)
	box.custom_minimum_size = Vector2(300, 0)
	box.add_theme_constant_override("separation", 5)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	bars_box = box
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(head)
	pname = Kit.label("Explorador", 19, TXT, true)
	head.add_child(pname)
	lvl_label = Kit.label("Nv 1", 15, Color("#ffe08a"), true)
	lvl_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(lvl_label)
	# #hp #mp #st full width (12px), #fd #wt #xp .sm (7px, 72 %); colores vivos de anime
	for spec in [["hp", "#ff4466", 12, 1.0], ["mp", "#3f86ff", 12, 1.0], ["st", "#7bd64a", 10, 1.0], ["fd", "#ff9a3a", 7, 0.72], ["wt", "#36c6e8", 7, 0.72], ["xp", "#e8b83a", 7, 0.72]]:
		var pb := Kit.bar(spec[2], Color(spec[1]), int(300 * spec[3]))
		pb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		pb.name = spec[0]
		box.add_child(pb)
		bars[spec[0]] = pb
	res_box = HFlowContainer.new()
	res_box.custom_minimum_size = Vector2(300, 0)
	res_box.add_theme_constant_override("h_separation", 10)
	res_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(res_box)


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
	var cbox := VBoxContainer.new()
	cbox.anchor_left = 1.0
	cbox.anchor_right = 1.0
	cbox.offset_left = -300
	cbox.offset_right = -16
	cbox.offset_top = 14
	cbox.add_theme_constant_override("separation", 0)
	cbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cbox)
	clock = Kit.label("", 15, TXT, true)
	clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cbox.add_child(clock)
	clock_place = Kit.label("", 14, TXT)
	Kit.outline(clock_place, 4)
	clock_place.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cbox.add_child(clock_place)
	# #qt
	quest_label = RichTextLabel.new()
	quest_label.bbcode_enabled = true
	quest_label.fit_content = true
	quest_label.scroll_active = false
	quest_label.anchor_left = 1.0
	quest_label.anchor_right = 1.0
	quest_label.offset_left = -276
	quest_label.offset_right = -16
	quest_label.offset_top = 84
	quest_label.add_theme_font_size_override("normal_font_size", 13)
	quest_label.add_theme_font_size_override("bold_font_size", 14)
	quest_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	quest_label.add_theme_constant_override("outline_size", 4) # contorno oscuro: se lee sobre cielo claro
	quest_label.add_theme_color_override("font_outline_color", Kit.A_INK)
	quest_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(quest_label)


func _build_bottom() -> void:
	# #hot: 6 slots 64x58
	hot_box = HBoxContainer.new()
	hot_box.anchor_left = 0.5
	hot_box.anchor_right = 0.5
	hot_box.anchor_top = 1.0
	hot_box.anchor_bottom = 1.0
	hot_box.offset_left = -(8 * 64 + 7 * 6) / 2.0 # 8 elementos (magic_data.gd)
	hot_box.offset_right = (8 * 64 + 7 * 6) / 2.0
	hot_box.offset_top = -16 - 58
	hot_box.offset_bottom = -16
	hot_box.add_theme_constant_override("separation", 6)
	hot_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hot_box)
	var Magic = load("res://scripts/data/magic_data.gd")
	var KEYS: Array = Magic.ELEMS
	var EL: Dictionary = Magic.EL
	for i in KEYS.size():
		var k: String = KEYS[i]
		var p := Panel.new()
		p.custom_minimum_size = Vector2(64, 58)
		p.clip_contents = false # sin recorte: el halo de la casilla elegida se ve fuera del borde
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hot_box.add_child(p)
		var kl := Kit.label(str(i + 1), 11, TXT * Color(1, 1, 1, 0.75), true)
		kl.position = Vector2(5, 2)
		p.add_child(kl)
		var d := Panel.new()
		d.position = Vector2(24, 9)
		d.size = Vector2(16, 16)
		var ds := Kit.box(Color(EL[k].c), Color(EL[k].c).lerp(Color.WHITE, 0.6), 8, 1, 0) # gema con aro claro
		ds.shadow_color = Color(Color(EL[k].c), 0.8)
		ds.shadow_size = 6
		d.add_theme_stylebox_override("panel", ds)
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(d)
		var hl := Panel.new() # brillo de la gema
		hl.position = Vector2(4, 3)
		hl.size = Vector2(5, 4)
		hl.add_theme_stylebox_override("panel", Kit.box(Color(1, 1, 1, 0.85), Color(0, 0, 0, 0), 3, 0, 0))
		hl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		d.add_child(hl)
		d.draw.connect(func(): # destello en cruz sobre la gema
			var q := Vector2(12, 4)
			d.draw_colored_polygon(PackedVector2Array([q + Vector2(0, -5), q + Vector2(1, 0), q + Vector2(0, 5), q + Vector2(-1, 0)]), Color(1, 1, 1, 0.85))
			d.draw_colored_polygon(PackedVector2Array([q + Vector2(-5, 0), q + Vector2(0, 1), q + Vector2(5, 0), q + Vector2(0, -1)]), Color(1, 1, 1, 0.85)))
		var nl := Kit.label(String(EL[k].n), 12, TXT, true)
		nl.position = Vector2(0, 28)
		nl.size = Vector2(64, 18)
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		p.add_child(nl)
		var cd := Panel.new() # sombra de carga / enfriamiento (esquinas de abajo redondeadas como la casilla)
		var cds := Kit.box(Color(0.02, 0.0, 0.06, 0.6), Color(0, 0, 0, 0), 0, 0, 0)
		cds.corner_radius_bottom_left = 12
		cds.corner_radius_bottom_right = 12
		cd.add_theme_stylebox_override("panel", cds)
		cd.anchor_left = 0
		cd.anchor_right = 1
		cd.anchor_top = 1
		cd.anchor_bottom = 1
		cd.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(cd)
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
	spell_box.offset_top = -84 - 22
	spell_box.offset_bottom = -84
	spell_box.alignment = BoxContainer.ALIGNMENT_CENTER
	spell_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(spell_box)
	spell_label = Kit.label("", 15, TXT, true)
	spell_box.add_child(spell_label)
	spell_small = Kit.label("", 14, TXT)
	Kit.outline(spell_small, 4)
	spell_box.add_child(spell_small)
	# #prompt
	prompt_panel = PanelContainer.new()
	prompt_panel.anchor_left = 0.5
	prompt_panel.anchor_right = 0.5
	prompt_panel.anchor_top = 1.0
	prompt_panel.anchor_bottom = 1.0
	prompt_panel.offset_top = -116 - 32
	prompt_panel.offset_bottom = -116
	prompt_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var pst := Kit.panel(Kit.A_BG, 12, 6)
	pst.content_margin_left = 14
	pst.content_margin_right = 14
	prompt_panel.add_theme_stylebox_override("panel", pst)
	prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_panel.visible = false
	add_child(prompt_panel)
	prompt_label = Kit.label("", 15, TXT, true)
	prompt_panel.add_child(prompt_label)


func _style_slots(sel: int) -> void:
	for i in slots.size():
		var on := i == sel
		var c: Color = slots[i].col
		# casilla redondeada con el borde del color de su elemento; la elegida: fondo teñido, borde dorado
		# grueso y halo del elemento
		var sb := Kit.box(c.darkened(0.55) * Color(1, 1, 1, 0.78) if on else Color(Kit.A_BG, 0.7), Kit.A_GOLD if on else Color(c, 0.75), 12, 3 if on else 2, 0)
		sb.border_width_bottom = 4 if on else 3
		sb.shadow_color = Color(c, 0.6) if on else Color(0, 0, 0, 0.3)
		sb.shadow_size = 10 if on else 3
		slots[i].panel.add_theme_stylebox_override("panel", sb)
		slots[i].name.add_theme_color_override("font_color", Color.WHITE if on else TXT * Color(1, 1, 1, 0.85))
		slots[i].on = on


## Estilo de HUD: "nuevo" enciende hud_skin.gd y esconde las piezas clásicas que reemplaza (se mantienen aviso, jefe, alarma,
## noticias, indicaciones y construcción); "clasico" deja el HUD de siempre.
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
		pname.get_parent().visible = true
		for n in [bars_bg, compass, hot_box, quest_label, clock, clock_place]:
			n.visible = true
		bars_box.position = Vector2(24, 20)


## Cada fotograma en estilo nuevo: apaga lo clásico que ya dibuja el skin y le pasa los datos.
func _apply_new(w, hi: Dictionary, cdp: float) -> void:
	var Sp = load("res://scripts/sim/spells.gd")
	for n in [bars_bg, compass, hot_box, quest_label, clock, clock_place, pname.get_parent(),
			res_box, spell_box, msg_label, ko_label, sneak_label, boss_box, alarm_box, cross]:
		n.visible = false
	for pb in bars:
		bars[pb].visible = false
	bars_box.position = Vector2(24, skin.bars_bottom() + 14 + 3 * 70 + 6) * skin.k
	bars_box.visible = true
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
	var radial_open: bool = String(w.get_meta("ui", "")) == "radial" # anillo abierto: se tapan los textos de detrás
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
	var qt := qt_text(w)
	if qt != "":
		var parts := qt.split("\n", true, 1)
		quest_label.text = "[right][color=#ffe08a][b]%s[/b][/color]\n%s[/right]" % [parts[0], parts[1] if parts.size() > 1 else ""]
	else:
		quest_label.text = ""
	quest_label.visible = playing and not ui_open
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
		slots[i].cd.offset_top = -58.0 * f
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
	res_box.visible = not new_style # la línea de recursos va en el inventario
	_render_res(P)
	_render_build(w)
	_msg(w, dt)
	bars_bg.position = bars_box.position - Vector2(12, 10) # el marco sigue a la caja (crece con los recursos)
	bars_bg.size = bars_box.size + Vector2(24, 18)
	bars_bg.visible = playing and not new_style # en el menú de inicio no tapa el emblema
	if new_style:
		_apply_new(w, hi, cdp)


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
