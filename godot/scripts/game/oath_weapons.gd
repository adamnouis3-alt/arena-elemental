## Weapon models ported from the user's own game Oathless (scripts/presentation/weapon_models.gd): swords
## with fullered blades, wheel pommels and leather grips, a greatsword with ricasso and parrying hooks, a
## bearded war axe, a flanged mace, a leaf-bladed spear, a poleaxe, a rondel dagger, a falchion, a war
## hammer, a halberd, a glaive and a morning star, plus a curved single-edged sabre for the katanas (built
## from the same pieces). Every model is ONE MeshInstance3D (named "Blade") under a Node3D; meshes and
## materials are cached and shared by every copy (oath_kit.gd).
##
## Convention (same as hero_model.gd w_mesh and mob_models.gd weapon groups): the origin is the centre of
## the main hand's grip, the weapon points along +Y, edges / axe bit towards ±X, flats of a blade ±Z.
##
## Game weapons (Ref WPN, by type `t` with this game's lengths so the attack poses still line up):
##   daga → Dagger .28 · katana → Sabre .72 · espada → Arming sword .70 · mandoble → Greatsword 1.02
##   hacha → War axe 1.13 (head at y .62 like the old double axe) · lanza → Spear 1.22 (tip at y 1.24).
## Weapons with WPN.glow (Katana carmesí, Hacha de escarcha, Mandoble del vacío) get a dark emissive blade
## of their glow colour. `enabled = false` makes every caller fall back to its old mesh.
extends RefCounted

const OK := preload("res://scripts/game/oath_kit.gd")

## false: callers keep their old meshes (tests of the reference geometry, fallback)
static var enabled := true

const BLADE := Color(0.8, 0.79, 0.76)
const IRON := Color(0.5, 0.51, 0.53)
const WOOD := Color(0.4, 0.29, 0.18)
const LEATHER := Color(0.26, 0.15, 0.08)
const BRASS := Color(0.78, 0.62, 0.3)
const ASH := Color(0.72, 0.6, 0.42)
const HALBERD_BUTT := -0.55
const GLAIVE_BUTT := -0.5
const FALCHION_BACK := -0.014
const GLAIVE_BACK := -0.016
const SABRE_BACK := -0.012

## Every model name build() knows.
const MODELS := ["Dagger", "Sabre", "Arming sword", "Longsword", "Greatsword", "Falchion", "War axe", "Mace",
	"Spear", "Poleaxe", "War hammer", "Halberd", "Glaive", "Morning star"]
## WPN type → [model, length]
const BY_TYPE := {
	"daga": ["Dagger", 0.28], "katana": ["Sabre", 0.72], "espada": ["Arming sword", 0.7],
	"mandoble": ["Greatsword", 1.02], "hacha": ["War axe", 1.13], "lanza": ["Spear", 1.22],
}

## Set while a mesh is being built: glow colour of the blade (a == 0: plain steel) and the greatsword grip.
static var _glow := Color(0, 0, 0, 0)
static var _gs_grip := 0.32


## [model, length] for a WPN id ("katana", "carmesi"...), or [] (fists, staffs, unknown ids).
static func model_for(id: String) -> Array:
	var W: Dictionary = load("res://scripts/data/ref_data.gd").wpn(id)
	if W.is_empty():
		return []
	return BY_TYPE.get(String(W.get("t", "")), [])


## Model for a player weapon id, with its WPN glow; null when there is none (or `enabled` is off).
static func build_for(id: String) -> Node3D:
	if not enabled:
		return null
	var mm := model_for(id)
	if mm.is_empty():
		return null
	var W: Dictionary = load("res://scripts/data/ref_data.gd").wpn(id)
	var glow: String = String(W.get("glow", ""))
	return build(mm[0], mm[1], Color(glow) if glow != "" else Color(0, 0, 0, 0))


## A model by name, `length` metres of blade / shaft, `glow` (alpha 0 = none). Null if unknown or disabled.
static func build(model: String, length: float, glow := Color(0, 0, 0, 0), grip := -1.0) -> Node3D:
	if not enabled or not model in MODELS:
		return null
	var root := Node3D.new()
	root.name = "Oath_" + model.replace(" ", "_")
	root.rotation_order = EULER_ORDER_XYZ
	root.set_meta("oath", model)
	var key := "oathw/%s/%.3f/%s/%.3f" % [model, length, glow.to_html() if glow.a > 0 else "-", grip]
	var mi := MeshInstance3D.new()
	mi.name = "Blade"
	mi.mesh = OK.shared(key, func() -> Mesh: return mesh(model, length, glow, grip))
	root.add_child(mi)
	return root


static func mesh(model: String, length: float, glow := Color(0, 0, 0, 0), grip := -1.0) -> Mesh:
	_glow = glow
	var kit := OK.Kit.new()
	match model:
		"Dagger":
			_dagger(kit, length, false)
		"Sabre":
			_sabre(kit, length, grip if grip > 0 else 0.22)
		"Arming sword":
			_sword(kit, length, grip if grip > 0 else 0.16, 0.026, 0.11, false)
		"Longsword":
			_sword(kit, length, grip if grip > 0 else 0.23, 0.026, 0.135, false)
		"Greatsword":
			_gs_grip = grip if grip > 0 else 0.26
			_greatsword(kit, length, false)
		"Falchion":
			_falchion(kit, length, false)
		"War axe":
			_axe(kit, length)
		"Mace":
			_mace(kit, length)
		"Poleaxe":
			_poleaxe(kit, length)
		"War hammer":
			_war_hammer(kit, length)
		"Halberd":
			_halberd(kit, length)
		"Glaive":
			_glaive(kit, length)
		"Morning star":
			_morning_star(kit, length)
		_:
			_spear(kit, length)
	_glow = Color(0, 0, 0, 0)
	return kit.commit()


static func _blade_steel() -> Material:
	if _glow.a > 0:
		var g := _glow
		return OK.shared("oathw/glow/" + g.to_html(), func() -> Material:
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.23, 0.21, 0.25).lerp(g, 0.18)
			m.metallic = 0.9
			m.roughness = 0.25
			m.emission_enabled = true
			m.emission = g
			m.emission_energy_multiplier = 0.85
			return m)
	return OK.surface(BLADE, 0.4, 0.45)


static func _iron() -> Material:
	if _glow.a > 0: # the enchanted blades keep their gold fittings
		return OK.surface(Color(0.72, 0.56, 0.24), 0.3, 0.9)
	return OK.surface(IRON, 0.42, 0.85)


static func _wood() -> Material:
	return OK.surface(WOOD, 0.8, 0.0, "wood", 4.0)


static func _grip() -> Material:
	return OK.surface(LEATHER, 0.75, 0.0, "leather", 18.0)


## A curved single-edged sabre (katana): long grip, small round guard, a narrow blade whose back curves
## gently towards -X and the edge (+X) sweeps to the point. Not in Oathless; built from its pieces.
static func _sabre(kit: OK.Kit, length: float, grip: float) -> void:
	var base := 0.06
	kit.use(_blade_steel())
	var rings: Array = []
	var n := 9
	for i in n + 1:
		var t := float(i) / n
		var y := base + length * t
		var curve := -0.05 * t * t # the whole blade bends back
		var w := lerpf(0.034, 0.026, t)
		if t > 0.86:
			w = lerpf(0.026, 0.0, (t - 0.86) / 0.14)
		var th := lerpf(0.006, 0.004, t) if t < 1.0 else 0.0
		var ring := _edge_ring(y, w, th, SABRE_BACK + curve)
		rings.append(ring)
	kit.loft(_single_edged(), rings, true, true)
	# habaki and round guard
	kit.use(_iron())
	kit.loft(OK.circle(16), [[base - 0.014, 0.0, 0.0], [base - 0.013, 0.042, 0.036], [base - 0.003, 0.042, 0.036],
			[base - 0.002, 0.0, 0.0]])
	kit.box(Vector3(0.036, 0.024, 0.014), Vector3(-0.004, base + 0.01, 0.0))
	# long wrapped grip and a cap
	kit.use(_grip())
	kit.loft(OK.squircle(10, 2.4), [[-grip, 0.015, 0.012], [-grip * 0.5, 0.017, 0.013], [base - 0.014, 0.016, 0.013],
			[base - 0.013, 0.0, 0.0]])
	kit.use(_iron())
	kit.loft(OK.circle(10), [[-grip - 0.014, 0.0, 0.0], [-grip - 0.012, 0.015, 0.012], [-grip + 0.004, 0.016, 0.013],
			[-grip + 0.005, 0.0, 0.0]])


## A blade's cross-section: flat with bevelled edges and a fuller down the
## middle of each flat. Its partner, `_lens()`, has no fuller; blending
## between them closes the fuller off towards the point.
static func _fullered() -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(1.0, 0.0), Vector2(0.55, 0.85), Vector2(0.3, 0.85), Vector2(0.14, 0.35),
		Vector2(-0.14, 0.35), Vector2(-0.3, 0.85), Vector2(-0.55, 0.85), Vector2(-1.0, 0.0),
		Vector2(-0.55, -0.85), Vector2(-0.3, -0.85), Vector2(-0.14, -0.35), Vector2(0.14, -0.35),
		Vector2(0.3, -0.85), Vector2(0.55, -0.85),
	])


static func _lens() -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(1.0, 0.0), Vector2(0.55, 0.55), Vector2(0.3, 0.8), Vector2(0.12, 0.95),
		Vector2(-0.12, 0.95), Vector2(-0.3, 0.8), Vector2(-0.55, 0.55), Vector2(-1.0, 0.0),
		Vector2(-0.55, -0.55), Vector2(-0.3, -0.8), Vector2(-0.12, -0.95), Vector2(0.12, -0.95),
		Vector2(0.3, -0.8), Vector2(0.55, -0.55),
	])


## A sword: wheel pommel, leather grip `grip` long, a gently curved cross,
## and a tapering blade `length` long that is `width` wide at the hilt
## (half-widths throughout).
static func _sword(kit: OK.Kit, length: float, grip: float, width: float, cross: float, sheathed: bool) -> void:
	var base := 0.07
	if sheathed:
		_scabbard(kit, base, length, width)
	else:
		kit.use(_blade_steel())
		kit.loft(_fullered(), [
			[base, width, 0.006, 0.0, 0.0, 0.0], [base + length * 0.55, width * 0.8, 0.0055, 0.0, 0.0, 0.15],
			[base + length * 0.72, width * 0.68, 0.005, 0.0, 0.0, 1.0], [base + length * 0.9, width * 0.4, 0.004, 0.0, 0.0, 1.0],
			[base + length, 0.0, 0.0, 0.0, 0.0, 1.0],
		], true, true, _lens())
	_hilt(kit, base, grip, cross)


## A sword's hilt below a blade starting at `base`: a cross `cross` wide
## each side, curving slightly towards the blade, a leather grip and a wheel
## pommel.
static func _hilt(kit: OK.Kit, base: float, grip: float, cross: float) -> void:
	# The cross, curving slightly towards the blade, with knobbed ends.
	kit.use(_iron())
	var path := PackedVector3Array()
	var radii := PackedVector2Array()
	for i in 7:
		var t := (i / 6.0) * 2.0 - 1.0
		path.append(Vector3(t * cross, base - 0.012 + absf(t) * absf(t) * 0.014, 0.0))
		radii.append(Vector2(0.012, 0.009) * (1.0 - absf(t) * 0.35))
	kit.tube(path, radii, 8, Vector3.FORWARD)
	for side: float in [-1.0, 1.0]:
		kit.ball(Vector3(0.011, 0.011, 0.011), Vector3(side * cross, base + 0.002, 0.0), 8, 4)
	kit.box(Vector3(0.034, 0.03, 0.02), Vector3(0.0, base - 0.008, 0.0))
	# The grip, swelling a little in the middle.
	kit.use(_grip())
	kit.loft(OK.squircle(10, 2.4), [
		[-grip, 0.014, 0.012], [-grip * 0.5, 0.017, 0.014], [base - 0.02, 0.015, 0.013], [base - 0.018, 0.0, 0.0],
	])
	# A wheel pommel, its flat facing the flat of the blade.
	kit.use(_iron())
	kit.transform = Transform3D(Basis.from_euler(Vector3(PI * 0.5, 0.0, 0.0)), Vector3(0.0, -grip - 0.028, 0.0))
	kit.loft(OK.circle(14), [[-0.014, 0.0, 0.0], [-0.013, 0.022, 0.022], [-0.008, 0.032, 0.032], [0.008, 0.032, 0.032],
			[0.013, 0.022, 0.022], [0.014, 0.0, 0.0]])
	kit.transform = Transform3D.IDENTITY
	kit.loft(OK.circle(8), [[-grip - 0.004, 0.0, 0.0], [-grip - 0.003, 0.009, 0.008], [-grip + 0.004, 0.009, 0.008],
			[-grip + 0.005, 0.0, 0.0]])


## A scabbard over a blade: leather, with a steel mouth and tip.
static func _scabbard(kit: OK.Kit, base: float, length: float, width: float) -> void:
	var shape := OK.squircle(12, 3.0)
	kit.use(OK.surface(LEATHER.darkened(0.2), 0.6))
	kit.loft(shape, [[base, width + 0.008, 0.014], [base + length * 0.85, width * 0.75 + 0.006, 0.011],
			[base + length + 0.01, width * 0.45, 0.009]])
	kit.use(_iron())
	kit.loft(shape, [[base - 0.002, width + 0.006, 0.013], [base, width + 0.011, 0.017], [base + 0.04, width + 0.011, 0.017],
			[base + 0.042, width + 0.008, 0.014]])
	kit.loft(shape, [[base + length - 0.06, width * 0.55 + 0.009, 0.013], [base + length + 0.01, width * 0.48, 0.011],
			[base + length + 0.03, 0.0, 0.0]])


## A rondel dagger: discs for guard and pommel, a narrow stiff blade.
static func _dagger(kit: OK.Kit, length: float, sheathed: bool) -> void:
	var base := 0.06
	if sheathed:
		_scabbard(kit, base, length, 0.014)
	else:
		kit.use(_blade_steel())
		kit.loft(_lens(), [[base, 0.015, 0.006], [base + length * 0.6, 0.011, 0.005], [base + length, 0.0, 0.0]], true, true)
	kit.use(_iron())
	for y: float in [base - 0.006, -0.062]:
		kit.loft(OK.circle(14), [[y - 0.005, 0.0, 0.0], [y - 0.004, 0.03, 0.03], [y + 0.004, 0.03, 0.03], [y + 0.005, 0.0, 0.0]])
	kit.use(OK.surface(WOOD.darkened(0.3), 0.7, 0.0, "wood", 6.0))
	kit.loft(OK.circle(10), [[-0.058, 0.012, 0.012], [0.0, 0.016, 0.016], [base - 0.01, 0.012, 0.012]])


## A bearded war axe on a long haft, with langets to protect the wood.
static func _axe(kit: OK.Kit, length: float) -> void:
	var bottom := -0.42
	var top := bottom + length
	var head := top - 0.09
	kit.use(_wood())
	kit.loft(OK.squircle(10, 2.4), [
		[bottom - 0.01, 0.0, 0.0], [bottom, 0.018, 0.02], [bottom + 0.05, 0.022, 0.024], [bottom + 0.1, 0.017, 0.02],
		[top - 0.1, 0.016, 0.019], [top, 0.016, 0.019], [top + 0.005, 0.0, 0.0],
	])
	kit.use(_grip())
	kit.loft(OK.circle(10), [[-0.12, 0.019, 0.021], [0.1, 0.019, 0.021]], true)
	kit.use(_iron())
	# The eye around the haft, and the langets running down from it.
	kit.loft(OK.squircle(10, 3.0), [[head - 0.05, 0.0, 0.0], [head - 0.049, 0.026, 0.024], [head + 0.05, 0.026, 0.024],
			[head + 0.051, 0.0, 0.0]])
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(0.012, 0.2, 0.004), Vector3(0.0, head - 0.14, side * 0.021))
	# The bit, flaring to a long hooked beard.
	kit.use(_blade_steel())
	kit.transform = Transform3D(Basis(Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)), Vector3(0.02, head, 0.0))
	kit.loft(OK.squircle(12, 4.0), [
		[0.0, 0.045, 0.016], [0.04, 0.032, 0.01, -0.006], [0.085, 0.05, 0.007, -0.024], [0.12, 0.08, 0.005, -0.042],
		[0.155, 0.104, 0.0032, -0.052], [0.17, 0.108, 0.0012, -0.054], [0.172, 0.104, 0.0, -0.054],
	], true, true)
	kit.transform = Transform3D.IDENTITY
	# A short poll behind.
	kit.box(Vector3(0.05, 0.05, 0.034), Vector3(-0.04, head, 0.0))


## A flanged mace: an iron head of seven flanges on a wooden haft.
static func _mace(kit: OK.Kit, length: float) -> void:
	var head := length - 0.15
	kit.use(_wood())
	kit.loft(OK.circle(10), [[-0.17, 0.0, 0.0], [-0.165, 0.017, 0.017], [head, 0.015, 0.015], [head + 0.01, 0.0, 0.0]])
	kit.use(_grip())
	kit.loft(OK.circle(10), [[-0.12, 0.019, 0.019], [0.08, 0.019, 0.019]], true)
	kit.use(_iron())
	kit.ball(Vector3(0.026, 0.02, 0.026), Vector3(0.0, -0.16, 0.0), 10, 5)
	kit.loft(OK.circle(12), [[head - 0.1, 0.0, 0.0], [head - 0.098, 0.021, 0.021], [head + 0.08, 0.021, 0.021],
			[head + 0.1, 0.012, 0.012], [head + 0.11, 0.0, 0.0]])
	for i in 7:
		kit.transform = Transform3D(Basis(Vector3.UP, TAU * i / 7.0), Vector3.ZERO)
		kit.loft(OK.squircle(8, 6.0), [
			[head - 0.09, 0.006, 0.004, 0.024], [head - 0.06, 0.022, 0.005, 0.04], [head + 0.02, 0.03, 0.006, 0.05],
			[head + 0.06, 0.024, 0.005, 0.044], [head + 0.09, 0.008, 0.004, 0.028], [head + 0.095, 0.0, 0.0, 0.022],
		], true, true)
	kit.transform = Transform3D.IDENTITY


## An ash spear: leaf-shaped head on a socket, an iron butt cap.
static func _spear(kit: OK.Kit, length: float) -> void:
	var bottom := -length * 0.31
	var socket := length * 0.67
	kit.use(_wood())
	kit.loft(OK.circle(10), [[bottom + 0.03, 0.019, 0.019], [socket + 0.02, 0.016, 0.016], [socket + 0.03, 0.0, 0.0]])
	kit.use(_iron())
	kit.loft(OK.circle(10), [[bottom - 0.04, 0.0, 0.0], [bottom - 0.03, 0.011, 0.011], [bottom + 0.03, 0.021, 0.021],
			[bottom + 0.06, 0.02, 0.02], [bottom + 0.061, 0.0, 0.0]])
	kit.loft(OK.circle(10), [[socket - 0.004, 0.0, 0.0], [socket - 0.003, 0.021, 0.021], [socket + 0.12, 0.013, 0.013],
			[socket + 0.125, 0.0, 0.0]])
	kit.use(_blade_steel())
	var tip := socket + 0.12
	kit.loft(_lens(), [[tip - 0.01, 0.01, 0.009], [tip + 0.06, 0.034, 0.008], [tip + 0.13, 0.036, 0.007],
			[tip + 0.22, 0.02, 0.005], [tip + 0.3, 0.0, 0.0]], true, true)


## A poleaxe: axe blade, hammer, top spike, langets, and a rondel to guard
## the hand.
static func _poleaxe(kit: OK.Kit, length: float) -> void:
	var bottom := -0.5
	var head := bottom + length - 0.22
	kit.use(_wood())
	kit.loft(OK.squircle(8, 3.0), [[bottom, 0.018, 0.018], [head, 0.017, 0.017], [head + 0.01, 0.0, 0.0]])
	kit.use(_iron())
	kit.loft(OK.circle(8), [[bottom - 0.08, 0.0, 0.0], [bottom - 0.002, 0.016, 0.016], [bottom + 0.02, 0.02, 0.02],
			[bottom + 0.021, 0.0, 0.0]])
	kit.loft(OK.circle(14), [[0.33, 0.0, 0.0], [0.331, 0.045, 0.045], [0.341, 0.045, 0.045], [0.342, 0.0, 0.0]])
	kit.loft(OK.squircle(8, 4.0), [[head - 0.06, 0.0, 0.0], [head - 0.059, 0.024, 0.024], [head + 0.06, 0.024, 0.024],
			[head + 0.061, 0.0, 0.0]])
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(0.012, 0.32, 0.004), Vector3(0.0, head - 0.22, side * 0.02))
		kit.box(Vector3(0.004, 0.32, 0.012), Vector3(side * 0.02, head - 0.22, 0.0))
	# The spike on top.
	kit.use(_blade_steel())
	kit.loft(_lens(), [[head + 0.05, 0.018, 0.012], [head + 0.18, 0.012, 0.008], [head + 0.3, 0.0, 0.0]], true, true)
	# The axe blade, out along +X.
	kit.transform = Transform3D(Basis(Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)), Vector3(0.02, head, 0.0))
	kit.loft(OK.squircle(12, 4.0), [[0.0, 0.042, 0.012], [0.05, 0.034, 0.007], [0.1, 0.055, 0.004],
			[0.13, 0.064, 0.0015], [0.131, 0.062, 0.0]], true, true)
	# The hammer, out along -X, with a squared face.
	kit.use(_iron())
	kit.transform = Transform3D(Basis(Vector3(0, 1, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1)), Vector3(-0.02, head, 0.0))
	kit.loft(OK.squircle(8, 5.0), [[0.0, 0.024, 0.022], [0.05, 0.017, 0.016], [0.058, 0.027, 0.026], [0.075, 0.027, 0.026],
			[0.076, 0.0, 0.0]], true, true)
	kit.transform = Transform3D.IDENTITY


## A jousting lance: a long tapered shaft, a narrow handgrip behind a steel
## vamplate, and a steel point.
static func _lance(kit: OK.Kit, length: float) -> void:
	var tip := length * 0.78
	kit.use(_wood())
	kit.loft(OK.circle(12), [
		[-0.75, 0.0, 0.0], [-0.74, 0.026, 0.026], [-0.3, 0.034, 0.034], [-0.16, 0.026, 0.026], [0.12, 0.026, 0.026],
		[0.3, 0.046, 0.046], [0.6, 0.042, 0.042], [tip, 0.019, 0.019], [tip + 0.01, 0.0, 0.0],
	])
	kit.use(_grip())
	kit.loft(OK.circle(12), [[-0.12, 0.029, 0.029], [0.1, 0.029, 0.029]], true)
	kit.use(OK.surface(BLADE, 0.4, 0.45, "", 1.0, true))
	kit.loft(OK.circle(18), [[0.1, 0.12, 0.12], [0.13, 0.112, 0.112], [0.32, 0.047, 0.047]], true)
	kit.use(_blade_steel())
	kit.loft(OK.circle(10), [[tip - 0.06, 0.021, 0.021], [tip, 0.022, 0.022], [tip + 0.16, 0.0, 0.0]], true, true)


## A single-edged blade's cross-section: a sharp edge at +X, a thick flat
## back at -X.
static func _single_edged() -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(1.0, 0.0), Vector2(0.4, 0.5), Vector2(-0.6, 0.9), Vector2(-1.0, 0.7),
		Vector2(-1.0, -0.7), Vector2(-0.6, -0.9), Vector2(0.4, -0.5),
	])


## A ring for a single-edged blade `width` wide from its back at `back` to
## its edge, `thickness` thick (half) at the back.
static func _edge_ring(y: float, width: float, thickness: float, back: float) -> Array:
	return [y, width * 0.5, thickness, back + width * 0.5]


## A cone or spike from `at` out along `direction`, `radius` thick at the base.
static func _spike(kit: OK.Kit, at: Vector3, direction: Vector3, length: float, radius: float, sides: int = 6) -> void:
	kit.transform = Transform3D(OK.along(direction), at)
	kit.loft(OK.circle(sides), [[0.0, radius, radius], [length * 0.6, radius * 0.45, radius * 0.45], [length, 0.0, 0.0]], true, true)
	kit.transform = Transform3D.IDENTITY


## Iron strips down a shaft from a head, two each side.
static func _langets(kit: OK.Kit, top: float, length: float, radius: float) -> void:
	kit.use(_iron())
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(0.012, length, 0.004), Vector3(0.0, top - length * 0.5, side * radius))
		kit.box(Vector3(0.004, length, 0.012), Vector3(side * radius, top - length * 0.5, 0.0))


## A falchion: a heavy single-edged blade that widens towards a clipped
## point, the back straight, the edge sweeping up to meet it.
static func _falchion(kit: OK.Kit, length: float, sheathed: bool) -> void:
	var base := 0.07
	if sheathed:
		_scabbard(kit, base, length, 0.034)
	else:
		kit.use(_blade_steel())
		kit.loft(_single_edged(), [
			_edge_ring(base, 0.04, 0.0065, FALCHION_BACK), _edge_ring(base + length * 0.3, 0.046, 0.006, FALCHION_BACK),
			_edge_ring(base + length * 0.55, 0.062, 0.0055, FALCHION_BACK),
			_edge_ring(base + length * 0.75, 0.082, 0.005, FALCHION_BACK),
			_edge_ring(base + length * 0.86, 0.088, 0.0045, FALCHION_BACK),
			_edge_ring(base + length * 0.93, 0.072, 0.004, FALCHION_BACK),
			_edge_ring(base + length * 0.975, 0.038, 0.003, FALCHION_BACK),
			_edge_ring(base + length, 0.0, 0.0, FALCHION_BACK),
		], true, true)
	_hilt(kit, base, 0.11, 0.09)


## A two-handed greatsword: a long grip, a broad cross, a leather-bound
## ricasso with parrying hooks where the sharp blade begins.
static func _greatsword(kit: OK.Kit, length: float, sheathed: bool) -> void:
	var base := 0.07
	var ricasso := 0.17
	var start := base + ricasso
	var blade := length - ricasso
	var width := 0.031
	if sheathed:
		_scabbard(kit, base, length, width)
	else:
		kit.use(_blade_steel())
		kit.loft(_fullered(), [
			[start - 0.005, width, 0.0065, 0.0, 0.0, 0.0], [start + blade * 0.55, width * 0.82, 0.006, 0.0, 0.0, 0.15],
			[start + blade * 0.75, width * 0.68, 0.005, 0.0, 0.0, 1.0], [start + blade * 0.92, width * 0.38, 0.004, 0.0, 0.0, 1.0],
			[start + blade, 0.0, 0.0, 0.0, 0.0, 1.0],
		], true, true, _lens())
		# The blunt ricasso, bound in leather for the hand that chokes up.
		kit.loft(_lens(), [[base - 0.01, 0.02, 0.007], [start, 0.02, 0.007]], true)
		kit.use(_grip())
		kit.loft(OK.squircle(10, 2.4), [[base + 0.01, 0.023, 0.011], [start - 0.03, 0.023, 0.011]], true)
		# The parrying hooks, curling back towards the hilt.
		kit.use(_iron())
		for side: float in [-1.0, 1.0]:
			kit.tube(PackedVector3Array([Vector3(side * 0.015, start, 0.0), Vector3(side * 0.04, start - 0.004, 0.0),
					Vector3(side * 0.055, start - 0.02, 0.0), Vector3(side * 0.056, start - 0.04, 0.0)]),
					PackedVector2Array([Vector2(0.006, 0.008), Vector2(0.005, 0.007), Vector2(0.004, 0.006), Vector2(0.002, 0.003)]),
					6, Vector3.BACK)
	_hilt(kit, base, _gs_grip, 0.2)


## A war hammer: a squared hammer face (+X), a down-curved beak behind it,
## a short top spike, langets, on a short haft.
static func _war_hammer(kit: OK.Kit, length: float) -> void:
	var head := length - 0.1
	kit.use(_wood())
	kit.loft(OK.circle(10), [[-0.17, 0.0, 0.0], [-0.165, 0.017, 0.017], [head, 0.016, 0.016], [head + 0.01, 0.0, 0.0]])
	kit.use(_grip())
	kit.loft(OK.circle(10), [[-0.12, 0.019, 0.019], [0.08, 0.019, 0.019]], true)
	_langets(kit, head, 0.24, 0.017)
	kit.ball(Vector3(0.022, 0.018, 0.022), Vector3(0.0, -0.16, 0.0), 10, 5)
	# The block the head is forged around.
	kit.box(Vector3(0.05, 0.07, 0.044), Vector3(0.0, head, 0.0))
	# The hammer, out along +X, flaring to a squared, toothed face.
	kit.transform = Transform3D(Basis(Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)), Vector3(0.02, head, 0.0))
	kit.loft(OK.squircle(8, 5.0), [[0.0, 0.022, 0.02], [0.035, 0.017, 0.016], [0.05, 0.03, 0.028], [0.08, 0.031, 0.029],
			[0.081, 0.0, 0.0]], true, true)
	kit.transform = Transform3D.IDENTITY
	# The beak behind, curving down.
	kit.tube(PackedVector3Array([Vector3(-0.02, head, 0.0), Vector3(-0.07, head - 0.004, 0.0), Vector3(-0.115, head - 0.02, 0.0),
			Vector3(-0.15, head - 0.05, 0.0), Vector3(-0.165, head - 0.075, 0.0)]),
			PackedVector2Array([Vector2(0.012, 0.022), Vector2(0.009, 0.015), Vector2(0.006, 0.01), Vector2(0.003, 0.005),
			Vector2(0.0005, 0.0005)]), 6, Vector3.BACK)
	kit.use(_blade_steel())
	kit.loft(_lens(), [[head + 0.03, 0.014, 0.012], [head + 0.08, 0.01, 0.008], [head + 0.14, 0.0, 0.0]], true, true)


## A morning star: an iron ball studded with spikes on a stout haft.
static func _morning_star(kit: OK.Kit, length: float) -> void:
	var head := length - 0.08
	var radius := 0.05
	kit.use(_wood())
	kit.loft(OK.circle(10), [[-0.17, 0.0, 0.0], [-0.165, 0.018, 0.018], [head - 0.05, 0.021, 0.021], [head, 0.021, 0.021],
			[head + 0.01, 0.0, 0.0]])
	kit.use(_grip())
	kit.loft(OK.circle(10), [[-0.12, 0.02, 0.02], [0.08, 0.02, 0.02]], true)
	_langets(kit, head - 0.04, 0.22, 0.021)
	kit.ball(Vector3(0.024, 0.02, 0.024), Vector3(0.0, -0.16, 0.0), 10, 5)
	# The collar under the ball, and the ball.
	kit.loft(OK.circle(12), [[head - 0.07, 0.0, 0.0], [head - 0.069, 0.026, 0.026], [head - 0.03, 0.028, 0.028],
			[head - 0.029, 0.0, 0.0]])
	kit.ball(Vector3(radius, radius, radius), Vector3(0.0, head, 0.0), 14, 8)
	# Spikes spread evenly over the ball (a Fibonacci sphere), none where
	# the haft goes in; a longer one on top.
	kit.use(_blade_steel())
	var count := 22
	for i in count:
		var y := 1.0 - 2.0 * (i + 0.5) / count
		if y < -0.55 or y > 0.95:
			continue
		var around := PI * (3.0 - sqrt(5.0)) * i
		var r := sqrt(1.0 - y * y)
		var out := Vector3(cos(around) * r, y, sin(around) * r)
		_spike(kit, Vector3(0.0, head, 0.0) + out * radius * 0.85, out, 0.05, 0.011)
	_spike(kit, Vector3(0.0, head + radius * 0.85, 0.0), Vector3.UP, 0.075, 0.013)



## A halberd: a broad axe blade (+X), a hooked fluke behind, and a long top
## spike, on langets and a long shaft.
static func _halberd(kit: OK.Kit, length: float) -> void:
	var bottom := HALBERD_BUTT
	var tip := bottom + length
	var head := tip - 0.42
	kit.use(_wood())
	kit.loft(OK.squircle(8, 3.0), [[bottom, 0.019, 0.019], [head + 0.06, 0.017, 0.017], [head + 0.07, 0.0, 0.0]])
	kit.use(_iron())
	kit.loft(OK.circle(8), [[bottom - 0.04, 0.0, 0.0], [bottom - 0.002, 0.016, 0.016], [bottom + 0.03, 0.021, 0.021],
			[bottom + 0.031, 0.0, 0.0]])
	_langets(kit, head - 0.08, 0.36, 0.019)
	kit.loft(OK.squircle(8, 4.0), [[head - 0.1, 0.0, 0.0], [head - 0.099, 0.024, 0.024], [head + 0.08, 0.022, 0.022],
			[head + 0.081, 0.0, 0.0]])
	# The top spike, long and square.
	kit.use(_blade_steel())
	kit.loft(_lens(), [[head + 0.07, 0.02, 0.014], [head + 0.25, 0.014, 0.01], [tip, 0.0, 0.0]], true, true)
	# The axe blade, out along +X: tall, its upper corner reaching up past
	# the socket.
	kit.transform = Transform3D(Basis(Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)), Vector3(0.02, head - 0.02, 0.0))
	kit.loft(OK.squircle(12, 4.0), [[0.0, 0.075, 0.011], [0.03, 0.05, 0.008, -0.005], [0.07, 0.072, 0.005, 0.0],
			[0.11, 0.1, 0.0035, 0.012], [0.14, 0.112, 0.0015, 0.018], [0.142, 0.106, 0.0, 0.018]], true, true)
	kit.transform = Transform3D.IDENTITY
	# The fluke behind, hooking down.
	kit.use(_iron())
	kit.tube(PackedVector3Array([Vector3(-0.01, head, 0.0), Vector3(-0.06, head - 0.005, 0.0), Vector3(-0.1, head - 0.025, 0.0),
			Vector3(-0.125, head - 0.06, 0.0), Vector3(-0.13, head - 0.08, 0.0)]),
			PackedVector2Array([Vector2(0.005, 0.03), Vector2(0.004, 0.02), Vector2(0.0035, 0.013), Vector2(0.002, 0.006),
			Vector2(0.0005, 0.001)]), 6, Vector3.BACK)


## A glaive: a long single-edged blade on a pole, its edge bellying out
## and sweeping up to the point, a spur on the back.
static func _glaive(kit: OK.Kit, length: float) -> void:
	var bottom := GLAIVE_BUTT
	var tip := bottom + length
	var blade := 0.58
	var base := tip - blade
	kit.use(_wood())
	kit.loft(OK.squircle(8, 3.0), [[bottom, 0.019, 0.019], [base, 0.017, 0.017], [base + 0.01, 0.0, 0.0]])
	kit.use(_iron())
	kit.loft(OK.circle(8), [[bottom - 0.04, 0.0, 0.0], [bottom - 0.002, 0.016, 0.016], [bottom + 0.03, 0.021, 0.021],
			[bottom + 0.031, 0.0, 0.0]])
	_langets(kit, base - 0.1, 0.28, 0.019)
	kit.loft(OK.circle(10), [[base - 0.13, 0.0, 0.0], [base - 0.129, 0.023, 0.023], [base + 0.01, 0.024, 0.024],
			[base + 0.02, 0.0, 0.0]])
	# The spur on the back, pointing up and out.
	kit.tube(PackedVector3Array([Vector3(GLAIVE_BACK, base + 0.07, 0.0), Vector3(GLAIVE_BACK - 0.03, base + 0.08, 0.0),
			Vector3(GLAIVE_BACK - 0.055, base + 0.105, 0.0)]),
			PackedVector2Array([Vector2(0.004, 0.016), Vector2(0.003, 0.008), Vector2(0.0005, 0.001)]), 6, Vector3.BACK)
	kit.use(_blade_steel())
	kit.loft(_single_edged(), [
		_edge_ring(base, 0.046, 0.0075, GLAIVE_BACK), _edge_ring(base + blade * 0.25, 0.07, 0.0065, GLAIVE_BACK),
		_edge_ring(base + blade * 0.55, 0.074, 0.0055, GLAIVE_BACK), _edge_ring(base + blade * 0.8, 0.056, 0.0045, GLAIVE_BACK),
		_edge_ring(base + blade * 0.93, 0.03, 0.003, GLAIVE_BACK), _edge_ring(tip, 0.0, 0.0, GLAIVE_BACK),
	], true, true)


