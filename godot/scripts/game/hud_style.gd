## Estilo «crónica» de la interfaz (inventario, HUD, menú radial): cuero oscuro, pergamino, oro viejo y luz de luna
## para lo mágico. Letra con serifa del sistema (Cinzel / Palatino / Book Antiqua / Noto Serif…, sin archivos nuevos),
## iconos SVG propios (elementos, salud, maná… y la familia de menú «m_*», grabada a línea) rasterizados aquí, y marcos
## con doble filete, filigrana en las esquinas y estrella élfica arriba. Solo dibujo: no guarda estado de partida.
extends RefCounted

const Kit := preload("res://scripts/game/ui_kit.gd")

const GOLD := Color("#e2bd70")
const GOLD_SOFT := Color(0.886, 0.741, 0.439, 0.55)
const BRONZE := Color("#8e6c3c") # filete exterior y remates
const BG_TOP := Color(0.152, 0.114, 0.076, 0.96) # cuero: casi opaco, el mundo de detrás no estorba al leer
const BG_BOT := Color(0.062, 0.046, 0.03, 0.98)
const INK := Color(0.055, 0.04, 0.025, 0.92)
const TXT := Color("#efe4c9") # pergamino
const DIM := Color("#ab9c7f")
const VIOLET := Color("#9cc8e2") # luz de luna (antes violeta y jade; el nombre se conserva)

const ICO := {
	"fuego": '<path d="M16 2c1.5 6 9 9 9 17a9 9 0 0 1-18 0c0-5 3-7.5 4-11.5 1 3 2.2 4.4 3.2 5.3C15.6 9 16.4 6 16 2z" fill="$c"/><path d="M16 14c2.2 3 4.2 5 4.2 8.2a4.2 4.2 0 0 1-8.4 0c0-3 2.1-5.1 4.2-8.2z" fill="#ffe6a0"/>',
	"rayo": '<path d="M19 2L6.5 18.5h7.5L11 30l14.5-18H17.5z" fill="$c"/><path d="M19 2l-5 11" stroke="#fff8" stroke-width="1.2"/>',
	"hielo": '<g stroke="$c" stroke-width="2.4" stroke-linecap="round" fill="none"><path d="M16 2.5v27M4.3 9.2l23.4 13.6M4.3 22.8l23.4-13.6"/><path d="M12 5.5l4 3.5 4-3.5M12 26.5l4-3.5 4 3.5M5.3 14l5.2-1-1.7-5M26.7 18l-5.2 1 1.7 5M5.3 18l5.2 1-1.7 5M26.7 14l-5.2-1 1.7-5"/></g><circle cx="16" cy="16" r="2.4" fill="#fff"/>',
	"veneno": '<path d="M16 3.5C9.4 3.5 5 8 5 14c0 3.6 1.6 6.2 4 7.7V27h14v-5.3c2.4-1.5 4-4.1 4-7.7C27 8 22.6 3.5 16 3.5z" fill="$c"/><circle cx="11.4" cy="14.6" r="3.1" fill="#1b140c"/><circle cx="20.6" cy="14.6" r="3.1" fill="#1b140c"/><path d="M16 17.6l-1.8 3.4h3.6z" fill="#1b140c"/><path d="M12.2 23.5v3.5M16 23.5v3.5M19.8 23.5v3.5" stroke="#1b140c" stroke-width="1.5"/>',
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
	"mision": '<path d="M16 2.5l13.5 13.5L16 29.5 2.5 16z" fill="#2a1f13" stroke="$c" stroke-width="2"/><path d="M16 9v8.5" stroke="$c" stroke-width="3" stroke-linecap="round"/><circle cx="16" cy="22.2" r="1.9" fill="$c"/>',
	"rombo_g": '<path d="M16 2.5l13.5 13.5L16 29.5 2.5 16z" fill="#21180e" stroke="$c" stroke-width="2.2"/><path d="M16 8.5l7.5 7.5-7.5 7.5-7.5-7.5z" fill="$c"/><path d="M16 8.5l7.5 7.5H8.5z" fill="#fff" fill-opacity=".35"/>',
	"rombo": '<path d="M16 5l11 11-11 11L5 16z" fill="none" stroke="$c" stroke-width="2.4"/>',
	# ---- menú (pestañas del inventario y anillo radial): una sola familia, rellenas con un toque de luz ----
	"m_bag": '<path d="M11.5 9.5h9l-1.7 2.7c4.7 2 7.2 5.9 7.2 10.3 0 4-3.1 6.5-10 6.5s-10-2.5-10-6.5c0-4.4 2.5-8.3 7.2-10.3z" fill="$c" fill-opacity=".2" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/><path d="M12.8 12.2h6.4" fill="none" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/><path d="M13 9.5c-1.2-2.6.1-5 3-5s4.2 2.4 3 5" fill="none" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.5"/><path d="M16 16.6l2.6 3.6-2.6 3.6-2.6-3.6z" fill="$c"/>',
	"m_equipo": '<path d="M16 3.5l10 3.4v7.5c0 6.5-4.1 11.2-10 14.1-5.9-2.9-10-7.6-10-14.1V6.9z" fill="$c" fill-opacity=".2" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/><path d="M16 8.6l1.7 5.4 5.4 1.7-5.4 1.7-1.7 5.4-1.7-5.4-5.4-1.7 5.4-1.7z" fill="$c"/>',
	"m_hab": '<path d="M16 28V9.5M16 19.5c-1.2-3.4-4-5-7.3-5.6M16 19.5c1.2-3.4 4-5 7.3-5.6M16 23c-2-1.6-4.7-1.9-7.2-1M16 23c2-1.6 4.7-1.9 7.2-1M11.5 28h9" fill="none" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/><circle cx="16" cy="6.6" r="2.3" fill="$c"/><circle cx="8" cy="13.4" r="1.9" fill="$c"/><circle cx="24" cy="13.4" r="1.9" fill="$c"/><circle cx="7.2" cy="21.6" r="1.5" fill="$c"/><circle cx="24.8" cy="21.6" r="1.5" fill="$c"/>',
	"m_mision": '<path d="M8.5 7.5h15v16.5h-15z" fill="$c" fill-opacity=".2" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/><rect x="6" y="4.5" width="20" height="4" rx="2" fill="$c" fill-opacity=".2" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/><rect x="6" y="23" width="20" height="4" rx="2" fill="$c" fill-opacity=".2" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/><path d="M11.5 12.5h9M11.5 15.8h9M11.5 19h5" fill="none" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.5"/><circle cx="21" cy="20.2" r="2.6" fill="$c"/>',
	"m_mapa": '<path d="M4.5 8l7-2.6 9 2.6 7-2.6v18.6l-7 2.6-9-2.6-7 2.6z" fill="$c" fill-opacity=".2" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/><path d="M11.5 5.4V24M20.5 8v18.6" fill="none" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.2" stroke-opacity=".6"/><path d="M7.5 20c2-1.2 3.3-4 6-4s3.4 2.6 6.4 1.2" fill="none" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.5" stroke-dasharray=".2 2.8"/><path d="M21.6 10.6l3.4 3.4M25 10.6l-3.4 3.4" fill="none" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" stroke-width="2"/>',
	"m_fab": '<path d="M4.5 13.5h17.5c0 2.8-2.3 4.5-5.3 4.9v2.6l3.1 3.5H8.6l3.1-3.5v-2.6C8.4 18 5.9 16.8 4.5 13.5z" fill="$c" fill-opacity=".2" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/><path d="M22 13.5h4.5c-.7 1.7-2.1 2.6-4.3 2.6" fill="none" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.6"/><path d="M9.5 10.5l8-7" fill="none" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" stroke-width="2"/><path d="M14.6 2.6l4.6 4.8 1.9-1.8-4.6-4.8z" fill="$c" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.3"/>',
	"m_pj": '<path d="M16 3.5c-4.6 0-7.2 3.8-7.2 8.4 0 2.4.8 4.4 2 5.8-3.9 1.6-6.1 4.6-6.6 9.8h23.6c-.5-5.2-2.7-8.2-6.6-9.8 1.2-1.4 2-3.4 2-5.8 0-4.6-2.6-8.4-7.2-8.4z" fill="$c" fill-opacity=".2" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/><path d="M12.2 13.4c.9 2.8 2.1 4 3.8 4s2.9-1.2 3.8-4" fill="none" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.5"/><path d="M16 21.5v5.5" fill="none" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.4" stroke-opacity=".7"/>',
	"m_ajustes": '<circle cx="16" cy="16" r="7.4" fill="$c" fill-opacity=".2" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/><circle cx="16" cy="16" r="2.8" fill="none" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.6"/><path d="M16 3.6v4.2M16 24.2v4.2M3.6 16h4.2M24.2 16h4.2M7.2 7.2l3 3M21.8 21.8l3 3M7.2 24.8l3-3M21.8 10.2l3-3" fill="none" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" stroke-width="2.6"/>',
	"m_pets": '<path d="M16 16.5c-3.6 0-6.6 3.6-6.6 7.2 0 2.4 1.8 3.8 3.6 3.8 1.2 0 2-.6 3-.6s1.8.6 3 .6c1.8 0 3.6-1.4 3.6-3.8 0-3.6-3-7.2-6.6-7.2z" fill="$c" fill-opacity=".2" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/><ellipse cx="7.8" cy="14.6" rx="2.2" ry="2.8" fill="$c" fill-opacity=".2" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.6"/><ellipse cx="12.6" cy="8.6" rx="2.2" ry="2.9" fill="$c" fill-opacity=".2" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.6"/><ellipse cx="19.4" cy="8.6" rx="2.2" ry="2.9" fill="$c" fill-opacity=".2" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.6"/><ellipse cx="24.2" cy="14.6" rx="2.2" ry="2.8" fill="$c" fill-opacity=".2" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.6"/>',
	"m_build": '<path d="M9 28V12.5h14V28z" fill="$c" fill-opacity=".2" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/><path d="M7 12.5V6h3.6v3h3.6V6h3.6v3h3.6V6H25v6.5z" fill="$c" fill-opacity=".2" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.7"/><path d="M13.5 28v-4.6a2.5 2.5 0 0 1 5 0V28M16 15.2v3.2M4.5 28h23" fill="none" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.7"/>',
	"m_coin": '<ellipse cx="16" cy="9" rx="9" ry="3.5" fill="$c" fill-opacity=".2" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/><path d="M7 9v5c0 1.9 4 3.5 9 3.5s9-1.6 9-3.5V9M7 14v5c0 1.9 4 3.5 9 3.5s9-1.6 9-3.5v-5M7 19v4c0 1.9 4 3.5 9 3.5s9-1.6 9-3.5v-4" fill="none" stroke="$c" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>',
	"rombo_ok": '<path d="M16 5l11 11-11 11L5 16z" fill="$c"/><path d="M11 16.5l3.4 3.4 6.6-7" stroke="#2a1f13" stroke-width="2.4" fill="none" stroke-linecap="round"/>',
}

static var _font: Font = null
static var _font_b: Font = null
static var _tex := {}


## Letra con serifa del sistema (no se distribuye ningún archivo): cuerpo legible y, para títulos, una mayúscula
## romana (Cinzel / Trajan si están) con algo de espacio entre letras.
static var _title: Font = null


static func font(bold: bool = false) -> Font:
	if bold and _font_b != null:
		return _font_b
	if not bold and _font != null:
		return _font
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Palatino Linotype", "Book Antiqua", "Palatino", "Noto Serif", "Georgia", "DejaVu Serif", "Liberation Serif", "serif"])
	f.font_weight = 600 if bold else 400
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	if bold:
		_font_b = f
	else:
		_font = f
	return f


static func title_font() -> Font:
	if _title == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Cinzel", "Trajan Pro", "Noto Serif Display", "Palatino Linotype", "Book Antiqua", "Georgia", "serif"])
		f.font_weight = 600
		f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		var v := FontVariation.new()
		v.base_font = f
		v.spacing_glyph = 1
		_title = v
	return _title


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


## Marco de panel «crónica»: cuero en degradado con luz de vela arriba, filete de bronce, segundo filete dorado
## interior, filigrana en cada esquina (escuadra, voluta, hoja y rombo) y estrella élfica arriba en el centro.
## h_title (opcional) dibuja bajo la cabecera un filete con remate a h_title px del borde de arriba.
static func frame(c: Control, h_title: float = 0.0, corner: float = 10.0) -> void:
	if c.has_meta("hud_frame"):
		return
	c.set_meta("hud_frame", true)
	c.draw.connect(_draw_frame.bind(c, h_title, corner))


static func _draw_frame(c: Control, h_title: float, corner: float) -> void:
	ornate_rect(c, Rect2(Vector2.ZERO, c.size), h_title, corner)


## El marco entero dentro de un rectángulo de cualquier lienzo (también lo usan las tarjetas del HUD). a = opacidad.
static func ornate_rect(c: CanvasItem, rc: Rect2, h_title: float = 0.0, corner: float = 10.0, a: float = 1.0, crest: bool = true, bg_top: Color = BG_TOP, bg_bot: Color = BG_BOT) -> void:
	var s := rc.size
	if s.x < 20.0 or s.y < 16.0:
		return
	var o := rc.position
	var r := minf(corner * 0.6, minf(s.x, s.y) * 0.2) # esquina cortada pequeña: el adorno la viste
	var pts := PackedVector2Array([Vector2(r, 0), Vector2(s.x - r, 0), Vector2(s.x, r), Vector2(s.x, s.y - r),
		Vector2(s.x - r, s.y), Vector2(r, s.y), Vector2(0, s.y - r), Vector2(0, r)])
	var cols := PackedColorArray()
	for i in pts.size():
		pts[i] += o
		var cc := bg_top.lerp(bg_bot, (pts[i].y - o.y) / s.y)
		cols.append(Color(cc, cc.a * a))
	c.draw_polygon(pts, cols)
	# luz de vela: un poco de oro arriba que se apaga hacia abajo
	var gh := minf(60.0, s.y * 0.35)
	c.draw_polygon(PackedVector2Array([o + Vector2(r, 1), o + Vector2(s.x - r, 1), o + Vector2(s.x - r, gh), o + Vector2(r, gh)]),
		PackedColorArray([Color(GOLD, 0.075 * a), Color(GOLD, 0.075 * a), Color(GOLD, 0.0), Color(GOLD, 0.0)]))
	var outl := pts.duplicate()
	outl.append(pts[0])
	c.draw_polyline(outl, Color(0, 0, 0, 0.55 * a), 3.4, true) # sombra del canto
	c.draw_polyline(outl, Color(BRONZE, 0.95 * a), 1.8, true)
	var k := 5.0
	var ir := Rect2(o + Vector2(k, k), s - Vector2(k, k) * 2.0)
	c.draw_rect(ir, Color(GOLD, 0.32 * a), false, 1.0)
	var L := clampf(minf(s.x, s.y) * 0.075, 10.0, 34.0)
	corner_orn(c, o + Vector2(0, 0), 1.0, 1.0, L, a)
	corner_orn(c, o + Vector2(s.x, 0), -1.0, 1.0, L, a)
	corner_orn(c, o + Vector2(s.x, s.y), -1.0, -1.0, L, a)
	corner_orn(c, o + Vector2(0, s.y), 1.0, -1.0, L, a)
	if crest and s.x > 600.0: # cresta: rombo alargado de cuero con filete de oro, estrella élfica y hojas a los lados
		var cx := o.x + s.x * 0.5
		var tw := minf(150.0, s.x * 0.22)
		rule(c, Vector2(cx - tw, o.y), Vector2(cx + tw, o.y), Color(GOLD, a), false, 2.0)
		for sg in [-1.0, 1.0]:
			var l0 := Vector2(cx + sg * 20.0, o.y)
			var l1 := Vector2(cx + sg * 40.0, o.y)
			c.draw_colored_polygon(PackedVector2Array([l0, (l0 + l1) * 0.5 + Vector2(0, -3.4), l1, (l0 + l1) * 0.5 + Vector2(0, 3.4)]), Color(GOLD, 0.9 * a))
			c.draw_circle(Vector2(cx + sg * 46.0, o.y), 1.8, Color(GOLD, 0.9 * a))
		var lz := PackedVector2Array([Vector2(cx - 18, o.y), Vector2(cx, o.y - 11), Vector2(cx + 18, o.y), Vector2(cx, o.y + 11)])
		c.draw_colored_polygon(lz, Color(0.07, 0.05, 0.03, a))
		var lzo := lz.duplicate()
		lzo.append(lz[0])
		c.draw_polyline(lzo, Color(GOLD, a), 1.6, true)
		star(c, Vector2(cx, o.y), 7.5, Color(GOLD, a))
		c.draw_circle(Vector2(cx, o.y), 1.8, Color(0.07, 0.05, 0.03, a))
		diamond(c, Vector2(cx, o.y + s.y), 4.0, Color(GOLD, 0.85 * a))
	if h_title > 0.0:
		rule(c, o + Vector2(14, h_title), o + Vector2(s.x - 14, h_title), Color(GOLD, 0.8 * a), true)


## Filigrana de esquina: escuadra doble dentro del marco, voluta al final de cada brazo, hoja en la diagonal y rombo.
## q = esquina exterior; sx, sy = hacia dentro (+1/-1).
static func corner_orn(c: CanvasItem, q: Vector2, sx: float, sy: float, L: float, a: float = 1.0) -> void:
	var g := Color(GOLD, 0.95 * a)
	var d := Vector2(sx, sy)
	var p0 := q + d * 8.0
	c.draw_polyline(PackedVector2Array([p0 + Vector2(0, sy * L), p0, p0 + Vector2(sx * L, 0)]), g, 1.7, true)
	c.draw_polyline(PackedVector2Array([p0 + Vector2(sx * 4.0, sy * L * 0.62), p0 + d * 4.0, p0 + Vector2(sx * L * 0.62, sy * 4.0)]), Color(g, 0.55 * a), 1.0, true)
	# volutas: aro que se enrosca hacia dentro al final de cada brazo, con un punto en el centro
	var vr := clampf(L * 0.13, 2.6, 4.2)
	var e1 := p0 + Vector2(sx * L, 0)
	var e2 := p0 + Vector2(0, sy * L)
	var c1 := e1 + Vector2(0, sy * vr)
	var s1 := (e1 - c1).angle()
	c.draw_arc(c1, vr, s1, s1 + PI * 1.5 * sx * sy, 10, g, 1.4, true)
	c.draw_circle(c1, 1.1, g)
	var c2 := e2 + Vector2(sx * vr, 0)
	var s2 := (e2 - c2).angle()
	c.draw_arc(c2, vr, s2, s2 - PI * 1.5 * sx * sy, 10, g, 1.4, true)
	c.draw_circle(c2, 1.1, g)
	# hoja en la diagonal y dos hojitas a sus lados
	var h0 := p0 + d * 4.0
	var h1 := p0 + d * (8.0 + L * 0.32)
	var n := Vector2(-sy, sx).normalized() * 3.0
	c.draw_colored_polygon(PackedVector2Array([h0, (h0 + h1) * 0.5 + n, h1, (h0 + h1) * 0.5 - n]), Color(g, 0.85 * a))
	for t in [Vector2(sx, 0), Vector2(0, sy)]:
		var b0: Vector2 = p0 + d * 4.0 + t * 3.0
		var b1: Vector2 = b0 + (d + t).normalized() * L * 0.24
		var bn := Vector2(-(b1 - b0).y, (b1 - b0).x).normalized() * 1.8
		c.draw_colored_polygon(PackedVector2Array([b0, (b0 + b1) * 0.5 + bn, b1, (b0 + b1) * 0.5 - bn]), Color(g, 0.6 * a))
	diamond(c, p0, 3.6, g)
	c.draw_circle(p0, 1.2, Color(0.07, 0.05, 0.03, a))


## Estrella de n puntas (la élfica es de 8): radio exterior r, interior r * inner.
static func star(c: CanvasItem, p: Vector2, r: float, col: Color, n: int = 8, inner: float = 0.42) -> void:
	var pts := PackedVector2Array()
	for i in n * 2:
		var ang := -PI / 2.0 + i * PI / n
		pts.append(p + Vector2(cos(ang), sin(ang)) * (r if i % 2 == 0 else r * inner))
	c.draw_colored_polygon(pts, col)


## Filete que se afina en los extremos (cabeceras, separadores); con mid, estrella y dos hojas en el centro.
static func rule(c: CanvasItem, p0: Vector2, p1: Vector2, col: Color, mid: bool = true, w: float = 1.2) -> void:
	var m := (p0 + p1) * 0.5
	c.draw_polyline_colors(PackedVector2Array([p0, m, p1]), PackedColorArray([Color(col, 0.0), col, Color(col, 0.0)]), w, true)
	if mid:
		var dx := (p1 - p0).normalized()
		for sgn in [-1.0, 1.0]:
			var a0: Vector2 = m + dx * sgn * 6.0
			var a1: Vector2 = m + dx * sgn * 18.0
			var nn := Vector2(-dx.y, dx.x) * 2.2
			c.draw_colored_polygon(PackedVector2Array([a0, (a0 + a1) * 0.5 + nn, a1, (a0 + a1) * 0.5 - nn]), Color(col, col.a * 0.85))
		star(c, m, 5.0, col, 8, 0.4)


static func diamond(c: CanvasItem, p: Vector2, r: float, col: Color) -> void:
	_diamond(c, p, r, col)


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
			cols.append(Color(0.192, 0.142, 0.085, 0.88).lerp(Color(0.079, 0.059, 0.036, 0.92), p.y / s.y))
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
