## Humans of the Salón de la Colina, dressed with the clothes and armour of the user's own game Oathless
## (scripts/presentation/skin_parts.gd, skin_commons.gd "Levy", skin_warriors.gd "Raider",
## skin_knights.gd mail): the body shapes, face, hair, beards, fists, shoes, sleeves, wraps, belts and capes
## are ported below (lofted meshes, oath_kit.gd), then assembled on mob_models.gd's civBody pivots so the
## civ walk / attack animation of creature_visual.gd drives them:
##   Leg0/Leg1 (hip pivots, legs in meta "legs"), Torso (extra.torso, waist pivot) > Head (extra.head),
##   ArmL/ArmR (extra.aL/aR) > Elbow > HandL/HandR > Weapon / Shield.
## The Oathless body faces -Z with its segments laid along +Y from each joint; the pivots here face +Z
## (mob_models.gd convention), so every Oathless piece hangs under a node turned by BODY / LEG_SEG /
## ARM_SEG / FIST.
## Looks (kind → look): aldeano_colina "aldeano" (farmer: straw hat, wool tunic, green hood, apron),
## aldeana_colina "aldeana" (woman: long braided hair, kerchief, bodice and long skirt with apron),
## herrero_colina "herrero" (smith: bare forearms, leather apron, war hammer), guardia_colina "guardia"
## (hill guard, horse-lord style in green and gold: mail hauberk, green tabard and cape, gilded helm with a
## horse-tail plume, leaf-bladed spear and a round green shield with a gold rim and sun boss).
extends RefCounted

const OK := preload("res://scripts/game/oath_kit.gd")
const OW := preload("res://scripts/game/oath_weapons.gd")

const LOOKS := {"aldeano_colina": "aldeano", "aldeana_colina": "aldeana", "herrero_colina": "herrero",
	"guardia_colina": "guardia", "soldado_colina": "guardia", "arquero_colina": "guardia"}
## creature_visual.gd role of each look (civBody arm poses): townsfolk walk with their arms swinging
const ROLES := {"aldeano": "folk", "aldeana": "folk", "herrero": "folk", "guardia": "gue"}

# Oathless body (fighter_view.gd constants)
const HIP_H := 0.95
const HIP_HALF := 0.1
const CHEST := 0.3
const SHOULDER := 0.5
const SHOULDER_HALF := 0.2
const HEAD_H := 0.72
const UPPER_ARM_L := 0.29
const FOREARM_L := 0.29
const THIGH_L := 0.45
const SHIN_L := 0.43
const ANKLE := 0.07
## the civ animation leans the Torso pivot .25 rad forward at rest: the body inside leans back by this
const UNLEAN := -0.2

const BODY := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1))
const LEG_SEG := Basis(Vector3(1, 0, 0), Vector3(0, -1, 0), Vector3(0, 0, -1))
const ARM_SEG := Basis(Vector3(-1, 0, 0), Vector3(0, -1, 0), Vector3(0, 0, 1))
const FIST := Basis(Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0))

const HILL_GREEN := Color(0.18, 0.36, 0.17)
const HILL_GREEN_DARK := Color(0.11, 0.22, 0.11)
const TUNIC := Color(0.44, 0.38, 0.28)
const PATCH := Color(0.38, 0.33, 0.27)
const APRON := Color(0.8, 0.76, 0.66)
const BRAIES := Color(0.52, 0.47, 0.38)
const STRAW := Color(0.84, 0.72, 0.42)
const HAIR_BROWN := Color(0.3, 0.2, 0.12)
const HAIR_BLOND := Color(0.72, 0.56, 0.3)
const HAIR_RED := Color(0.42, 0.2, 0.1)
const HAIR_GREY := Color(0.55, 0.53, 0.5)
const OCHRE := Color(0.66, 0.48, 0.2)
const DRESS := Color(0.24, 0.42, 0.3)
const IRON := Color(0.42, 0.42, 0.43)
const WRAPS := Color(0.62, 0.57, 0.48)


static func is_human(kind: String) -> bool:
	return LOOKS.has(kind)


## Builds a human of `kind` into a mob_models.gd builder `b` (b.root, b.extra, b.legs, b.mats).
static func build_into(b, kind: String) -> void:
	var look: String = LOOKS.get(kind, "aldeano")
	var root: Node3D = b.root
	b.extra.human = look
	b.extra.role = ROLES[look]
	b.extra.tb = 0.05
	# legs
	for s in [-1, 1]:
		var Lg := _node("Leg%d" % b.legs.size(), Vector3(s * HIP_HALF, HIP_H, 0), root)
		_mesh(look, "thigh", Lg, Transform3D(LEG_SEG, Vector3.ZERO))
		_mesh(look, "shin", Lg, Transform3D(LEG_SEG, Vector3(0, -THIGH_L, 0)))
		_mesh(look, "foot", Lg, Transform3D(BODY, Vector3(0, -THIGH_L - SHIN_L, 0.0)))
		b.legs.append(Lg)
	_mesh(look, "pelvis", root, Transform3D(BODY, Vector3(0, HIP_H, 0)))
	if look == "aldeana":
		_mesh(look, "skirt", root, Transform3D(BODY, Vector3(0, HIP_H, 0)))
	# torso, head and arms
	var T := _node("Torso", Vector3(0, HIP_H, 0), root, Vector3(0.25, 0, 0))
	b.extra.torso = T
	var inner := _node("Body", Vector3.ZERO, T, Vector3(UNLEAN, 0, 0))
	_mesh(look, "torso", inner, Transform3D(BODY, Vector3(0, CHEST, 0)))
	if look == "guardia":
		_mesh(look, "cape", inner, Transform3D(BODY, Vector3(0, SHOULDER + 0.06, -0.19)))
	var Hd := _node("Head", Vector3(0, HEAD_H - 0.1, 0), inner)
	b.extra.head = Hd
	_mesh(look, "head", Hd, Transform3D(BODY, Vector3(0, 0.1, 0)))
	var hands := []
	for s in [-1, 1]:
		var A := _node("ArmL" if s < 0 else "ArmR", Vector3(s * SHOULDER_HALF, SHOULDER - 0.03, 0), inner)
		_mesh(look, "upper_arm", A, Transform3D(ARM_SEG, Vector3.ZERO))
		var E := _node("Elbow", Vector3(0, -UPPER_ARM_L, 0), A, Vector3(-0.22, 0, 0))
		_mesh(look, "forearm", E, Transform3D(ARM_SEG, Vector3.ZERO))
		var H := _node("HandL" if s < 0 else "HandR", Vector3(0, -FOREARM_L - 0.035, 0.01), E)
		_mesh(look, "hand", H, Transform3D(FIST, Vector3.ZERO))
		hands.append(H)
		b.extra["aL" if s < 0 else "aR"] = A
	_gear(look, hands[0], hands[1])
	# per-instance copies of the shared materials, so a hit flashes only this one (creature_visual set_flash)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).get_parent().has_meta("oath"):
			continue # Oathless weapon (shared materials, does not flash)
		var m: Mesh = (mi as MeshInstance3D).mesh
		for i in m.get_surface_count():
			var mt: Material = m.surface_get_material(i)
			if mt == null:
				continue
			var dup := mt.duplicate() as Material
			(mi as MeshInstance3D).set_surface_override_material(i, dup)
			b.mats.append(dup)


## Weapon / tool in the right hand and shield on the left forearm.
static func _gear(look: String, hL: Node3D, hR: Node3D) -> void:
	if look == "guardia":
		# the spear rests tilted forward when the arm hangs (civ Weapon groups lie at x PI/2)
		var Wp := _node("Weapon", Vector3(0, 0, 0.01), hR, Vector3(0.7, 0, 0))
		var sp := OW.build("Spear", 1.9)
		if sp:
			Wp.add_child(sp)
		var G := _node("Shield", Vector3(-0.02, 0.13, 0.09), hL, Vector3(-0.15, -0.55, 0))
		var mi := MeshInstance3D.new()
		mi.name = "ShieldFace"
		mi.mesh = OK.shared("oskin/shield", _round_shield)
		G.add_child(mi)
	elif look == "herrero":
		var Wp := _node("Weapon", Vector3.ZERO, hR, Vector3(PI / 2, 0, 0))
		var hm := OW.build("War hammer", 0.5)
		if hm:
			Wp.add_child(hm)


static func _node(nm: String, pos: Vector3, parent: Node3D, rot := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.name = nm
	n.rotation_order = EULER_ORDER_XYZ
	n.position = pos
	n.rotation = rot
	parent.add_child(n)
	return n


static func _mesh(look: String, part: String, parent: Node3D, xf: Transform3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part.capitalize().replace(" ", "")
	mi.mesh = part_mesh(look, part)
	mi.transform = xf
	parent.add_child(mi)
	return mi


## The (shared) mesh of one body part of a look.
static func part_mesh(look: String, part: String) -> Mesh:
	return OK.shared("oskin/%s/%s" % [look, part], func() -> Mesh: return _make(look, part))


static func _make(look: String, part: String) -> Mesh:
	var kit := OK.Kit.new()
	match look:
		"aldeano":
			_aldeano(kit, part)
		"aldeana":
			_aldeana(kit, part)
		"herrero":
			_herrero(kit, part)
		_:
			_guardia(kit, part)
	return kit.commit()


# --- the farmer -------------------------------------------------------------------------------------

static func _aldeano(kit: OK.Kit, part: String) -> void:
	var tunic := wool(TUNIC)
	match part:
		"head":
			face(kit, SKIN_TAN)
			hair_cap(kit, wool(HAIR_BROWN), 0.008)
			brows(kit, wool(HAIR_BROWN))
			beard(kit, wool(HAIR_BROWN), 0.03, 0.95, true, -0.05)
			_straw_hat(kit, HILL_GREEN)
		"torso":
			_neck(kit, SKIN_TAN)
			var body := grown(TORSO, 0.014)
			kit.use(tunic)
			kit.loft(OK.squircle(18, 2.4), body)
			kit.use(wool(PATCH))
			kit.loft(squircle_arc(300.0, 330.0, 4), grown([ring_at(body, 0.02), ring_at(body, 0.12)], 0.003), false)
			_bib_apron(kit, body)
			_hood_down(kit, HILL_GREEN)
		"pelvis":
			kit.use(cloth(BRAIES, false))
			kit.loft(OK.squircle(18, 2.4), HIPS)
			kit.use(tunic)
			kit.loft(OK.circle(18), [[-0.32, 0.235, 0.205], [-0.16, 0.205, 0.165], [0.0, 0.172, 0.126], [0.14, 0.165, 0.12]], true)
			kit.use(cloth(APRON))
			panel(kit, 270.0, 84.0, 0.08, 0.5, Vector2(0.188, 0.142), Vector2(0.23, 0.2), 0.03)
			kit.use(wool(Color(0.72, 0.63, 0.45).darkened(0.2)))
			kit.loft(OK.circle(18), [[0.07, 0.178, 0.132], [0.09, 0.178, 0.132]], true)
		"upper_arm":
			sleeve(kit, tunic, UPPER_ARM, 0.012)
		"forearm":
			sleeve(kit, flesh(SKIN_TAN), FOREARM, 0.0)
			sleeve(kit, tunic, FOREARM, 0.01, -INF, 0.05)
			wraps(kit, tunic, FOREARM, [0.06], 0.02, 0.018)
		"hand":
			fist(kit, flesh(SKIN_TAN))
		"thigh":
			sleeve(kit, cloth(BRAIES, false), THIGH, 0.016)
		"shin":
			_wrapped_shin(kit, cloth(BRAIES, false), wool(APRON.darkened(0.15)))
		_:
			shoe(kit, leather(Color(0.34, 0.25, 0.17)), null, 0.18)


# --- the woman --------------------------------------------------------------------------------------

static func _aldeana(kit: OK.Kit, part: String) -> void:
	var dress := wool(DRESS)
	var chemise := cloth(APRON)
	match part:
		"head":
			face(kit, SKIN_FAIR)
			var hair := wool(HAIR_RED)
			hair_cap(kit, hair, 0.01)
			brows(kit, hair, 0.7, 0.0)
			long_hair(kit, hair, 0.2, 1.05)
			braid(kit, hair, cloth(HILL_GREEN), PackedVector3Array([Vector3(0.0, -0.12, 0.09), Vector3(0.0, -0.2, 0.11),
					Vector3(0.0, -0.28, 0.12), Vector3(0.0, -0.36, 0.12), Vector3(0.0, -0.42, 0.115)]), 0.022)
			# a green ribbon round the head
			kit.use(cloth(HILL_GREEN))
			kit.loft(OK.circle(20), [[0.05, 0.093, 0.111, 0.0, 0.008], [0.068, 0.092, 0.11, 0.0, 0.009]], true)
		"torso":
			_neck(kit, SKIN_FAIR)
			var body := scaled(grown(TORSO, 0.01), 0.93, 1.0)
			kit.use(chemise)
			kit.loft(OK.squircle(18, 2.4), between(body, 0.05, 0.3))
			# the bodice, laced at the front, with a square neckline
			kit.use(dress)
			kit.loft(OK.squircle(18, 2.4), grown(between(body, -0.3, 0.16), 0.006))
			kit.use(leather(Color(0.25, 0.16, 0.08)))
			for n in 5:
				var y := -0.16 + n * 0.06
				var r := ring_at(body, y)
				kit.box(Vector3(0.05, 0.006, 0.006), Vector3(0.0, y, -r[2] - 0.012))
			kit.use(gold())
			kit.loft(OK.squircle(18, 2.4), grown([ring_at(body, 0.15), ring_at(body, 0.165)], 0.009), true)
		"pelvis":
			kit.use(dress)
			kit.loft(OK.squircle(18, 2.4), HIPS)
			kit.use(leather(Color(0.25, 0.16, 0.08)))
			kit.loft(OK.squircle(18, 2.4), [[0.07, 0.172, 0.128], [0.1, 0.172, 0.128]], true)
		"skirt":
			# long skirt to the ankles, gathered at the waist, and an apron over it
			kit.use(dress)
			kit.loft(OK.circle(24), [[-0.86, 0.33, 0.3, 0.0, 0.0], [-0.6, 0.29, 0.26], [-0.3, 0.235, 0.205], [-0.1, 0.19, 0.15],
					[0.08, 0.168, 0.124], [0.1, 0.0, 0.0]], true)
			kit.use(cloth(HILL_GREEN_DARK))
			kit.loft(OK.circle(24), [[-0.87, 0.334, 0.304], [-0.8, 0.322, 0.292]], true)
			kit.use(cloth(APRON))
			panel(kit, 270.0, 80.0, 0.06, 0.82, Vector2(0.18, 0.136), Vector2(0.31, 0.285), 0.03)
		"upper_arm":
			sleeve(kit, chemise, UPPER_ARM, 0.016)
		"forearm":
			sleeve(kit, chemise, FOREARM, 0.012, -INF, 0.2)
			kit.use(flesh(SKIN_FAIR))
			kit.loft(OK.circle(12), between(FOREARM, 0.18, 0.3))
			wraps(kit, cloth(HILL_GREEN), FOREARM, [0.19], 0.016, 0.01)
		"hand":
			fist(kit, flesh(SKIN_FAIR))
		"thigh":
			sleeve(kit, wool(DRESS.darkened(0.2)), THIGH, 0.012)
		"shin":
			sleeve(kit, wool(DRESS.darkened(0.2)), SHIN, 0.006)
		_:
			shoe(kit, leather(Color(0.3, 0.2, 0.12)), null, 0.17, 0.0, 0.3)


# --- the smith --------------------------------------------------------------------------------------

static func _herrero(kit: OK.Kit, part: String) -> void:
	var shirt := wool(Color(0.5, 0.42, 0.32))
	var hide := leather(Color(0.36, 0.22, 0.12))
	match part:
		"head":
			face(kit, SKIN_TAN)
			var hair := wool(HAIR_GREY.darkened(0.25))
			kit.use(hair)
			kit.loft(OK.arc(-20.0, 200.0, 14), [[-0.06, 0.078, 0.094, 0.0, 0.016], [0.02, 0.083, 0.101, 0.0, 0.008],
					[0.05, 0.08, 0.098, 0.0, 0.01]], false)
			brows(kit, hair, 1.4, 0.4)
			beard(kit, hair, 0.11, 1.15, true, -0.03)
			# a leather cap
			kit.use(hide)
			kit.loft(OK.circle(18), [[0.035, 0.086, 0.104, 0.0, 0.008], [0.08, 0.082, 0.1, 0.0, 0.01], [0.11, 0.06, 0.076, 0.0, 0.012],
					[0.126, 0.0, 0.0, 0.0, 0.012]])
		"torso":
			_neck(kit, SKIN_TAN)
			var body := grown(TORSO, 0.022)
			kit.use(shirt)
			kit.loft(OK.squircle(18, 2.4), body)
			# the heavy apron, from the chest down (the pelvis carries the rest), straps round the neck
			kit.use(hide)
			kit.loft(squircle_arc(228.0, 312.0, 10), grown([ring_at(body, -0.3), ring_at(body, -0.1), ring_at(body, 0.12)], 0.01), false)
			for side: float in [-1.0, 1.0]:
				kit.tube(PackedVector3Array([Vector3(side * 0.09, 0.11, -0.15), Vector3(side * 0.08, 0.2, -0.1), Vector3(side * 0.06, 0.26, -0.02),
						Vector3(0.0, 0.27, 0.07)]),
						PackedVector2Array([Vector2(0.014, 0.004), Vector2(0.014, 0.004), Vector2(0.014, 0.004), Vector2(0.014, 0.004)]), 4)
		"pelvis":
			kit.use(wool(Color(0.3, 0.26, 0.2)))
			kit.loft(OK.squircle(18, 2.4), grown(HIPS, 0.01))
			kit.use(hide)
			panel(kit, 270.0, 120.0, 0.14, 0.62, Vector2(0.2, 0.15), Vector2(0.24, 0.2), 0.02)
			belt(kit, leather(), metal(IRON, 0.5, 0.6), 0.09, 2)
		"upper_arm":
			sleeve(kit, shirt, UPPER_ARM, 0.014, -INF, 0.16)
			kit.use(flesh(SKIN_TAN))
			kit.loft(OK.circle(12), grown(between(UPPER_ARM, 0.12, 0.345), 0.006))
		"forearm":
			kit.use(flesh(SKIN_TAN))
			kit.loft(OK.circle(12), grown(FOREARM, 0.006))
			sleeve(kit, hide, FOREARM, 0.018, 0.1, 0.25)
			wraps(kit, leather(LEATHER.darkened(0.3)), FOREARM, [0.13, 0.22], 0.021, 0.006)
		"hand":
			fist(kit, flesh(SKIN_TAN), 0.004)
		"thigh":
			sleeve(kit, wool(Color(0.3, 0.26, 0.2)), THIGH, 0.018)
		"shin":
			boot_leg(kit, hide, 0.08, 0.014, 0.03)
			sleeve(kit, wool(Color(0.3, 0.26, 0.2)), SHIN, 0.008, -INF, 0.1)
		_:
			shoe(kit, hide, leather(LEATHER.darkened(0.4)), 0.2, 0.6)


# --- the hill guard ---------------------------------------------------------------------------------

static func _guardia(kit: OK.Kit, part: String) -> void:
	var green := wool(HILL_GREEN)
	var hose := wool(HILL_GREEN_DARK)
	var boot := leather(Color(0.32, 0.2, 0.11))
	var trim := gold()
	match part:
		"head":
			face(kit, SKIN_FAIR)
			var hair := wool(HAIR_BLOND)
			beard(kit, hair, 0.05, 1.0, true, -0.04)
			# long hair to the shoulders under the helm
			kit.use(hair)
			kit.loft(OK.arc(-30.0, 210.0, 14), [[-0.2, 0.09, 0.09, 0.0, 0.05], [-0.06, 0.09, 0.102, 0.0, 0.022],
					[0.03, 0.092, 0.108, 0.0, 0.008]], false)
			_guard_helm(kit)
		"torso":
			_neck(kit, SKIN_FAIR)
			# mail hauberk
			var body := grown(TORSO, 0.018)
			kit.use(mail())
			kit.loft(OK.squircle(18, 2.4), body)
			# green tabard front and back with a gold border, and a gold sun on the chest
			kit.use(green)
			for c: float in [270.0, 90.0]:
				strip(kit, body, -0.3, 0.2, c - 34.0, c + 34.0, 0.006)
			kit.use(trim)
			for c: float in [270.0, 90.0]:
				for e: float in [-36.0, 34.0]:
					strip(kit, body, -0.3, 0.2, c + e, c + e + 2.5, 0.009, 1)
			var r := ring_at(body, 0.03)
			kit.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0, 0.03, -r[2] - 0.012))
			kit.loft(OK.circle(16), [[0.0, 0.0, 0.0], [0.002, 0.045, 0.045], [0.008, 0.04, 0.04], [0.01, 0.0, 0.0]])
			for n in 8:
				var a := TAU * n / 8.0
				kit.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0, 0.03, -r[2] - 0.012)) * Transform3D(
						Basis(Vector3.UP, a), Vector3.ZERO)
				kit.loft(PackedVector2Array([Vector2(-1, 0), Vector2(1, 0)]), [[0.0, 0.0, 0.0, 0.05, 0.0]], false)
				kit.box(Vector3(0.012, 0.004, 0.03), Vector3(0.0, 0.004, 0.062))
			kit.transform = Transform3D.IDENTITY
			# shoulders: a green mantle pinned with gold brooches
			kit.use(green)
			kit.loft(OK.circle(20), [[0.06, 0.25, 0.18, 0.0, 0.01], [0.14, 0.245, 0.172, 0.0, 0.008], [0.21, 0.19, 0.135],
					[0.27, 0.11, 0.1], [0.3, 0.085, 0.088, 0.0, 0.01]], true)
			kit.use(trim)
			kit.loft(OK.circle(20), [[0.05, 0.252, 0.182, 0.0, 0.01], [0.07, 0.252, 0.182, 0.0, 0.01]], true)
			for side: float in [-1.0, 1.0]:
				kit.ball(Vector3(0.03, 0.03, 0.014), Vector3(side * 0.12, 0.17, -0.17), 10, 5)
		"cape":
			kit.use(cloth(HILL_GREEN.darkened(0.15)))
			cape(kit, 0.24, 1.1, 1.35, 0.3)
			kit.use(trim)
			kit.loft(PackedVector2Array([Vector2(-1.0, -0.3 * 1.0), Vector2(1.0, -0.3)]), [[-1.1, 0.33, 0.24, 0.0, 0.031],
					[-1.06, 0.325, 0.24, 0.0, 0.03]], false)
		"pelvis":
			kit.use(hose)
			kit.loft(OK.squircle(18, 2.4), HIPS)
			# mail skirt to mid-thigh, the tabard's hem below the belt
			kit.use(mail(MAIL_STEEL, true))
			kit.loft(OK.circle(18), [[-0.3, 0.24, 0.21], [-0.15, 0.205, 0.17], [0.0, 0.176, 0.13], [0.14, 0.168, 0.122]], true)
			kit.use(green)
			panel(kit, 270.0, 66.0, 0.1, 0.44, Vector2(0.186, 0.14), Vector2(0.25, 0.22), 0.02)
			belt(kit, leather(), trim, 0.09, 1, Vector2(0.184, 0.138), 0.045)
		"upper_arm":
			sleeve(kit, mail(), UPPER_ARM, 0.014)
		"forearm":
			sleeve(kit, mail(), FOREARM, 0.01, -INF, 0.1)
			sleeve(kit, boot, FOREARM, 0.018, 0.06, 0.25)
			wraps(kit, trim, FOREARM, [0.08, 0.235], 0.022, 0.006)
		"hand":
			fist(kit, leather(Color(0.3, 0.2, 0.12)), 0.004)
		"thigh":
			sleeve(kit, hose, THIGH, 0.014)
		"shin":
			boot_leg(kit, boot, 0.04, 0.014, 0.035)
			wraps(kit, trim, SHIN, [0.075], 0.03, 0.006)
		_:
			shoe(kit, boot, leather(LEATHER.darkened(0.4)), 0.19)


## Rounded iron helm on a gilded brow band, a nasal, cheek guards and a horse-tail plume down the back.
static func _guard_helm(kit: OK.Kit) -> void:
	var steel := metal(Color(0.7, 0.7, 0.72), 0.3, 0.8)
	kit.use(steel)
	kit.loft(OK.circle(20), [[0.02, 0.098, 0.116, 0.0, 0.006], [0.07, 0.098, 0.116, 0.0, 0.006],
			[0.12, 0.082, 0.098, 0.0, 0.008], [0.17, 0.05, 0.058, 0.0, 0.01], [0.2, 0.016, 0.018, 0.0, 0.012],
			[0.206, 0.0, 0.0, 0.0, 0.012]])
	kit.box(Vector3(0.016, 0.085, 0.01), Vector3(0.0, -0.005, -0.13))
	for side: float in [-1.0, 1.0]:
		kit.loft(OK.arc(200.0 if side < 0 else -20.0, 250.0 if side < 0 else 30.0, 4), [[-0.07, 0.1, 0.118, 0.0, 0.004],
				[0.03, 0.104, 0.122, 0.0, 0.006]], false)
	kit.use(gold())
	kit.loft(OK.circle(20), [[0.012, 0.104, 0.122, 0.0, 0.006], [0.045, 0.104, 0.122, 0.0, 0.006]], true)
	kit.tube(PackedVector3Array([Vector3(0.0, 0.05, -0.122), Vector3(0.0, 0.16, -0.065), Vector3(0.0, 0.205, 0.012),
			Vector3(0.0, 0.16, 0.085), Vector3(0.0, 0.06, 0.124)]),
			PackedVector2Array([Vector2(0.012, 0.007), Vector2(0.012, 0.007), Vector2(0.012, 0.007), Vector2(0.012, 0.007),
			Vector2(0.012, 0.007)]), 6)
	kit.ball(Vector3(0.018, 0.022, 0.018), Vector3(0.0, 0.212, 0.012), 8, 4)
	# the plume: a white horse tail from the crown down the back
	kit.use(fur(Color(0.92, 0.9, 0.84)))
	kit.tube(PackedVector3Array([Vector3(0.0, 0.215, 0.02), Vector3(0.0, 0.22, 0.09), Vector3(0.0, 0.17, 0.16),
			Vector3(0.0, 0.06, 0.18), Vector3(0.0, -0.08, 0.17), Vector3(0.0, -0.2, 0.15)]),
			PackedVector2Array([Vector2(0.016, 0.016), Vector2(0.03, 0.024), Vector2(0.04, 0.028), Vector2(0.042, 0.026),
			Vector2(0.034, 0.02), Vector2(0.004, 0.004)]), 8)


## A round wooden shield painted green, gilded rim and sun boss; its face towards +Z, centred.
static func _round_shield() -> Mesh:
	var kit := OK.Kit.new()
	var r := 0.36
	kit.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
	kit.use(cloth(HILL_GREEN, false))
	kit.loft(OK.circle(28), [[-0.02, 0.0, 0.0], [-0.019, r * 0.98, r * 0.98], [0.0, r, r], [0.012, r * 0.96, r * 0.96],
			[0.016, 0.0, 0.0]])
	kit.use(wood_back())
	kit.loft(OK.circle(28), [[-0.03, 0.0, 0.0], [-0.022, r * 0.97, r * 0.97], [-0.018, r * 0.97, r * 0.97]])
	kit.use(gold())
	kit.loft(OK.circle(28), [[-0.024, r + 0.004, r + 0.004], [0.006, r + 0.012, r + 0.012], [0.018, r * 0.97, r * 0.97],
			[0.019, r * 0.94, r * 0.94]], true)
	kit.loft(OK.circle(16), [[0.0, 0.08, 0.08], [0.03, 0.075, 0.075], [0.055, 0.045, 0.045], [0.065, 0.0, 0.0]])
	# gold rays
	for n in 8:
		var a := TAU * n / 8.0 + PI / 8.0
		kit.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO) * Transform3D(Basis(Vector3.UP, a), Vector3.ZERO)
		kit.box(Vector3(0.022, 0.006, r * 0.62), Vector3(0.0, 0.015, r * 0.52))
	kit.transform = Transform3D.IDENTITY
	return kit.commit()


static func wood_back() -> Material:
	return OK.surface(Color(0.4, 0.29, 0.18), 0.8, 0.0, "wood", 4.0)


# --- shared pieces ----------------------------------------------------------------------------------

static func _neck(kit: OK.Kit, tone: Color) -> void:
	kit.use(flesh(tone))
	kit.loft(OK.circle(10), [[0.2, 0.056, 0.056, 0.0, 0.005], [0.33, 0.05, 0.05, 0.0, 0.008], [0.42, 0.045, 0.045, 0.0, 0.01]])


static func _straw_hat(kit: OK.Kit, band_col: Color) -> void:
	var straw := OK.surface(STRAW, 0.95, 0.0, "wood", 26.0, true)
	kit.use(straw)
	kit.loft(OK.circle(24), [[0.02, 0.25, 0.25, 0.0, 0.01], [0.052, 0.22, 0.22, 0.0, 0.01], [0.064, 0.13, 0.14, 0.0, 0.01],
			[0.09, 0.105, 0.116, 0.0, 0.01], [0.17, 0.1, 0.11, 0.0, 0.012], [0.21, 0.08, 0.088, 0.0, 0.014],
			[0.23, 0.04, 0.044, 0.0, 0.014], [0.235, 0.0, 0.0, 0.0, 0.014]])
	kit.loft(OK.circle(24), [[0.01, 0.252, 0.252, 0.0, 0.01], [0.02, 0.25, 0.25, 0.0, 0.01]], true)
	kit.use(dyed(band_col))
	kit.loft(OK.circle(24), [[0.096, 0.107, 0.117, 0.0, 0.01], [0.13, 0.096, 0.106, 0.0, 0.011]], true)


static func _bib_apron(kit: OK.Kit, body: Array) -> void:
	kit.use(cloth(APRON))
	kit.loft(squircle_arc(232.0, 308.0, 10), grown([ring_at(body, -0.28), ring_at(body, -0.1), ring_at(body, 0.08)], 0.008), false)
	for side: float in [-1.0, 1.0]:
		kit.tube(PackedVector3Array([Vector3(side * 0.085, 0.07, -0.142), Vector3(side * 0.07, 0.2, -0.09), Vector3(side * 0.06, 0.26, -0.02),
				Vector3(0.0, 0.27, 0.07)]),
				PackedVector2Array([Vector2(0.012, 0.004), Vector2(0.012, 0.004), Vector2(0.012, 0.004), Vector2(0.012, 0.004)]), 4)


static func _hood_down(kit: OK.Kit, col: Color) -> void:
	kit.use(dyed(col))
	kit.loft(OK.circle(18), [[0.08, 0.215, 0.16, 0.0, 0.012], [0.16, 0.214, 0.15, 0.0, 0.01], [0.22, 0.16, 0.12, 0.0, 0.01],
			[0.27, 0.1, 0.1, 0.0, 0.015], [0.33, 0.085, 0.092, 0.0, 0.03]], true)
	kit.loft(OK.circle(14), [[0.26, 0.12, 0.13, 0.0, 0.08], [0.3, 0.11, 0.08, 0.0, 0.14], [0.33, 0.07, 0.05, 0.0, 0.16]], true)


## A shin in woollen hose, wound with strips of cloth from the ankle to the knee (Oathless _wrapped_shin).
static func _wrapped_shin(kit: OK.Kit, under: Material, wrap: Material) -> void:
	sleeve(kit, under, SHIN, 0.004)
	sleeve(kit, wrap, SHIN, 0.008, 0.04, 0.43)
	var heights: Array = []
	for n in 9:
		heights.append(0.06 + n * 0.042)
	wraps(kit, wrap, SHIN, heights, 0.012, 0.008)


# --- ported from Oathless skin_parts.gd ---------------------------------------------------------------

const SKIN_FAIR := Color(0.78, 0.6, 0.48)
const SKIN_TAN := Color(0.66, 0.46, 0.33)
const SKIN_BROWN := Color(0.5, 0.33, 0.22)
const MAIL_STEEL := Color(0.6, 0.59, 0.57)
const LEATHER := Color(0.3, 0.19, 0.11)
const GOLD := Color(0.86, 0.66, 0.26)
const BRASS := Color(0.78, 0.6, 0.3)

## The face, as FighterView draws it.
const FACE := [
	[-0.13, 0.0, 0.0, 0.0, -0.035], [-0.125, 0.03, 0.025, 0.0, -0.045], [-0.105, 0.055, 0.055, 0.0, -0.03],
	[-0.06, 0.07, 0.083, 0.0, -0.008], [-0.02, 0.076, 0.094], [0.03, 0.08, 0.1, 0.0, 0.004],
	[0.07, 0.076, 0.096, 0.0, 0.01], [0.1, 0.058, 0.075, 0.0, 0.012], [0.12, 0.0, 0.0, 0.0, 0.012],
]
## The bare body, as FighterView draws it.
const TORSO := [
	[-0.27, 0.148, 0.104], [-0.16, 0.14, 0.1], [-0.05, 0.155, 0.108, 0.0, -0.005],
	[0.06, 0.175, 0.118, 0.0, -0.01], [0.14, 0.186, 0.112, 0.0, -0.005], [0.2, 0.17, 0.095],
	[0.235, 0.12, 0.078], [0.255, 0.075, 0.062], [0.262, 0.0, 0.0],
]
const HIPS := [
	[-0.13, 0.0, 0.0], [-0.12, 0.08, 0.07], [-0.08, 0.14, 0.1], [0.0, 0.158, 0.11],
	[0.08, 0.152, 0.105], [0.17, 0.146, 0.102], [0.18, 0.0, 0.0],
]
const UPPER_ARM := [
	[-0.06, 0.0, 0.0], [-0.05, 0.042, 0.042], [-0.025, 0.058, 0.056], [0.04, 0.06, 0.056],
	[0.15, 0.05, 0.047], [0.26, 0.044, 0.043], [0.3, 0.04, 0.04], [0.33, 0.025, 0.025], [0.345, 0.0, 0.0],
]
const FOREARM := [
	[-0.035, 0.0, 0.0], [-0.025, 0.035, 0.035], [0.0, 0.044, 0.042], [0.08, 0.048, 0.044],
	[0.2, 0.036, 0.031], [0.255, 0.031, 0.027], [0.27, 0.0, 0.0],
]
const THIGH := [
	[-0.07, 0.0, 0.0], [-0.05, 0.062, 0.062], [0.0, 0.088, 0.088], [0.12, 0.08, 0.08],
	[0.3, 0.064, 0.062], [0.42, 0.056, 0.056], [0.47, 0.04, 0.04], [0.5, 0.0, 0.0],
]
const SHIN := [
	[-0.04, 0.0, 0.0], [-0.025, 0.045, 0.045], [0.02, 0.054, 0.053], [0.13, 0.056, 0.058, 0.0, 0.012],
	[0.3, 0.042, 0.044], [0.42, 0.036, 0.036], [0.465, 0.0, 0.0],
]


# --- Materials ----------------------------------------------------------------

static func cloth(colour: Color, two_sided: bool = true) -> Material:
	return OK.surface(colour, 0.95, 0.0, "cloth", 14.0, two_sided)


## Coarse, thick wool or felt: a heavier weave.
static func wool(colour: Color) -> Material:
	return OK.surface(colour, 1.0, 0.0, "cloth", 7.0, true)


static func flesh(tone: Color) -> Material:
	return OK.surface(tone, 0.7)


static func metal(colour: Color, roughness: float = 0.36, metallic: float = 0.7, two_sided: bool = false) -> Material:
	return OK.surface(colour, roughness, metallic, "", 1.0, two_sided)


static func gold() -> Material:
	return OK.surface(GOLD, 0.3, 0.85)


static func mail(colour: Color = MAIL_STEEL, two_sided: bool = false) -> Material:
	return OK.surface(colour, 0.5, 0.6, "mail", 32.0, two_sided)


static func leather(colour: Color = LEATHER) -> Material:
	return OK.surface(colour, 0.62, 0.0, "", 1.0, true)


## Fur and pelts: streaky, matte, both sides drawn.
static func fur(colour: Color) -> Material:
	return OK.surface(colour, 1.0, 0.0, "wood", 9.0, true)


static func dark() -> Material:
	return OK.surface(Color(0.03, 0.03, 0.035), 0.9)


## The team's colour as dyed cloth.
static func dyed(team: Color, two_sided: bool = true) -> Material:
	return cloth(team.darkened(0.08), two_sided)


# --- Shapes -------------------------------------------------------------------

## Adds `amount` to the width and depth of every ring.
static func grown(rings: Array, amount: float) -> Array:
	var result: Array = []
	for ring: Array in rings:
		var copy := ring.duplicate()
		if copy[1] > 0.0 or copy[2] > 0.0:
			copy[1] += amount
			copy[2] += amount
		result.append(copy)
	return result


## Only the rings between two heights.
static func between(rings: Array, from_y: float, to_y: float) -> Array:
	var result: Array = []
	for ring: Array in rings:
		if ring[0] >= from_y and ring[0] <= to_y:
			result.append(ring)
	return result


## Every ring scaled: widths by `sx`, depths by `sz`.
static func scaled(rings: Array, sx: float, sz: float) -> Array:
	var result: Array = []
	for ring: Array in rings:
		var copy := ring.duplicate()
		copy[1] *= sx
		copy[2] *= sz
		result.append(copy)
	return result


## Part of a squircle (see OK.squircle), from one angle to another in
## degrees (270 is the front), for a strip laid on a squircle body.
static func squircle_arc(from_degrees: float, to_degrees: float, steps: int, power: float = 2.4) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in steps + 1:
		var angle := deg_to_rad(lerpf(from_degrees, to_degrees, float(i) / steps))
		var c := cos(angle)
		var s := sin(angle)
		points.append(Vector2(signf(c) * pow(absf(c), 2.0 / power), signf(s) * pow(absf(s), 2.0 / power)))
	return points


## A circle with `flutes` grooves round it, `depth` deep: fluted plate.
static func fluted(sides: int, flutes: int, depth: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in sides:
		var angle := TAU * i / sides
		var r := 1.0 - depth * 0.5 + depth * 0.5 * cos(angle * flutes)
		points.append(Vector2(cos(angle), sin(angle)) * r)
	return points


## A band round a body at height `y`, `half` tall, on rings `width` x
## `depth` (taken from `rings` at that height when they are zero).
static func band(kit: OK.Kit, section: PackedVector2Array, y: float, half: float, width: float, depth: float,
		dz: float = 0.0) -> void:
	kit.loft(section, [[y - half, width, depth, 0.0, dz], [y + half, width, depth, 0.0, dz]], true)


## The width and depth of `rings` at height `y`, by straight lines between rings.
static func size_at(rings: Array, y: float) -> Vector2:
	for i in rings.size() - 1:
		var a: Array = rings[i]
		var b: Array = rings[i + 1]
		if y >= a[0] and y <= b[0]:
			var t: float = 0.0 if b[0] == a[0] else (y - a[0]) / (b[0] - a[0])
			return Vector2(lerpf(a[1], b[1], t), lerpf(a[2], b[2], t))
	var last: Array = rings[rings.size() - 1] if y > rings[0][0] else rings[0]
	return Vector2(last[1], last[2])


## The ring of `rings` at height `y`, offsets and all, by straight lines
## between rings: [y, width, depth, offset x, offset z].
static func ring_at(rings: Array, y: float) -> Array:
	var a: Array = rings[0]
	var b: Array = rings[0]
	for i in rings.size() - 1:
		if y >= rings[i][0] and y <= rings[i + 1][0]:
			a = rings[i]
			b = rings[i + 1]
			break
		if y > rings[i + 1][0]:
			a = rings[i + 1]
			b = rings[i + 1]
	var t: float = 0.0 if b[0] == a[0] else (y - a[0]) / (b[0] - a[0])
	var result := [y]
	for k in range(1, 5):
		var from: float = a[k] if a.size() > k else 0.0
		var to: float = b[k] if b.size() > k else 0.0
		result.append(lerpf(from, to, t))
	return result


## Rags along a hem: thin tapering strips hanging from each point along
## `down`, of random lengths up to `longest`, `width` wide across `across`.
static func tatters(kit: OK.Kit, from: PackedVector3Array, down: Vector3, across: Vector3, longest: float,
		width: float, seed_value: int) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	var square := PackedVector2Array([Vector2(-1.0, 0.0), Vector2(1.0, 0.0)])
	var placed := kit.transform
	for at in from:
		var length := random.randf_range(0.3, 1.0) * longest
		var lean := random.randf_range(-0.25, 0.25) * length
		kit.transform = placed * Transform3D(Basis(across, down, across.cross(down)), at)
		kit.loft(square, [[0.0, width, 0.0], [length * 0.55, width * 0.7, 0.0, lean * 0.3],
				[length, width * 0.08, 0.0, lean]], false)
	kit.transform = placed


# --- The person -----------------------------------------------------------------

## A face without features but its jaw, brow, nose, ears and eyes, as the
## view draws it, in `tone`.
static func face(kit: OK.Kit, tone: Color, ears: bool = true) -> void:
	kit.use(flesh(tone))
	kit.loft(OK.squircle(16, 2.3), FACE)
	var placed := kit.transform
	kit.transform = placed * Transform3D(Basis.from_euler(Vector3(-0.35, 0.0, 0.0)), Vector3(0.0, -0.005, -0.094))
	kit.loft(OK.circle(6), [[-0.03, 0.012, 0.004], [0.0, 0.014, 0.014, 0.0, -0.006], [0.025, 0.006, 0.006, 0.0, -0.002]])
	kit.transform = placed
	kit.ball(Vector3(0.07, 0.016, 0.02), Vector3(0.0, 0.045, -0.088), 10, 4)
	if ears:
		for side: float in [-1.0, 1.0]:
			kit.ball(Vector3(0.012, 0.03, 0.02), Vector3(side * 0.08, 0.005, 0.01), 8, 4)
	kit.use(dark())
	for side: float in [-1.0, 1.0]:
		kit.ball(Vector3(0.013, 0.007, 0.006), Vector3(side * 0.033, 0.024, -0.093), 6, 3)


## A cap of hair over the skull, down to the nape.
static func hair_cap(kit: OK.Kit, material: Material, thickness: float = 0.008) -> void:
	kit.use(material)
	var t := thickness
	kit.loft(OK.arc(-40.0, 220.0, 16), [[-0.08, 0.074 + t, 0.088 + t, 0.0, 0.012], [-0.02, 0.078 + t, 0.096 + t, 0.0, 0.004],
			[0.03, 0.082 + t, 0.102 + t, 0.0, 0.006]], false)
	kit.loft(OK.squircle(16, 2.3), [[0.025, 0.082 + t, 0.102 + t, 0.0, 0.006], [0.07, 0.078 + t, 0.098 + t, 0.0, 0.012],
			[0.1, 0.06 + t, 0.077 + t, 0.0, 0.014], [0.122 + t, 0.0, 0.0, 0.0, 0.014]])


## A full beard and moustache. `length` is how far below the chin it falls.
static func beard(kit: OK.Kit, material: Material, length: float, width: float = 1.0, full: bool = true,
		top: float = 0.0) -> void:
	kit.use(material)
	if full:
		var rings: Array = []
		for ring: Array in [[-0.13 - length, 0.03 * width, 0.02, 0.0, -0.075], [-0.12 - length * 0.6, 0.06 * width, 0.04, 0.0, -0.07],
				[-0.1, 0.075 * width, 0.07, 0.0, -0.04], [-0.06, 0.08, 0.09, 0.0, -0.01], [-0.02, 0.082, 0.096, 0.0, 0.0],
				[0.0, 0.081, 0.094]]:
			if ring[0] <= top + 0.001:
				rings.append(ring)
		if rings[rings.size() - 1][0] < top:
			rings.append(ring_at([[-0.06, 0.08, 0.09, 0.0, -0.01], [-0.02, 0.082, 0.096, 0.0, 0.0], [0.0, 0.081, 0.094]], top))
		kit.loft(OK.arc(170.0, 370.0, 14), rings, false)
	# The moustache over the lip.
	kit.tube(PackedVector3Array([Vector3(-0.045, -0.06, -0.085), Vector3(-0.02, -0.035, -0.1), Vector3(0.0, -0.033, -0.104),
			Vector3(0.02, -0.035, -0.1), Vector3(0.045, -0.06, -0.085)]),
			PackedVector2Array([Vector2(0.006, 0.006), Vector2(0.011, 0.01), Vector2(0.012, 0.01), Vector2(0.011, 0.01),
			Vector2(0.006, 0.006)]), 6)


## A fist round a grip along Y through the origin, the wrist towards +Z, as
## the view draws it. `bulk` thickens it for a glove.
static func fist(kit: OK.Kit, material: Material, bulk: float = 0.0) -> void:
	kit.use(material)
	kit.loft(OK.squircle(16, 3.0), [
		[-0.052, 0.0, 0.0, 0.0, 0.022], [-0.05, 0.02 + bulk, 0.028 + bulk, 0.0, 0.022],
		[-0.044, 0.032 + bulk, 0.046 + bulk, 0.0, 0.022], [-0.032, 0.039 + bulk, 0.055 + bulk, 0.0, 0.024],
		[0.0, 0.04 + bulk, 0.057 + bulk, 0.0, 0.024], [0.032, 0.039 + bulk, 0.055 + bulk, 0.0, 0.024],
		[0.044, 0.03 + bulk, 0.042 + bulk, 0.0, 0.022], [0.05, 0.018 + bulk, 0.025 + bulk, 0.0, 0.022],
		[0.052, 0.0, 0.0, 0.0, 0.022],
	])
	var thumb := 1.0 + bulk * 20.0
	kit.tube(PackedVector3Array([Vector3(-0.03, 0.038, 0.05), Vector3(-0.042, 0.048, 0.01), Vector3(-0.03, 0.05, -0.026)]),
			PackedVector2Array([Vector2(0.017, 0.017) * thumb, Vector2(0.014, 0.014) * thumb, Vector2(0.011, 0.011) * thumb]), 7)


## A cuff from the wrist up the forearm: rings along the forearm, from the
## heel of the hand, as [distance, radius].
static func cuff(kit: OK.Kit, material: Material, rings: Array) -> void:
	kit.use(material)
	var placed := kit.transform
	kit.transform = placed * Transform3D(Basis.from_euler(Vector3(PI * 0.5, 0.0, 0.0)), Vector3.ZERO)
	var lofted: Array = []
	for ring: Array in rings:
		lofted.append([ring[0], ring[1], ring[1] * 0.95])
	kit.loft(OK.circle(12), lofted)
	kit.transform = placed


## A foot from the ankle, at the origin, forward along -Z, standing on the
## ground ANKLE below. `toe` is how far it reaches, `high` how far up the
## ankle it comes (0 for a shoe, up to 0.1 for a boot's foot), `square` a
## wide, blunt toe.
static func shoe(kit: OK.Kit, upper: Material, sole: Material, toe: float = 0.19, square: float = 0.0,
		pointed: float = 0.0) -> void:
	var ground := -ANKLE
	kit.use(upper)
	var shape := OK.squircle(12, 2.6 + square * 2.0)
	# Rings across the foot from heel to toe: [z, half width, top, bottom].
	var rings := [
		[0.075, 0.0, ground + 0.06, ground + 0.01], [0.07, 0.034, ground + 0.075, ground + 0.006],
		[0.03, 0.044, ground + 0.085, ground + 0.004], [-0.02, 0.046, ground + 0.08, ground + 0.004],
		[-0.08, 0.047 + square * 0.006, ground + 0.06, ground + 0.004],
		[-toe * 0.8, 0.04 + square * 0.012, ground + 0.045 + pointed * 0.01, ground + 0.004 + pointed * 0.01],
		[-toe, 0.022 + square * 0.02 - pointed * 0.012, ground + 0.032 + pointed * 0.04, ground + 0.008 + pointed * 0.04],
		[-toe - 0.012 - pointed * 0.05, 0.0, ground + 0.022 + pointed * 0.06, ground + 0.016 + pointed * 0.06],
	]
	_foot(kit, shape, rings)
	if sole != null:
		kit.use(sole)
		_foot(kit, shape, [[0.072, 0.0, ground + 0.01, ground], [0.068, 0.034, ground + 0.012, ground - 0.002],
				[-toe * 0.85, 0.041 + square * 0.012, ground + 0.012, ground - 0.002],
				[-toe + 0.005, 0.0, ground + 0.014 + pointed * 0.04, ground + 0.004 + pointed * 0.04]])
	# The ankle, into the shin.
	kit.use(upper)
	kit.loft(OK.circle(10), [[ground + 0.06, 0.04, 0.045], [0.02, 0.04, 0.044], [0.05, 0.036, 0.038]])


## Lofts a foot from rings of [z, half width, top, bottom].
static func _foot(kit: OK.Kit, shape: PackedVector2Array, rings: Array) -> void:
	var placed := kit.transform
	kit.transform = placed * Transform3D(Basis.from_euler(Vector3(-PI * 0.5, 0.0, 0.0)), Vector3.ZERO)
	var lofted: Array = []
	for ring: Array in rings:
		var top: float = ring[2]
		var bottom: float = ring[3]
		# The loft's Y runs along -Z, its depth is up the foot.
		lofted.append([-ring[0], ring[1], (top - bottom) * 0.5, 0.0, (top + bottom) * 0.5])
	kit.loft(shape, lofted)
	kit.transform = placed


## A bare foot in a sandal: sole, a strap over the toes and laces up the ankle.
static func sandal(kit: OK.Kit, tone: Color, strap: Material, laces: int = 3) -> void:
	shoe(kit, flesh(tone), strap, 0.18)
	kit.use(strap)
	var ground := -ANKLE
	kit.loft(OK.circle(10), [[ground + 0.02, 0.05, 0.05, 0.0, -0.06], [ground + 0.04, 0.049, 0.046, 0.0, -0.06]], true)
	for n in laces:
		var y := ground + 0.07 + n * 0.035
		kit.loft(OK.circle(10), [[y, 0.043 - n * 0.002, 0.047 - n * 0.002], [y + 0.012, 0.043 - n * 0.002, 0.047 - n * 0.002]])


## A limb's shape in `material`, grown by `grow`, between two heights.
static func sleeve(kit: OK.Kit, material: Material, shape: Array, grow: float, from_y: float = -INF,
		to_y: float = INF) -> void:
	kit.use(material)
	kit.loft(OK.circle(12), grown(between(shape, from_y, to_y), grow), true)


## Rings round a limb at the heights given: wrappings, garters, straps.
static func wraps(kit: OK.Kit, material: Material, shape: Array, heights: Array, grow: float, half: float = 0.012) -> void:
	kit.use(material)
	for y: float in heights:
		var size := size_at(shape, y)
		kit.loft(OK.circle(12), [[y - half, size.x + grow, size.y + grow], [y + half, size.x + grow, size.y + grow]], true)


## Eyebrows over the eyes, a little heavier for `heavy`.
static func brows(kit: OK.Kit, material: Material, heavy: float = 1.0, frown: float = 0.15) -> void:
	kit.use(material)
	for side: float in [-1.0, 1.0]:
		kit.tube(PackedVector3Array([Vector3(side * 0.014, 0.042 - frown * 0.01, -0.097), Vector3(side * 0.034, 0.046, -0.095),
				Vector3(side * 0.054, 0.043 + frown * 0.004, -0.088)]),
				PackedVector2Array([Vector2(0.007, 0.004) * heavy, Vector2(0.008, 0.005) * heavy, Vector2(0.004, 0.003) * heavy]), 5)


## Hair falling behind the head to `length` below the middle of it, over
## the nape and onto the shoulders.
static func long_hair(kit: OK.Kit, material: Material, length: float = 0.24, spread: float = 1.0) -> void:
	kit.use(material)
	kit.loft(OK.arc(-35.0, 215.0, 16), [[-length, 0.1 * spread, 0.09, 0.0, 0.06], [-0.14, 0.098 * spread, 0.1, 0.0, 0.04],
			[-0.06, 0.092, 0.104, 0.0, 0.016], [0.03, 0.09, 0.108, 0.0, 0.008]], false)


## A braid from `from` along `path` points, `radius` thick, bound at its end.
static func braid(kit: OK.Kit, material: Material, band: Material, path: PackedVector3Array, radius: float) -> void:
	kit.use(material)
	var radii := PackedVector2Array()
	for i in path.size():
		var t := float(i) / (path.size() - 1)
		radii.append(Vector2.ONE * radius * lerpf(1.0, 0.65, t) * (1.0 + 0.12 * sin(i * 2.6)))
	radii[radii.size() - 1] = Vector2.ONE * radius * 0.3
	kit.tube(path, radii, 6)
	if band != null:
		kit.use(band)
		var end := path[path.size() - 2].lerp(path[path.size() - 1], 0.2)
		kit.ball(Vector3(radius * 0.9, radius * 0.9, radius * 0.9), end, 8, 4)


## A belt round the hips in the pelvis's frame at height `y`, buckled at the
## front, with a pouch behind each hip if asked (behind, where the thighs
## never swing through them).
static func belt(kit: OK.Kit, strap: Material, buckle: Material, y: float = 0.09, pouches: int = 1,
		size: Vector2 = Vector2(0.178, 0.132), wide: float = 0.04) -> void:
	kit.use(strap)
	kit.loft(OK.squircle(18, 2.4), [[y - wide * 0.5, size.x, size.y], [y + wide * 0.5, size.x, size.y]], true)
	if buckle != null:
		kit.use(buckle)
		kit.loft(OK.squircle(8, 3.0), [[y - wide * 0.6, 0.024, 0.006, 0.0, -size.y - 0.004],
				[y + wide * 0.6, 0.024, 0.006, 0.0, -size.y - 0.004]], true)
	kit.use(strap)
	for n in pouches:
		var side := 1.0 if n == 0 else -1.0
		var angle := deg_to_rad(90.0 - side * 42.0)
		var at := Vector3(cos(angle) * (size.x + 0.02), y - 0.055, sin(angle) * (size.y + 0.02))
		kit.transform = Transform3D(Basis(Vector3.UP, -angle + PI * 0.5), at)
		kit.loft(OK.squircle(10, 3.0), [[-0.05, 0.0, 0.0], [-0.048, 0.036, 0.016], [0.02, 0.04, 0.02], [0.032, 0.034, 0.02],
				[0.034, 0.0, 0.0]])
		# The flap.
		kit.loft(OK.squircle(10, 3.0), [[-0.005, 0.041, 0.022], [0.034, 0.042, 0.023], [0.036, 0.0, 0.0]])
		kit.transform = Transform3D.IDENTITY


## A flat device laid on a body (rings in the segment's frame) between two
## heights and two angles (270 is the front): a strip of a tabard, a cross's
## arm, a stripe of heraldry. `lift` keeps it off the cloth underneath.
static func strip(kit: OK.Kit, rings: Array, from_y: float, to_y: float, from_degrees: float, to_degrees: float,
		lift: float = 0.004, steps: int = 6) -> void:
	var lofted: Array = []
	for k in 4:
		lofted.append(ring_at(rings, lerpf(from_y, to_y, k / 3.0)))
	kit.loft(squircle_arc(from_degrees, to_degrees, steps), grown(lofted, lift), false)


## A row of small studs or rivets round a body at height `y`.
static func studs(kit: OK.Kit, material: Material, rings: Array, y: float, count: int, from_degrees: float = 0.0,
		to_degrees: float = 360.0, radius: float = 0.008, lift: float = 0.004) -> void:
	kit.use(material)
	var size := size_at(rings, y)
	for n in count:
		var angle := deg_to_rad(lerpf(from_degrees, to_degrees, (n + 0.5) / count))
		var c := cos(angle)
		var s := sin(angle)
		var p := Vector2(signf(c) * pow(absf(c), 2.0 / 2.4), signf(s) * pow(absf(s), 2.0 / 2.4))
		kit.ball(Vector3.ONE * radius, Vector3(p.x * (size.x + lift), y, p.y * (size.y + lift)), 6, 3)


## A boot to below the knee over the shin, rings along the shin from `top`,
## turned down in a cuff if asked.
static func boot_leg(kit: OK.Kit, material: Material, top: float = 0.0, grow: float = 0.012, cuff: float = 0.0) -> void:
	kit.use(material)
	kit.loft(OK.circle(12), grown(between(SHIN, top, 0.47), grow), true)
	if cuff > 0.0:
		var size := size_at(SHIN, top + 0.02)
		kit.loft(OK.circle(12), [[top - 0.005, size.x + grow + 0.004, size.y + grow + 0.004],
				[top + cuff, size.x + grow + cuff * 0.35, size.y + grow + cuff * 0.35]], true)


# --- Cloth that moves -------------------------------------------------------------

## A skirt panel hung round the pelvis's axis, centred at `centre` degrees
## (270 is the front), `width` degrees wide, from `top` down to `top -
## length`, its radius going from `upper` to `lower` (x, z). Dress swings
## it about its top edge. Only the part from `from` to `to` of the way down
## is made: a long panel comes in two, the lower one hanging from the knee
## (see Dress.panel).
static func panel(kit: OK.Kit, centre: float, width: float, top: float, length: float, upper: Vector2,
		lower: Vector2, pleats: float = 0.06, from: float = 0.0, to: float = 1.0) -> void:
	var half := width * 0.5
	var section := PackedVector2Array()
	for step in 9:
		var angle := deg_to_rad(lerpf(centre - half, centre + half, step / 8.0))
		var fold := 1.0 + (pleats if step % 2 == 1 else -pleats * 0.3) + absf(step - 4.0) * 0.004
		section.append(Vector2(cos(angle), sin(angle)) * fold)
	var rings: Array = []
	for step in 4:
		var f := lerpf(to, from, step / 3.0)
		var r := upper.lerp(lower, f)
		rings.append([top - length * f, r.x, r.y])
	kit.loft(section, rings, false)


## Where a panel made by `panel()` hangs from, for Dress.
static func panel_hinge(centre: float, top: float, upper: Vector2) -> Vector3:
	var angle := deg_to_rad(centre)
	return Vector3(cos(angle) * upper.x, top, sin(angle) * upper.y)


## A strip of cape from its top edge at the origin, hanging along -Y and
## curving round the back (+Z out), `width` across the top, widening by
## `flare` at the hem.
static func cape(kit: OK.Kit, width: float, length: float, flare: float = 1.25, curve: float = 0.25) -> void:
	var shape := PackedVector2Array()
	for step in 9:
		var x := lerpf(-1.0, 1.0, step / 8.0)
		shape.append(Vector2(x, -curve * x * x))
	kit.loft(shape, [[-length, width * flare, width, 0.0, 0.03], [-length * 0.5, width * lerpf(1.0, flare, 0.6), width, 0.0, 0.02],
			[-0.08, width, width * 0.8], [0.0, width * 0.95, width * 0.6]], false)


