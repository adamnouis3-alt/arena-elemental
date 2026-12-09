## Floating UI of one creature (mundo.html 726-733, 904-906, 963-966, 1487-1491, 2001-2002):
##  - health bar (mkBarSprite/drawBar): 128×18 canvas, black .6 frame, fill o.col × hp/max; shown while
##    (barT>0 or tame) and hp<max and not dead and not boss. Mobs: y = cy*2+.55, width 1.3; golems: y 3.15, width 1.7.
##  - name label (mobLabel): "Nv L · name" (white, or rarity colour if rar>0) over "Rareza · tier" (rarity
##    colour), black outline; non-boss mobs only, y = cy*2+.95; visible when not tame, not dead and < TAG_RANGE (12 m).
##  - rarity glow (rar ≥ 3): additive glow sprite, rarity colour, opacity .32, size 2.4 at y = cy.
##  - pet label (mkLabel(petLabel)): "Tu lobo" / "Lobo de Ana" on a dark plate, y = (sc ? cy : o.cy)*2+.85.
##  - duel_ai.gd (not in the reference): a swordsman's yellow stamina bar just under the health bar while it is
##    below full (o.ml.st / 100; orange while staggered or guard-broken), and a red "!" over the head while a
##    melee blow winds up (o.wind), growing and turning white in the perfect-parry instant.
## Canvas sprites become Sprite3D/Label3D (billboard, no depth test, drawn on top like renderOrder 10/11).
extends Node3D

const Ref := preload("res://scripts/data/ref_data.gd")
const JS := preload("res://scripts/core/jsmath.gd")
## Name / level tags only show up close (they were readable from 28 m and through walls, cluttering camps).
const TAG_RANGE := 12.0

var bar: Sprite3D
var bar_img: Image
var bar_tex: ImageTexture
var _bar_frac := -1.0
var lbl1: Label3D
var lbl2: Label3D
var glow: Sprite3D
var pet_lbl: Label3D
var _lvl := -1
var _rar := -1
var _tame := false
var _pet_text := ""
var boss := false
var post: Sprite3D
var post_img: Image
var post_tex: ImageTexture
var _post_frac := -1.0
var _post_brk := false
var warn: Label3D
## npc_ai.gd awareness marker: yellow "?" while suspicious, orange "!" for a few seconds once alert;
## "Zzz" while knocked out (capture.gd)
var aware: Label3D
var _alert_t := 0.0
var _was_alert := false


static func tier_of(l: int) -> String:
	for t in Ref.t("TIERS"):
		if l <= float(t[0]):
			return String(t[1])
	return ""


## mobName(o)
static func mob_name(o: Dictionary) -> String:
	if String(o.get("vn", "")) != "": # veteranos con nombre y el orco curtido (npc_life.gd, spy_ops.gd)
		return String(o.vn)
	var dn: String = load("res://scripts/sim/dungeon_sim.gd").ent_name(o) # dungeon bosses have their own names
	if dn != "":
		return dn
	var d: Dictionary = Ref.mob(o.kind)
	if d.is_empty():
		return "Gólem"
	if not d.has("gob") or d.has("civ"): # civilisations (WIP): if(!d.gob||d.civ)return d.n
		return d.n
	var L: int = int(o.get("lvl", 1))
	if d.gob == "gue":
		return "Goblin campeón" if L >= 30 else ("Goblin veterano" if L >= 15 else "Goblin guerrero")
	if d.gob == "exp":
		return "Goblin asesino" if L >= 15 else "Goblin explorador"
	return d.n


func _label(size: int, outline: int) -> Label3D:
	var l := Label3D.new()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = false
	l.pixel_size = 0.0058
	l.font_size = size
	l.outline_size = outline + 2 # contorno grueso azul noche, como los rótulos de anime
	l.outline_modulate = Color(0.07, 0.06, 0.18, 0.9)
	l.render_priority = 11
	l.outline_render_priority = 10
	add_child(l)
	return l


func setup(o: Dictionary) -> void:
	var def: Dictionary = Ref.mob(o.kind)
	boss = bool(o.get("boss", false))
	var golem: bool = o.kind == "golem"
	var cy: float = float(o.get("cy", def.get("cy", 0.8))) if golem else float(def.get("cy", o.get("cy", 0.8)))
	var y := 3.15 if golem else cy * 2 + 0.55
	var wdt := 1.7 if golem else 1.3
	bar_img = Image.create_empty(128, 18, false, Image.FORMAT_RGBA8)
	bar_tex = ImageTexture.create_from_image(bar_img)
	bar = Sprite3D.new()
	bar.texture = bar_tex
	bar.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bar.no_depth_test = true
	bar.render_priority = 10
	bar.pixel_size = wdt / 128.0
	bar.scale = Vector3(1, 0.22 / (18.0 * wdt / 128.0), 1)
	bar.position.y = y
	bar.visible = false
	add_child(bar)
	if golem or boss:
		return
	post_img = Image.create_empty(128, 10, false, Image.FORMAT_RGBA8)
	post_tex = ImageTexture.create_from_image(post_img)
	post = Sprite3D.new()
	post.texture = post_tex
	post.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	post.no_depth_test = true
	post.render_priority = 10
	post.pixel_size = wdt / 128.0
	post.scale = Vector3(1, 0.11 / (10.0 * wdt / 128.0), 1)
	post.position.y = y - 0.19
	post.visible = false
	add_child(post)
	warn = _label(64, 14)
	warn.text = "!"
	warn.modulate = Color("#ff4a3a")
	warn.position.y = cy * 2 + 1.4
	warn.visible = false
	aware = _label(56, 12)
	aware.position.y = cy * 2 + 1.25
	aware.visible = false
	lbl1 = _label(34, 10)
	lbl1.position.y = cy * 2 + 0.95 + 0.08
	lbl2 = _label(25, 8)
	lbl2.position.y = cy * 2 + 0.95 - 0.1
	lbl1.visible = false
	lbl2.visible = false
	pet_lbl = _label(30, 8) # mkLabel draws a dark .5 plate; an outline stands in for it
	pet_lbl.modulate = Color.WHITE
	pet_lbl.position.y = (cy if def.has("sc") else float(o.get("cy", cy))) * 2 + 0.85
	pet_lbl.visible = false
	var rar: int = int(o.get("rar", 0))
	if rar >= 3:
		glow = Sprite3D.new()
		var R: Dictionary = Ref.t("RARS")[rar]
		glow.texture = _glow_tex()
		glow.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		glow.modulate = Color(String(R.c), 0.32)
		glow.pixel_size = 2.4 / 64.0
		glow.position.y = cy
		glow.shaded = false
		glow.transparent = true
		glow.double_sided = true
		glow.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		add_child(glow)


static var _glow: ImageTexture
static func _glow_tex() -> ImageTexture:
	if _glow == null:
		var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
		for j in 64:
			for i in 64:
				var d := Vector2(i - 31.5, j - 31.5).length() / 32.0
				var a := clampf(1.0 - d, 0.0, 1.0)
				img.set_pixel(i, j, Color(1, 1, 1, a * a))
		_glow = ImageTexture.create_from_image(img)
	return _glow


## Estilo anime de las barras: marco azul noche redondeado, pista oscura, relleno con brillo arriba y una
## línea blanca suave encima. Mismas medidas y mismo relleno que drawBar (2 px de margen, 124 px útiles).
const FRAME := Color(0.07, 0.06, 0.16, 0.88)
const TRACK := Color(0.2, 0.2, 0.32, 0.92)


## Recorta las esquinas (radio r) del rectángulo entero de la imagen: quedan transparentes.
static func _round_corners(img: Image, r: int) -> void:
	var w := img.get_width()
	var h := img.get_height()
	for y in h:
		for x in w:
			if x >= r and x < w - r:
				continue
			var p := Vector2(x + 0.5, y + 0.5)
			var c := Vector2(clampf(p.x, r, w - r), clampf(p.y, r, h - r))
			if p.distance_to(c) > r:
				img.set_pixel(x, y, Color(0, 0, 0, 0))


## Barra redondeada: marco, pista y relleno (rows y0..y0+hh-1) con brillo en las `hi` filas de arriba.
static func _anime_bar(img: Image, f: float, col: Color, hh: int, hi: int) -> void:
	img.fill(FRAME)
	img.fill_rect(Rect2i(2, 2, 124, hh), TRACK)
	var wpx := int(124 * f)
	if wpx > 0:
		img.fill_rect(Rect2i(2, 2, wpx, hh), col)
		img.fill_rect(Rect2i(2, 2, wpx, hi), col.lerp(Color.WHITE, 0.45))
		img.fill_rect(Rect2i(2, 2 + hh - 1, wpx, 1), col.darkened(0.25))
	_round_corners(img, mini(5, img.get_height() / 2))


## drawBar(o)
func _draw_bar(o: Dictionary) -> void:
	var f: float = clampf(float(o.hp) / maxf(1.0, float(o.max)), 0.0, 1.0)
	if absf(f - _bar_frac) < 0.002:
		return
	_bar_frac = f
	_anime_bar(bar_img, f, Color(String(o.col)), 14, 5)
	bar_tex.update(bar_img)


## Stamina bar of a swordsman (duel_ai.gd o.ml.st / 100); orange while it reels.
static func _ml_st(o: Dictionary) -> float:
	return float(o.ml.st) if o.has("ml") else 100.0


func _draw_post(o: Dictionary) -> void:
	var brk: bool = float(o.get("stun", 0.0)) > 0
	var f: float = clampf(_ml_st(o) / 100.0, 0.0, 1.0)
	if absf(f - _post_frac) < 0.004 and brk == _post_brk:
		return
	_post_frac = f
	_post_brk = brk
	_anime_bar(post_img, f, Color("#ff8a2a") if brk else Color("#ffd23a"), 6, 2) # filas 4-6: color exacto
	post_tex.update(post_img)


## Per frame (animEnt part): bar/label visibility and contents. `pet_text` comes from petLabel (scene side).
func update(o: Dictionary, ppos: Vector3, pet_text: String = "") -> void:
	var show_bar: bool = (float(o.get("bar_t", 0.0)) > 0 or o.tame) and o.hp < o.max and not o.dead and not boss
	bar.visible = show_bar
	if show_bar:
		_draw_bar(o)
	if post != null:
		var show_post: bool = not o.dead and not o.tame and _ml_st(o) < 99.5
		post.visible = show_post
		if show_post:
			_draw_post(o)
	if aware != null:
		var af: int = int(o.get("af", 0))
		var al: bool = (af & 256) != 0
		if al and not _was_alert:
			_alert_t = 2.0
		_was_alert = al
		_alert_t = maxf(0.0, _alert_t - 1.0 / 60.0)
		var txt := ""
		if af & 32:
			txt = "Zzz"
			aware.modulate = Color("#bcd6ff")
		elif af & 128:
			txt = "?"
			aware.modulate = Color("#ffe14a")
		elif al and _alert_t > 0:
			txt = "!"
			aware.modulate = Color("#ff8a2a")
		aware.visible = txt != "" and not o.dead and not o.tame and float(o.get("wind", 0.0)) <= 0
		if aware.visible and aware.text != txt:
			aware.text = txt
	if warn != null:
		var wd: float = float(o.get("wind", 0.0))
		warn.visible = wd > 0 and not o.dead and not o.tame
		if warn.visible:
			var k := clampf(1.0 - wd / 0.45, 0.0, 1.0)
			warn.scale = Vector3.ONE * (0.8 + 0.7 * k)
			warn.modulate = Color("#fff6d0") if wd <= 0.09 else Color("#ff4a3a")
	if lbl1 == null:
		return
	var lv: int = int(o.get("lvl", 1))
	var rr: int = int(o.get("rar", 0))
	if lv != _lvl or rr != _rar:
		_lvl = lv
		_rar = rr
		var R: Dictionary = Ref.t("RARS")[rr]
		lbl1.text = "Nv %d · %s" % [lv, mob_name(o)]
		lbl1.modulate = Color(String(R.c)) if rr else Color("#f4efe6")
		lbl2.text = "%s · %s" % [R.n, tier_of(lv)]
		lbl2.modulate = Color(String(R.c))
	var near := JS.hypot(o.pos.x - ppos.x, o.pos.z - ppos.z) < TAG_RANGE
	var shown: bool = load("res://scripts/game/settings.gd").show_texts # opción: nombres y niveles ocultos por defecto
	var vis: bool = shown and not o.tame and not o.dead and near
	lbl1.visible = vis
	lbl2.visible = vis
	pet_lbl.visible = shown and o.tame and pet_text != ""
	if pet_lbl.visible:
		var def: Dictionary = Ref.mob(o.kind)
		pet_lbl.position.y = (float(def.cy) if def.has("sc") else float(o.get("cy", def.cy))) * 2 + 0.85
	if pet_lbl.visible and pet_text != _pet_text:
		_pet_text = pet_text
		pet_lbl.text = pet_text
