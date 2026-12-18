## Inventory panel (#inv): port of refreshInv / ivDetail / the #inv click handler (mundo.html ~1733-1792)
## and its CSS (~78-170). Tabs Mochila / Fabricar / Mascotas / Construcción; bag filters, item grid,
## equipment slots, stats rows, item detail with Usar/Equipar/Fusionar buttons, recipe cards, pets, pieces.
## Logic goes through scripts/sim/inventory_ops.gd (use/equip/unequip, bag order, stats) and
## scripts/sim/crafting.gd (craft, fuse, ok_r, near_forge, near_arcana). Tab is w meta "iv_tab".
## Buttons carry node names (tab_<id>, fil_<id>, cell_<k>, eqs_<slot>, uneq_<slot>, use_<k>,
## fuse_<k>_<slot>, craft_<i>, inv_close) so tests can find and press them.
extends PanelContainer

const Ref := preload("res://scripts/data/ref_data.gd")
const JS := preload("res://scripts/core/jsmath.gd")
const Inv := preload("res://scripts/sim/inventory_ops.gd")
const Crafting := preload("res://scripts/sim/crafting.gd")
const Building := preload("res://scripts/sim/building.gd")
const Skills := preload("res://scripts/sim/skills.gd")
const Attr := preload("res://scripts/sim/attributes.gd")
const Civs := preload("res://scripts/sim/civs.gd")
const Kit := preload("res://scripts/game/ui_kit.gd")
const PetOrders := preload("res://scripts/sim/pet_orders.gd")
const St := preload("res://scripts/game/hud_style.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const TXT := Color("#efe4c9")
const SUB := Color("#b6aa92")
const SEC := Color("#d6b46e")
const PURPLE := Color("#94b4c8")
## Pestañas en tres grupos (Personaje · Viaje · Oficios), separados por una estrella; Comercio se suma a Oficios junto
## a un mercader. MAIN_TABS / EXTRA_TABS se conservan para quien las mire.
const TAB_GROUPS := [[["bag", "Inventario"], ["eq", "Equipo"], ["atr", "Atributos"], ["hab", "Habilidades"]],
	[["quest", "Misiones"], ["map", "Mapa"]], [["craft", "Fabricar"], ["build", "Construcción"], ["pets", "Mascotas"]]]
const GROUP_NAMES := ["Personaje", "Viaje", "Oficios"]
const MAIN_TABS := [["bag", "Inventario"], ["eq", "Equipo"], ["hab", "Habilidades"], ["quest", "Misiones"], ["map", "Mapa"]]
const EXTRA_TABS := [["craft", "Fabricar"], ["pets", "Mascotas"], ["build", "Construcción"], ["atr", "Atributos"]]
const TABS := MAIN_TABS + EXTRA_TABS
const FILS := [["all", "Todo"], ["eq", "Equipo"], ["con", "Consumibles"], ["mag", "Magia"], ["mat", "Materiales"]]
## const BI={…} (renderInv construcción)
## Qué hace cada pieza (una línea en su tarjeta) e imágenes pintadas (IA): assets/ui/construccion/<pieza>.png, assets/ui/pets/<animal>.png y ord_<orden>.png.
const BD := {"hoguera": "Asa la carne, cura y marca tu reaparición", "suelo": "Base de 3 m; se apila y en ladera lleva cimiento", "pared": "Cierra un lado de la celda",
	"muro": "Pared de piedra, más dura que la madera", "rampa": "Sube de un piso al siguiente", "forja": "Permite fabricar armas"}
const PET_PICS := ["lobo", "jabali", "oso", "ciervo", "caballo", "arana", "wyvern"]
const TAMABLE := [["lobo", "Lobo"], ["jabali", "Jabalí"], ["oso", "Oso"], ["ciervo", "Ciervo"], ["caballo", "Caballo"]]
static var _pics := {}
static func pic(path: String) -> Texture2D:
	if not _pics.has(path):
		_pics[path] = load(path) if ResourceLoader.exists(path) else null
	return _pics[path]
static func pet_pic(kind: String) -> Texture2D:
	for k in PET_PICS:
		if kind.contains(k):
			return pic("res://assets/ui/pets/%s.png" % k)
	return null
const BI := {"hoguera": ["fire", "#ff8a3a"], "suelo": ["plank", "#b07a45"], "pared": ["plank", "#c08a55"], "muro": ["rock", "#9a968e"], "rampa": ["plank", "#a06a3a"], "forja": ["anvil", "#8a8e98"]}

signal close_requested

var w = null
var fil := "all"
var sel = null # ivSel
var lvinfo: HBoxContainer
var tabs: HBoxContainer
var body: VBoxContainer
var scroll: ScrollContainer
var detail_text := "" # plain text of the last detail panel (tests)
var title_l: Label
var compare := false # Equipo: comparar lo elegido con lo que llevas puesto
var _pv: SubViewportContainer = null # Equipo: retrato del héroe (una cámara propia que mira al héroe del mundo)
var _pv_vp: SubViewport = null
var _pv_cam: Camera3D = null
var _sig := ""
var _gs: ScrollContainer = null # Inventario: la rejilla de objetos se desplaza sola (la ficha queda siempre a la vista)
var _gs_v := 0 # posición de esa rejilla, que se conserva al elegir un objeto (el panel se rehace entero)
const BAG_COLS := 11
const BAG_ROWS := 4 # filas visibles sin desplazar
const SORTS := [["", "Llegada"], ["rar", "Rareza"], ["nom", "Nombre"]]
var sort_by := "" # orden de la rejilla (solo vista: no cambia la mochila)


func _init() -> void:
	name = "Inventario"
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.5
	anchor_bottom = 0.5
	offset_left = -600
	offset_right = 600
	offset_top = -348
	offset_bottom = 348
	# marco de fantasía oscura (hud_style.gd): degradado azul noche, filete dorado y rombos en las esquinas
	var sb := StyleBoxEmpty.new()
	add_theme_stylebox_override("panel", sb)
	St.frame(self, 0.0, 18.0)
	theme = Theme.new() # letra con serifa para todo lo de dentro (los rótulos de ui_kit no fijan ninguna)
	theme.default_font = St.font()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	add_child(v)
	# .ivh header
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	var hm := MarginContainer.new()
	for s in ["left", "right"]:
		hm.add_theme_constant_override("margin_" + s, 34) # sitio para la filigrana de las esquinas
	hm.add_theme_constant_override("margin_top", 16)
	hm.add_theme_constant_override("margin_bottom", 10)
	hm.add_child(head)
	v.add_child(hm)
	title_l = St.label("Inventario", 25, St.GOLD, true)
	title_l.add_theme_font_override("font", St.title_font())
	title_l.uppercase = true
	title_l.custom_minimum_size.x = 230
	head.add_child(title_l)
	lvinfo = HBoxContainer.new()
	lvinfo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lvinfo.add_theme_constant_override("separation", 12)
	head.add_child(lvinfo)
	var x := Kit.button("✕", Color(0.096, 0.071, 0.042, 0.9), Color(St.GOLD, 0.7), St.TXT, 20, 40)
	x.custom_minimum_size.x = 40
	x.name = "inv_close"
	x.tooltip_text = "Cerrar (I / Esc)"
	x.pressed.connect(func(): close_requested.emit())
	head.add_child(x)
	v.add_child(_hline())
	# .ivt tabs
	var tm := MarginContainer.new()
	tm.add_theme_constant_override("margin_left", 14)
	tm.add_theme_constant_override("margin_right", 14)
	tm.add_theme_constant_override("margin_top", 6)
	tabs = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 2)
	tm.add_child(tabs)
	v.add_child(tm)
	v.add_child(_hline())
	# .ivb body
	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.clip_contents = true
	v.add_child(scroll)
	var bm := MarginContainer.new()
	bm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for s in ["left", "right", "top", "bottom"]:
		bm.add_theme_constant_override("margin_" + s, 16 if s != "top" else 14)
	scroll.add_child(bm)
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	bm.add_child(body)


func _hline() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(Kit.A_GOLD, 0.28)
	r.custom_minimum_size.y = 1
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func tab(w) -> String:
	return String(w.get_meta("iv_tab", "bag"))


## Rebuilds when anything the panel shows has changed (inventory, gear, level, stations, pets…).
func update(w_) -> void:
	w = w_
	var P = w.P
	Civs.check_trade(w) # el comercio se cierra al alejarte del mercader
	var s := "%s|%s|%s|%s|%s|%s|%d|%d|%d|%d|%s|%s|%s|%s|%s" % [tab(w), fil, sel, str(P.inv), str(P.eq), P.hand, P.lvl, P.xp, int(JS.js_round(P.hp)), int(JS.js_round(P.mp)),
		str(P.fus), str(P.pets), Crafting.near_forge(w), Crafting.near_arcana(w), str(load("res://scripts/sim/elf_gear.gd").near_bench(w)) + str(P.adm.free) + str(P.sk) + str(P.at) + P.cls + str(Civs.trade_m(w).n if Civs.trade_m(w) != null else "") + _ce_sig() + _pets_sig()]
	if s != _sig:
		refresh_inv(w)


## function refreshInv() (panel part)
func refresh_inv(w_) -> void:
	w = w_
	var P = w.P
	var t := tab(w)
	# #lvinfo
	Kit.clear(lvinfo)
	var need: int = P.xp_need(P.lvl)
	var lv := Kit.label(str(P.lvl), 17, Color("#ffe9a8"), true)
	lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lv.custom_minimum_size = Vector2(44, 44)
	var lvp := PanelContainer.new()
	lvp.add_theme_stylebox_override("panel", Kit.box(Color("#54402a"), Color("#c9a24a"), 22, 2, 0))
	lvp.tooltip_text = "Nivel"
	lvp.add_child(lv)
	lvinfo.add_child(lvp)
	var xv := VBoxContainer.new()
	xv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	xv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var xh := HBoxContainer.new()
	var l1 := Kit.label("Nivel %d" % P.lvl, 12, Color("#cac1ae"))
	l1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l1.name = "lv_text"
	xh.add_child(l1)
	var l2 := Kit.label("%d / %d XP" % [P.xp, need], 12, Color("#cac1ae"))
	l2.name = "xp_text"
	xh.add_child(l2)
	xv.add_child(xh)
	var xb := Kit.bar(7, Color("#c99a3e"))
	xb.value = minf(1.0, float(P.xp) / need)
	xv.add_child(xb)
	lvinfo.add_child(xv)
	# #ivtabs
	Kit.clear(tabs)
	var have := Inv.bag(P, "all")
	var nok := 0
	for r in Crafting.recipes():
		if Crafting.ok_r(w, r):
			nok += 1
	Civs.check_trade(w)
	var tm = Civs.trade_m(w)
	var groups: Array = TAB_GROUPS.duplicate(true)
	if tm != null:
		groups[2].append(["trade", "Comercio"])
	elif t == "trade":
		t = "bag"
	var counts := {"trade": str(int(P.inv.get("moneda", 0))), "bag": str(have.size()), "craft": str(nok), "pets": "%d/%d" % [P.pets.size(), P.max_pets()], "build": "", "hab": (str(Skills.free_points(P)) if Skills.free_points(P) > 0 else ""), "atr": ("!" if P.cls == "" else (str(Attr.free_points(P)) if Attr.free_points(P) > 0 else "")),
		"eq": "", "quest": "", "map": ""}
	for gi in groups.size():
		if gi > 0: # estrella entre grupos
			tabs.add_child(_tab_sep())
		for tb in groups[gi]:
			var b := _tab_button(tb[0], tb[1], counts.get(tb[0], ""), t == tb[0], true)
			b.tooltip_text = "%s · %s" % [GROUP_NAMES[gi], tb[1]]
			tabs.add_child(b)
			if tb[0] == t:
				title_l.text = tb[1]
	# drop a selection that is no longer owned or worn
	var worn: Array = []
	for s in P.eq:
		if P.eq[s]:
			worn.append(P.eq[s])
	if sel != null and not (Inv.count(P, sel) > 0) and not worn.has(sel):
		sel = null
	if is_instance_valid(_gs) and _gs.is_inside_tree():
		_gs_v = _gs.scroll_vertical
	_gs = null
	if _pv != null and _pv.get_parent() != null: # el retrato se conserva entre refrescos
		_pv.get_parent().remove_child(_pv)
	Kit.clear(body)
	match t:
		"eq": _equip_tab()
		"quest": _quest_tab()
		"map": _map_tab()
		"craft": _craft_tab()
		"pets": _pets_tab()
		"build": _build_tab()
		"hab": _skills_tab()
		"atr": _attr_tab()
		"trade": _trade_tab()
		_: _bag_tab()
	_sig = sort_by + "%s|%s|%s|%s|%s|%s|%d|%d|%d|%d|%s|%s|%s|%s|%s" % [tab(w), fil, sel, str(P.inv), str(P.eq), P.hand, P.lvl, P.xp, int(JS.js_round(P.hp)), int(JS.js_round(P.mp)),
		str(P.fus), str(P.pets), Crafting.near_forge(w), Crafting.near_arcana(w), str(load("res://scripts/sim/elf_gear.gd").near_bench(w)) + str(P.adm.free) + str(P.sk) + str(P.at) + P.cls + str(Civs.trade_m(w).n if Civs.trade_m(w) != null else "") + _ce_sig() + _pets_sig()]


func set_tab(id: String) -> void:
	w.set_meta("iv_tab", id)
	refresh_inv(w)


func set_fil(id: String) -> void:
	fil = id
	sel = null
	_gs_v = 0
	if is_instance_valid(_gs):
		_gs.scroll_vertical = 0
	refresh_inv(w)


func select(k) -> void:
	sel = k
	refresh_inv(w)


# ---------------- small builders ----------------
func _box(pad: int = 12) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Kit.box(Color(0.123, 0.091, 0.055, 0.72), Color(St.GOLD, 0.28), 8, 1, pad))
	return p


func _sec(t: String, sub: String = "") -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var tl := Kit.label(t.to_upper(), 12, SEC, true)
	tl.add_theme_font_override("font", St.title_font())
	h.add_child(tl)
	if sub != "":
		h.add_child(Kit.label(sub, 12, Color("#a29884")))
	return h


## const chip=(svg,txt,cls='',tt='')
func _chip(tex: Texture2D, txt: String, cls: String = "", tt: String = "") -> PanelContainer:
	var border := Color(1, 1, 1, 0.08)
	var fg := Color("#e6ded0")
	if cls == "bad":
		border = Color(1, 80 / 255.0, 100 / 255.0, 0.5)
		fg = Color("#ff9aa8")
	elif cls == "ok":
		border = Color(110 / 255.0, 220 / 255.0, 140 / 255.0, 0.4)
		fg = Color("#d4ebfa")
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Kit.box(Color(1, 1, 1, 0.05), border, 7, 1, 3))
	p.tooltip_text = tt
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(Kit.icon_rect(tex, 15))
	h.add_child(Kit.label(txt, 12, fg))
	p.add_child(h)
	return p


func _chips(list: Array) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 5)
	f.add_theme_constant_override("v_separation", 5)
	for c in list:
		f.add_child(c)
	return f


## const needChips=need=>…
func _need_chips(need: Dictionary) -> Array:
	var P = w.P
	var out: Array = []
	for k in need:
		var have := Inv.count(P, k)
		out.append(_chip(Kit.ico(k, 32), "%d/%d" % [have, int(need[k])], "ok" if have >= int(need[k]) else "bad", Ref.item_name(k)))
	return out


func _ivdi(tex: Texture2D, r: int, px: int) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Kit.box(Color(1, 1, 1, 0.06) if r < 2 else Kit.RB[r] * Color(1, 1, 1, 0.25), Kit.RB[r] if r > 0 else Color("#4a3c2c"), 12, 1, 4))
	p.custom_minimum_size = Vector2(px, px)
	var ic := Kit.icon_rect(tex, int(px * 0.74))
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_child(ic)
	return p


func _act_button(t: String, nm: String, cb: Callable) -> Button:
	var b := Kit.button(t, Color("#6e5029"), Kit.A_GOLD, Color("#fbefd2"), 13, 36)
	b.name = nm
	b.pressed.connect(cb)
	return b


static func _jsn(v) -> String:
	var f := float(v)
	return str(int(f)) if f == floor(f) else str(f)


# ---------------- Mochila ----------------
func _bag_tab() -> void:
	var P = w.P
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	body.add_child(row)
	# equipment box
	var left := _box()
	left.custom_minimum_size.x = 292
	row.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	left.add_child(lv)
	var eh := HBoxContainer.new()
	var et := Kit.label("EQUIPO", 12, SEC, true)
	et.add_theme_font_override("font", St.title_font())
	et.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	eh.add_child(et)
	eh.add_child(Kit.label("X: arma ⇄ báculo", 11, Color("#a29884")))
	lv.add_child(eh)
	# figura con las 8 piezas alrededor, cada una unida por un hilo dorado a su sitio del cuerpo
	lv.add_child(_doll())
	# en mano: arma y báculo, grandes (X cambia entre ellos). Se elige una casilla para ver la ficha y «Quitar».
	var hands := HBoxContainer.new()
	hands.add_theme_constant_override("separation", 8)
	hands.alignment = BoxContainer.ALIGNMENT_CENTER
	lv.add_child(hands)
	for s in ["arma", "baculo"]:
		hands.add_child(_eq_slot(s, true))
	var outfit := _outfit()
	if outfit != null:
		lv.add_child(outfit)
	# #ivstats
	var stg := GridContainer.new()
	stg.columns = 2
	stg.name = "ivstats"
	stg.add_theme_constant_override("h_separation", 6)
	stg.add_theme_constant_override("v_separation", 4)
	for st in Inv.stats(P):
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", Kit.box(Color(0, 0, 0, 0.22), Color(0.886, 0.741, 0.439, 0.12), 4, 1, 5))
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		h.add_child(Kit.icon_rect(Kit.ico_s(st[0], st[1], 32), 15))
		var n := Kit.label(st[2], 12, Color("#cac1ae"))
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(n)
		var vl := Kit.label(str(st[3]), 13, Color.WHITE, true)
		vl.name = "v_" + String(st[2])
		h.add_child(vl)
		p.add_child(h)
		stg.add_child(p)
	lv.add_child(stg)
	# bag box
	var right := _box()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	right.add_child(rv)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	rv.add_child(top)
	var fl := HFlowContainer.new()
	fl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fl.add_theme_constant_override("h_separation", 6)
	for f in FILS:
		var on: bool = fil == f[0]
		var b := Kit.button(f[1], Color("#5e4424") if on else Color(1, 1, 1, 0.04), Kit.A_GOLD if on else Color("#4a3c2c"), Color("#fbefd2") if on else Color("#cac1ae"), 12, 30)
		b.name = "fil_" + f[0]
		b.pressed.connect(set_fil.bind(f[0]))
		fl.add_child(b)
	top.add_child(fl)
	var si := 0
	for i in SORTS.size():
		if SORTS[i][0] == sort_by:
			si = i
	var sb := Kit.button("⇅ " + String(SORTS[si][1]), Color(1, 1, 1, 0.04), Color("#4a3c2c"), Color("#cac1ae"), 12, 30)
	sb.name = "sort"
	sb.tooltip_text = "Ordenar la rejilla: llegada, rareza o nombre"
	sb.pressed.connect(func():
		sort_by = String(SORTS[(si + 1) % SORTS.size()][0])
		refresh_inv(w))
	top.add_child(sb)
	top.add_child(_load_box(P))
	var list := Inv.bag(P, fil)
	if sort_by == "rar":
		list.sort_custom(func(x, y): return Inv.rar(x) > Inv.rar(y) if Inv.rar(x) != Inv.rar(y) else Ref.item_name(x) < Ref.item_name(y))
	elif sort_by == "nom":
		list.sort_custom(func(x, y): return Ref.item_name(x).naturalnocasecmp_to(Ref.item_name(y)) < 0)
	if sel == null and list.size():
		sel = list[0]
	var grid := GridContainer.new()
	grid.columns = BAG_COLS
	grid.name = "items"
	grid.add_theme_constant_override("h_separation", 7)
	grid.add_theme_constant_override("v_separation", 7)
	for k in list:
		grid.add_child(_cell(k))
	for i in maxi(BAG_COLS * BAG_ROWS, ceili(list.size() / float(BAG_COLS)) * BAG_COLS) - list.size(): # casillas vacías hasta llenar la fila
		var e := Panel.new()
		e.custom_minimum_size = Vector2(64, 64)
		var es := Kit.box(Color(0, 0, 0, 0.3), Color(0.886, 0.741, 0.439, 0.08), 5, 1, 0)
		e.add_theme_stylebox_override("panel", es)
		e.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grid.add_child(e)
	var gs := ScrollContainer.new()
	gs.name = "items_scroll"
	gs.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	gs.custom_minimum_size.y = BAG_ROWS * 71 - 7
	gs.add_child(grid)
	rv.add_child(gs)
	_gs = gs
	if _gs_v > 0: # vuelve a la fila donde estabas en cuanto la rejilla tenga tamaño
		var vb := gs.get_v_scroll_bar()
		var want := _gs_v
		vb.changed.connect(func(): vb.value = want, CONNECT_ONE_SHOT)
	rv.add_child(_hline())
	rv.add_child(_detail(sel))


## Lo que lleva la elfa del vestido (elf_preview/avatar.gd, F10): no son objetos de la mochila, solo se enseñan.
const OUTFIT := [["vestido", "Vestido de seda marfil con enredaderas"], ["manto", "Manto de gasa verde salvia"], ["diadema", "Diadema de hojas con esmeralda"],
	["pendientes", "Pendientes de hojas"], ["collar", "Collar con esmeralda"], ["brazalete", "Brazalete de rama dorada"]]


func _outfit() -> Control:
	var el = null
	for m in Engine.get_main_loop().root.get_children(): # main.gd (también cuando lo carga una herramienta)
		if m.get("planta_elf") != null:
			el = m.get("planta_elf")
	if el == null or not bool(el.get("selected")):
		return null
	var v := VBoxContainer.new()
	v.name = "atuendo"
	v.add_theme_constant_override("separation", 4)
	var t := Kit.label("ATUENDO DE LA ELFA", 11, SEC, true)
	t.add_theme_font_override("font", St.title_font())
	v.add_child(t)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)
	for o in OUTFIT:
		var path := "res://assets/ui/items/elfa/%s.png" % o[0]
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", _tile_box(Color(0.081, 0.06, 0.037, 0.92), Color(Kit.A_GOLD, 0.6), 1))
		p.tooltip_text = String(o[1])
		p.custom_minimum_size = Vector2(42, 42)
		if ResourceLoader.exists(path):
			var ic := Kit.icon_rect(load(path), 36)
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			p.add_child(ic)
		h.add_child(p)
	return v


## Piezas de la figura: [ranura, lado (0 izq., 1 der.), fila, punto del cuerpo al que se une].
const DOLL := [["yelmo", 0, 0, Vector2(132, 34)], ["hombreras", 0, 1, Vector2(110, 78)], ["brazales", 0, 2, Vector2(98, 140)], ["guantes", 0, 3, Vector2(92, 190)],
	["armadura", 1, 0.5, Vector2(150, 108)], ["quijotes", 1, 1.5, Vector2(148, 196)], ["grebas", 1, 2.5, Vector2(148, 238)], ["botas", 1, 3.5, Vector2(150, 276)]]
const DOLL_W := 280.0
const DOLL_STEP := 66.0


## Figura del personaje (silueta de cuero con filete dorado sobre un sello élfico) con las ocho casillas de armadura
## alrededor; un hilo dorado une cada pieza puesta a su sitio del cuerpo.
func _doll() -> Control:
	var P = w.P
	var d := Control.new()
	d.name = "figura"
	d.custom_minimum_size = Vector2(DOLL_W, DOLL_STEP * 3.5 + 62)
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var worn := {}
	for e in DOLL:
		worn[e[0]] = P.eq.get(e[0]) != null
	d.draw.connect(func():
		var cx := DOLL_W * 0.5
		# sello de fondo: estrella élfica grande y dos aros
		St.star(d, Vector2(cx, 140), 104, Color(St.GOLD, 0.05), 8, 0.62)
		d.draw_arc(Vector2(cx, 140), 96, 0, TAU, 64, Color(St.GOLD, 0.12), 1.0, true)
		d.draw_arc(Vector2(cx, 140), 70, 0, TAU, 64, Color(St.GOLD, 0.08), 1.0, true)
		var fig := [ # cabeza, cuello, tronco, brazos, piernas (de pie, de frente)
			PackedVector2Array([Vector2(cx - 18, 54), Vector2(cx - 8, 52), Vector2(cx - 6, 62), Vector2(cx + 6, 62), Vector2(cx + 8, 52), Vector2(cx + 18, 54), Vector2(cx + 30, 64), Vector2(cx + 26, 112), Vector2(cx + 20, 168), Vector2(cx - 20, 168), Vector2(cx - 26, 112), Vector2(cx - 30, 64)]),
			PackedVector2Array([Vector2(cx - 30, 64), Vector2(cx - 22, 74), Vector2(cx - 30, 132), Vector2(cx - 36, 186), Vector2(cx - 46, 192), Vector2(cx - 48, 182), Vector2(cx - 42, 130), Vector2(cx - 38, 76)]),
			PackedVector2Array([Vector2(cx + 30, 64), Vector2(cx + 22, 74), Vector2(cx + 30, 132), Vector2(cx + 36, 186), Vector2(cx + 46, 192), Vector2(cx + 48, 182), Vector2(cx + 42, 130), Vector2(cx + 38, 76)]),
			PackedVector2Array([Vector2(cx - 20, 166), Vector2(cx - 2, 166), Vector2(cx - 4, 222), Vector2(cx - 6, 272), Vector2(cx - 4, 284), Vector2(cx - 22, 284), Vector2(cx - 20, 272), Vector2(cx - 22, 222)]),
			PackedVector2Array([Vector2(cx + 20, 166), Vector2(cx + 2, 166), Vector2(cx + 4, 222), Vector2(cx + 6, 272), Vector2(cx + 4, 284), Vector2(cx + 22, 284), Vector2(cx + 20, 272), Vector2(cx + 22, 222)])]
		for f in fig:
			d.draw_colored_polygon(f, Color(0.16, 0.12, 0.08, 0.92))
			var o: PackedVector2Array = f.duplicate()
			o.append(f[0])
			d.draw_polyline(o, Color(St.GOLD, 0.16), 4.0, true)
			d.draw_polyline(o, Color(St.GOLD, 0.7), 1.2, true)
		d.draw_circle(Vector2(cx, 34), 17, Color(0.16, 0.12, 0.08, 0.95))
		d.draw_arc(Vector2(cx, 34), 17, 0, TAU, 32, Color(St.GOLD, 0.7), 1.2, true)
		d.draw_line(Vector2(cx, 72), Vector2(cx, 160), Color(St.GOLD, 0.18), 1.0, true) # costura del jubón
		# hilos de las piezas al cuerpo
		for e in DOLL:
			var side: int = e[1]
			var y: float = float(e[2]) * DOLL_STEP + 30.0
			var a := Vector2(56.0 if side == 0 else DOLL_W - 56.0, y)
			var t: Vector2 = Vector2(e[3].x + (cx - 140.0), e[3].y)
			var on: bool = worn[e[0]]
			var mid := Vector2((a.x + t.x) * 0.5, a.y)
			d.draw_polyline(PackedVector2Array([a, mid, t]), Color(St.GOLD, 0.75 if on else 0.18), 1.2 if on else 1.0, true)
			St.diamond(d, t, 3.4 if on else 2.6, St.GOLD if on else Color(St.GOLD, 0.3)))
	for e in DOLL:
		var b := _eq_slot(String(e[0]), false)
		b.position = Vector2(0.0 if int(e[1]) == 0 else DOLL_W - 56.0, float(e[2]) * DOLL_STEP)
		b.size = Vector2(56, 60)
		d.add_child(b)
	return d


## Carga de la mochila (attributes.gd): pasar del máximo te frena, así que se ve junto a la rejilla.
func _load_box(P) -> Control:
	var ld: float = Attr.load_of(P)
	var cap: float = Attr.carry(P)
	var over := ld > cap
	var col := Color("#ff8a5a") if over else (Color("#e9c46a") if ld > cap * 0.85 else Color("#b7cbd8"))
	var v := VBoxContainer.new()
	v.name = "carga"
	v.custom_minimum_size.x = 150
	v.add_theme_constant_override("separation", 3)
	v.tooltip_text = "Peso que llevas / carga máxima. Si te pasas vas más lento; sube «Peso» en Atributos (L)."
	var l := Kit.label("Carga  %d / %d kg%s" % [int(ld), int(cap), "  · lento" if over else ""], 12, col, over)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	v.add_child(l)
	var b := Kit.bar(6, col)
	b.value = minf(1.0, ld / maxf(cap, 1.0))
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	v.add_child(b)
	return v


## Casilla de equipo de la mochila. `big`: arma y báculo (nombre debajo); si no, solo el icono con el nombre de la ranura.
func _eq_slot(s: String, big: bool) -> Button:
	var P = w.P
	var spec: Array = []
	for x in Inv.SLOTS:
		if x[0] == s:
			spec = x
	var k = P.eq[s]
	var r: int = Inv.rar(k) if k else 0
	var hand: bool = P.hand == s
	var on: bool = k != null and sel == k
	var cell := Button.new()
	cell.name = "eqs_" + s
	cell.focus_mode = Control.FOCUS_NONE
	cell.custom_minimum_size = Vector2(128, 84) if big else Vector2(56, 60)
	cell.tooltip_text = "%s: %s" % [spec[1], Ref.item_name(k) if k else ("Puños" if s == "arma" else "vacío")]
	var border: Color = Kit.A_GOLD if hand else (Color.WHITE if on else (Kit.RB[r] if k and r > 0 else Color("#4a3c2c")))
	var bg: Color = Color(0.081, 0.06, 0.037, 0.92).lerp(Kit.RB[r], 0.1 if r >= 2 else 0.0) if k else Color(0, 0, 0, 0.22)
	for st in ["normal", "hover", "pressed"]:
		var sb := Kit.box(bg.lightened(0.08) if st == "hover" else bg, PURPLE.lightened(0.2) if st == "hover" and not hand else border, 5, 2 if hand or on else 1, 3)
		if hand:
			sb.shadow_color = Color(Kit.A_GOLD, 0.3)
			sb.shadow_size = 6
		cell.add_theme_stylebox_override(st, sb)
	if k:
		cell.pressed.connect(select.bind(k))
	var cv := VBoxContainer.new()
	cv.set_anchors_preset(Control.PRESET_FULL_RECT)
	cv.add_theme_constant_override("separation", 1)
	cv.alignment = BoxContainer.ALIGNMENT_CENTER
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(cv)
	if big:
		var lb := Kit.label(("EN MANO · " if hand else "") + String(spec[1]).to_upper(), 9, Kit.A_GOLD if hand else SUB, hand)
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(lb)
	var ic := Kit.icon_rect(Kit.ico(k) if k else Kit.ico_s(spec[2], "#e2bd7038"), 44 if big else 38)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(ic)
	var nm := Kit.label((Ref.item_name(k) if k else ("Puños" if s == "arma" else "Vacío")) if big else String(spec[1]), 11 if big else 9, (Kit.RT[r] if k else Color("#766655")) if big else (SUB if k else Color("#625546")), big and k != null)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.custom_minimum_size.x = 120 if big else 52
	nm.name = "name"
	cv.add_child(nm)
	if big and k and P.fus.has(k):
		var FEL: Dictionary = Ref.t("FEL")
		var fl := Kit.label("✦ " + String(FEL[P.fus[k].e].n), 9, Color(FEL[P.fus[k].e].c))
		fl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(fl)
	return cell


## Caja de casilla: filete fino y una franja de 3 px abajo del mismo color (la rareza).
func _tile_box(bg: Color, border: Color, bw: int) -> StyleBoxFlat:
	var sb := Kit.box(bg, border, 5, bw, 0) # esquinas casi rectas: engaste, no botón
	sb.border_width_bottom = 3
	return sb


func _cell(k: String) -> Button:
	var P = w.P
	var r := Inv.rar(k)
	var b := Button.new()
	b.name = "cell_" + k
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = Ref.item_name(k)
	b.custom_minimum_size = Vector2(64, 64)
	# fondo oscuro igual para todas; la rareza va en el filete y en la franja de abajo (antes todo el fondo
	# se teñía y la rejilla era un muro de colores)
	var rc: Color = Kit.RB[r] if r > 0 else Color("#564b3f")
	var bg: Color = Color(0.081, 0.06, 0.037, 0.92).lerp(rc, 0.1 if r >= 2 else 0.0)
	var nb := _tile_box(bg, Kit.A_GOLD if sel == k else Color(rc, 0.75), 2 if sel == k else 1)
	if sel == k: # casilla elegida: borde dorado con halo
		nb.shadow_color = Color(Kit.A_GOLD, 0.45)
		nb.shadow_size = 7
	b.add_theme_stylebox_override("normal", nb)
	var hb := _tile_box(bg.lightened(0.07), PURPLE, 2)
	hb.shadow_color = Color(PURPLE, 0.35)
	hb.shadow_size = 5
	b.add_theme_stylebox_override("hover", hb)
	b.add_theme_stylebox_override("pressed", _tile_box(bg, Color.WHITE, 2))
	b.icon = Kit.ico(k)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_constant_override("icon_max_width", 54) # icono grande: se ve el volumen
	var n := Kit.label(str(Inv.count(P, k)), 12, Color.WHITE, true)
	n.anchor_left = 1.0
	n.anchor_right = 1.0
	n.anchor_top = 1.0
	n.anchor_bottom = 1.0
	n.offset_left = -30
	n.offset_right = -4
	n.offset_top = -18
	n.offset_bottom = -2
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	b.add_child(n)
	var eq := false
	for s in P.eq:
		if P.eq[s] == k:
			eq = true
	if eq: # .cell.eqd:after{content:"E"}
		var e := Kit.label("E", 10, Color("#e9c46a"), true)
		e.position = Vector2(4, 2)
		b.add_child(e)
	b.pressed.connect(select.bind(k))
	b.gui_input.connect(_cell_input.bind(k))
	return b


## dblclick on a cell with a USE action uses it
func _cell_input(ev: InputEvent, k: String) -> void:
	if ev is InputEventMouseButton and ev.double_click and Inv.can_use(k):
		_use(k)


## function ivDetail(k)
func _detail(k) -> Control:
	var P = w.P
	if k == null:
		var e := Kit.label("Toca un objeto para ver qué es y para qué sirve.", 13, Color("#938873"))
		e.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		e.custom_minimum_size.y = 120
		e.name = "ivdet"
		detail_text = e.text
		return e
	var IT: Dictionary = Ref.t("ITEMS")
	var EQUIP: Dictionary = Ref.t("EQUIP")
	var FUSE: Dictionary = Ref.t("FUSE")
	var FEL: Dictionary = Ref.t("FEL")
	var RARS: Array = Ref.t("RARS")
	var r := Inv.rar(k)
	var e = EQUIP.get(k)
	var desc: String = Inv.IDESC.get(k, String(IT.get(k, {}).get("d", ""))) # "d": dungeon_data.gd items
	var st: Array = []
	if e != null and e.s == "arma":
		var wd := Ref.wpn(k)
		desc = String(Ref.t("WDESC")[wd.t]) + "." + ((" Golpes con elemento %s." % wd.el) if wd.get("el") else "")
		st.append(_chip(Kit.ico_s("sword", "#ffd0a0", 32), "Daño %s" % _jsn(wd.dmg)))
		st.append(_chip(Kit.ico_s("spear", "#a8c8ff", 32), "Alcance %s m" % _jsn(wd.reach)))
		st.append(_chip(Kit.ico_s("feather", "#d8f0ff", 32), "%.1f golpes/s" % (1.0 / float(wd.cd))))
		st.append(_chip(Kit.ico_s("drop", "#bcd8e9", 32), "Estamina %s" % _jsn(wd.st)))
	elif e != null and e.s == "baculo":
		var s: Dictionary = Ref.t("STF")[k]
		desc = "Permite lanzar magia mientras lo tienes en mano (X)."
		st.append(_chip(Kit.ico_s("staff", "#abc4d4", 32), "Daño mágico +%d %%" % int(JS.js_round((float(s.mul) - 1) * 100))))
		st.append(_chip(Kit.ico_s("drop", "#5aa0ff", 32), ("Maná −%d %%" % int(JS.js_round((1 - float(s.cost)) * 100))) if float(s.cost) < 1 else "Maná normal"))
	elif e != null:
		desc = String(e.d)
	if FUSE.has(k):
		var F: Dictionary = FEL[FUSE[k]]
		desc = "Fusiónalo con tu arma o tu báculo. %s. La rareza de la fusión sale al azar; si fusionas el mismo elemento otra vez sube de nivel (máx. 5)." % F.d
	var fu = P.fus.get(k)
	if fu != null:
		st.append(_chip(Kit.ico_s("spark", String(FEL[fu.e].c), 32), "%s · %s · nv %d" % [FEL[fu.e].n, RARS[int(fu.r)].n, int(fu.lv)], "", String(FEL[fu.e].d)))
	var eqd: bool = e != null and P.eq[e.s] == k
	var row := HBoxContainer.new()
	row.name = "ivdet"
	row.add_theme_constant_override("separation", 14)
	row.custom_minimum_size.y = 120
	var ib := _ivdi(Kit.ico(k), r, 78)
	ib.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(ib)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	row.add_child(v)
	var lines: Array = []
	var h4 := Kit.label(String(IT[k].n), 19, Kit.RT[r], true)
	v.add_child(h4)
	lines.append(h4.text)
	var ty := Kit.label(Inv.itipo(k) + ((" · tienes %d" % Inv.count(P, k)) if Inv.count(P, k) > 0 else "") + (" · equipado" if eqd else ""), 12, SUB)
	v.add_child(ty)
	lines.append(ty.text)
	var dl := Kit.label(desc, 13, Color("#e6ded0"))
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(dl)
	lines.append(desc)
	if st.size():
		v.add_child(_chips(st))
		for c in st:
			lines.append(c.get_child(0).get_child(1).text)
	if e != null and P.eq[e.s] and not eqd:
		var o := Kit.label("Ahora llevas: " + Ref.item_name(P.eq[e.s]), 12, SUB)
		v.add_child(o)
		lines.append(o.text)
	var uses: Array = []
	for x in Crafting.recipes():
		if x.need.has(k):
			var n := Ref.item_name(x.k)
			if not uses.has(n):
				uses.append(n)
	for p in Building.table():
		if p.need.has(k):
			uses.append(String(p.n))
	if uses.size():
		var ul := Kit.label("Sirve para fabricar: " + ", ".join(PackedStringArray(uses.slice(0, 6))) + ("…" if uses.size() > 6 else ""), 12, SUB)
		ul.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(ul)
		lines.append(ul.text)
	var act := HBoxContainer.new()
	act.add_theme_constant_override("separation", 8)
	if Inv.can_use(k) and Inv.count(P, k) > 0 and not eqd:
		act.add_child(_act_button(Inv.use_label(k), "use_" + k, _use.bind(k)))
	if eqd: # lo llevas puesto: se quita desde aquí (las casillas de equipo ya no llevan botón)
		act.add_child(_act_button("Quitar", "uneq_" + String(e.s), _unequip.bind(String(e.s))))
	if FUSE.has(k) and Inv.count(P, k) > 0:
		for s in ["arma", "baculo"]:
			if P.eq[s]:
				act.add_child(_act_button("Fusionar con " + Ref.item_name(P.eq[s]), "fuse_%s_%s" % [k, s], _fuse.bind(k, s)))
	v.add_child(act)
	act.visible = act.get_child_count() > 0
	for b in act.get_children():
		lines.append(b.text)
	detail_text = "\n".join(PackedStringArray(lines))
	return row


func _use(k: String) -> void:
	Inv.use_item(w, k)
	refresh_inv(w)


func _fuse(k: String, s: String) -> void:
	Crafting.fuse(w, k, s)
	refresh_inv(w)


func _unequip(s: String) -> void:
	Inv.unequip(w, s)
	refresh_inv(w)


func _craft(i: int) -> void:
	Crafting.craft(w, i)
	refresh_inv(w)


# ---------------- Fabricar ----------------
func _craft_tab() -> void:
	var EQUIP: Dictionary = Ref.t("EQUIP")
	var nf := Crafting.near_forge(w)
	var na := Crafting.near_arcana(w)
	var R := Crafting.recipes()
	var grp := [["Pociones", "Se fabrican en cualquier sitio", func(r): return not EQUIP.has(r.k) and r.get("st") == null],
		["Hechizos", "En la mesa arcana de la aldea · luego fusiónalos con un arma desde la mochila", func(r): return r.get("st") == "arcana"],
		["Equipo básico", "Se fabrica en cualquier sitio", func(r): return EQUIP.has(r.k) and r.get("st") == null],
		["Forja", "Necesitas estar junto a una forja (la del pueblo o una tuya)", func(r): return r.get("st") == "forja" and not r.get("up", false) and Inv.rar(r.k) < 4],
		["Mejorar armas", "Forja + el arma de la rareza anterior (en la mochila, no equipada). Las míticas no se forjan: solo caen de criaturas míticas, únicas y jefes", func(r): return r.get("up", false)],
		["Legendarias", "Forja + trofeo de jefe", func(r): return r.get("st") == "forja" and not r.get("up", false) and Inv.rar(r.k) >= 4],
		["Élfico", "Banco élfico: en el santuario élfico o junto a un mercader élfico", func(r): return r.get("st") == "elfica"]]
	var ne: bool = load("res://scripts/sim/elf_gear.gd").near_bench(w)
	var strip := HBoxContainer.new() # estaciones cerca: lo primero que hay que saber para fabricar
	strip.add_theme_constant_override("separation", 8)
	strip.add_child(_sec("Estaciones cerca"))
	for stn in [["anvil", "Forja", nf], ["spark", "Mesa arcana", na], ["anvil", "Banco élfico", ne]]:
		strip.add_child(_chip(Kit.ico_s(String(stn[0]), "#e2bd70" if stn[2] else "#6b5a44", 32), ("✓ " if stn[2] else "✗ ") + String(stn[1]), "ok" if stn[2] else "bad"))
	body.add_child(strip)
	for g in grp:
		body.add_child(_sec(g[0], g[1]))
		var gr := GridContainer.new()
		gr.columns = 3
		gr.add_theme_constant_override("h_separation", 9)
		gr.add_theme_constant_override("v_separation", 9)
		for i in R.size():
			var r: Dictionary = R[i]
			if not g[2].call(r):
				continue
			var ok := Crafting.ok_r(w, r)
			var chips := _need_chips(r.need)
			if r.get("st") == "forja":
				chips.append(_chip(Kit.ico_s("anvil", "#bcd8e9" if nf else "#ff9a5a", 32), "Forja cerca" if nf else "Falta forja", "ok" if nf else "bad"))
			elif r.get("st") == "arcana":
				chips.append(_chip(Kit.ico_s("spark", "#bcd8e9" if na else "#a1c1d4", 32), "Mesa arcana cerca" if na else "Falta mesa arcana", "ok" if na else "bad"))
			elif r.get("st") == "elfica":
				chips.append(_chip(Kit.ico_s("anvil", "#bcd8e9" if ne else "#ccecff", 32), "Banco élfico cerca" if ne else "Falta banco élfico", "ok" if ne else "bad"))
			var b := _act_button("Fabricar", "craft_%d" % i, _craft.bind(i))
			b.disabled = not ok
			gr.add_child(_card(Kit.ico(r.k), Inv.rar(r.k), Ref.item_name(r.k), String(r.get("d", "")), chips, ok, b))
		body.add_child(gr)


## .rc card: icon, name, small text, chips, optional button
func _card(tex: Texture2D, r: int, title: String, small: String, chips: Array, ok: bool, btn: Control = null, px: int = 54) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size.x = 300
	var cb := Kit.box(Color(0.15, 0.112, 0.07, 0.85) if ok else Color(0.05, 0.036, 0.022, 0.7), Color(Kit.A_GOLD, 0.7) if ok else Color("#3a2e20"), 5, 1, 9)
	if ok: # se puede hacer ya: filete dorado y un poco de luz de luna
		cb.shadow_color = Color(St.VIOLET, 0.16)
		cb.shadow_size = 5
	p.add_theme_stylebox_override("panel", cb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	p.add_child(h)
	var ib := _ivdi(tex, r, px)
	ib.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ib)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)
	v.add_child(Kit.label(title, 14, Kit.RT[r], true))
	if small != "":
		var s := Kit.label(small, 11, SUB)
		s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(s)
	if chips.size():
		v.add_child(_chips(chips))
	h.add_child(v)
	if btn != null:
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(btn)
	return p


# ---------------- Mascotas: órdenes, montura y alforjas (pet_orders.gd) ----------------
static func pet_sel(w) -> String:
	var id := String(w.get_meta("pet_sel", "")) if w.has_meta("pet_sel") else ""
	if id != "" and PetOrders.entry(w, id) == null:
		w.set_meta("pet_sel", "")
		return ""
	return id


func _pets_tab() -> void:
	var P = w.P
	var sid := pet_sel(w)
	body.add_child(_sec("Órdenes a todas", "teclas 1-6 sin ninguna elegida"))
	var ga := HFlowContainer.new()
	ga.add_theme_constant_override("h_separation", 6)
	ga.add_theme_constant_override("v_separation", 6)
	for i in PetOrders.ORDERS.size():
		var r: Array = PetOrders.ORDERS[i]
		var b := _act_button("%d · %s" % [i + 1, r[1]], "pord_all_" + String(r[0]), _pet_order.bind("", String(r[0])))
		_ord_icon(b, String(r[0]))
		b.disabled = P.pets.is_empty()
		ga.add_child(b)
	body.add_child(ga)
	body.add_child(_sec("Tus mascotas · %d/%d" % [P.pets.size(), P.max_pets()], "pulsa una para darle órdenes solo a ella"))
	if P.pets.is_empty():
		body.add_child(_pets_empty())
	else:
		var gr := GridContainer.new()
		gr.columns = 3
		gr.add_theme_constant_override("h_separation", 9)
		gr.add_theme_constant_override("v_separation", 9)
		for p in P.pets:
			gr.add_child(_pet_card(String(p.id), String(p.id) == sid))
		body.add_child(gr)
	if sid != "":
		_pet_detail(sid)
	var h := Kit.label("P: abre este panel (eligiendo la mascota a la que apuntas). H: montar. Una mascota más cada 5 niveles.", 12, Color("#a29884"))
	h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(h)


## Icono pintado de la orden en su botón (si existe).
func _ord_icon(b: Button, ord: String) -> void:
	var t := pic("res://assets/ui/pets/ord_%s.png" % ord)
	if t != null:
		b.icon = t # sin expand_icon: con él el botón no reserva sitio para el icono
		b.add_theme_constant_override("icon_max_width", 22)


## Sin mascotas: retratos de los animales que se pueden domar y cómo hacerlo.
func _pets_empty() -> Control:
	var fc: Array = _fcard("")
	var v: VBoxContainer = fc[1]
	v.add_theme_constant_override("separation", 10)
	var t := Kit.label("Aún no tienes mascotas", 18, Color("#e8c477"), true)
	t.add_theme_font_override("font", St.title_font())
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	for a in TAMABLE:
		var c := VBoxContainer.new()
		c.add_theme_constant_override("separation", 3)
		var tx := pic("res://assets/ui/pets/%s.png" % a[0])
		c.add_child(_ivdi(tx if tx != null else Kit.ico_s("paw", "#c9a36a"), 0, 84))
		var n := Kit.label(String(a[1]), 13, TXT, true)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.add_child(n)
		var f := Kit.label(String(Ref.tame(String(a[0])).get("d", "")), 11, SUB) # comida que pide (tabla TAME)
		f.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.add_child(f)
		row.add_child(c)
	v.add_child(row)
	var e := Kit.label("Debilítalo sin matarlo y pulsa E con su comida en la mochila. Agáchate (Z) y acércate despacio para que no huya.", 13, Color("#b8ab92"))
	e.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(e)
	return fc[0]


func _pet_card(id: String, on: bool) -> Control:
	var I := PetOrders.info(w, id)
	var M := Ref.mob(String(I.kind))
	var sm := "%s · Nivel %d" % [String(I.kn), int(I.lvl)]
	sm += ("\n" + _cap(PetOrders.order_text(String(I.ord)))) if bool(I.here) else "\nLejos de ti"
	if bool(I.ridden):
		sm += " · montado"
	var b := Button.new()
	b.name = "pet_" + id
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(300, 84)
	b.toggle_mode = false
	var nb := Kit.box(Color(226 / 255.0, 189 / 255.0, 112 / 255.0, 0.14) if on else Color(8 / 255.0, 6 / 255.0, 14 / 255.0, 0.55), Kit.A_GOLD if on else Color("#433627"), 11, 2 if on else 1, 9)
	b.add_theme_stylebox_override("normal", nb)
	b.add_theme_stylebox_override("hover", Kit.box(Color(150 / 255.0, 90 / 255.0, 230 / 255.0, 0.2), PURPLE, 11, 1, 9))
	b.add_theme_stylebox_override("pressed", nb)
	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 9)
	hb.add_theme_constant_override("separation", 10)
	var pp := pet_pic(String(I.kind))
	var ib := _ivdi(pp if pp != null else Kit.ico_s("paw", String(M.get("col", "#aec6d4"))), 0, 54)
	ib.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ib.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(ib)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)
	v.add_child(Kit.label(String(I.nm), 14, Color.WHITE if on else TXT, true))
	v.add_child(Kit.label(sm, 11, SUB))
	if bool(I.here):
		var bar := Kit.bar(7, Color("#93b3c8"))
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.value = clampf(float(I.hp) / maxf(1.0, float(I.max)), 0.0, 1.0)
		v.add_child(bar)
	hb.add_child(v)
	b.add_child(hb)
	b.pressed.connect(_pick_pet.bind("" if on else id))
	return b


func _pet_detail(id: String) -> void:
	var I := PetOrders.info(w, id)
	var box := _box(12)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	box.add_child(v)
	var head := HBoxContainer.new()
	var t := Kit.label(String(I.nm), 20, Color("#ffe6a8"), true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var x := Kit.button("Todas", Color(1, 1, 1, 0.05), Color("#614627"), Color("#fcf0d8"), 12, 30)
	x.name = "pet_unpick"
	x.tooltip_text = "Volver a dar órdenes a todas"
	x.pressed.connect(_pick_pet.bind(""))
	head.add_child(x)
	v.add_child(head)
	var line := "%s · Nivel %d" % [String(I.kn), int(I.lvl)]
	if bool(I.here):
		line += " · Vida %d/%d · %s" % [int(JS.js_round(float(I.hp))), int(float(I.max)), PetOrders.order_text(String(I.ord))]
	else:
		line += " · lejos de ti"
	v.add_child(Kit.label(line, 13, SUB))
	v.add_child(_sec("Órdenes", "teclas 1-6"))
	var go := HFlowContainer.new()
	go.add_theme_constant_override("h_separation", 6)
	go.add_theme_constant_override("v_separation", 6)
	for i in PetOrders.ORDERS.size():
		var r: Array = PetOrders.ORDERS[i]
		var cur: bool = String(r[0]) == String(I.ord)
		var b := Kit.button("%d · %s" % [i + 1, r[1]], Color("#3a2b1a") if not cur else Color("#6e5029"), Kit.A_GOLD if cur else Color("#6b5434"), Color("#f1ece4"), 13, 34)
		b.name = "pord_one_" + String(r[0])
		_ord_icon(b, String(r[0]))
		b.pressed.connect(_pet_order.bind(id, String(r[0])))
		go.add_child(b)
	v.add_child(go)
	if bool(I.mount): # silla de montar
		var MT := Ref.mount(String(I.kind))
		v.add_child(_sec("Montura", "silla puesta · paso %s · galope %s" % [_jsn(MT.get("spd", 0)), _jsn(MT.get("run", 0))]))
		var mb := _act_button("Desmontar" if bool(I.ridden) else "Montar", "pet_mount", _pet_mount.bind(id))
		mb.disabled = not bool(I.here) or (not bool(I.ridden) and float(I.dist) > 4.5)
		mb.tooltip_text = "" if not mb.disabled else "Acércate a ella (o dale la orden «Volver a mí»)"
		var mh := HBoxContainer.new()
		mh.add_theme_constant_override("separation", 10)
		mh.add_child(mb)
		mh.add_child(Kit.label("También con H junto a ella", 12, Color("#a29884")))
		v.add_child(mh)
	if bool(I.bag):
		_pet_bag(v, id)
	body.add_child(box)


func _pet_bag(v: VBoxContainer, id: String) -> void:
	var P = w.P
	var p = PetOrders.entry(w, id)
	var bag: Dictionary = PetOrders.bag_of(p)
	var cap := PetOrders.bag_cap(String(p.kind))
	var ld := PetOrders.bag_load(bag)
	var near := PetOrders.bag_near(w, id)
	v.add_child(_sec("Alforjas", "%s / %s kg%s" % [_kg(ld), _kg(cap), "" if near else " · acércate para usarlas"]))
	var lb := Kit.bar(7, Color("#c9a24a"))
	lb.value = clampf(ld / cap, 0.0, 1.0)
	v.add_child(lb)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 14)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(Kit.label("En las alforjas · clic: sacar 1 · clic derecho: todo", 12, SEC))
	var lf := HFlowContainer.new()
	lf.add_theme_constant_override("h_separation", 5)
	lf.add_theme_constant_override("v_separation", 5)
	var keys: Array = bag.keys()
	keys.sort()
	for k in keys:
		lf.add_child(_move_cell(String(k), int(bag[k]), "bagout_", _bag_move.bind(id, String(k), false), near))
	if keys.is_empty():
		lf.add_child(Kit.label("Vacías", 12, Color("#938873")))
	left.add_child(lf)
	cols.add_child(left)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(Kit.label("Tu mochila · clic: guardar 1 · clic derecho: todo", 12, SEC))
	var rf := HFlowContainer.new()
	rf.add_theme_constant_override("h_separation", 5)
	rf.add_theme_constant_override("v_separation", 5)
	for k in Inv.bag(P, "all"):
		if not Ref.t("ITEMS").has(String(k)):
			continue
		rf.add_child(_move_cell(String(k), Inv.count(P, String(k)), "bagin_", _bag_move.bind(id, String(k), true), near))
	right.add_child(rf)
	cols.add_child(right)
	v.add_child(cols)


static func _cap(t: String) -> String:
	return t.substr(0, 1).to_upper() + t.substr(1)


static func _kg(f: float) -> String:
	return str(int(f)) if is_equal_approx(f, floor(f)) else "%.1f" % f


## An item button that moves one (left click) or all (right click).
func _move_cell(k: String, n: int, pre: String, cb: Callable, on: bool) -> Button:
	var r := Inv.rar(k)
	var b := Button.new()
	b.name = pre + k
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = "%s · %s kg" % [Ref.item_name(k), _kg(Attr.item_weight(k))]
	b.custom_minimum_size = Vector2(54, 54)
	b.disabled = not on
	var bg: Color = Color(1, 1, 1, 0.07) if r < 2 else Kit.RB[r] * Color(1, 1, 1, 0.22)
	b.add_theme_stylebox_override("normal", Kit.box(bg, Kit.RB[r], 10, 1, 0))
	b.add_theme_stylebox_override("hover", Kit.box(bg.lightened(0.12), PURPLE.lightened(0.2), 10, 2, 0))
	b.add_theme_stylebox_override("pressed", Kit.box(bg, Color.WHITE, 10, 2, 0))
	b.add_theme_stylebox_override("disabled", Kit.box(Color(0, 0, 0, 0.3), Color("#433627"), 10, 1, 0))
	b.icon = Kit.ico(k)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_constant_override("icon_max_width", 34)
	var nl := Kit.label(str(n), 11, Color.WHITE, true)
	nl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	nl.offset_left = -28
	nl.offset_top = -17
	nl.offset_right = -3
	nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	b.add_child(nl)
	b.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT and not b.disabled:
			cb.call(true))
	b.pressed.connect(func(): cb.call(false))
	return b


func _pick_pet(id: String) -> void:
	w.set_meta("pet_sel", id)
	refresh_inv(w)


## Order for pet `id` ("" = every pet).
func _pet_order(id: String, ord: String) -> void:
	var tid := String(w.get_meta("pet_aim", "")) if w.has_meta("pet_aim") else ""
	if id == "":
		PetOrders.order_all(w, ord, tid)
	else:
		PetOrders.order_one(w, id, ord, tid)
	refresh_inv(w)


## Keys 1-6 while this tab is open (ui_root.gd): the order for the chosen pet, or for all.
func pet_key(i: int) -> bool:
	if tab(w) != "pets" or i < 0 or i >= PetOrders.ORDERS.size():
		return false
	_pet_order(pet_sel(w), String(PetOrders.ORDERS[i][0]))
	return true


func _pet_mount(id: String) -> void:
	var riding: bool = w.P.mount != null
	if riding or PetOrders.info(w, id).get("dist", INF) <= 4.5:
		close_requested.emit() # the climb needs the panel closed (pets.gd mount_tick)
	PetOrders.mount_pet(w, id)


func _bag_move(all: bool, id: String, k: String, put: bool) -> void:
	var n := 9999 if all else 1
	if put:
		PetOrders.bag_put(w, id, k, n)
	else:
		PetOrders.bag_take(w, id, k, n)
	refresh_inv(w)


## The pets tab rebuilds when a pet's health, order, distance or the chosen pet changes.
func _pets_sig() -> String:
	if tab(w) != "pets":
		return ""
	var s := pet_sel(w)
	for p in w.P.pets:
		var o = w.find_ent(String(p.id))
		if o != null:
			s += "|%d|%s|%s|%s" % [int(o.hp), str(o.get("pord", {}).get("o", "")), PetOrders.bag_near(w, String(p.id)),
				JS.hypot(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z) <= 4.5] # Montar turns on within reach
	return s


# ---------------- Construcción ----------------
func _build_tab() -> void:
	var P = w.P
	body.add_child(_sec("Piezas"))
	var gr := GridContainer.new()
	gr.columns = 3
	gr.add_theme_constant_override("h_separation", 9)
	gr.add_theme_constant_override("v_separation", 9)
	for p in Building.table():
		var b: Array = BI.get(p.id, ["plank", "#b07a45"])
		var bp := pic("res://assets/ui/construccion/%s.png" % p.id)
		gr.add_child(_card(bp if bp != null else Kit.ico_s(b[0], b[1]), 0, String(p.n), String(BD.get(p.id, "")), _need_chips(p.need), Building.can(P, p.need), null, 76))
	body.add_child(gr)
	var h := Kit.label("Pulsa B para entrar en modo construcción. La hoguera asa la carne, cura más rápido, aleja a las criaturas y marca tu punto de reaparición. La forja permite fabricar armas.", 12, Color("#a29884"))
	h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(h)


# ---------------- Habilidades (skills.gd; mundo.html renderSkills) ----------------
## Glifo de cada habilidad (familia SVG de hud_style.gd).
const SK_ICO := {"fue": "espadas", "vit": "salud", "agu": "aguante", "pie": "m_equipo", "eje": "exp", "arc": "luz", "men": "libro", "flu": "mana",
	"fus": "fuego", "tor": "rayo", "sig": "luna", "agi": "viento", "rec": "m_bag", "ala": "viento", "reg": "salud", "dom": "m_pets"}


## Efecto acumulado con los rangos que tienes: multiplica el primer número de la descripción («+6 % daño» con 2 rangos → «+12 % daño»).
static func sk_total(d: String, rk: int) -> String:
	var re := RegEx.create_from_string("(\\d+(?:,\\d+)?)")
	var m := re.search(d)
	if m == null or rk <= 0:
		return ""
	var v := float(m.get_string(1).replace(",", ".")) * rk
	var t := (str(int(v)) if is_equal_approx(v, roundf(v)) else ("%.1f" % v).replace(".", ","))
	return d.substr(0, m.get_start(1)) + t + d.substr(m.get_end(1))


## Árbol de habilidades: tres ramas en columnas de medallones unidos por un hilo de luz (encendido hasta donde llegas),
## con los rangos en rombos, el efecto que llevas acumulado y, a la derecha, los puntos libres y el reinicio.
func _skills_tab() -> void:
	var P = w.P
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	body.add_child(row)
	var cols := HBoxContainer.new()
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 12)
	row.add_child(cols)
	for b in Skills.SK:
		var bc := Color(b.c)
		var fc: Array = _fcard("")
		fc[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols.add_child(fc[0])
		var v: VBoxContainer = fc[1]
		v.add_theme_constant_override("separation", 0)
		# estandarte de la rama: nombre en mayúsculas romanas, puntos gastados y un filete del color de la rama
		var bh := HBoxContainer.new()
		var bn := Kit.label(String(b.n), 18, bc.lightened(0.25), true)
		bn.add_theme_font_override("font", St.title_font())
		bn.uppercase = true
		bn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bh.add_child(bn)
		var bsum := 0
		for sk in b.s:
			bsum += int(P.skv(sk.k))
		bh.add_child(Kit.label("%d / %d" % [bsum, b.s.size() * Skills.MAX_RANK], 12, SUB))
		v.add_child(bh)
		var rl := Control.new()
		rl.custom_minimum_size.y = 14
		rl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rl.draw.connect(func(): St.rule(rl, Vector2(0, 7), Vector2(rl.size.x, 7), Color(bc, 0.85), true))
		v.add_child(rl)
		for i in b.s.size():
			var sk: Dictionary = b.s[i]
			if i > 0: # hilo entre medallones: encendido si el de arriba ya tiene rango
				v.add_child(_sk_link(bc, int(P.skv(b.s[i - 1].k)) > 0))
			v.add_child(_sk_node(sk, bc))
	# columna derecha: puntos, reparto y reinicio
	var side: Array = _fcard("Puntos de habilidad", Vector2(250, 0))
	row.add_child(side[0])
	var sv: VBoxContainer = side[1]
	var free := Skills.free_points(P)
	var big := Control.new()
	big.name = "sk_free"
	big.custom_minimum_size = Vector2(0, 92)
	big.mouse_filter = Control.MOUSE_FILTER_IGNORE
	big.draw.connect(func():
		var c := Vector2(big.size.x * 0.5, 46)
		if free > 0:
			big.draw_texture_rect(St.glow_tex(), Rect2(c - Vector2(60, 60), Vector2(120, 120)), false, Color(St.VIOLET, 0.45))
		big.draw_circle(c, 38, Color(0.07, 0.05, 0.03, 0.95))
		big.draw_arc(c, 38, 0, TAU, 48, St.GOLD, 2.0, true)
		big.draw_arc(c, 33, 0, TAU, 48, Color(St.GOLD, 0.35), 1.0, true)
		for i in 8:
			var a := i * TAU / 8.0
			St.diamond(big, c + Vector2(cos(a), sin(a)) * 38, 3.0, St.GOLD)
		var f := St.title_font()
		var t := str(free)
		var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
		big.draw_string(f, c + Vector2(-tw * 0.5, 12), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, St.GOLD if free > 0 else St.DIM))
	sv.add_child(big)
	var fl := Kit.label("libres" if free != 1 else "libre", 13, St.TXT)
	fl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sv.add_child(fl)
	var tot: int = Skills.spent(P) + free
	var gl := Kit.label("Gastados %d de %d · 1 por nivel" % [Skills.spent(P), tot], 12, SUB)
	gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sv.add_child(gl)
	var sp := Control.new()
	sp.custom_minimum_size.y = 6
	sv.add_child(sp)
	for b in Skills.SK: # reparto por rama
		var n := 0
		for sk in b.s:
			n += int(P.skv(sk.k))
		var hb := HBoxContainer.new()
		var nl := Kit.label(String(b.n), 13, Color(b.c).lightened(0.2), true)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(nl)
		hb.add_child(Kit.label(str(n), 13, St.TXT, true))
		sv.add_child(hb)
		var br := Kit.bar(5, Color(b.c))
		br.value = n / float(b.s.size() * Skills.MAX_RANK)
		sv.add_child(br)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sv.add_child(gap)
	var rb := _act_button("Reiniciar habilidades", "sk_reset", func(): Skills.reset(w); refresh_inv(w))
	rb.disabled = Skills.spent(P) == 0
	rb.tooltip_text = "Devuelve todos los puntos. Es gratis."
	sv.add_child(rb)
	var h := Kit.label("Cada habilidad pide 1 rango en la de encima. K abre esta pestaña.", 11, Color("#a29884"))
	h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sv.add_child(h)


## Hilo de luz entre dos medallones (alineado con su centro).
func _sk_link(col: Color, lit: bool) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = 12
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		var x := 25.0
		if lit:
			c.draw_line(Vector2(x, -2), Vector2(x, c.size.y + 2), Color(col, 0.25), 7.0)
			c.draw_line(Vector2(x, -2), Vector2(x, c.size.y + 2), col.lightened(0.3), 2.0)
		else:
			c.draw_dashed_line(Vector2(x, 0), Vector2(x, c.size.y), Color(St.GOLD, 0.28), 1.4, 3.0))
	return c


## Medallón de una habilidad: glifo dentro de un aro del color de la rama (apagado si no tiene rango), nombre, rangos en
## rombos, lo que da ahora y el botón + (sk_<clave>; las pruebas lo pulsan).
func _sk_node(sk: Dictionary, bc: Color) -> Control:
	var P = w.P
	var k: String = sk.k
	var rk: int = P.skv(k)
	var why := Skills.why_not(P, k)
	var locked := rk == 0 and why != "" and Skills.free_points(P) > 0
	var h := HBoxContainer.new()
	h.name = "node_" + k
	h.add_theme_constant_override("separation", 9)
	h.tooltip_text = "%s · %s por rango" % [sk.n, sk.d]
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	var med := Control.new()
	med.custom_minimum_size = Vector2(50, 50)
	med.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gtex: Texture2D = St.ico(String(SK_ICO.get(k, "rombo")), bc.lightened(0.35) if rk > 0 else Color(St.DIM, 0.7), 64)
	med.draw.connect(func():
		var c := Vector2(25, 25)
		if rk > 0:
			med.draw_texture_rect(St.glow_tex(), Rect2(c - Vector2(34, 34), Vector2(68, 68)), false, Color(bc, 0.35))
		med.draw_circle(c, 23, Color(0.05, 0.036, 0.022, 0.96))
		med.draw_circle(c, 20, Color(bc, 0.16 if rk > 0 else 0.04))
		med.draw_arc(c, 23, 0, TAU, 40, Color(0, 0, 0, 0.6), 3.0, true)
		med.draw_arc(c, 23, 0, TAU, 40, bc if rk > 0 else St.BRONZE, 2.0, true)
		med.draw_arc(c, 19, 0, TAU, 40, Color(St.GOLD, 0.35 if rk > 0 else 0.12), 1.0, true)
		if rk >= Skills.MAX_RANK: # dominada: corona de rombos dorados
			for i in 6:
				var a := -PI / 2.0 + i * TAU / 6.0
				St.diamond(med, c + Vector2(cos(a), sin(a)) * 23, 2.6, St.GOLD)
		if gtex != null:
			med.draw_texture_rect(gtex, Rect2(c - Vector2(13, 13), Vector2(26, 26)), false))
	h.add_child(med)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_theme_constant_override("separation", 1)
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.add_child(Kit.label(String(sk.n), 14, St.TXT if rk > 0 else Color(St.TXT, 0.8), true))
	var pips := Control.new()
	pips.custom_minimum_size = Vector2(0, 10)
	pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pips.draw.connect(func():
		for i in Skills.MAX_RANK:
			var p := Vector2(5 + i * 13, 5)
			St.diamond(pips, p, 4.6, Color(0, 0, 0, 0.6))
			St.diamond(pips, p, 3.6, bc.lightened(0.2) if i < rk else Color(St.GOLD, 0.18)))
	tv.add_child(pips)
	var now := sk_total(String(sk.d), rk)
	var dl := Kit.label(now if now != "" else String(sk.d) + ("" if String(sk.d).contains("por rango") else " por rango"), 11, (St.GOLD if now != "" else SUB))
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dl.custom_minimum_size.x = 120
	tv.add_child(dl)
	h.add_child(tv)
	var btn := Kit.button("+", Color("#6e5029"), Kit.A_GOLD, Color("#fbefd2"), 16, 30)
	btn.name = "sk_" + k
	btn.custom_minimum_size = Vector2(30, 30)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.disabled = why != ""
	btn.tooltip_text = why if why != "" else "Subir a rango %d" % (rk + 1)
	btn.pressed.connect(_sk_up.bind(k))
	if rk >= Skills.MAX_RANK:
		btn.visible = false
	h.add_child(btn)
	if locked:
		h.modulate = Color(1, 1, 1, 0.55)
	return h


func _sk_up(k: String) -> void:
	if Skills.up(w, k):
		load("res://scripts/audio/sfx.gd").ui("skill_unlock")
	refresh_inv(w)


# ---------------- Atributos y clase (attributes.gd) ----------------
func _attr_tab() -> void:
	var P = w.P
	if P.cls == "": # primero se elige la clase, una sola vez
		var hd := _sec("Elige tu clase", "Es definitiva: no se puede cambiar después")
		hd.name = "cls_head"
		body.add_child(hd)
		var gr := GridContainer.new()
		gr.columns = 2
		gr.add_theme_constant_override("h_separation", 9)
		gr.add_theme_constant_override("v_separation", 9)
		for k in Attr.CLASS_ORDER:
			var C: Dictionary = Attr.CLASSES[k]
			var b := _act_button("Elegir", "cls_" + k, _pick_class.bind(k))
			var card := _card(Kit.ico_s("spark", String(C.c), 32), 0, String(C.n), String(C.d), [], false, b)
			card.custom_minimum_size.x = 330
			gr.add_child(card)
		body.add_child(gr)
	else:
		var C: Dictionary = Attr.CLASSES[P.cls]
		body.add_child(_sec("Clase: %s" % C.n, String(C.d)))
	var head := _sec("Puntos libres: %d" % Attr.free_points(P), "Ganas %d puntos por nivel · aparte de las habilidades · reiniciar es gratis" % Attr.PER_LEVEL)
	head.name = "at_free"
	body.add_child(head)
	var ld := Attr.load_of(P)
	var cap := Attr.carry(P)
	var lb := Kit.label("Carga: %d / %d kg%s" % [int(ld), int(cap), "  · vas más lento" if ld > cap else ""], 13, Color("#ff8a5a") if ld > cap else Color("#ddd3bf"))
	lb.name = "at_load"
	body.add_child(lb) # arriba, junto a los puntos: al fondo quedaba cortada por el marco
	var gr2 := GridContainer.new()
	gr2.columns = 2
	gr2.add_theme_constant_override("h_separation", 9)
	gr2.add_theme_constant_override("v_separation", 9)
	for a in Attr.AT:
		var k: String = a.k
		var n: int = Attr.val(P, k)
		var why := Attr.why_not(P, k)
		var btn := _act_button("+", "at_" + k, _at_up.bind(k))
		btn.disabled = why != ""
		btn.tooltip_text = why if why != "" else "Subir a %d" % (n + 1)
		btn.custom_minimum_size.x = 36
		var card := _card(Kit.ico_s("spark", String(a.c), 32), 0, "%s  %d" % [a.n, n], String(a.d), [], n > 0, btn)
		card.custom_minimum_size.x = 330
		gr2.add_child(card)
	body.add_child(gr2)
	var rb := _act_button("Reiniciar atributos", "at_reset", func(): Attr.reset(w); refresh_inv(w))
	rb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rb.disabled = Attr.spent(P) == 0
	body.add_child(rb)


func _at_up(k: String) -> void:
	Attr.up(w, k)
	refresh_inv(w)


func _pick_class(k: String) -> void:
	Attr.choose_class(w, k)
	refresh_inv(w)


# ---------------- Comercio (civs.gd; mundo.html renderTrade) ----------------
func _trade_tab() -> void:
	var P = w.P
	var m = Civs.trade_m(w)
	if m == null:
		return
	var coins: int = int(P.inv.get("moneda", 0))
	body.add_child(_sec(String(m.n), "%d monedas de oro" % coins))
	body.add_child(Kit.label("Género nuevo cada amanecer", 12, Color("#b6aa92")))
	var gr := GridContainer.new()
	gr.columns = 3
	gr.add_theme_constant_override("h_separation", 9)
	gr.add_theme_constant_override("v_separation", 9)
	var rotating: Array = Civs.rotating_stock(w, m)
	for k in Civs.stock_for(w, m):
		var p: int = Civs.price(k)
		var b := _act_button("Comprar", "buy_" + k, _trade.bind(k, true))
		b.disabled = coins < p
		var desc := ("Hoy · " if rotating.has(k) else "") + "Precio %d monedas" % p
		gr.add_child(_card(Kit.ico(k), Inv.rar(k), Ref.item_name(k), desc, [], coins >= p, b))
	body.add_child(gr)
	body.add_child(_sec("Vender"))
	var sell: Array = Civs.sellable(w)
	if sell.size():
		var g2 := GridContainer.new()
		g2.columns = 3
		g2.add_theme_constant_override("h_separation", 9)
		g2.add_theme_constant_override("v_separation", 9)
		for k in sell:
			var b := _act_button("Vender", "sell_" + k, _trade.bind(k, false))
			g2.add_child(_card(Kit.ico(k), Inv.rar(k), Ref.item_name(k), "Tienes %d · te dan %d" % [int(P.inv[k]), Civs.sell_price(k)], [], false, b))
		body.add_child(g2)
	else:
		body.add_child(Kit.label("No tienes nada que vender.", 13, Color("#938873")))
	var CE = load("res://scripts/sim/captive_econ.gd")
	var raw_c = m.get("captives", [])
	var caps: Array = raw_c if raw_c is Array else []
	var near_peon = CE.peon_near(w, 8.0)
	if caps.size() > 0 or near_peon != null:
		body.add_child(_sec("Cautivos"))
		var cg := GridContainer.new()
		cg.columns = 2
		cg.add_theme_constant_override("h_separation", 9)
		cg.add_theme_constant_override("v_separation", 9)
		if caps.size() > 0:
			var bc := _act_button("Comprar cautivo", "buy_captive", _buy_captive)
			bc.disabled = coins < CE.BUY
			cg.add_child(_card(Kit.ico("scroll"), 0, "Cautivo", "Precio %d monedas" % CE.BUY, [], coins >= CE.BUY, bc))
		if near_peon != null:
			var bs := _act_button("Vender cautivo", "sell_captive", _sell_captive)
			cg.add_child(_card(Kit.ico("scroll"), 0, "Vender cautivo", "Te dan %d monedas" % CE.SELL, [], true, bs))
		body.add_child(cg)
	var h := Kit.label("Las criaturas y los cofres dan monedas de oro. Los mercados son zona neutral: aquí nadie te ataca.", 12, Color("#a29884"))
	h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(h)


func _trade(k: String, buy: bool) -> void:
	Civs.trade(w, k, buy)
	refresh_inv(w)


func _buy_captive() -> void:
	load("res://scripts/sim/captive_econ.gd").buy(w)
	refresh_inv(w)


func _sell_captive() -> void:
	load("res://scripts/sim/captive_econ.gd").sell(w)
	refresh_inv(w)


## Captive stock and a worker standing at the stall: the trade tab rebuilds when either changes.
func _ce_sig() -> String:
	var m = Civs.trade_m(w)
	var caps := ""
	if m != null:
		caps = str(m.get("captives", []))
	var near: bool = load("res://scripts/sim/captive_econ.gd").peon_near(w, 8.0) != null
	return caps + str(near)

# ---------------- pestañas y tarjetas (estilo del HUD) ----------------
const TAB_ICO := {"bag": "m_bag", "eq": "m_equipo", "hab": "m_hab", "quest": "m_mision", "map": "m_mapa", "craft": "m_fab", "pets": "m_pets", "build": "m_build", "atr": "m_pj", "trade": "m_coin"}


## Pestaña: icono grabado y texto, sin caja; la elegida, dorada, con un filete dorado abajo y luz de vela detrás.
func _tab_button(id: String, text: String, count: String, on: bool, _big: bool) -> Button:
	var b := Button.new()
	b.name = "tab_" + id
	if TAB_ICO.has(id):
		b.icon = St.ico(TAB_ICO[id], St.GOLD if on else St.DIM, 44)
		b.add_theme_constant_override("icon_max_width", 19)
		b.add_theme_constant_override("h_separation", 6)
	b.text = text + ("  " + count if count != "" else "")
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 40
	b.add_theme_font_override("font", St.font(true))
	b.add_theme_font_size_override("font_size", 14)
	var fg: Color = St.GOLD if on else St.TXT.darkened(0.12)
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, fg if c != "font_hover_color" or on else St.TXT.lightened(0.3))
	b.add_theme_color_override("icon_hover_color", St.TXT.lightened(0.3))
	for st in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(St.GOLD, 0.11) if on else (Color(St.GOLD, 0.05) if st == "hover" else Color(0, 0, 0, 0))
		sb.border_color = St.GOLD if on else Color(St.GOLD, 0.35 if st == "hover" else 0.0)
		sb.border_width_bottom = 2
		sb.corner_radius_top_left = 4
		sb.corner_radius_top_right = 4
		sb.content_margin_left = 8
		sb.content_margin_right = 8
		b.add_theme_stylebox_override(st, sb)
	var tid := id
	b.pressed.connect(func(): set_tab(tid))
	return b


## Separador entre grupos de pestañas: estrella élfica pequeña entre dos trazos.
func _tab_sep() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(20, 40)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		var m := c.size * 0.5
		c.draw_line(m + Vector2(0, -13), m + Vector2(0, -6), Color(St.GOLD, 0.45), 1.0, true)
		c.draw_line(m + Vector2(0, 6), m + Vector2(0, 13), Color(St.GOLD, 0.45), 1.0, true)
		St.star(c, m, 4.6, Color(St.GOLD, 0.85)))
	return c


## Tarjeta con el marco del HUD y, si lleva título, una cabecera separada por la línea dorada del marco;
## devuelve [tarjeta, caja de contenido].
func _fcard(title: String, min_size: Vector2 = Vector2.ZERO) -> Array:
	var p := PanelContainer.new()
	var sb := StyleBoxEmpty.new()
	sb.content_margin_left = 28 # deja sitio a la filigrana de las esquinas
	sb.content_margin_right = 24
	sb.content_margin_top = 16
	sb.content_margin_bottom = 14
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = min_size
	St.frame(p, 40.0 if title != "" else 0.0, 12.0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	if title != "":
		var tl := St.label(title, 17, St.GOLD, true)
		tl.custom_minimum_size.y = 26
		v.add_child(tl)
		var gap := Control.new()
		gap.custom_minimum_size.y = 4
		v.add_child(gap)
	return [p, v]


# ---------------- Equipo ----------------
## Pantalla de equipo: estadísticas a la izquierda, el héroe en el centro, el equipo puesto a la derecha y abajo
## la mochila y la ficha del objeto elegido con Equipar, Comparar y Cerrar.
func _equip_tab() -> void:
	var P = w.P
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	body.add_child(top)
	# estadísticas
	var c1 := _fcard("Estadísticas", Vector2(270, 262))
	top.add_child(c1[0])
	var sv: VBoxContainer = c1[1]
	sv.add_theme_constant_override("separation", 3)
	var lvr := HBoxContainer.new()
	lvr.add_theme_constant_override("separation", 10)
	sv.add_child(lvr)
	var lv := St.label(str(P.lvl), 18, St.GOLD, true)
	lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lv.custom_minimum_size = Vector2(42, 42)
	var lvp := PanelContainer.new()
	lvp.add_theme_stylebox_override("panel", Kit.box(Color(0.262, 0.195, 0.119), St.GOLD, 21, 2, 0))
	lvp.add_child(lv)
	lvr.add_child(lvp)
	var lvv := VBoxContainer.new()
	lvv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lvv.add_theme_constant_override("separation", 3)
	lvr.add_child(lvv)
	lvv.add_child(St.label("Nivel %d" % P.lvl + ((" · " + _cap(P.cls)) if P.cls != "" else ""), 14, St.TXT, true))
	var need: int = P.xp_need(P.lvl)
	var xb := Kit.bar(8, Color("#c99a3e"))
	xb.value = minf(1.0, float(P.xp) / maxf(1.0, need))
	lvv.add_child(xb)
	lvv.add_child(St.label("%d / %d EXP" % [P.xp, need], 12, St.DIM))
	for st in Inv.stats(P) + [["boots", "#9adfa0", "Velocidad", ("%+d %%" % int(JS.js_round((P.spd_mul() - 1) * 100))) + (" (carga)" if Attr.carry_mul(P) < 1.0 else "")]]:
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 8)
		r.add_child(Kit.icon_rect(Kit.ico_s(st[0], st[1], 32), 18))
		var n := St.label(String(st[2]), 14, St.DIM)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(n)
		r.add_child(St.label(str(st[3]), 14, St.TXT, true))
		sv.add_child(r)
	# héroe
	var c2 := _fcard("", Vector2(0, 262))
	c2[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(c2[0])
	var hv: VBoxContainer = c2[1]
	hv.add_child(_preview())
	var cap := St.label("Tu héroe", 15, St.TXT, true)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hv.add_child(cap)
	# equipo puesto
	var c3 := _fcard("Equipo actual", Vector2(320, 262))
	top.add_child(c3[0])
	var ev: VBoxContainer = c3[1]
	for spec in Inv.SLOTS:
		ev.add_child(_eq_row(spec))
	# abajo: mochila y ficha
	var bot := HBoxContainer.new()
	bot.add_theme_constant_override("separation", 14)
	body.add_child(bot)
	var c4 := _fcard("Inventario", Vector2(0, 0))
	c4[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot.add_child(c4[0])
	var iv: VBoxContainer = c4[1]
	var fl := HBoxContainer.new()
	fl.add_theme_constant_override("separation", 6)
	for f in FILS:
		var on: bool = fil == f[0]
		var b := Kit.button(f[1], Color(St.VIOLET, 0.35) if on else Color(1, 1, 1, 0.03), St.GOLD if on else Color(St.GOLD, 0.2), Color.WHITE if on else St.DIM, 12, 28)
		b.name = "fil_" + f[0]
		b.pressed.connect(set_fil.bind(f[0]))
		fl.add_child(b)
	iv.add_child(fl)
	var list := Inv.bag(P, fil)
	if sel == null and list.size():
		sel = list[0]
	var grid := GridContainer.new()
	grid.columns = 10
	grid.name = "items"
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	for k in list:
		grid.add_child(_cell(k))
	for i in maxi(0, 20 - list.size()):
		var e := Panel.new()
		e.custom_minimum_size = Vector2(64, 64)
		e.add_theme_stylebox_override("panel", Kit.box(Color(0, 0, 0, 0.3), Color(St.GOLD, 0.12), 8, 1, 0))
		e.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grid.add_child(e)
	iv.add_child(grid)
	var c5 := _fcard("Objeto", Vector2(360, 0))
	bot.add_child(c5[0])
	_sel_sheet(c5[1])


## Fila de una ranura del equipo puesto: icono, ranura, nombre (color de su rareza) y «Quitar».
func _eq_row(spec: Array) -> Control:
	var P = w.P
	var s: String = spec[0]
	var k = P.eq[s]
	var r: int = Inv.rar(k) if k else 0
	var hand: bool = P.hand == s
	var b := Button.new()
	b.name = "eqr_" + s
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 46)
	for st in ["normal", "hover", "pressed"]:
		var sb := Kit.box(Color(St.VIOLET, 0.18) if (k and sel == k) else (Color(1, 1, 1, 0.06) if st == "hover" else Color(0.087, 0.064, 0.037, 0.6)),
			St.GOLD if hand else Color(St.GOLD, 0.22), 6, 1, 0)
		b.add_theme_stylebox_override(st, sb)
	if k:
		b.pressed.connect(select.bind(k))
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 6
	h.offset_right = -6
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var ib := _ivdi(Kit.ico(k) if k else Kit.ico_s(spec[2], "#ffffff30"), r, 38)
	ib.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ib.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(ib)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	v.add_child(St.label(String(spec[1]).to_upper() + ("  · EN MANO" if hand else ""), 11, St.GOLD if hand else St.DIM, true))
	var nm := St.label(Ref.item_name(k) if k else ("Puños" if s == "arma" else "Vacío"), 15, Kit.RT[r] if k else Color("#766655"), k != null)
	nm.name = "name"
	nm.clip_text = true
	nm.custom_minimum_size.x = 150
	v.add_child(nm)
	if k:
		var ub := Kit.button("Quitar", Color(0, 0, 0, 0.4), Color(St.GOLD, 0.35), St.TXT, 11, 26)
		ub.name = "equn_" + s
		ub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ub.pressed.connect(_unequip.bind(s))
		h.add_child(ub)
	return b


## Ficha del objeto elegido: icono, nombre, tipo y sus valores; con «Comparar», cada valor frente al de lo que
## llevas puesto en esa ranura (verde si mejora, rojo si empeora). Botones Equipar, Comparar y Cerrar.
func _sel_sheet(v: VBoxContainer) -> void:
	var P = w.P
	var k = sel
	if k == null:
		var e := St.label("Elige un objeto de la mochila o del equipo.", 14, St.DIM)
		e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(e)
	else:
		var r := Inv.rar(k)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		v.add_child(h)
		h.add_child(_ivdi(Kit.ico(k), r, 50))
		var hv := VBoxContainer.new()
		hv.add_theme_constant_override("separation", 2)
		hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(hv)
		var nm := St.label(Ref.item_name(k), 17, Kit.RT[r], true)
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hv.add_child(nm)
		hv.add_child(St.label(Inv.itipo(k) + " · " + Inv.rar_name(k), 12, St.DIM))
		var rows := _cmp_rows(k)
		if rows.is_empty():
			var d := St.label(String(Inv.IDESC.get(k, Ref.t("ITEMS").get(k, {}).get("d", ""))), 13, St.TXT)
			d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(d)
		else:
			var cur = P.eq.get(String(Ref.t("EQUIP")[k].s))
			if compare:
				v.add_child(St.label("Comparado con: " + (Ref.item_name(cur) if cur else "nada"), 12, St.DIM))
			var rg := VBoxContainer.new()
			rg.add_theme_constant_override("separation", 0)
			v.add_child(rg)
			for row in rows:
				var rh := HBoxContainer.new()
				rh.add_theme_constant_override("separation", 6)
				var n := St.label(String(row[0]), 14, St.DIM)
				n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				rh.add_child(n)
				if compare and cur != k:
					rh.add_child(St.label(String(row[1]), 14, St.DIM))
					rh.add_child(St.label("→", 13, St.GOLD))
					var c: Color = St.TXT if row[3] == 0 else (Color("#b6d5e9") if row[3] > 0 else Color("#ff7a86"))
					rh.add_child(St.label(String(row[2]), 14, c, true))
				else:
					rh.add_child(St.label(String(row[2]), 14, St.TXT, true))
				rg.add_child(rh)
	var act := HBoxContainer.new()
	act.add_theme_constant_override("separation", 8)
	act.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(act)
	var can_eq: bool = k != null and Inv.is_equip(k) and Inv.count(P, k) > 0
	var be := _act_button("Equipar", "eq_equip", func(): Inv.equip(w, String(k)); refresh_inv(w))
	be.disabled = not can_eq
	act.add_child(be)
	var bc := Kit.button("Comparar", Color(St.VIOLET, 0.3) if compare else Color(0.096, 0.071, 0.042, 0.9), St.GOLD if compare else Color(St.GOLD, 0.45), St.TXT, 13, 36)
	bc.name = "eq_compare"
	bc.disabled = k == null or _cmp_rows(k).is_empty()
	bc.pressed.connect(func():
		compare = not compare
		refresh_inv(w))
	act.add_child(bc)
	var bx := Kit.button("Cerrar", Color(0.096, 0.071, 0.042, 0.9), Color(St.GOLD, 0.45), St.TXT, 13, 36)
	bx.name = "eq_close"
	bx.pressed.connect(func(): close_requested.emit())
	act.add_child(bx)


## [[nombre, valor de lo puesto, valor de k, +1 mejor / −1 peor / 0 igual]] de un objeto de equipo.
func _cmp_rows(k) -> Array:
	var P = w.P
	var e = Ref.t("EQUIP").get(k)
	if e == null:
		return []
	var cur = P.eq.get(String(e.s))
	var out: Array = []
	match String(e.s):
		"arma":
			var W: Dictionary = Ref.t("WPN")
			var a: Dictionary = W.get(cur, W.puno) if cur else W.puno
			var b := Ref.wpn(String(k))
			out.append(["Daño", _jsn(a.dmg), _jsn(b.dmg), int(sign(float(b.dmg) - float(a.dmg)))])
			out.append(["Alcance", "%s m" % _jsn(a.reach), "%s m" % _jsn(b.reach), int(sign(float(b.reach) - float(a.reach)))])
			out.append(["Golpes/s", "%.1f" % (1.0 / float(a.cd)), "%.1f" % (1.0 / float(b.cd)), int(sign(float(a.cd) - float(b.cd)))])
			out.append(["Estamina", _jsn(a.st), _jsn(b.st), int(sign(float(a.st) - float(b.st)))])
		"baculo":
			var S: Dictionary = Ref.t("STF")
			var a: Dictionary = S.get(cur, {"mul": 1.0, "cost": 1.0}) if cur else {"mul": 1.0, "cost": 1.0}
			var b: Dictionary = S.get(k, {"mul": 1.0, "cost": 1.0})
			out.append(["Daño mágico", "+%d %%" % int(JS.js_round((float(a.mul) - 1) * 100)), "+%d %%" % int(JS.js_round((float(b.mul) - 1) * 100)), int(sign(float(b.mul) - float(a.mul)))])
			out.append(["Coste de maná", "%d %%" % int(JS.js_round(float(a.cost) * 100)), "%d %%" % int(JS.js_round(float(b.cost) * 100)), int(sign(float(a.cost) - float(b.cost)))])
		"armadura":
			var a := _ak(cur)
			var b := _ak(k)
			out.append(["Defensa", "%d %%" % int(JS.js_round(a * 100)), "%d %%" % int(JS.js_round(b * 100)), int(sign(b - a))])
		"botas":
			out.append(["Velocidad", "+15 %" if cur else "+0 %", "+15 %", 0 if cur else 1])
	return out


## Defensa de una armadura (la misma cuenta que player_state.gd armor_k, sin habilidades).
static func _ak(k) -> float:
	if not k:
		return 0.0
	if k == "armhierro":
		return 0.3
	if k == "armcuero":
		return 0.15
	return float(Ref.t("EQUIP").get(k, {}).get("ak", 0.0))


## Retrato del héroe: una SubViewport que comparte el mundo y una cámara propia delante del héroe. Se crea una vez
## y se conserva entre refrescos; solo se dibuja mientras la pestaña Equipo está a la vista.
func _preview() -> Control:
	if _pv == null:
		_pv = SubViewportContainer.new()
		_pv.name = "retrato"
		_pv.stretch = true
		_pv.custom_minimum_size = Vector2(0, 186)
		_pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pv_vp = SubViewport.new()
		_pv_vp.msaa_3d = Viewport.MSAA_2X
		_pv_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_pv.add_child(_pv_vp)
		_pv_cam = Camera3D.new()
		_pv_cam.fov = 32.0
		_pv_cam.far = 400.0
		_pv_vp.add_child(_pv_cam)
	return _pv


func _main():
	var n: Node = get_parent()
	while n != null:
		if n.get("main") != null:
			return n.main
		n = n.get_parent()
	return null


func _process(_dt: float) -> void:
	if _pv == null or _pv_vp == null:
		return
	var on := is_visible_in_tree() and _pv.is_inside_tree() and w != null and tab(w) == "eq"
	var m = _main() if on else null
	var hero = m.get("hero") if m != null else null
	if hero == null or not (hero is Node3D) or not hero.is_inside_tree():
		_pv_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	if _pv_vp.world_3d == null:
		_pv_vp.world_3d = hero.get_viewport().find_world_3d()
		_pv_cam.current = true
	_pv_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var rot: float = hero.global_rotation.y
	var fwd := Vector3(sin(rot), 0, cos(rot))
	var side := Vector3(cos(rot), 0, -sin(rot))
	var c: Vector3 = hero.global_position + Vector3(0, 0.95, 0)
	_pv_cam.global_position = c + fwd * 3.5 + side * 0.7 + Vector3(0, 0.2, 0)
	_pv_cam.look_at(c, Vector3.UP)


# ---------------- Misiones ----------------
## Todas las misiones de la historia: hechas (tachadas en verde), la actual con su barra de progreso y las que
## faltan, apagadas.
## Crónica del viaje: a la izquierda el camino (hitos unidos por un hilo; estrella si está hecha, luna si es la de ahora,
## rombo hueco si está por llegar) y a la derecha la misión actual en grande, con su progreso y su recompensa.
func _quest_tab() -> void:
	var P = w.P
	var QS: Array = Ref.t("QUESTS")
	var cur := int(P.q.i)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	body.add_child(row)
	var c := _fcard("Crónica del viaje · %d de %d" % [mini(cur, QS.size()), QS.size()])
	c[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(c[0])
	var v: VBoxContainer = c[1]
	v.add_theme_constant_override("separation", 0)
	for i in QS.size():
		var Q: Dictionary = QS[i]
		var done := i < cur or (i == cur and bool(P.q.done))
		var now := i == cur
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		h.custom_minimum_size.y = 40
		v.add_child(h)
		var mk := Control.new() # hito y tramo del hilo
		mk.custom_minimum_size = Vector2(28, 40)
		mk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var first := i == 0
		var last := i == QS.size() - 1
		mk.draw.connect(func():
			var m := Vector2(14, mk.size.y * 0.5)
			var lit := Color(St.GOLD, 0.8)
			var dim := Color(St.GOLD, 0.2)
			if not first:
				mk.draw_line(Vector2(14, 0), m, lit if (done or now) else dim, 2.0 if (done or now) else 1.0, true)
			if not last:
				mk.draw_line(m, Vector2(14, mk.size.y), lit if done else dim, 2.0 if done else 1.0, true)
			if done:
				St.star(mk, m, 9.0, Color(0.07, 0.05, 0.03, 1.0))
				St.star(mk, m, 7.5, St.GOLD)
			elif now:
				mk.draw_texture_rect(St.glow_tex(), Rect2(m - Vector2(20, 20), Vector2(40, 40)), false, Color(St.VIOLET, 0.6))
				mk.draw_circle(m, 8.0, Color(0.07, 0.05, 0.03, 1.0))
				mk.draw_arc(m, 8.0, 0, TAU, 24, St.VIOLET, 2.0, true)
				mk.draw_circle(m, 3.6, St.VIOLET)
			else:
				mk.draw_colored_polygon(PackedVector2Array([m + Vector2(0, -6), m + Vector2(6, 0), m + Vector2(0, 6), m + Vector2(-6, 0)]), Color(0.07, 0.05, 0.03, 1.0))
				mk.draw_polyline(PackedVector2Array([m + Vector2(0, -6), m + Vector2(6, 0), m + Vector2(0, 6), m + Vector2(-6, 0), m + Vector2(0, -6)]), dim.lightened(0.3), 1.2, true))
		h.add_child(mk)
		var tl := St.label(String(Q.t), 15 if now else 14, St.GOLD if now else (St.TXT if done else Color("#857a66")), now or done)
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(tl)
		var n := int(Q.get("n", 0))
		var pr := "hecha" if done else ("%d / %d" % [int(P.q.n), n] if now and n > 0 else "")
		var pl := St.label(pr, 13, St.GOLD if now else SUB, now)
		pl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(pl)
	# misión actual
	var side := _fcard("Misión actual", Vector2(380, 0))
	row.add_child(side[0])
	var sv: VBoxContainer = side[1]
	if cur >= QS.size():
		sv.add_child(St.label("Has completado la crónica.", 16, St.GOLD, true))
		return
	var Qc: Dictionary = QS[cur]
	var tt := St.label(String(Qc.t), 21, Color("#ffd98a"), true)
	tt.add_theme_font_override("font", St.title_font())
	tt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sv.add_child(tt)
	var dd := St.label(String(Qc.d), 15, St.TXT)
	dd.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sv.add_child(dd)
	var nn := int(Qc.get("n", 0))
	if nn > 0:
		var ph := HBoxContainer.new()
		var pk := St.label("Progreso", 13, SUB)
		pk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ph.add_child(pk)
		ph.add_child(St.label("¡Hecha! Vuelve con la Maestra Ilia" if bool(P.q.done) else "%d / %d" % [int(P.q.n), nn], 13, St.GOLD, true))
		sv.add_child(ph)
		var pb := Kit.bar(9, Color("#d9a63e"))
		pb.value = 1.0 if bool(P.q.done) else minf(1.0, float(P.q.n) / nn)
		sv.add_child(pb)
	var gap := Control.new()
	gap.custom_minimum_size.y = 8
	sv.add_child(gap)
	sv.add_child(_sec("Recompensa"))
	var rw: Array = []
	if int(Qc.get("xp", 0)) > 0:
		rw.append(_chip(St.ico("exp", St.GOLD, 32), "%d EXP" % int(Qc.xp)))
	var rew: Dictionary = Qc.get("rew", {})
	for k in rew:
		rw.append(_chip(Kit.ico(String(k), 32), "%s × %d" % [Ref.item_name(String(k)), int(rew[k])]))
	if rw.size():
		sv.add_child(_chips(rw))


# ---------------- Mapa ----------------
## El mundo entero (la imagen del minimapa) con el santuario, guaridas, aldea, campamentos descubiertos y la flecha
## del jugador; la leyenda a la derecha.
func _map_tab() -> void:
	var P = w.P
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	body.add_child(row)
	var c := _fcard("", Vector2(560, 560))
	row.add_child(c[0])
	var m := Control.new()
	m.custom_minimum_size = Vector2(528, 528)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c[1].add_child(m)
	var Mini = load("res://scripts/game/hud_minimap.gd")
	var tex: Texture2D = Mini._tex
	var marks: Array = [[0.0, 0.0, "✦", Color("#abc4d4")]]
	for L in w.lairs:
		marks.append([float(L.x), float(L.z), "☠", Color("#ff6a5a")])
	if w.village != null:
		marks.append([float(w.village.x), float(w.village.z), "⌂", Color("#ffe08a")])
	for cp in w.camps:
		if cp.get("found", false):
			marks.append([float(cp.x), float(cp.z), "⚔", Color("#9adf3a")])
	var px: float = P.pos.x
	var pz: float = P.pos.z
	var hd := atan2(sin(P.yaw), -cos(P.yaw))
	var f := St.font(true)
	m.draw.connect(func():
		var sz := m.size
		if tex != null:
			m.draw_texture_rect(tex, Rect2(Vector2.ZERO, sz), false, Color(0.989, 0.954, 0.883))
		else:
			m.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.14, 0.109, 0.075))
			m.draw_string(f, Vector2(20, sz.y * 0.5), "Dibujando el mapa…", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, St.DIM)
		m.draw_rect(Rect2(Vector2.ZERO, sz), Color(St.GOLD, 0.6), false, 1.0)
		var k := sz.x / Terrain.S
		for mk in marks:
			var p := Vector2(float(mk[0]) + Terrain.HALF, float(mk[1]) + Terrain.HALF) * k
			var g: String = mk[2]
			var ts := f.get_string_size(g, HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
			var o := p + Vector2(-ts.x * 0.5, ts.y * 0.3)
			m.draw_string_outline(f, o, g, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 4, Color(0.087, 0.064, 0.037, 0.9))
			m.draw_string(f, o, g, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, mk[3])
		var c0 := Vector2(px + Terrain.HALF, pz + Terrain.HALF) * k
		var fw := Vector2(sin(hd), -cos(hd))
		var sd := Vector2(-fw.y, fw.x)
		var pts := PackedVector2Array([c0 + fw * 12.0, c0 - fw * 8.0 + sd * 8.0, c0 - fw * 4.0, c0 - fw * 8.0 - sd * 8.0])
		m.draw_colored_polygon(pts, Color("#fff2c4"))
		pts.append(pts[0])
		m.draw_polyline(pts, Color(0.175, 0.128, 0.075), 1.5, true))
	var lc := _fcard("Leyenda", Vector2(300, 0))
	lc[0].size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(lc[0])
	for it in [["▲", "Tú", "#fff2c4"], ["✦", "Santuario de los Elementos", "#abc4d4"], ["⌂", "Aldea", "#ffe08a"], ["☠", "Guarida", "#ff6a5a"], ["⚔", "Campamento descubierto", "#9adf3a"]]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		var g := St.label(it[0], 18, Color(it[2]), true)
		g.custom_minimum_size.x = 24
		g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		h.add_child(g)
		h.add_child(St.label(it[1], 14, St.TXT))
		lc[1].add_child(h)
	var pl := St.label("Estás en: %s" % load("res://scripts/game/hud.gd").place_name(w), 13, St.DIM)
	pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lc[1].add_child(pl)
