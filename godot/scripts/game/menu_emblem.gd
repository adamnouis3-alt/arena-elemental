## Animated procedural emblem for the start menu: "Mundo Elemental" title with the
## six elements orbiting it on a tilted ellipse (pseudo-3D), fading trails and sparkles.
## Pure _draw(), no assets. Drive manually with step(dt) in tests.
extends Control

const TITLE := "Mundo Elemental"
const SUBTITLE := "Arena Elemental"
const GOLD := Color("#e9c46a")
const ELEMENT_NAMES := ["agua", "fuego", "tierra", "aire", "rayo", "hielo"]
const ELEMENT_COLORS := [
	Color("#3a9bff"), Color("#ff6a2b"), Color("#c08a4a"),
	Color("#d6efe9"), Color("#ffe14a"), Color("#8ee8ff"),
]
const MIN_SIZE := Vector2(600, 170)
const ORBIT_SPEED := 0.55  # rad/s
const TRAIL_STEPS := 5
const TRAIL_GAP := 0.07  # rad between trail samples
const SPARKLE_COUNT := 22

var t := 0.0
var min_size := MIN_SIZE # set_compact() shrinks it for the main menu's left column
var title_size := 56
var _sparkles: Array = []  # each: [Vector2 base(0..1), float speed, float phase, float size]


func _init() -> void:
	custom_minimum_size = MIN_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = 7741
	for i in SPARKLE_COUNT:
		_sparkles.append([
			Vector2(rng.randf(), rng.randf()),
			rng.randf_range(0.04, 0.12),
			rng.randf() * TAU,
			rng.randf_range(1.0, 2.4),
		])


## Smaller emblem (main menu column): minimum size and title font size; radii follow the size.
func set_compact(sz: Vector2, title_fs: int) -> void:
	min_size = sz
	title_size = title_fs
	custom_minimum_size = sz
	queue_redraw()


func _process(delta: float) -> void:
	step(delta)


func step(dt: float) -> void:
	t += dt
	queue_redraw()


func _area() -> Vector2:
	return Vector2(maxf(size.x, min_size.x), maxf(size.y, min_size.y))


func _center() -> Vector2:
	var a := _area()
	return Vector2(a.x * 0.5, a.y * 0.56)


func _radii() -> Vector2:
	var a := _area()
	return Vector2(a.x * 0.45, a.y * 0.24)


func _orb_at(angle: float) -> Vector2:
	var r := _radii()
	# Slight tilt so the ring reads as a plane seen from above at an angle.
	var p := Vector2(cos(angle) * r.x, sin(angle) * r.y)
	return _center() + p.rotated(-0.06)


func _angle(i: int) -> float:
	return t * ORBIT_SPEED + float(i) * TAU / 6.0


## Six entries {pos: Vector2, depth: float (-1 back .. +1 front), front: bool, color: Color, name: String}.
func orb_positions() -> Array:
	var out: Array = []
	for i in 6:
		var a := _angle(i)
		var d := sin(a)
		out.append({
			"pos": _orb_at(a), "depth": d, "front": d >= 0.0,
			"color": ELEMENT_COLORS[i], "name": ELEMENT_NAMES[i],
		})
	return out


func _draw() -> void:
	var c := _center()
	var r := _radii()
	# Back halo behind the title.
	var pulse := 0.5 + 0.5 * sin(t * 2.2)
	draw_circle(c, r.y * 2.3, Color(GOLD, 0.05 + 0.03 * pulse))
	draw_circle(c, r.y * 1.4, Color(GOLD, 0.06 + 0.04 * pulse))
	# Faint orbit ring (back half then front half is overkill; one polyline is fine).
	var ring := PackedVector2Array()
	for k in 33:
		ring.append(_orb_at(TAU * float(k) / 32.0))
	draw_polyline(ring, Color(GOLD, 0.16), 1.5, true)

	_draw_sparkles()
	var orbs := orb_positions()
	for i in 6:
		if not bool(orbs[i]["front"]):
			_draw_orb(i)
	_draw_title()
	for i in 6:
		if bool(orbs[i]["front"]):
			_draw_orb(i)


func _draw_orb(i: int) -> void:
	var col: Color = ELEMENT_COLORS[i]
	var a := _angle(i)
	var depth := sin(a)  # -1 back .. +1 front
	var k := 0.6 + 0.4 * (depth + 1.0) * 0.5  # scale 0.6..1.0
	var dim := 0.45 + 0.55 * (depth + 1.0) * 0.5
	var rad := 9.0 * k
	# Fading trail behind the orb (along the orbit, older samples smaller/fainter).
	for s in range(TRAIL_STEPS, 0, -1):
		var ta := a - float(s) * TRAIL_GAP
		var f := 1.0 - float(s) / float(TRAIL_STEPS + 1)
		draw_circle(_orb_at(ta), rad * (0.35 + 0.5 * f), Color(col, 0.28 * f * dim))
	var p := _orb_at(a)
	var flick := 0.85 + 0.15 * sin(t * 6.0 + float(i) * 1.7)
	draw_circle(p, rad * 2.4 * flick, Color(col, 0.12 * dim))
	draw_circle(p, rad * 1.5, Color(col, 0.35 * dim))
	draw_circle(p, rad, Color(col.lerp(Color.WHITE, 0.15), dim))
	draw_circle(p + Vector2(-rad, -rad) * 0.3, rad * 0.38, Color(1, 1, 1, 0.75 * dim))


func _draw_title() -> void:
	var font := ThemeDB.fallback_font
	var a := _area()
	var c := _center()
	var fs := title_size
	var sub_fs := maxi(12, int(round(title_size * 18.0 / 56.0)))
	var pulse := 0.5 + 0.5 * sin(t * 2.2)
	var base := Vector2(0, c.y + fs * 0.33)
	var w := a.x
	# Glow: wide soft outlines, pulsing.
	draw_string_outline(font, base, TITLE, HORIZONTAL_ALIGNMENT_CENTER, w, fs, 14,
		Color(GOLD, 0.06 + 0.06 * pulse))
	draw_string_outline(font, base, TITLE, HORIZONTAL_ALIGNMENT_CENTER, w, fs, 7,
		Color(GOLD, 0.14 + 0.10 * pulse))
	# Dark rim + drop shadow for legibility.
	draw_string_outline(font, base + Vector2(0, 3), TITLE, HORIZONTAL_ALIGNMENT_CENTER, w, fs, 3,
		Color(0.08, 0.04, 0.0, 0.7))
	draw_string_outline(font, base, TITLE, HORIZONTAL_ALIGNMENT_CENTER, w, fs, 3,
		Color(0.25, 0.14, 0.03, 0.95))
	# Fake bold: two offset fills.
	draw_string(font, base + Vector2(1, 0), TITLE, HORIZONTAL_ALIGNMENT_CENTER, w, fs, GOLD.darkened(0.12))
	draw_string(font, base, TITLE, HORIZONTAL_ALIGNMENT_CENTER, w, fs, GOLD.lerp(Color(1, 0.97, 0.85), 0.15 * pulse))
	# Subtitle above, tracked out, softly breathing.
	var sub_base := Vector2(0, c.y - fs * 0.62)
	draw_string(font, sub_base, SUBTITLE.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, w, sub_fs,
		Color(0.84, 0.94, 0.92, 0.65 + 0.25 * pulse))


func _draw_sparkles() -> void:
	var a := _area()
	for sp in _sparkles:
		var b: Vector2 = sp[0]
		var spd: float = sp[1]
		var ph: float = sp[2]
		var sz: float = sp[3]
		var y := fposmod(b.y - t * spd, 1.0)
		var x := b.x + 0.015 * sin(t * 1.3 + ph)
		var tw := 0.5 + 0.5 * sin(t * 3.0 + ph)
		# Fade in/out near the vertical edges.
		var edge := minf(y, 1.0 - y) * 5.0
		var alpha := clampf(edge, 0.0, 1.0) * (0.25 + 0.6 * tw)
		draw_circle(Vector2(x * a.x, y * a.y), sz * (0.7 + 0.5 * tw), Color(1.0, 0.92, 0.7, alpha))
