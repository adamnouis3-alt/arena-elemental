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

const TXT := Color("#ece4f6")
const SUB := Color("#9a88b8")
const SEC := Color("#c9a8ff")
const PURPLE := Color("#a07af0")
const TABS := [["bag", "Mochila"], ["craft", "Fabricar"], ["pets", "Mascotas"], ["build", "Construcción"], ["hab", "Habilidades"], ["atr", "Atributos"]]
const FILS := [["all", "Todo"], ["eq", "Equipo"], ["con", "Consumibles"], ["mag", "Magia"], ["mat", "Materiales"]]
## const BI={…} (renderInv construcción)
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
var _sig := ""


func _init() -> void:
	name = "Inventario"
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.5
	anchor_bottom = 0.5
	offset_left = -500
	offset_right = 500
	offset_top = -330
	offset_bottom = 330
	var sb := Kit.panel(Color(0.075, 0.06, 0.17, 0.94), 16, 0, Color(Kit.A_GOLD, 0.6)) # panel anime: borde dorado y halo violeta
	sb.shadow_color = Color(150 / 255.0, 80 / 255.0, 230 / 255.0, 0.35)
	sb.shadow_size = 24
	add_theme_stylebox_override("panel", sb)
	Kit.ornate(self, 16) # esquinas doradas, degradado y filigrana
	mouse_filter = Control.MOUSE_FILTER_STOP
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	add_child(v)
	# .ivh header
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	var hm := MarginContainer.new()
	for s in ["left", "right"]:
		hm.add_theme_constant_override("margin_" + s, 18)
	hm.add_theme_constant_override("margin_top", 14)
	hm.add_theme_constant_override("margin_bottom", 10)
	hm.add_child(head)
	v.add_child(hm)
	head.add_child(Kit.label("Inventario", 26, Color("#ffe6a8"), true))
	lvinfo = HBoxContainer.new()
	lvinfo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lvinfo.add_theme_constant_override("separation", 12)
	head.add_child(lvinfo)
	var x := Kit.button("✕", Color(1, 1, 1, 0.05), Color("#5a4380"), Color("#e0cfff"), 20, 40)
	x.custom_minimum_size.x = 40
	x.name = "inv_close"
	x.tooltip_text = "Cerrar (I / Esc)"
	x.pressed.connect(func(): close_requested.emit())
	head.add_child(x)
	v.add_child(_hline())
	# .ivt tabs
	var tm := MarginContainer.new()
	tm.add_theme_constant_override("margin_left", 14)
	tm.add_theme_constant_override("margin_top", 8)
	tabs = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	tm.add_child(tabs)
	v.add_child(tm)
	v.add_child(_hline())
	# .ivb body
	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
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
	lvp.add_theme_stylebox_override("panel", Kit.box(Color("#3a2660"), Color("#c9a24a"), 22, 2, 0))
	lvp.tooltip_text = "Nivel"
	lvp.add_child(lv)
	lvinfo.add_child(lvp)
	var xv := VBoxContainer.new()
	xv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	xv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var xh := HBoxContainer.new()
	var l1 := Kit.label("Nivel %d" % P.lvl, 12, Color("#b6a8cc"))
	l1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l1.name = "lv_text"
	xh.add_child(l1)
	var l2 := Kit.label("%d / %d XP" % [P.xp, need], 12, Color("#b6a8cc"))
	l2.name = "xp_text"
	xh.add_child(l2)
	xv.add_child(xh)
	var xb := Kit.bar(7, Color("#b05ada"))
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
	var tabs_now: Array = TABS.duplicate()
	if tm != null:
		tabs_now.append(["trade", "Comercio"])
	elif t == "trade":
		t = "bag"
	var counts := {"trade": str(int(P.inv.get("moneda", 0))), "bag": str(have.size()), "craft": str(nok), "pets": "%d/%d" % [P.pets.size(), P.max_pets()], "build": "", "hab": (str(Skills.free_points(P)) if Skills.free_points(P) > 0 else ""), "atr": ("!" if P.cls == "" else (str(Attr.free_points(P)) if Attr.free_points(P) > 0 else ""))}
	for tb in tabs_now:
		var on: bool = t == tb[0]
		var b := Kit.button(tb[1] + ("  " + counts[tb[0]] if counts[tb[0]] != "" else ""),
			Color(150 / 255.0, 90 / 255.0, 230 / 255.0, 0.42) if on else Color(0, 0, 0, 0), Color(Kit.A_GOLD, 0.75) if on else Color(0, 0, 0, 0),
			Color.WHITE if on else Color("#a898c0"), 14, 38)
		b.name = "tab_" + tb[0]
		var id: String = tb[0]
		b.pressed.connect(func(): set_tab(id))
		tabs.add_child(b)
	# drop a selection that is no longer owned or worn
	var worn: Array = []
	for s in P.eq:
		if P.eq[s]:
			worn.append(P.eq[s])
	if sel != null and not (Inv.count(P, sel) > 0) and not worn.has(sel):
		sel = null
	Kit.clear(body)
	match t:
		"craft": _craft_tab()
		"pets": _pets_tab()
		"build": _build_tab()
		"hab": _skills_tab()
		"atr": _attr_tab()
		"trade": _trade_tab()
		_: _bag_tab()
	_sig = "%s|%s|%s|%s|%s|%s|%d|%d|%d|%d|%s|%s|%s|%s|%s" % [tab(w), fil, sel, str(P.inv), str(P.eq), P.hand, P.lvl, P.xp, int(JS.js_round(P.hp)), int(JS.js_round(P.mp)),
		str(P.fus), str(P.pets), Crafting.near_forge(w), Crafting.near_arcana(w), str(load("res://scripts/sim/elf_gear.gd").near_bench(w)) + str(P.adm.free) + str(P.sk) + str(P.at) + P.cls + str(Civs.trade_m(w).n if Civs.trade_m(w) != null else "") + _ce_sig() + _pets_sig()]


func set_tab(id: String) -> void:
	w.set_meta("iv_tab", id)
	refresh_inv(w)


func set_fil(id: String) -> void:
	fil = id
	sel = null
	refresh_inv(w)


func select(k) -> void:
	sel = k
	refresh_inv(w)


# ---------------- small builders ----------------
func _box(pad: int = 12) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Kit.box(Color(0.1, 0.08, 0.22, 0.55), Color(160 / 255.0, 120 / 255.0, 220 / 255.0, 0.3), 12, 1, pad))
	return p


func _sec(t: String, sub: String = "") -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.add_child(Kit.label(t.to_upper(), 12, SEC, true))
	if sub != "":
		h.add_child(Kit.label(sub, 12, Color("#8a7ca4")))
	return h


## const chip=(svg,txt,cls='',tt='')
func _chip(tex: Texture2D, txt: String, cls: String = "", tt: String = "") -> PanelContainer:
	var border := Color(1, 1, 1, 0.08)
	var fg := Color("#d8cce8")
	if cls == "bad":
		border = Color(1, 80 / 255.0, 100 / 255.0, 0.5)
		fg = Color("#ff9aa8")
	elif cls == "ok":
		border = Color(110 / 255.0, 220 / 255.0, 140 / 255.0, 0.4)
		fg = Color("#a8f0bc")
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
	p.add_theme_stylebox_override("panel", Kit.box(Color(1, 1, 1, 0.06) if r < 2 else Kit.RB[r] * Color(1, 1, 1, 0.25), Kit.RB[r] if r > 0 else Color("#3a2c55"), 12, 1, 4))
	p.custom_minimum_size = Vector2(px, px)
	var ic := Kit.icon_rect(tex, int(px * 0.74))
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_child(ic)
	return p


func _act_button(t: String, nm: String, cb: Callable) -> Button:
	var b := Kit.button(t, Color("#7048c4"), PURPLE, Color("#f1ece4"), 13, 36)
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
	left.custom_minimum_size.x = 250
	row.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	left.add_child(lv)
	lv.add_child(Kit.label("EQUIPO", 12, SEC, true))
	var eql := GridContainer.new()
	eql.columns = 2
	eql.add_theme_constant_override("h_separation", 8)
	eql.add_theme_constant_override("v_separation", 8)
	lv.add_child(eql)
	var FEL: Dictionary = Ref.t("FEL")
	for spec in Inv.SLOTS:
		var s: String = spec[0]
		var k = P.eq[s]
		var r: int = Inv.rar(k) if k else 0
		var hand: bool = P.hand == s
		var cell := Button.new()
		cell.name = "eqs_" + s
		cell.focus_mode = Control.FOCUS_NONE
		cell.custom_minimum_size = Vector2(112, 118)
		var border: Color = Color("#e9c46a") if hand else (Color.WHITE if k and sel == k else (Kit.RB[r] if k and r > 0 else Color("#3a2c55")))
		for st in ["normal", "hover", "pressed"]:
			cell.add_theme_stylebox_override(st, Kit.box(Color(1, 1, 1, 0.05) if st != "hover" else Color(1, 1, 1, 0.09), border, 10, 2 if hand or (k and sel == k) else 1, 4))
		if k:
			cell.pressed.connect(select.bind(k))
		var cv := VBoxContainer.new()
		cv.set_anchors_preset(Control.PRESET_FULL_RECT)
		cv.add_theme_constant_override("separation", 2)
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(cv)
		var lb := Kit.label(("EN MANO · " if hand else "") + String(spec[1]).to_upper(), 10, Color("#e9c46a") if hand else SUB, hand)
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(lb)
		var ic := Kit.icon_rect(Kit.ico(k) if k else Kit.ico_s(spec[2], "#ffffff1c"), 40)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cv.add_child(ic)
		var nm := Kit.label(Ref.item_name(k) if k else ("Puños" if s == "arma" else "Vacío"), 12, Kit.RT[r] if k else Color("#6a5c80"), k != null)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nm.name = "name"
		cv.add_child(nm)
		if k and P.fus.has(k):
			var fl := Kit.label("✦ " + String(FEL[P.fus[k].e].n), 10, Color(FEL[P.fus[k].e].c))
			fl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cv.add_child(fl)
		if k:
			var ub := Kit.button("Quitar", Color(0, 0, 0, 0.35), Color("#4a3a66"), Color("#f1ece4"), 11, 24)
			ub.name = "uneq_" + s
			ub.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			ub.pressed.connect(_unequip.bind(s))
			cv.add_child(ub)
		eql.add_child(cell)
	# #ivstats
	var stg := GridContainer.new()
	stg.columns = 2
	stg.name = "ivstats"
	stg.add_theme_constant_override("h_separation", 6)
	stg.add_theme_constant_override("v_separation", 6)
	for st in Inv.stats(P):
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", Kit.box(Color(1, 1, 1, 0.03), Color(1, 1, 1, 0.05), 8, 1, 6))
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 7)
		h.add_child(Kit.icon_rect(Kit.ico_s(st[0], st[1], 32), 16))
		var n := Kit.label(st[2], 12, Color("#b6a8cc"))
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(n)
		var vl := Kit.label(str(st[3]), 13, Color.WHITE, true)
		vl.name = "v_" + String(st[2])
		h.add_child(vl)
		p.add_child(h)
		stg.add_child(p)
	lv.add_child(stg)
	var hint := Kit.label("Pulsa X para cambiar entre arma y báculo. La magia solo funciona con el báculo en mano.", 12, Color("#8a7ca4"))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 226
	lv.add_child(hint)
	# bag box
	var right := _box()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	right.add_child(rv)
	var fl := HFlowContainer.new()
	fl.add_theme_constant_override("h_separation", 6)
	for f in FILS:
		var on: bool = fil == f[0]
		var b := Kit.button(f[1], Color("#7a4ad0") if on else Color(1, 1, 1, 0.04), Color("#a07af0") if on else Color("#3a2c55"), Color.WHITE if on else Color("#b6a8cc"), 12, 30)
		b.name = "fil_" + f[0]
		b.pressed.connect(set_fil.bind(f[0]))
		fl.add_child(b)
	rv.add_child(fl)
	var list := Inv.bag(P, fil)
	if sel == null and list.size():
		sel = list[0]
	var grid := GridContainer.new()
	grid.columns = 8
	grid.name = "items"
	grid.add_theme_constant_override("h_separation", 7)
	grid.add_theme_constant_override("v_separation", 7)
	for k in list:
		grid.add_child(_cell(k))
	for i in Inv.bag_pad(list.size()):
		var e := Panel.new()
		e.custom_minimum_size = Vector2(64, 64)
		var es := Kit.box(Color(0, 0, 0, 0.25), Color("#2a2040"), 10, 1, 0)
		e.add_theme_stylebox_override("panel", es)
		e.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grid.add_child(e)
	rv.add_child(grid)
	rv.add_child(_detail(sel))


func _cell(k: String) -> Button:
	var P = w.P
	var r := Inv.rar(k)
	var b := Button.new()
	b.name = "cell_" + k
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = Ref.item_name(k)
	b.custom_minimum_size = Vector2(64, 64)
	var bg: Color = Color(1, 1, 1, 0.07) if r < 2 else Kit.RB[r] * Color(1, 1, 1, 0.22)
	var border: Color = Color.WHITE if sel == k else Kit.RB[r]
	var nb := Kit.box(bg, Kit.A_GOLD if sel == k else border, 12, 2 if sel == k else 1, 0)
	if sel == k: # casilla elegida: borde dorado con halo
		nb.shadow_color = Color(Kit.A_GOLD, 0.45)
		nb.shadow_size = 7
	b.add_theme_stylebox_override("normal", nb)
	var hb := Kit.box(bg.lightened(0.12), PURPLE.lightened(0.2), 12, 2, 0)
	hb.shadow_color = Color(PURPLE, 0.4)
	hb.shadow_size = 5
	b.add_theme_stylebox_override("hover", hb)
	b.add_theme_stylebox_override("pressed", Kit.box(bg, Color.WHITE, 10, 2, 0))
	b.icon = Kit.ico(k)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_constant_override("icon_max_width", 40)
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
		var e := Kit.label("Toca un objeto para ver qué es y para qué sirve.", 13, Color("#7a6c94"))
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
		st.append(_chip(Kit.ico_s("drop", "#8ae0a0", 32), "Estamina %s" % _jsn(wd.st)))
	elif e != null and e.s == "baculo":
		var s: Dictionary = Ref.t("STF")[k]
		desc = "Permite lanzar magia mientras lo tienes en mano (X)."
		st.append(_chip(Kit.ico_s("staff", "#c8a0ff", 32), "Daño mágico +%d %%" % int(JS.js_round((float(s.mul) - 1) * 100))))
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
	var dl := Kit.label(desc, 13, Color("#d8cce8"))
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
				chips.append(_chip(Kit.ico_s("anvil", "#8ae0a0" if nf else "#ff9a5a", 32), "Forja cerca" if nf else "Falta forja", "ok" if nf else "bad"))
			elif r.get("st") == "arcana":
				chips.append(_chip(Kit.ico_s("spark", "#8ae0a0" if na else "#c08aff", 32), "Mesa arcana cerca" if na else "Falta mesa arcana", "ok" if na else "bad"))
			elif r.get("st") == "elfica":
				chips.append(_chip(Kit.ico_s("anvil", "#8ae0a0" if ne else "#9affd8", 32), "Banco élfico cerca" if ne else "Falta banco élfico", "ok" if ne else "bad"))
			var b := _act_button("Fabricar", "craft_%d" % i, _craft.bind(i))
			b.disabled = not ok
			gr.add_child(_card(Kit.ico(r.k), Inv.rar(r.k), Ref.item_name(r.k), String(r.get("d", "")), chips, ok, b))
		body.add_child(gr)


## .rc card: icon, name, small text, chips, optional button
func _card(tex: Texture2D, r: int, title: String, small: String, chips: Array, ok: bool, btn: Control = null) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size.x = 300
	p.add_theme_stylebox_override("panel", Kit.box(Color(80 / 255.0, 160 / 255.0, 90 / 255.0, 0.12) if ok else Color(8 / 255.0, 6 / 255.0, 14 / 255.0, 0.55), Color("#5a8a5a") if ok else Color("#33264d"), 11, 1, 9))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	p.add_child(h)
	var ib := _ivdi(tex, r, 54)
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
		b.disabled = P.pets.is_empty()
		ga.add_child(b)
	body.add_child(ga)
	body.add_child(_sec("Tus mascotas · %d/%d" % [P.pets.size(), P.max_pets()], "pulsa una para darle órdenes solo a ella"))
	if P.pets.is_empty():
		var e := Kit.label("Aún no tienes mascotas.\nDebilita un lobo o un jabalí y pulsa E con comida para domarlo.", 13, Color("#7a6c94"))
		e.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(e)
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
	var h := Kit.label("P: abre este panel (eligiendo la mascota a la que apuntas). H: montar. Una mascota más cada 5 niveles.", 12, Color("#8a7ca4"))
	h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(h)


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
	var nb := Kit.box(Color(150 / 255.0, 90 / 255.0, 230 / 255.0, 0.28) if on else Color(8 / 255.0, 6 / 255.0, 14 / 255.0, 0.55), Kit.A_GOLD if on else Color("#33264d"), 11, 2 if on else 1, 9)
	b.add_theme_stylebox_override("normal", nb)
	b.add_theme_stylebox_override("hover", Kit.box(Color(150 / 255.0, 90 / 255.0, 230 / 255.0, 0.2), PURPLE, 11, 1, 9))
	b.add_theme_stylebox_override("pressed", nb)
	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 9)
	hb.add_theme_constant_override("separation", 10)
	var ib := _ivdi(Kit.ico_s("paw", String(M.get("col", "#c9a8ff"))), 0, 54)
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
		var bar := Kit.bar(7, Color("#5ac07a"))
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
	var x := Kit.button("Todas", Color(1, 1, 1, 0.05), Color("#5a4380"), Color("#e0cfff"), 12, 30)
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
		var b := Kit.button("%d · %s" % [i + 1, r[1]], Color("#7048c4") if not cur else Color("#a07af0"), Kit.A_GOLD if cur else PURPLE, Color("#f1ece4"), 13, 34)
		b.name = "pord_one_" + String(r[0])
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
		mh.add_child(Kit.label("También con H junto a ella", 12, Color("#8a7ca4")))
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
		lf.add_child(Kit.label("Vacías", 12, Color("#7a6c94")))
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
	b.add_theme_stylebox_override("disabled", Kit.box(Color(0, 0, 0, 0.3), Color("#33264d"), 10, 1, 0))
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
		gr.add_child(_card(Kit.ico_s(b[0], b[1]), 0, String(p.n), "", _need_chips(p.need), Building.can(P, p.need)))
	body.add_child(gr)
	var h := Kit.label("Pulsa B para entrar en modo construcción. La hoguera asa la carne, cura más rápido, aleja a las criaturas y marca tu punto de reaparición. La forja permite fabricar armas.", 12, Color("#8a7ca4"))
	h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(h)


# ---------------- Habilidades (skills.gd; mundo.html renderSkills) ----------------
func _skills_tab() -> void:
	var P = w.P
	var head := _sec("Puntos libres: %d" % Skills.free_points(P), "Ganas 1 punto por nivel · reiniciar es gratis")
	head.name = "sk_free"
	body.add_child(head)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 10)
	for b in Skills.SK:
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 7)
		v.add_child(Kit.label(String(b.n).to_upper(), 13, Color(b.c), true))
		for s in b.s:
			var k: String = s.k
			var rk: int = P.skv(k)
			var why := Skills.why_not(P, k)
			var btn := _act_button("+", "sk_" + k, _sk_up.bind(k))
			btn.disabled = why != ""
			btn.tooltip_text = why if why != "" else "Subir a rango %d" % (rk + 1)
			btn.custom_minimum_size.x = 36
			var card := _card(Kit.ico_s("spark", String(b.c), 32), 0, "%s  %d/%d" % [s.n, rk, Skills.MAX_RANK], String(s.d), [], rk > 0, btn)
			card.custom_minimum_size.x = 250
			var bar := Kit.bar(5, Color(b.c))
			bar.value = rk / float(Skills.MAX_RANK)
			card.get_child(0).get_child(1).add_child(bar)
			v.add_child(card)
		cols.add_child(v)
	body.add_child(cols)
	var rb := _act_button("Reiniciar habilidades", "sk_reset", func(): Skills.reset(w); refresh_inv(w))
	rb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rb.disabled = Skills.spent(P) == 0
	body.add_child(rb)
	var h := Kit.label("Para subir una habilidad necesitas al menos 1 rango en la anterior de su rama. Pulsa K para abrir esta pestaña.", 12, Color("#8a7ca4"))
	h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(h)


func _sk_up(k: String) -> void:
	Skills.up(w, k)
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
	var ld := Attr.load_of(P)
	var cap := Attr.carry(P)
	var lb := Kit.label("Carga: %d / %d%s" % [int(ld), int(cap), "  · vas más lento" if ld > cap else ""], 13, Color("#ff8a5a") if ld > cap else Color("#c8b8e0"))
	lb.name = "at_load"
	body.add_child(lb)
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
	body.add_child(Kit.label("Género nuevo cada amanecer", 12, Color("#9a88b8")))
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
		body.add_child(Kit.label("No tienes nada que vender.", 13, Color("#7a6c94")))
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
	var h := Kit.label("Las criaturas y los cofres dan monedas de oro. Los mercados son zona neutral: aquí nadie te ataca.", 12, Color("#8a7ca4"))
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
