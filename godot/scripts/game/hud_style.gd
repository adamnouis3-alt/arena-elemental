## Estilo del HUD de fantasía oscura: letra con serifa del sistema (Palatino / Book Antiqua / Georgia, sin archivos
## nuevos; si no hay ninguna, la del motor), iconos SVG propios (elementos, salud, maná, experiencia, luna, sol,
## libro, espadas, misión) rasterizados con ui_kit.gd y marcos con filete dorado, segundo filete interior y
## esquinas con rombos. Solo dibujo: no guarda estado de partida.
extends RefCounted

const Kit := preload("res://scripts/game/ui_kit.gd")

const GOLD := Color("#e9c77a")
const GOLD_SOFT := Color(0.914, 0.78, 0.478, 0.55)
const BG_TOP := Color(0.117, 0.202, 0.171, 0.94) # casi opaco: el mundo de detrás ya no estorba al leer
const BG_BOT := Color(0.049, 0.083, 0.07, 0.97)
const INK := Color(0.056, 0.101, 0.084, 0.92)
const TXT := Color("#f3ecdd")
const DIM := Color("#b2c3bd")
const VIOLET := Color("#51cc9f") # jade (antes violeta; el nombre se conserva)

const ICO := {
	"fuego": '<path d="M16 2c1.5 6 9 9 9 17a9 9 0 0 1-18 0c0-5 3-7.5 4-11.5 1 3 2.2 4.4 3.2 5.3C15.6 9 16.4 6 16 2z" fill="$c"/><path d="M16 14c2.2 3 4.2 5 4.2 8.2a4.2 4.2 0 0 1-8.4 0c0-3 2.1-5.1 4.2-8.2z" fill="#ffe6a0"/>',
	"rayo": '<path d="M19 2L6.5 18.5h7.5L11 30l14.5-18H17.5z" fill="$c"/><path d="M19 2l-5 11" stroke="#fff8" stroke-width="1.2"/>',
	"hielo": '<g stroke="$c" stroke-width="2.4" stroke-linecap="round" fill="none"><path d="M16 2.5v27M4.3 9.2l23.4 13.6M4.3 22.8l23.4-13.6"/><path d="M12 5.5l4 3.5 4-3.5M12 26.5l4-3.5 4 3.5M5.3 14l5.2-1-1.7-5M26.7 18l-5.2 1 1.7 5M5.3 18l5.2 1-1.7 5M26.7 14l-5.2-1 1.7-5"/></g><circle cx="16" cy="16" r="2.4" fill="#fff"/>',
	"veneno": '<path d="M16 3.5C9.4 3.5 5 8 5 14c0 3.6 1.6 6.2 4 7.7V27h14v-5.3c2.4-1.5 4-4.1 4-7.7C27 8 22.6 3.5 16 3.5z" fill="$c"/><circle cx="11.4" cy="14.6" r="3.1" fill="#101c17"/><circle cx="20.6" cy="14.6" r="3.1" fill="#101c17"/><path d="M16 17.6l-1.8 3.4h3.6z" fill="#101c17"/><path d="M12.2 23.5v3.5M16 23.5v3.5M19.8 23.5v3.5" stroke="#101c17" stroke-width="1.5"/>',
	"oscuridad": '<path d="M16 3.5C24 3.5 28.5 10 27.5 16.5 26.5 23.5 19.5 28 13 26 7 24 4.5 17.5 7.5 12.5 10 8.5 16 8 19 11 22 14 21 19.5 17 20.5 13.8 21.3 11.5 18.5 13 16" fill="none" stroke="$c" stroke-width="2.6" stroke-linecap="round"/><circle cx="15.6" cy="16" r="1.8" fill="#fff"/>',
	"viento": '<path d="M3.5 11.5h15.5a4.2 4.2 0 1 0-4.2-4.2M3.5 17h21a4.2 4.2 0 1 1-4.2 4.2M6 22.5h8.5" fill="none" stroke="$c" stroke-width="2.6" stroke-linecap="round"/>',
	"tierra": '<path d="M16 2.5l5.5 9.5L16 29.5 10.5 12z" fill="$c"/><path d="M8.5 12.5l3 4.5-2 11-5.5-9.5zM23.5 12.5l-3 4.5 2 11 5.5-9.5z" fill="$c" fill-opacity=".72"/><path d="M16 2.5l-5.5 9.5h11z" fill="#fff" fill-opacity=".35"/>',
	"luz": '<circle cx="16" cy="16" r="6.6" fill="$c"/><g stroke="$c" stroke-width="2.3" stroke-linecap="round"><path d="M16 2.5v5M16 24.5v5M2.5 16h5M24.5 16h5M6.4 6.4L10 10M22 22l3.6 3.6M6.4 25.6L10 22M22 10l3.6-3.6"/></g><circle cx="14" cy="14" r="2.2" fill="#fff" fill-opacity=".75"/>',
	"salud": '<path d="M16 28C6 21 3 15.5 5 10.5c2-4.5 8.2-5 11 0 2.8-5 9-4.5 11 0 2 5-1 10.5-11 17.5z" fill="$c"/><path d="M8.5 11c1-2 3-2.6 4.6-1.8" stroke="#fff" stroke-opacity=".6" stroke-width="1.6" fill="none" stroke-linecap="round"/>',
	"mana": '<path d="M16 3c5.2 7 9 12 9 17.2a9 9 0 0 1-18 0C7 15 10.8 10 16 3z" fill="$c"/><path d="M11.5 19c0 2.5 1.5 4.4 3.6 5" stroke="#fff" stroke-opacity=".6" stroke-width="1.6" fill="none" stroke-linecap="round"/>',
	"exp": '<path d="M5 24.5L4 10.5l7 6 5-10.5 5 10.5 7-6-1 14z" fill="$c"/><rect x="5" y="25.5" width="22" height="3" rx="1" fill="$c"/><circle cx="16" cy="5" r="1.8" fill="$c"/><circle cx="4" cy="9.5" r="1.5" fill="$c"/><circle cx="28" cy="9.5" r="1.5" fill="$c"/>',
	"aguante": '<path d="M18 3L8 17h6.5l-2.5 12L23 14h-6.5z" fill="$c"/>',
	"comida": '<path d="M9 22c-5-6 1-16 10-16 7 0 10 5 8 11-2 6-11 9-15 6z" fill="$c"/><path d="M11 21l-5 5" stroke="#f0e6d8" stroke-width="3.2" stroke-linecap="round"/>',
	"agua": '<path d="M16 4c5 7 9 12 9 17a9 9 0 0 1-18 0c0-5 4-10 9-17z" fill="$c"/>',
	"luna": '<path d="M20.5 3.5a12.5 12.5 0 1 0 8 20.5A10.5 10.5 0 0 1 20.5 3.5z" fill="$c"/>',
	"libro": '<path d="M2.5 7.5c5-2 9.5-1.2 13.5 2v18c-4-3-8.5-4-13.5-2z" fill="$c"/><path d="M29.5 7.5c-5-2-9.5-1.2-13.5 2v18c4-3 8.5-4 13.5-2z" fill="$c" fill-opacity=".82"/><path d="M6 11.5c3-.8 5-.3 7 1M6 15.5c3-.8 5-.3 7 1M19 12.5c2-1.3 4-1.7 7-1M19 16.5c2-1.3 4-1.7 7-1" stroke="#000" stroke-opacity=".35" stroke-width="1.1" fill="none"/>',
	"espadas": '<path d="M6 3.5l15.5 15.5M26 3.5L10.5 19" stroke="$c" stroke-width="2.6" stroke-linecap="round"/><path d="M18.5 22.5l4.5-4.5M13.5 22.5L9 18" stroke="$c" stroke-width="2.4" stroke-linecap="round"/><path d="M21.5 21.5l5 5M10.5 21.5l-5 5" stroke="$c" stroke-width="3.2" stroke-linecap="round"/>',
	"mision": '<path d="M16 2.5l13.5 13.5L16 29.5 2.5 16z" fill="#1a2c25" stroke="$c" stroke-width="2"/><path d="M16 9v8.5" stroke="$c" stroke-width="3" stroke-linecap="round"/><circle cx="16" cy="22.2" r="1.9" fill="$c"/>',
	"rombo_g": '<path d="M16 2.5l13.5 13.5L16 29.5 2.5 16z" fill="#14231e" stroke="$c" stroke-width="2.2"/><path d="M16 8.5l7.5 7.5-7.5 7.5-7.5-7.5z" fill="$c"/><path d="M16 8.5l7.5 7.5H8.5z" fill="#fff" fill-opacity=".35"/>',
	"rombo": '<path d="M16 5l11 11-11 11L5 16z" fill="none" stroke="$c" stroke-width="2.4"/>',
	# ---- menú (pestañas del inventario y anillo radial): una sola familia, rellenas con un toque de luz ----
	"m_bag": '<path d="M11 8.5h10l-1.6 3.2c5.4 2 8.6 6.4 8.6 11.3 0 4-3.2 6.5-12 6.5S4 27 4 23c0-4.9 3.2-9.3 8.6-11.3z" fill="$c"/><path d="M10 5.5c2 1.6 4 2.2 6 2.2s4-.6 6-2.2l-1 3h-10z" fill="$c" fill-opacity=".75"/><path d="M11.5 11.7h9" stroke="#000" stroke-opacity=".35" stroke-width="1.6"/><path d="M8.5 20c.4-2.6 2-4.6 4.4-5.8" stroke="#fff" stroke-opacity=".45" stroke-width="1.6" fill="none" stroke-linecap="round"/><circle cx="16" cy="11.7" r="1.7" fill="#fff" fill-opacity=".7"/>',
	"m_equipo": '<path d="M16 4.5l5.5 2.2 5.5-1.2 1.5 6.5-3.5 2.4V28c-3 1.4-6 2-9 2s-6-.6-9-2V14.4L3.5 12 5 5.5l5.5 1.2z" fill="$c"/><path d="M16 9c1.8 3.6 2.4 7.4 0 13.5-2.4-6.1-1.8-9.9 0-13.5z" fill="#000" fill-opacity=".28"/><path d="M16 22.5V27" stroke="#000" stroke-opacity=".28" stroke-width="1.4"/><path d="M8.5 15.5c0-2.5 1.2-4.6 3.2-6" stroke="#fff" stroke-opacity=".45" stroke-width="1.6" fill="none" stroke-linecap="round"/>',
	"m_hab": '<path d="M16 28.5v-9M16 19.5l-7.5-6M16 19.5l7.5-6M8.5 13.5V8M23.5 13.5V8M16 19.5v-8" stroke="$c" stroke-width="2.2" stroke-linecap="round" fill="none"/><circle cx="16" cy="28" r="2.6" fill="$c"/><circle cx="8.5" cy="7" r="3.4" fill="$c"/><circle cx="23.5" cy="7" r="3.4" fill="$c"/><circle cx="16" cy="10" r="3.4" fill="$c"/><circle cx="16" cy="10" r="1.3" fill="#fff" fill-opacity=".8"/><circle cx="8.5" cy="7" r="1.3" fill="#fff" fill-opacity=".55"/><circle cx="23.5" cy="7" r="1.3" fill="#fff" fill-opacity=".55"/>',
	"m_mision": '<path d="M8 5h15.5a3 3 0 0 1 3 3v17.5a3.5 3.5 0 0 1-3.5 3.5H9.5" fill="$c"/><path d="M8 5a3 3 0 0 0-3 3v2h5.5V8A2.5 2.5 0 0 0 8 5z" fill="$c" fill-opacity=".7"/><path d="M10.5 8v18.5a3 3 0 0 1-6 0 3 3 0 0 1 3-3" fill="$c" fill-opacity=".85"/><path d="M14 11h8.5M14 15h8.5M14 19h5" stroke="#000" stroke-opacity=".35" stroke-width="1.5" stroke-linecap="round"/><circle cx="21.5" cy="23.5" r="3.2" fill="#b8323c"/><path d="M20 23.5l1 1 2-2" stroke="#fff" stroke-opacity=".85" stroke-width="1.1" fill="none"/>',
	"m_mapa": '<path d="M3.5 7.5l8-3 9 3 8-3v20l-8 3-9-3-8 3z" fill="$c"/><path d="M11.5 4.5v20M20.5 7.5v20" stroke="#000" stroke-opacity=".3" stroke-width="1.3"/><path d="M6 20c3-1 4-4 7-4s4 3 7 2" stroke="#000" stroke-opacity=".35" stroke-width="1.3" fill="none" stroke-dasharray="1.6 1.6"/><path d="M22.5 10.5a3.5 3.5 0 0 1 3.5 3.5c0 2.6-3.5 6-3.5 6s-3.5-3.4-3.5-6a3.5 3.5 0 0 1 3.5-3.5z" fill="#b8323c"/><circle cx="22.5" cy="14" r="1.3" fill="#fff"/>',
	"m_fab": '<path d="M4 15.5h17c0 2.4 2 3.6 5 3.6v1.4H18.5l-1.5 2.5v3h3.5V28h-12v-2h3.5v-3l-1.5-2.5H6z" fill="$c"/><path d="M6 17.5h12" stroke="#fff" stroke-opacity=".4" stroke-width="1.3"/><path d="M19.5 3.5l5 5-2.5 2.5-5-5z" fill="$c" fill-opacity=".85"/><path d="M19.5 9.5l-6.5 6.5" stroke="$c" stroke-width="2.4" stroke-linecap="round"/><path d="M24 12.5l1.5 1.5M26.5 10l2 .5M27 6.5l1.5-1" stroke="#ffd46a" stroke-width="1.4" stroke-linecap="round"/>',
	"m_pj": '<path d="M16 3.5c5.5 0 9 4 9 9.5 0 3.2-1.2 6-3 7.8V22c3.6 1 6.5 3.4 6.5 7H3.5c0-3.6 2.9-6 6.5-7v-1.2c-1.8-1.8-3-4.6-3-7.8 0-5.5 3.5-9.5 9-9.5z" fill="$c"/><path d="M7.2 11.5L2 8.5l5.6 7.5M24.8 11.5L30 8.5l-5.6 7.5" fill="$c"/><path d="M10 12.5c1.5-4 3.5-5.5 6-5.5s4.5 1.5 6 5.5c-2-1.5-4-2-6-2s-4 .5-6 2z" fill="#000" fill-opacity=".25"/><circle cx="16" cy="25.5" r="1.8" fill="#ffd46a"/>',
	"m_ajustes": '<path d="M13.6 3h4.8l.7 3.4 2.4 1 2.9-2 3.4 3.4-2 2.9 1 2.4 3.2.7v4.8l-3.2.7-1 2.4 2 2.9-3.4 3.4-2.9-2-2.4 1-.7 3.4h-4.8l-.7-3.4-2.4-1-2.9 2-3.4-3.4 2-2.9-1-2.4L2 18.4v-4.8l3.4-.7 1-2.4-2-2.9 3.4-3.4 2.9 2 2.4-1z" fill="$c"/><circle cx="16" cy="16" r="5" fill="#000" fill-opacity=".38"/><circle cx="16" cy="16" r="2.4" fill="$c"/>',
	"m_pets": '<ellipse cx="16" cy="21.5" rx="6.5" ry="5.5" fill="$c"/><ellipse cx="7" cy="13.5" rx="3" ry="3.8" fill="$c"/><ellipse cx="25" cy="13.5" rx="3" ry="3.8" fill="$c"/><ellipse cx="12" cy="7.5" rx="2.8" ry="3.6" fill="$c"/><ellipse cx="20" cy="7.5" rx="2.8" ry="3.6" fill="$c"/><path d="M12.5 20c.8-1.8 2-2.5 3.5-2.5" stroke="#fff" stroke-opacity=".45" stroke-width="1.5" fill="none" stroke-linecap="round"/>',
	"m_build": '<path d="M5 28.5V14l5.5-5.5L16 14v14.5zM16 28.5V10.5l5.5-6 5.5 6v18z" fill="$c"/><path d="M8.5 28.5v-5a2 2 0 0 1 4 0v5M19.5 28.5v-6a2 2 0 0 1 4 0v6" fill="#000" fill-opacity=".35"/><path d="M19.5 14h4M19.5 17.5h4" stroke="#000" stroke-opacity=".3" stroke-width="1.4"/><path d="M21.5 4.5V1.5l3.5 1.2-3.5 1.2" fill="#b8323c"/>',
	"m_coin": '<circle cx="16" cy="16" r="12" fill="$c"/><circle cx="16" cy="16" r="8.5" fill="none" stroke="#000" stroke-opacity=".3" stroke-width="1.5"/><path d="M16 10.5l1.7 3.5 3.8.5-2.8 2.6.7 3.8-3.4-1.8-3.4 1.8.7-3.8-2.8-2.6 3.8-.5z" fill="#000" fill-opacity=".3"/><path d="M8 12c1.2-3 3.6-4.6 6-5" stroke="#fff" stroke-opacity=".5" stroke-width="1.6" fill="none" stroke-linecap="round"/>',
	"rombo_ok": '<path d="M16 5l11 11-11 11L5 16z" fill="$c"/><path d="M11 16.5l3.4 3.4 6.6-7" stroke="#1a2c25" stroke-width="2.4" fill="none" stroke-linecap="round"/>',
}

static var _font: Font = null
static var _font_b: Font = null
static var _tex := {}


## Letra con serifa del sistema (no se distribuye ningún archivo).
static func font(bold: bool = false) -> Font:
	if bold and _font_b != null:
		return _font_b
	if not bold and _font != null:
		return _font
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Segoe UI", "Bahnschrift", "Calibri", "Arial", "sans-serif"])
	f.font_weight = 600 if bold else 400
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	if bold:
		_font_b = f
	else:
		_font = f
	return f


static func ico(shape: String, col: Color, px: int = 48) -> Texture2D:
	var key := "%s|%s|%d" % [shape, col.to_html(false), px]
	if _tex.has(key):
		return _tex[key]
	var body: String = String(ICO.get(shape, ICO.rombo)).replace("$c", "#" + col.to_html(false))
	var svg := "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"32\" height=\"32\" viewBox=\"0 0 32 32\">" + Kit._alpha_hex(body) + "</svg>"
	var img := Image.new()
	var tex: Texture2D = null
	if img.load_svg_from_string(svg, px / 32.0) == OK:
		tex = ImageTexture.create_from_image(img)
	_tex[key] = tex
	return tex


static func icon_rect(shape: String, col: Color, px: int) -> TextureRect:
	var t := TextureRect.new()
	t.texture = ico(shape, col, px * 2)
	t.custom_minimum_size = Vector2(px, px)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


static func label(text: String, size: int, col: Color = TXT, bold: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(bold))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_constant_override("outline_size", 4)
	l.add_theme_color_override("font_outline_color", INK)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Pone la letra del HUD a un Label que ya existe (los de ui_kit que miran las pruebas).
static func restyle(l: Control, size: int = -1, col = null) -> void:
	l.add_theme_font_override("font", font(true))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0)) # el contorno basta: una pasada menos
	if size > 0:
		l.add_theme_font_size_override("font_size", size)
	if col != null:
		l.add_theme_color_override("font_color", col)


## Marco de panel: fondo en degradado azul noche → negro violáceo, filete dorado, segundo filete interior tenue,
## esquinas con escuadra y rombo, un rombo arriba en el centro. title (opcional) dibuja una cabecera separada por
## una línea dorada con rombo a h_title px del borde de arriba.
static func frame(c: Control, h_title: float = 0.0, corner: float = 10.0) -> void:
	if c.has_meta("hud_frame"):
		return
	c.set_meta("hud_frame", true)
	c.draw.connect(_draw_frame.bind(c, h_title, corner))


static func _draw_frame(c: Control, h_title: float, corner: float) -> void:
	var s := c.size
	if s.x < 20.0 or s.y < 16.0:
		return
	var r := minf(corner, minf(s.x, s.y) * 0.3)
	var pts := PackedVector2Array([Vector2(r, 0), Vector2(s.x - r, 0), Vector2(s.x, r), Vector2(s.x, s.y - r),
		Vector2(s.x - r, s.y), Vector2(r, s.y), Vector2(0, s.y - r), Vector2(0, r)])
	var cols := PackedColorArray()
	for p in pts:
		cols.append(BG_TOP.lerp(BG_BOT, p.y / s.y))
	c.draw_polygon(pts, cols)
	# halo jade muy suave arriba
	var glow := PackedVector2Array([Vector2(r, 1), Vector2(s.x - r, 1), Vector2(s.x - r, minf(26.0, s.y * 0.4)), Vector2(r, minf(26.0, s.y * 0.4))])
	c.draw_polygon(glow, PackedColorArray([Color(VIOLET, 0.16), Color(VIOLET, 0.16), Color(VIOLET, 0.0), Color(VIOLET, 0.0)]))
	var outl := pts.duplicate()
	outl.append(pts[0])
	c.draw_polyline(outl, Color(GOLD, 0.85), 1.2, true)
	var k := 4.0
	var inner := PackedVector2Array([Vector2(r + k * 0.4, k), Vector2(s.x - r - k * 0.4, k), Vector2(s.x - k, r + k * 0.4),
		Vector2(s.x - k, s.y - r - k * 0.4), Vector2(s.x - r - k * 0.4, s.y - k), Vector2(r + k * 0.4, s.y - k),
		Vector2(k, s.y - r - k * 0.4), Vector2(k, r + k * 0.4)])
	inner.append(inner[0])
	c.draw_polyline(inner, Color(GOLD, 0.22), 1.0, true)
	# esquinas: rombo dorado sobre la esquina cortada y dos trazos que la abrazan
	for q in [Vector2(r * 0.5, r * 0.5), Vector2(s.x - r * 0.5, r * 0.5), Vector2(s.x - r * 0.5, s.y - r * 0.5), Vector2(r * 0.5, s.y - r * 0.5)]:
		_diamond(c, q, 3.2, GOLD)
	_diamond(c, Vector2(s.x * 0.5, 0), 4.0, GOLD)
	c.draw_line(Vector2(s.x * 0.5 - 22, 0), Vector2(s.x * 0.5 - 7, 0), Color(GOLD, 0.0), 1.0)
	_diamond(c, Vector2(s.x * 0.5, s.y), 3.0, Color(GOLD, 0.8))
	if h_title > 0.0:
		var y := h_title
		var grad := PackedVector2Array([Vector2(10, y), Vector2(s.x * 0.5, y), Vector2(s.x - 10, y)])
		c.draw_polyline_colors(grad, PackedColorArray([Color(GOLD, 0.0), Color(GOLD, 0.75), Color(GOLD, 0.0)]), 1.0, true)
		_diamond(c, Vector2(s.x * 0.5, y), 2.6, GOLD)


static func _diamond(c: CanvasItem, p: Vector2, r: float, col: Color) -> void:
	c.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)]), col)


## Panel con marco: un Control (no Container) del tamaño dado, con el dibujo del marco.
static func panel(sz: Vector2, h_title: float = 0.0) -> Control:
	var p := Control.new()
	p.size = sz
	p.custom_minimum_size = sz
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame(p, h_title)
	return p


## Placa de puntas en ángulo (hora, lugar): fondo oscuro translúcido, filete dorado y un rombo en cada punta.
static func plate(c: Control) -> void:
	if c.has_meta("hud_plate"):
		return
	c.set_meta("hud_plate", true)
	c.draw.connect(func():
		var s := c.size
		if s.x < 30.0:
			return
		var y := s.y * 0.5
		var k := minf(14.0, y)
		var pts := PackedVector2Array([Vector2(k, 0), Vector2(s.x - k, 0), Vector2(s.x, y), Vector2(s.x - k, s.y), Vector2(k, s.y), Vector2(0, y)])
		var cols := PackedColorArray()
		for p in pts:
			cols.append(Color(0.117, 0.202, 0.171, 0.88).lerp(Color(0.049, 0.083, 0.07, 0.92), p.y / s.y))
		c.draw_polygon(pts, cols)
		pts.append(pts[0])
		c.draw_polyline(pts, Color(GOLD, 0.85), 1.2, true)
		_diamond(c, Vector2(0, y), 3.5, GOLD)
		_diamond(c, Vector2(s.x, y), 3.5, GOLD))


static var _glow: Texture2D = null


## Resplandor redondo blanco (se tiñe con modulate): fondo de las casillas de habilidad y de arma.
static func glow_tex() -> Texture2D:
	if _glow != null:
		return _glow
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.3), Color(1, 1, 1, 0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64
	gt.height = 64
	_glow = gt
	return _glow
