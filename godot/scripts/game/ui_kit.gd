## Inventory icons: the reference's ICO SVG shapes (mundo.html 1688-1718, generated verbatim from the
## reference) + ISH item→shape map (1719-1721), rasterised with Image.load_svg_from_string; plus small
## Control/StyleBox helpers shared by the ui_* scripts.
extends RefCounted

const Ref := preload("res://scripts/data/ref_data.gd")

const ICO := {
	"log": '<rect x="4" y="10" width="22" height="12" rx="6" fill="$c"/><ellipse cx="25" cy="16" rx="3.5" ry="6" fill="#e8c890"/><ellipse cx="25" cy="16" rx="1.6" ry="3" fill="none" stroke="#a87a4a" stroke-width="1"/><path d="M8 14h12M9 18h10" stroke="#0005" stroke-width="1.4"/>',
	"rock": '<path d="M4 25l5-11 7-6 9 3 3 14z" fill="$c"/><path d="M9 14l7 3 9-6M16 17v8" stroke="#0004" fill="none" stroke-width="1.4"/><path d="M10 13l6-4" stroke="#fff4" stroke-width="1.4"/>',
	"berry": '<path d="M16 8c2-4 6-5 9-4-1 3-4 5-9 4z" fill="#5aa04a"/><circle cx="11" cy="19" r="5.5" fill="$c"/><circle cx="21" cy="20" r="5.5" fill="$c"/><circle cx="16" cy="13" r="5" fill="$c"/><circle cx="14.5" cy="11.5" r="1.4" fill="#fff8"/><circle cx="9.5" cy="17.5" r="1.4" fill="#fff8"/>',
	"meat": '<path d="M9 22c-5-6 1-16 10-16 7 0 10 5 8 11-2 6-11 9-15 6z" fill="$c"/><path d="M13 11c3-2 7-2 9 0" stroke="#fff5" stroke-width="1.6" fill="none"/><path d="M11 21l-5 5" stroke="#f0e6d8" stroke-width="3.2" stroke-linecap="round"/><circle cx="5" cy="25.5" r="2.2" fill="#f0e6d8"/><circle cx="6.5" cy="27.5" r="2.2" fill="#f0e6d8"/>',
	"gem": '<path d="M16 3l10 10-10 16L6 13z" fill="$c"/><path d="M6 13h20M16 3l-4 10 4 16 4-16z" stroke="#fff7" fill="none" stroke-width="1"/><path d="M16 3l10 10H16z" fill="#fff3"/>',
	"flask": '<rect x="12.5" y="2" width="7" height="3.5" rx="1" fill="#a87a4a"/><path d="M13.5 5h5v7l6.5 11a4 4 0 0 1-3.5 6h-11a4 4 0 0 1-3.5-6l6.5-11z" fill="#ffffff1c" stroke="#e8e0f0" stroke-width="1.3"/><path d="M9.5 19h13l2 3.5a3 3 0 0 1-2.6 4.5H10.1a3 3 0 0 1-2.6-4.5z" fill="$c"/><circle cx="13" cy="23" r="1.3" fill="#fff9"/>',
	"orb": '<circle cx="16" cy="17" r="10" fill="$c"/><circle cx="16" cy="17" r="6" fill="#ffd08a"/><path d="M16 6c3 4 1 6 0 8-2-3-3-5 0-8z" fill="#ffe8b0"/><circle cx="12.5" cy="13.5" r="2" fill="#fff9"/>',
	"fang": '<path d="M9 5c7 0 14 1 14 3.5C22 17 18 24 13.5 28 12 20 9 13 9 5z" fill="$c"/><path d="M11 8c1 6 2.5 11 3 16" stroke="#0003" stroke-width="1.4" fill="none"/>',
	"hide": '<path d="M8 5l4 3h8l4-3 2.5 7-3 4 3 10-6.5-2h-8L5.5 26l3-10-3-4z" fill="$c"/><path d="M12 12c3 2 5 2 8 0M11 19c3 2 7 2 10 0" stroke="#0003" fill="none" stroke-width="1.3"/>',
	"ingot": '<path d="M3 23l5.5-10h15L29 23z" fill="$c"/><path d="M8.5 13h15l-2 3.5h-11z" fill="#fff5"/><path d="M3 23h26v3H3z" fill="#0003"/>',
	"spool": '<rect x="8" y="5" width="16" height="3" rx="1" fill="#7a5a3a"/><rect x="8" y="24" width="16" height="3" rx="1" fill="#7a5a3a"/><rect x="10" y="8" width="12" height="16" fill="$c"/><path d="M10 11h12M10 14h12M10 17h12M10 20h12" stroke="#0002"/><path d="M22 16c4 2 5 6 3 10" stroke="$c" fill="none" stroke-width="1.2"/>',
	"shell": '<path d="M5 22c0-9 5-15 11-15s11 6 11 15z" fill="$c"/><path d="M9.5 22c0-6 3-11 6.5-11s6.5 5 6.5 11M16 7v15" stroke="#0004" fill="none" stroke-width="1.3"/><path d="M4 22h24v3H4z" fill="#0003"/>',
	"feather": '<path d="M26 3C15 5 8 13 7 24l3.5-1.5C13 14 18 9 26 3z" fill="$c"/><path d="M26 3c-1 9-6 15-15.5 19.5" fill="#fff3"/><path d="M5 29L25 4" stroke="#fffa" stroke-width="1.2"/>',
	"staff": '<path d="M7 29L21 11" stroke="#8a6040" stroke-width="2.8" stroke-linecap="round"/><path d="M19 9.5l4.5 3.5" stroke="#c9a24a" stroke-width="2"/><circle cx="23.5" cy="7.5" r="5" fill="$c"/><circle cx="22" cy="6" r="1.8" fill="#fffa"/>',
	"sword": '<path d="M24.5 3.5H28.5V7.5L15 21l-4-4z" fill="$c"/><path d="M26 6L14 18" stroke="#fff6" stroke-width="1"/><path d="M8 16l8 8" stroke="#c9a24a" stroke-width="2.6" stroke-linecap="round"/><path d="M11.5 20.5L5.5 26.5" stroke="#5a3a2a" stroke-width="3" stroke-linecap="round"/><circle cx="4.5" cy="27.5" r="2" fill="#c9a24a"/>',
	"katana": '<path d="M28.5 3C25 10 19 16 13 20l-2-2C17 13 23 7.5 28.5 3z" fill="$c"/><path d="M27 5C23 10 18 14.5 12.5 18.5" stroke="#fff7" stroke-width=".9" fill="none"/><ellipse cx="11.5" cy="20.5" rx="3" ry="1.4" transform="rotate(45 11.5 20.5)" fill="#292c2b" stroke="#c9a24a" stroke-width=".8"/><path d="M10 22L4.5 27.5" stroke="#1b1f1e" stroke-width="3.2" stroke-linecap="round"/><path d="M9 23l-1 1M7 25l-1 1" stroke="#e8e0f0" stroke-width="1"/>',
	"dagger": '<path d="M17 4h3v3l-6.5 6.5-3-3z" fill="$c"/><path d="M8.5 9.5l5.5 5.5" stroke="#c9a24a" stroke-width="2" stroke-linecap="round"/><path d="M11 12.5L6 17.5" stroke="#5a3a2a" stroke-width="2.6" stroke-linecap="round"/><path d="M27 15h-3v3l6.5 6.5" fill="none"/><path d="M25 14h3v3l-6.5 6.5-3-3z" fill="$c"/><path d="M16.5 19.5l5.5 5.5" stroke="#c9a24a" stroke-width="2" stroke-linecap="round"/><path d="M19 22.5l-5 5" stroke="#5a3a2a" stroke-width="2.6" stroke-linecap="round"/>',
	"great": '<path d="M23 2h7v7L15.5 23.5l-7-7z" fill="$c"/><path d="M27 5L13 19" stroke="#fff6" stroke-width="1.2"/><path d="M6 15l11 11" stroke="#c9a24a" stroke-width="3" stroke-linecap="round"/><path d="M11 21L4.5 27.5" stroke="#3a2a2a" stroke-width="3.4" stroke-linecap="round"/>',
	"spear": '<path d="M5 27L21 11" stroke="#8a6040" stroke-width="2.6" stroke-linecap="round"/><path d="M29 3l-3 10-3.5-3.5-3.5-3.5z" fill="$c"/><path d="M19.5 10.5l2 2" stroke="#c9a24a" stroke-width="2.4"/>',
	"bow": '<path d="M9 3c13 3 17 23 0 26" fill="none" stroke="$c" stroke-width="2.8" stroke-linecap="round"/><path d="M9 3v26" stroke="#e8e0c8" stroke-width="1"/><path d="M4 16h22" stroke="#d8c8a8" stroke-width="1.4"/><path d="M29 16l-4-2.5v5z" fill="#c8ccd6"/><path d="M4 16l-2-2M4 16l-2 2" stroke="#e0d8d0" stroke-width="1.2"/>',
	"arrows": '<path d="M6 28L24 6M10 29L27 10M4 24L20 4" stroke="$c" stroke-width="1.8" stroke-linecap="round"/><path d="M26 4l-5 1 3 3zM29 8l-5 1 3 3zM22 2l-5 1 3 3z" fill="#c8ccd6"/><path d="M6 28l-3-1M6 28l-1 3M10 29l-3-1M4 24l-3-1" stroke="#a02a1a" stroke-width="1.6"/>',
	"axe": '<path d="M7 29L22 7" stroke="#6a4a2a" stroke-width="2.8" stroke-linecap="round"/><path d="M17 5c5-4 11-3 13 2-4 1-6 5-6 10-4-2-6.5-7-7-12z" fill="$c"/><path d="M28 8c-3 1-4.5 4-5 7" stroke="#fff6" stroke-width="1.1" fill="none"/>',
	"armor": '<path d="M10 4l6 3.5L22 4l6.5 4.5-3 5.5v14H9.5V14l-3-5.5z" fill="$c"/><path d="M16 7.5V28M9.5 16h13M9.5 22h13" stroke="#0004" stroke-width="1.3"/><path d="M10 4l6 3.5L22 4" stroke="#fff5" stroke-width="1.2" fill="none"/>',
	"boots": '<path d="M9 3h9v15l8.5 4.5V28H7z" fill="$c"/><path d="M7 25h19.5" stroke="#0004" stroke-width="2.2"/><path d="M9 8h9M9 12h9" stroke="#0003" stroke-width="1.3"/>',
	"heart": '<path d="M16 27C6 20 3 15 5 10c2-4.5 8-5 11 0 3-5 9-4.5 11 0 2 5-1 10-11 17z" fill="$c"/>',
	"drop": '<path d="M16 4c5 7 9 12 9 17a9 9 0 0 1-18 0c0-5 4-10 9-17z" fill="$c"/>',
	"paw": '<circle cx="16" cy="21" r="6.5" fill="$c"/><circle cx="7.5" cy="13" r="3" fill="$c"/><circle cx="12.5" cy="7.5" r="3" fill="$c"/><circle cx="19.5" cy="7.5" r="3" fill="$c"/><circle cx="24.5" cy="13" r="3" fill="$c"/>',
	"fire": '<path d="M6 29.5l20-3.5M6 26l20 3.5" stroke="#7a5030" stroke-width="2.4"/><path d="M16 3c2 6 9 9 9 16a9 9 0 0 1-18 0c0-5 3-7 4-11 1 3 2 4 3 5 1-4 2-6 2-10z" fill="$c"/><path d="M16 14c2 3 4 5 4 8a4 4 0 0 1-8 0c0-3 2-5 4-8z" fill="#ffe08a"/>',
	"plank": '<rect x="4" y="6" width="24" height="5.5" rx="1" fill="$c"/><rect x="4" y="13.5" width="24" height="5.5" rx="1" fill="$c"/><rect x="4" y="21" width="24" height="5.5" rx="1" fill="$c"/><path d="M8 8.8h2M21 16.2h2M13 23.8h2" stroke="#0005" stroke-width="2"/>',
	"anvil": '<path d="M4 9h21c0 3 2 4.5 4 4.5v2H21l-2 4h3V25H10v-5.5h3l-2-4H7C5 15.5 3.5 12 4 9z" fill="$c"/><path d="M4 9h21" stroke="#fff5" stroke-width="1.4"/>',
	"scroll": '<rect x="7" y="6" width="18" height="20" rx="2" fill="#e8dcc0"/><rect x="5" y="4" width="22" height="4" rx="2" fill="#c8b890"/><rect x="5" y="24" width="22" height="4" rx="2" fill="#c8b890"/><path d="M10 11h12M10 14h12M10 17h8" stroke="#8a7a5a" stroke-width="1.2"/><circle cx="21" cy="21" r="4.5" fill="$c"/><circle cx="21" cy="21" r="1.7" fill="#fff9"/>',
	"spark": '<path d="M16 3l3 9 9 4-9 4-3 9-3-9-9-4 9-4z" fill="$c"/><circle cx="16" cy="16" r="3" fill="#fff9"/>',
}
const ISH := {"madera": "log", "piedra": "rock", "bayas": "berry", "carne": "meat", "asado": "meat", "cristal": "gem", "pocion": "flask", "elixir": "flask", "granpocion": "flask", "nucleo": "orb", "colmillo": "fang", "cuero": "hide", "hierro": "ingot", "oro": "ingot", "seda": "spool", "quitina": "shell", "pluma": "feather", "aprendiz": "staff", "baston": "staff", "cetro": "staff", "astral": "staff", "katana": "katana", "carmesi": "katana", "daga": "dagger", "espada": "sword", "lanza": "spear", "hacha": "axe", "escarcha": "axe", "mandoble": "great", "vacio": "great", "armcuero": "armor", "armhierro": "armor", "botas": "boots", "chispa": "spark", "veneno": "drop", "fhielo": "gem", "nrayo": "orb", "oscura": "orb", "h_fuego": "scroll", "h_rayo": "scroll", "h_veneno": "scroll", "h_hielo": "scroll", "h_oscuro": "scroll",
	"arco": "bow", "flechas": "arrows", "jabalina": "spear", "hacha_arrojadiza": "axe", "cuchillo_arrojadizo": "dagger",
	"hoja_elfica": "katana", "hoja_alba": "katana", "arm_hojas": "armor", "hoja_guardiana": "katana", "arm_guardiana": "armor", "g_yelmo": "armor", "g_hombreras": "armor", "g_brazales": "armor", "g_guantes": "armor", "g_quijotes": "armor", "g_grebas": "armor", "g_botas": "boots"} # armas a distancia (ranged_data.gd) · equipo élfico (elf_gear.gd)

## rarity colours: .r1/.r2/.r3 borders and .rt0-.rt3 text (mundo.html CSS ~145-150)
## 6 rarezas (Normal, Poco común, Raro, Épico, Legendario, Mítico): gris, verde, azul, violeta, dorado, rojo
const RT := [Color("#c8c0d4"), Color("#6ae88a"), Color("#7ab0ff"), Color("#c08aff"), Color("#ffc060"), Color("#ff5a6a")]
const RB := [Color("#3a2c55"), Color("#2e9a4a"), Color("#3e6aa8"), Color("#8a4ad8"), Color("#e0902a"), Color("#d82a3a")]

static var _tex := {}
static var _hex := RegEx.create_from_string("(fill|stroke)=\"#([0-9a-fA-F]{4}|[0-9a-fA-F]{8})\"")


## #rgba / #rrggbbaa → #rrggbb + *-opacity (the SVG rasteriser does not read alpha in hex colours)
static func _alpha_hex(svg: String) -> String:
	var out := svg
	for m in _hex.search_all(svg):
		var h: String = m.get_string(2)
		var c := Color("#" + h)
		var rep := "%s=\"#%s\" %s-opacity=\"%.3f\"" % [m.get_string(1), c.to_html(false), m.get_string(1), c.a]
		out = out.replace(m.get_string(0), rep)
	return out


## const icoS=(s,c)=>`<svg viewBox="0 0 32 32">${ICO[s].replaceAll('$c',c)}</svg>`
static func ico_s(shape: String, col: String, px: int = 64) -> Texture2D:
	var key := "%s|%s|%d" % [shape, col, px]
	if _tex.has(key):
		return _tex[key]
	var body: String = String(ICO.get(shape, ICO.gem)).replace("$c", col)
	var svg := "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"32\" height=\"32\" viewBox=\"0 0 32 32\">" + _alpha_hex(body) + "</svg>"
	var img := Image.new()
	var tex: Texture2D = null
	if img.load_svg_from_string(svg, px / 32.0) == OK:
		tex = ImageTexture.create_from_image(img)
	_tex[key] = tex
	return tex


## const ico=k=>icoS(ISH[k]||'gem',(ITEMS[k]||{}).c||'#aaa')
static func ico(k: String, px: int = 64) -> Texture2D:
	var it = Ref.t("ITEMS").get(k)
	var sh = ISH.get(k)
	if sh == null: # armas por rareza (katana_r3…): la forma de su arma básica
		sh = ISH.get(load("res://scripts/data/weapon_tiers.gd").base_of(k), "gem")
	return ico_s(String(sh), String(it.c) if it != null else "#aaa", px)


# ---------------- Control helpers ----------------
# Paleta de la interfaz estilo anime: fondos de pino translúcidos, borde dorado fino, brillo suave.
const A_BG := Color(0.099, 0.156, 0.135, 0.86) # fondo de panel (pino oscuro)
const A_BG2 := Color(0.144, 0.23, 0.199, 0.9) # fondo más claro (tarjetas, casillas)
const A_GOLD := Color("#f0cf7a") # borde dorado
const A_GLOW := Color(0.313, 0.8, 0.621, 0.28) # halo jade
const A_INK := Color(0.069, 0.129, 0.107, 0.92) # contorno de los textos

## Neutros oscuros (grises casi negros del diseño antiguo) → pino oscuro; los colores vivos no cambian.
static func _tint(c: Color) -> Color:
	if c.a <= 0.0 or c.s > 0.35 or c.v > 0.32:
		return c
	return Color.from_hsv(0.44, 0.34, maxf(c.v, 0.06) * 1.15 + 0.02, c.a) # pino (antes 0.7: violeta)


static func box(bg: Color, border: Color = Color(0, 0, 0, 0), radius: int = 10, bw: int = 1, pad: int = 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = _tint(bg)
	s.border_color = _tint(border)
	s.set_border_width_all(bw if border.a > 0 else 0)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	s.anti_aliasing = true
	return s


## Panel de RPG anime: fondo de pino translúcido, borde dorado fino y halo suave alrededor.
static func panel(bg: Color = A_BG, radius: int = 14, pad: int = 10, border: Color = Color(A_GOLD, 0.6), glow: Color = A_GLOW) -> StyleBoxFlat:
	var s := box(bg, border, radius, 1, pad)
	s.shadow_color = glow
	s.shadow_size = 10
	return s


## Adorno de panel de RPG (se dibuja con la señal `draw` del propio panel, encima de su StyleBox y debajo
## de sus hijos; no añade nodos): degradado vertical (luz violeta arriba, sombra abajo), filigrana sutil
## (rejilla de destellos dorados), esquinas doradas ornamentadas y una cresta en el centro del borde de arriba.
static func ornate(c: Control, radius: float = 14.0, filigree: bool = true, gold: Color = A_GOLD) -> void:
	if c.has_meta("ornate"):
		return
	c.set_meta("ornate", true)
	c.draw.connect(_draw_ornate.bind(c, radius, filigree, gold))


static func _draw_ornate(c: Control, radius: float, filigree: bool, gold: Color) -> void:
	var s := c.size
	if s.x < 40.0 or s.y < 24.0:
		return
	var rr := minf(radius, minf(s.x, s.y) * 0.5) - 1.0
	# 1) degradado: polígono redondeado con color por vértice según la altura
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var ctrs := [Vector2(rr + 1, rr + 1), Vector2(s.x - rr - 1, rr + 1), Vector2(s.x - rr - 1, s.y - rr - 1), Vector2(rr + 1, s.y - rr - 1)]
	for i in 4:
		for k in 6:
			var a := PI + i * PI * 0.5 + k * PI * 0.1
			var p: Vector2 = ctrs[i] + Vector2(cos(a), sin(a)) * rr
			pts.append(p)
			var f := p.y / s.y
			cols.append(Color(0.38, 0.8, 0.646, 0.14 * (1.0 - f / 0.5)) if f < 0.5 else Color(0.014, 0.037, 0.028, 0.24 * (f - 0.5) / 0.5))
	c.draw_polygon(pts, cols)
	# 2) filigrana: rejilla en rombo de destellos diminutos (una sola llamada)
	if filigree and s.y > 60.0:
		var seg := PackedVector2Array()
		var sp := 26.0
		var row := 0
		var y := rr + 10.0
		while y < s.y - rr - 6.0:
			var x := rr + 10.0 + (sp * 0.5 if row % 2 == 1 else 0.0)
			while x < s.x - rr - 6.0:
				seg.append_array([Vector2(x - 2.5, y), Vector2(x + 2.5, y), Vector2(x, y - 2.5), Vector2(x, y + 2.5)])
				x += sp
			y += sp * 0.5
			row += 1
		if seg.size() > 0:
			c.draw_multiline(seg, Color(gold, 0.07), 1.0)
	# 3) esquinas ornamentadas: escuadra doble, rombo y voluta
	var L := minf(30.0, minf(s.x, s.y) * 0.28)
	for sx in [1.0, -1.0]:
		for sy in [1.0, -1.0]:
			var o := Vector2(4.0 if sx > 0 else s.x - 4.0, 4.0 if sy > 0 else s.y - 4.0)
			c.draw_polyline(PackedVector2Array([o + Vector2(L * sx, 0), o, o + Vector2(0, L * sy)]), Color(gold, 0.95), 1.6, true)
			var o2 := o + Vector2(4 * sx, 4 * sy)
			c.draw_polyline(PackedVector2Array([o2 + Vector2(L * 0.55 * sx, 0), o2, o2 + Vector2(0, L * 0.55 * sy)]), Color(gold, 0.45), 1.0, true)
			var d := 3.6
			c.draw_colored_polygon(PackedVector2Array([o + Vector2(0, -d), o + Vector2(d, 0), o + Vector2(0, d), o + Vector2(-d, 0)]), gold.lightened(0.25))
			# volutas al final de cada brazo
			c.draw_arc(o + Vector2((L + 3) * sx, 3 * sy), 3.0, 0, TAU * 0.75, 10, Color(gold, 0.8), 1.2, true)
			c.draw_arc(o + Vector2(3 * sx, (L + 3) * sy), 3.0, 0, TAU * 0.75, 10, Color(gold, 0.8), 1.2, true)
			c.draw_circle(o + Vector2(L * sx, 0), 1.4, gold)
			c.draw_circle(o + Vector2(0, L * sy), 1.4, gold)
	# 4) cresta en el centro del borde superior: rombo con dos alas curvas
	if s.x > 160.0:
		var m := Vector2(s.x * 0.5, 1.0)
		var w := minf(46.0, s.x * 0.12)
		for sx in [-1.0, 1.0]:
			c.draw_line(m + Vector2(8 * sx, 0), m + Vector2(w * sx, 0), Color(gold, 0.9), 2.0, true)
			c.draw_circle(m + Vector2((w + 3) * sx, 0), 1.8, gold)
		var g := 5.0
		c.draw_circle(m, 9.0, Color(A_GLOW, 0.5))
		c.draw_colored_polygon(PackedVector2Array([m + Vector2(0, -g * 1.3), m + Vector2(g, 0), m + Vector2(0, g * 1.3), m + Vector2(-g, 0)]), gold)
		c.draw_circle(m + Vector2(-1, -1.5), 1.2, Color(1, 1, 1, 0.9))


## Contorno oscuro (o del color pedido) alrededor del texto: títulos y rótulos del HUD.
static func outline(l: Control, size: int = 4, col: Color = A_INK) -> void:
	l.add_theme_constant_override("outline_size", size)
	l.add_theme_color_override("font_outline_color", col)


static func label(text: String, size: int = 15, col: Color = Color("#f1ece4"), bold: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0.046, 0.092, 0.075, 0.75))
	l.add_theme_constant_override("shadow_offset_y", 1)
	if bold: # contorno de cómic: oscuro y grueso en los rótulos grandes
		outline(l, 3 if size < 14 else (4 if size < 20 else 6))
		l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Botón con estados claros: normal (biselado: borde inferior más grueso), encima (más claro, borde dorado y
## halo), pulsado (más oscuro y hundido 2 px) y desactivado (apagado).
static func button(text: String, bg: Color = Color("#2a2e38"), border: Color = Color("#363a46"), fg: Color = Color("#f1ece4"), size: int = 14, min_h: int = 36) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = min_h
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", Color.WHITE if fg.v > 0.4 else fg)
	b.add_theme_color_override("font_pressed_color", fg)
	b.add_theme_color_override("font_disabled_color", fg * Color(1, 1, 1, 0.45))
	if fg.v > 0.4: # texto claro sobre fondo oscuro: contorno fino para que se lea sobre cualquier fondo
		b.add_theme_constant_override("outline_size", 2)
		b.add_theme_color_override("font_outline_color", Color(A_INK, 0.6))
	var nb := box(bg, border, 10, 1, 6)
	if bg.a > 0.05: # relieve suave: borde inferior más grueso y sombra corta debajo
		nb.border_width_bottom = 2
		nb.shadow_color = Color(0.028, 0.074, 0.057, 0.35)
		nb.shadow_size = 2
		nb.shadow_offset = Vector2(0, 2)
	b.add_theme_stylebox_override("normal", nb)
	var hb := box(bg.lightened(0.16) if bg.a > 0.05 else Color(1, 1, 1, 0.07), Color(A_GOLD, 0.85) if border.a > 0 else Color(0, 0, 0, 0), 10, 1, 6)
	hb.border_width_bottom = 2 if border.a > 0 else 0
	hb.shadow_color = Color(A_GOLD, 0.22) if bg.a > 0.05 else Color(0, 0, 0, 0)
	hb.shadow_size = 6
	b.add_theme_stylebox_override("hover", hb)
	var pb := box(bg.darkened(0.18), border, 10, 1, 6)
	pb.content_margin_top = 8
	pb.content_margin_bottom = 4
	b.add_theme_stylebox_override("pressed", pb)
	b.add_theme_stylebox_override("disabled", box(bg * Color(1, 1, 1, 0.45), border * Color(1, 1, 1, 0.45), 10, 1, 6))
	return b


static func icon_rect(tex: Texture2D, px: int) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.custom_minimum_size = Vector2(px, px)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## A coloured bar like .bar > i (track + fill); value 0..1 via set_bar().
static func bar(h: int, fill: Color, w: int = 0) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.show_percentage = false
	pb.max_value = 1.0
	pb.step = 0.0
	pb.custom_minimum_size = Vector2(w, h)
	var r := int(ceil(h / 2.0))
	# vaina: azul-violeta oscuro con borde dorado fino
	var bg := box(Color(0.039, 0.074, 0.061, 0.7), Color(A_GOLD, 0.45 if h >= 8 else 0.3), r, 1, 0)
	bg.shadow_color = Color(0, 0, 0, 0.35)
	bg.shadow_size = 3
	pb.add_theme_stylebox_override("background", bg)
	# relleno: degradado vertical (claro arriba, oscuro abajo) con extremos redondeados y halo del color
	var st := StyleBoxTexture.new()
	st.texture = _bar_tex(fill, h)
	st.texture_margin_left = r
	st.texture_margin_right = r
	st.set_content_margin_all(0)
	pb.add_theme_stylebox_override("fill", st)
	pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# destello en la punta del relleno (estrella pequeña blanca con halo del color)
	pb.draw.connect(func():
		var f := pb.value / maxf(pb.max_value, 0.0001)
		if f <= 0.02 or pb.size.x < 20.0:
			return
		var p := Vector2(clampf(f * pb.size.x - r * 0.9, r * 0.8, pb.size.x - 2.0), pb.size.y * 0.42)
		var k := pb.size.y * 0.5
		pb.draw_circle(p, k * 1.1, Color(fill.lerp(Color.WHITE, 0.6), 0.35))
		pb.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -k), p + Vector2(k * 0.28, 0), p + Vector2(0, k), p + Vector2(-k * 0.28, 0)]), Color(1, 1, 1, 0.9))
		pb.draw_colored_polygon(PackedVector2Array([p + Vector2(-k * 1.4, 0), p + Vector2(0, k * 0.22), p + Vector2(k * 1.4, 0), p + Vector2(0, -k * 0.22)]), Color(1, 1, 1, 0.8)))
	# brillo de cristal encima de toda la barra (franja clara arriba)
	var sh := TextureRect.new()
	sh.name = "brillo"
	sh.texture = _shine_tex()
	sh.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sh.stretch_mode = TextureRect.STRETCH_SCALE
	sh.set_anchors_preset(Control.PRESET_FULL_RECT)
	sh.offset_left = r * 0.6
	sh.offset_right = -r * 0.6
	sh.offset_top = 1
	sh.offset_bottom = -h * 0.5
	sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pb.add_child(sh)
	return pb


static var _bar_cache := {}


## Textura del relleno de una barra: cápsula de alto h con degradado vertical y borde superior brillante.
static func _bar_tex(c: Color, h: int) -> Texture2D:
	var key := "%s|%d" % [c.to_html(), h]
	if _bar_cache.has(key):
		return _bar_cache[key]
	h = maxi(h, 4)
	var r := h / 2.0
	var wd := h * 2 + 2
	var img := Image.create(wd, h, false, Image.FORMAT_RGBA8)
	var top := c.lerp(Color.WHITE, 0.45)
	var bot := c.darkened(0.35)
	for y in h:
		var f := (y + 0.5) / h
		var col := top.lerp(c, clampf(f * 2.2, 0, 1)) if f < 0.45 else c.lerp(bot, (f - 0.45) / 0.55)
		if y == 0:
			col = c.lerp(Color.WHITE, 0.7)
		for x in wd:
			# distancia al eje de la cápsula para redondear los extremos (con suavizado)
			var cx := clampf(x + 0.5, r, wd - r)
			var d := Vector2(x + 0.5 - cx, y + 0.5 - r).length()
			var a := clampf(r - d + 0.5, 0.0, 1.0)
			img.set_pixel(x, y, Color(col, col.a * a))
	var tex := ImageTexture.create_from_image(img)
	_bar_cache[key] = tex
	return tex


static var _shine: Texture2D = null


static func _shine_tex() -> Texture2D:
	if _shine == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0.32), Color(1, 1, 1, 0.0)])
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.width = 4
		gt.height = 16
		gt.fill_from = Vector2(0, 0)
		gt.fill_to = Vector2(0, 1)
		_shine = gt
	return _shine


static var _trash: Array = []


## Removes the children now (so lookups see the new content at once) and frees them on flush():
## a panel rebuilt from a button's own `pressed` handler must not free that button mid-signal.
static func clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		_trash.append(c)


## Frees the nodes removed by clear(); ui_root calls it once per frame and when it is deleted.
static func flush() -> void:
	for c in _trash:
		if is_instance_valid(c):
			c.free()
	_trash.clear()


## Drops the rasterised icon cache (tests call it so no texture outlives the run).
static func clear_cache() -> void:
	_tex.clear()
	_bar_cache.clear()
	_shine = null
