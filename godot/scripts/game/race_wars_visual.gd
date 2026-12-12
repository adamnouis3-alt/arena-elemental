## Race wars and hill-town recruits on screen (race_wars.gd, recruits.gd; not in the reference):
##   - speech lines over the heads of talking patrols / recruits (Label3D, the race's colour, fading);
##   - an owner banner at the gate of every camp (pole + waving flag in the owner's colour + name), so a
##     conquered fort shows who holds it with the existing camp models;
##   - the command panel (O): orders for your men (1-5), the war map (camps coloured by owner, the hill town,
##     marching raids, recent conquests pulsing, you), holdings / strength per race and the war news;
##   - the men panel (left): your recruits with health and what they are doing, fame and party size;
##   - a toast at the top for new war news ("Los orcos han conquistado …").
## Added by main.gd once the world exists; reads main.world every frame and never writes the sim except
## through Recruits.key (input, handled in main.gd). Everything is guarded: no world → nothing drawn.
extends Node3D

const RW := preload("res://scripts/sim/race_wars.gd")
const Rec := preload("res://scripts/sim/recruits.gd")
const Kit := preload("res://scripts/game/ui_kit.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const Settings := preload("res://scripts/game/settings.gd")

var main
var bubbles := {} # ent id -> Label3D
var slave_marks := {} # ent id -> cuffs and help marker
var banners := {} # camp index -> {n: Node3D, mat, lbl, own}
var layer: CanvasLayer
var men_panel: PanelContainer
var men_label: RichTextLabel
var cmd_panel: PanelContainer
var cmd_label: RichTextLabel
var news_label: RichTextLabel
var map_view: Control
var toast: Label
var _toast_t := 0.0
var _news_seen := -1.0
var _ban_t := 0.0


class MapView:
	extends Control
	var vis # the owner race_wars_visual.gd
	func _draw() -> void:
		var w = vis.main.world if vis != null and vis.main != null else null
		if w == null or not w.generated:
			return
		var sz := size
		draw_rect(Rect2(Vector2.ZERO, sz), Color(0.09, 0.08, 0.06, 0.92))
		draw_rect(Rect2(Vector2.ZERO, sz), Color("#e9c46a", 0.5), false, 2.0)
		var H := float(Terrain.HALF)
		var to := func(x: float, z: float) -> Vector2: return Vector2((x + H) / (2.0 * H) * sz.x, (z + H) / (2.0 * H) * sz.y)
		var font := get_theme_default_font()
		# grid
		for k in range(1, 4):
			var f := float(k) / 4.0
			draw_line(Vector2(sz.x * f, 0), Vector2(sz.x * f, sz.y), Color(1, 1, 1, 0.05))
			draw_line(Vector2(0, sz.y * f), Vector2(sz.x, sz.y * f), Color(1, 1, 1, 0.05))
		# hill town
		var L: Dictionary = Landmarks.town(w)
		if not L.is_empty():
			var tp: Vector2 = to.call(float(L.x), float(L.z))
			draw_rect(Rect2(tp - Vector2(7, 7), Vector2(14, 14)), Color(RW.COL.colina))
			draw_string(font, tp + Vector2(10, 5), "Salón de la Colina", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(RW.COL.colina))
		var md: Dictionary = RW.map_data(w)
		# raids: band → target
		for r in md.raids:
			var to_i := int(r.get("to", -1))
			if to_i < 0 or to_i >= w.camps.size():
				continue
			var a: Vector2 = to.call(float(r.x), float(r.z))
			var b: Vector2 = to.call(float(w.camps[to_i].x), float(w.camps[to_i].z))
			var c := Color(String(RW.COL.get(String(r.race), "#ffffff")))
			draw_dashed_line(a, b, Color(c, 0.8), 2.0, 6.0)
			draw_circle(a, 4.0, c)
		# camps
		var i := 0
		for c in md.camps:
			var p: Vector2 = to.call(float(c.x), float(c.z))
			var col := Color(String(RW.COL.get(String(c.own), "#ffffff")))
			var builder := String(w.camps[i].get("civ", ""))
			builder = builder if builder != "" else "gob"
			draw_circle(p, 9.0, Color(String(RW.COL.get(builder, "#ffffff")), 0.35))
			draw_circle(p, 6.0, col)
			draw_arc(p, 9.0, 0, TAU * float(c.gs), 20, Color(1, 1, 1, 0.6), 1.5)
			draw_string(font, p + Vector2(11, -2), String(c.n), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#f1ece4"))
			draw_string(font, p + Vector2(11, 12), String(RW.SHORT.get(String(c.own), "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)
			i += 1
		# recent conquests pulse
		for n in md.news:
			var age: float = w.T - float(n.get("t", -99.0))
			if age >= 0.0 and age < 20.0:
				var p: Vector2 = to.call(float(n.x), float(n.z))
				var k := fmod(age, 1.5) / 1.5
				draw_arc(p, 10.0 + 22.0 * k, 0, TAU, 32, Color(String(n.c), 1.0 - k), 2.0)
		# you
		var P = w.P
		var pp: Vector2 = to.call(P.pos.x, P.pos.z)
		var f := Vector2(sin(P.face), cos(P.face))
		var rt := Vector2(f.y, -f.x)
		draw_colored_polygon(PackedVector2Array([pp + f * 9.0, pp - f * 5.0 + rt * 5.0, pp - f * 5.0 - rt * 5.0]), Color("#ffffff"))


func _init(m = null) -> void:
	main = m
	name = "RaceWarsVisual"


func _ready() -> void:
	layer = CanvasLayer.new()
	layer.layer = 4
	add_child(layer)
	# men panel (left)
	men_panel = PanelContainer.new()
	men_panel.add_theme_stylebox_override("panel", Kit.box(Color(0.06, 0.06, 0.08, 0.62), Color("#e9c46a", 0.35), 8, 1, 8))
	men_panel.position = Vector2(14, 230)
	men_panel.custom_minimum_size = Vector2(340, 0)
	men_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(men_panel)
	men_label = _rich(13)
	men_panel.add_child(men_label)
	# command panel (O)
	cmd_panel = PanelContainer.new()
	cmd_panel.add_theme_stylebox_override("panel", Kit.box(Color(0.07, 0.06, 0.05, 0.9), Color("#e9c46a", 0.6), 10, 2, 12))
	cmd_panel.anchor_left = 0.5
	cmd_panel.anchor_right = 0.5
	cmd_panel.anchor_top = 0.5
	cmd_panel.anchor_bottom = 0.5
	cmd_panel.offset_left = -390
	cmd_panel.offset_right = 390
	cmd_panel.offset_top = -250
	cmd_panel.offset_bottom = 250
	cmd_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cmd_panel.visible = false
	layer.add_child(cmd_panel)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	cmd_panel.add_child(hb)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(300, 0)
	left.add_theme_constant_override("separation", 8)
	hb.add_child(left)
	cmd_label = _rich(14)
	cmd_label.custom_minimum_size = Vector2(300, 250)
	left.add_child(cmd_label)
	news_label = _rich(12)
	news_label.custom_minimum_size = Vector2(300, 190)
	left.add_child(news_label)
	map_view = MapView.new()
	map_view.vis = self
	map_view.custom_minimum_size = Vector2(440, 440)
	map_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(map_view)
	# toast
	toast = Kit.label("", 20, Color("#ffe08a"), true)
	toast.anchor_left = 0.5
	toast.anchor_right = 0.5
	toast.offset_left = -400
	toast.offset_right = 400
	toast.offset_top = 92
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	toast.add_theme_constant_override("outline_size", 6)
	toast.visible = false
	layer.add_child(toast)


func _rich(sz: int) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_size_override("normal_font_size", sz)
	r.add_theme_font_size_override("bold_font_size", sz)
	r.add_theme_color_override("default_color", Color("#f1ece4"))
	return r


func _process(dt: float) -> void:
	var w = main.world if main != null else null
	if w == null or not w.generated or w.camps.is_empty():
		return
	_bubbles(w)
	_slave_marks(w)
	_ban_t -= dt
	if _ban_t <= 0:
		_ban_t = 0.5
		_banners(w)
	_wave(w)
	_ui(w, dt)


# ---------------------------------------------------------------- speech
func _bubbles(w) -> void:
	var s: Dictionary = RW.st(w)
	var seen := {}
	var k := 0
	var shown: bool = load("res://scripts/game/settings.gd").show_texts
	for x in (s.says if shown else []): # el dato `says` sigue (voces); sin la opción no se dibuja el texto
		k += 1
		var id := String(x.id)
		var o = w.find_ent(id)
		if o == null or o.gone:
			continue
		seen[id] = true
		var lb: Label3D = bubbles.get(id)
		if lb == null:
			lb = Label3D.new()
			lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lb.pixel_size = 0.0045
			lb.font_size = 56
			lb.outline_size = 14
			lb.outline_modulate = Color(0, 0, 0, 0.85)
			lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lb.width = 620
			lb.no_depth_test = true
			lb.render_priority = 2
			add_child(lb)
			bubbles[id] = lb
		lb.text = "«%s»" % String(x.n)
		var c := Color(String(x.get("c", "#ffffff"))).lerp(Color.WHITE, 0.45)
		c.a = clampf(float(x.t) * 1.5, 0.0, 1.0)
		lb.modulate = c
		# above the name / level label; neighbours' lines staggered so they do not overlap
		lb.position = Vector3(o.pos.x, o.pos.y + float(o.get("cy", 1.0)) * 2.0 + 1.7 + float(k % 3) * 0.42, o.pos.z)
	for id in bubbles.keys():
		if not seen.has(id):
			bubbles[id].queue_free()
			bubbles.erase(id)


func _slave_marks(w) -> void:
	var seen := {}
	for e in w.ents:
		if e.gone or e.dead or String(e.get("bond", "")) != "esclavo":
			continue
		var id := String(e.id)
		seen[id] = true
		var mark: Node3D = slave_marks.get(id)
		if mark == null:
			mark = Node3D.new()
			var gold := StandardMaterial3D.new()
			gold.albedo_color = Color("#d5a846")
			gold.metallic = 0.55
			for side in [-1, 1]:
				var cuff := MeshInstance3D.new()
				var ring := TorusMesh.new()
				ring.inner_radius = 0.055
				ring.outer_radius = 0.085
				cuff.mesh = ring
				cuff.material_override = gold
				cuff.position = Vector3(float(side) * 0.2, 0.13, 0.0)
				mark.add_child(cuff)
			var help := Label3D.new()
			help.text = "¡Ayuda!"
			help.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			help.pixel_size = 0.0045
			help.font_size = 52
			help.outline_size = 12
			help.outline_modulate = Color(0, 0, 0, 0.9)
			help.modulate = Color("#ffd58a")
			help.no_depth_test = true
			help.name = "Ayuda"
			help.position.y = float(e.get("cy", 1.0)) * 2.0 + 1.25
			mark.add_child(help)
			add_child(mark)
			slave_marks[id] = mark
		mark.position = e.pos
		var hl = mark.get_node_or_null("Ayuda")
		if hl != null:
			hl.visible = load("res://scripts/game/settings.gd").show_texts
	for id in slave_marks.keys():
		if not seen.has(id):
			slave_marks[id].queue_free()
			slave_marks.erase(id)


# ---------------------------------------------------------------- banners
func _banners(w) -> void:
	for i in w.camps.size():
		var own := RW.owner(w, i)
		var b = banners.get(i)
		if b == null:
			b = _make_banner(w, i)
			banners[i] = b
		if String(b.own) != own:
			b.own = own
			(b.mat as StandardMaterial3D).albedo_color = Color(String(RW.COL.get(own, "#ffffff")))
			(b.mat as StandardMaterial3D).emission = Color(String(RW.COL.get(own, "#ffffff"))) * 0.25
			b.lbl.text = RW.cap_first(String(RW.SHORT.get(own, own)))
			b.lbl.modulate = Color(String(RW.COL.get(own, "#ffffff"))).lerp(Color.WHITE, 0.3)


func _make_banner(w, i: int) -> Dictionary:
	var c: Dictionary = w.camps[i]
	var g: Vector2 = RW.gate_out(w, i, 3.0)
	var ctr := Vector2(float(c.x), float(c.z))
	var d := (g - ctr).normalized()
	var side := Vector2(d.y, -d.x)
	var p := g + side * 4.5
	var n := Node3D.new()
	n.position = Vector3(p.x, w.ground_at(p.x, p.y, 200.0), p.y)
	n.rotation.y = atan2(d.x, d.y)
	add_child(n)
	var pole := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.06
	cm.bottom_radius = 0.08
	cm.height = 5.5
	pole.mesh = cm
	pole.position.y = 2.75
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color("#5a3a22")
	pole.material_override = pm
	n.add_child(pole)
	var flag := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.04, 1.1, 1.7)
	flag.mesh = bm
	flag.position = Vector3(0, 4.85, 0.9)
	var fm := StandardMaterial3D.new()
	fm.emission_enabled = true
	flag.material_override = fm
	flag.name = "Flag"
	n.add_child(flag)
	var lbl := Label3D.new()
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.pixel_size = 0.01
	lbl.font_size = 64
	lbl.outline_size = 12
	lbl.position = Vector3(0, 6.3, 0)
	n.add_child(lbl)
	return {"n": n, "mat": fm, "lbl": lbl, "own": "", "flag": flag}


func _wave(w) -> void:
	for i in banners:
		var f: MeshInstance3D = banners[i].flag
		f.rotation.y = sin(w.T * 1.7 + float(i)) * 0.25
		f.rotation.x = sin(w.T * 2.3 + float(i) * 2.0) * 0.06


# ---------------------------------------------------------------- HUD
func _ui(w, dt: float) -> void:
	var playing: bool = w.playing and not w.ui_open
	var rs: Dictionary = Rec.st(w)
	# men panel
	var rows: Array = Rec.hud_rows(w)
	men_panel.visible = playing and not rows.is_empty()
	if men_panel.visible:
		var t := "[b][color=#ffd24a]Tus hombres[/color][/b] %d/%d · fama %d · [color=#ffe08a]O[/color]: mando\n" % [Rec.active(w).size(), Rec.cap(w), int(float(rs.rep))]
		for r in rows:
			var hp: float = float(r[2])
			var bar := ""
			if hp >= 0:
				var k := int(round(hp * 8))
				bar = "[color=%s]%s[/color][color=#ffffff30]%s[/color] " % ["#7aff7a" if hp > 0.5 else ("#ffd24a" if hp > 0.25 else "#ff5a4a"), "▮".repeat(k), "▮".repeat(8 - k)]
			t += "%s [b]%s[/b] [color=#c8c0d4]%s[/color] · %s\n" % [bar, String(r[0]), String(r[1]), String(r[3])]
		men_label.text = t.strip_edges()
	# command panel
	cmd_panel.visible = bool(rs.menu) and playing
	if cmd_panel.visible:
		var md: Dictionary = RW.map_data(w)
		var t2 := "[b][color=#ffd24a]Mando[/color][/b]  [color=#c8c0d4](O cerrar)[/color]\n"
		t2 += "[color=#ffe08a]1[/color] Seguidme\n[color=#ffe08a]2[/color] Esperad aquí\n[color=#ffe08a]3[/color] Atacad mi objetivo (el que miras)\n"
		t2 += "[color=#ffe08a]4[/color] Volved a la colina\n[color=#ffe08a]5[/color] Llamar a los que esperan (en la colina)\n\n"
		t2 += "[b]Fuerzas[/b]\n"
		for f in RW.RACES + ["colina"]:
			var h: int = int(md.hold.get(f, 0))
			t2 += "[color=%s]●[/color] %s: %d %s · poder %.2f\n" % [String(RW.COL[f]), RW.cap_first(String(RW.SHORT[f])), h,
				"plaza" if h == 1 else "plazas", RW.power(w, f) if f != "colina" else 1.0 + 0.25 * maxf(0.0, float(h) - 1.0)]
		cmd_label.text = t2.strip_edges()
		var t3 := "[b]Noticias de la guerra[/b]\n"
		var nw: Array = md.news
		if nw.is_empty():
			t3 += "[color=#c8c0d4]Nada nuevo por ahora.[/color]"
		for k in range(nw.size() - 1, maxi(-1, nw.size() - 6), -1):
			t3 += "[color=%s]●[/color] %s\n" % [String(nw[k].c), String(nw[k].n)]
		for r in md.raids:
			if int(r.get("to", -1)) >= 0 and int(r.to) < w.camps.size():
				t3 += "[color=%s]→[/color] %s marchan contra %s (%d)\n" % [String(RW.COL.get(String(r.race), "#fff")), RW.cap_first(RW.the_pl(String(r.race))), RW.camp_name(w, int(r.to)), int(r.n)]
		news_label.text = t3.strip_edges()
		map_view.queue_redraw()
	# toast for new war news
	var s: Dictionary = RW.st(w)
	if not (s.news as Array).is_empty():
		var last: Dictionary = s.news[-1]
		var lt: float = float(last.get("t", -1.0))
		if _news_seen < 0:
			_news_seen = lt if lt >= 0 else 0.0
		elif lt > _news_seen:
			_news_seen = lt
			toast.text = String(last.n)
			toast.add_theme_color_override("font_color", Color(String(last.c)).lerp(Color.WHITE, 0.35))
			_toast_t = 6.0
	_toast_t = maxf(0.0, _toast_t - dt)
	toast.visible = _toast_t > 0 and playing and Settings.hud_style != "nuevo" # en el nuevo no hay texto suelto de noticias
	toast.modulate.a = clampf(_toast_t, 0.0, 1.0)
