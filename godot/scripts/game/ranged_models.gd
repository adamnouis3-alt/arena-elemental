## Modelos de las armas a distancia, portados del juego Oathless del usuario
## (scripts/presentation/weapon_models.gd): el arco de tejo que se tensa (bend_bow), la flecha, la jabalina,
## el hacha arrojadiza (francisca) y un cuchillo arrojadizo; y los datos con los que vuelan y se clavan:
## point() (lo que entra primero), bite() (+Y una punta, +X el filo de un hacha), balance() (alrededor de
## qué gira en el aire) y flies_point_first(). Las armas cuerpo a cuerpo del juego usan los modelos de
## oath_weapons.gd (los mismos que en la mano, a la escala del héroe HERO_SCALE).
##
## Convención (la de oath_weapons.gd / Oathless): origen en el centro de la empuñadura, el arma apunta a +Y,
## el filo de un hacha hacia +X. La flecha: culatín en el origen, punta en +Y. El arco: vertical con la
## empuñadura en el origen, la cuerda en su lado -X y la flecha apuntando a +X (pasa por su lado -Z).
extends RefCounted

const OK := preload("res://scripts/game/oath_kit.gd")
const OW := preload("res://scripts/game/oath_weapons.gd")
const Ref := preload("res://scripts/data/ref_data.gd")

const HERO_SCALE := 1.35 # hero_model.gd g.scale: las armas de la mano se ven así de grandes
const BLADE := Color(0.8, 0.79, 0.76)
const IRON := Color(0.5, 0.51, 0.53)
const WOOD := Color(0.4, 0.29, 0.18)
const LEATHER := Color(0.26, 0.15, 0.08)
const YEW := Color(0.62, 0.42, 0.22)
const ASH := Color(0.72, 0.6, 0.42)
const FEATHER := Color(0.78, 0.76, 0.7)
const COCK_FEATHER := Color(0.55, 0.12, 0.08)
const STRING := Color(0.86, 0.82, 0.7)

const BOW_LENGTH := 1.25
const ARROW_LENGTH := 0.75
const BOW_GRIP := 0.08
const BOW_BRACE := 0.158
const BOW_FULL_DRAW := 0.62
const ARROW_REST := Vector3(0.0, 0.035, -0.012)
const JAVELIN_LENGTH := 1.5
const JAVELIN_BUTT := -0.55
const THROWING_AXE_LENGTH := 0.45
const THROWING_AXE_BUTT := -0.14
const KNIFE_LENGTH := 0.17
const _BRACED_BEND := Vector2(0.16, 0.24)
const _DRAWN_BEND := Vector2(0.36, 0.58)


# ======================================================================= datos de vuelo
## Escala del modelo de `item` en el mundo (las armas de la mano, a la del héroe).
static func scale_of(item: String) -> float:
	return HERO_SCALE if _is_melee(item) else 1.0


static func _is_melee(item: String) -> bool:
	return item != "arco" and (Ref.t("WPN") as Dictionary).has(item)


static func _type(item: String) -> String:
	return String(Ref.wpn(item).get("t", "")) if _is_melee(item) else item


## Lo que entra primero al clavarse, en el espacio del modelo (sin escala).
static func point(item: String) -> Vector3:
	match _type(item):
		"daga":
			return Vector3(0.0, 0.34, 0.0)
		"katana":
			return Vector3(-0.012, 0.79, 0.0)
		"espada":
			return Vector3(0.0, 0.77, 0.0)
		"mandoble":
			return Vector3(0.0, 1.09, 0.0)
		"hacha":
			return Vector3(0.19, 0.58, 0.0) # el centro del filo
		"lanza":
			return Vector3(0.0, 1.237, 0.0)
		"flechas":
			return Vector3(0.0, ARROW_LENGTH, 0.0)
		"jabalina":
			return Vector3(0.0, JAVELIN_BUTT + JAVELIN_LENGTH, 0.0)
		"hacha_arrojadiza":
			return Vector3(0.135, THROWING_AXE_BUTT + THROWING_AXE_LENGTH - 0.08, 0.0)
		"cuchillo_arrojadizo":
			return Vector3(0.0, KNIFE_LENGTH, 0.0)
	return Vector3(0.0, 0.5, 0.0)


## Por dónde muerde: +Y una punta, +X el filo de un hacha.
static func bite(item: String) -> Vector3:
	return Vector3.RIGHT if _type(item) in ["hacha", "hacha_arrojadiza"] else Vector3.UP


## Punto de equilibrio a lo largo de +Y: gira alrededor de él en el aire.
static func balance(item: String) -> float:
	match _type(item):
		"daga":
			return 0.03
		"katana":
			return 0.14
		"espada":
			return 0.1
		"mandoble":
			return 0.2
		"hacha":
			return 0.43
		"lanza":
			return 0.32
		"flechas":
			return ARROW_LENGTH * 0.55
		"jabalina":
			return 0.04
		"hacha_arrojadiza":
			return THROWING_AXE_BUTT + THROWING_AXE_LENGTH * 0.7
		"cuchillo_arrojadizo":
			return 0.02
	return 0.2


## De punta y sin girar (lanzas, jabalinas, flechas).
static func flies_point_first(item: String) -> bool:
	return _type(item) in ["lanza", "jabalina", "flechas"]


# ======================================================================= modelos
## Modelo de un objeto que vuela o está en el suelo (sin escala: ver scale_of).
static func build(item: String) -> Node3D:
	match item:
		"arco":
			return bow()
		"flechas":
			return _one("ranged/arrow", _arrow_mesh, "Arrow")
		"jabalina":
			return _one("ranged/javelin", _javelin_mesh, "Javelin")
		"hacha_arrojadiza":
			return _one("ranged/taxe", _throwing_axe_mesh, "ThrowingAxe")
		"cuchillo_arrojadizo":
			return _one("ranged/knife", _knife_mesh, "Knife")
	var n: Node3D = OW.build_for(item)
	if n != null:
		return n
	# respaldo: el arma de la mano de hero_model.gd
	return load("res://scripts/game/hero_model.gd").w_mesh(item)


static func _one(key: String, make: Callable, nm: String) -> Node3D:
	var root := Node3D.new()
	root.name = nm
	var mi := MeshInstance3D.new()
	mi.name = "Blade"
	mi.mesh = OK.shared(key, make)
	root.add_child(mi)
	return root


static func _iron() -> Material:
	return OK.surface(IRON, 0.42, 0.85)


static func _blade_steel() -> Material:
	return OK.surface(BLADE, 0.4, 0.45)


static func _wood() -> Material:
	return OK.surface(WOOD, 0.8, 0.0, "wood", 4.0)


static func _grip() -> Material:
	return OK.surface(LEATHER, 0.75, 0.0, "leather", 18.0)


static func _lens() -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(1.0, 0.0), Vector2(0.55, 0.55), Vector2(0.3, 0.8), Vector2(0.12, 0.95),
		Vector2(-0.12, 0.95), Vector2(-0.3, 0.8), Vector2(-0.55, 0.55), Vector2(-1.0, 0.0),
		Vector2(-0.55, -0.55), Vector2(-0.3, -0.8), Vector2(-0.12, -0.95), Vector2(0.12, -0.95),
		Vector2(0.3, -0.8), Vector2(0.55, -0.55),
	])


## Una flecha: astil de fresno, punta estrecha de acero, tres plumas (una teñida) y culatín de cuerno.
static func _arrow(kit: OK.Kit, length: float, placement: Transform3D = Transform3D.IDENTITY) -> void:
	kit.transform = placement
	kit.use(OK.surface(ASH, 0.7, 0.0, "wood", 10.0))
	kit.loft(OK.circle(6), [[0.008, 0.0045, 0.0045], [length - 0.05, 0.0045, 0.0045], [length - 0.045, 0.0, 0.0]])
	kit.use(_iron())
	kit.loft(OK.circle(6), [[length - 0.06, 0.0, 0.0], [length - 0.059, 0.0055, 0.0055], [length - 0.035, 0.0065, 0.0065],
			[length, 0.0, 0.0]], true, true)
	kit.use(OK.surface(Color(0.12, 0.1, 0.08), 0.5))
	kit.loft(OK.circle(6), [[0.0, 0.0, 0.0], [0.001, 0.005, 0.005], [0.012, 0.005, 0.005], [0.013, 0.0, 0.0]])
	for i in 3:
		kit.use(OK.surface(COCK_FEATHER if i == 0 else FEATHER, 0.9, 0.0, "", 1.0, true))
		kit.transform = placement * Transform3D(Basis(Vector3.UP, TAU * i / 3.0), Vector3.ZERO)
		# una pluma: baja delante, más alta justo antes del final
		kit.loft(OK.circle(4), [[0.03, 0.004, 0.0006, 0.004], [0.06, 0.012, 0.0006, 0.012],
				[0.15, 0.006, 0.0006, 0.006], [0.17, 0.0, 0.0, 0.004]], true, true)
	kit.transform = Transform3D.IDENTITY


static func _arrow_mesh() -> Mesh:
	var kit := OK.Kit.new()
	_arrow(kit, ARROW_LENGTH)
	return kit.commit()


## La flecha centrada y apuntando a +Z (fx_root.gd la orienta con looking_at(…, true)): para las flechas
## de los arqueros enemigos.
static func arrow_mesh_z() -> Mesh:
	return OK.shared("ranged/arrow_z", func() -> Mesh:
		var kit := OK.Kit.new()
		_arrow(kit, ARROW_LENGTH, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, -ARROW_LENGTH * 0.5)))
		return kit.commit())


## Una jabalina: astil fino de fresno, una correa de cuero donde va la mano y una punta larga y estrecha.
static func _javelin_mesh() -> Mesh:
	var kit := OK.Kit.new()
	var bottom := JAVELIN_BUTT
	var tip := bottom + JAVELIN_LENGTH
	var socket := tip - 0.27
	kit.use(OK.surface(ASH, 0.7, 0.0, "wood", 6.0))
	kit.loft(OK.circle(8), [[bottom, 0.0, 0.0], [bottom + 0.005, 0.009, 0.009], [bottom + 0.3, 0.012, 0.012],
			[socket + 0.01, 0.011, 0.011], [socket + 0.02, 0.0, 0.0]])
	kit.use(_grip())
	kit.loft(OK.circle(8), [[-0.07, 0.0145, 0.0145], [0.07, 0.0145, 0.0145]], true)
	kit.use(_iron())
	kit.loft(OK.circle(8), [[socket - 0.04, 0.0, 0.0], [socket - 0.039, 0.0135, 0.0135], [socket + 0.03, 0.008, 0.008],
			[socket + 0.12, 0.005, 0.005], [socket + 0.13, 0.0, 0.0]])
	kit.use(_blade_steel())
	kit.loft(_lens(), [[socket + 0.11, 0.006, 0.006], [socket + 0.16, 0.016, 0.007], [socket + 0.2, 0.013, 0.006],
			[tip, 0.0, 0.0]], true, true)
	return kit.commit()


## Una francisca: mango corto algo curvo y una cabeza compacta cuyo filo cae hacia delante.
static func _throwing_axe_mesh() -> Mesh:
	var kit := OK.Kit.new()
	var bottom := THROWING_AXE_BUTT
	var top := bottom + THROWING_AXE_LENGTH
	var head := top - 0.06
	kit.use(_wood())
	kit.loft(OK.squircle(10, 2.4), [
		[bottom - 0.008, 0.0, 0.0], [bottom, 0.016, 0.018], [bottom + 0.04, 0.019, 0.021, -0.004],
		[head - 0.12, 0.015, 0.018, -0.006], [top - 0.01, 0.014, 0.017, -0.002], [top, 0.0, 0.0],
	])
	kit.use(_grip())
	kit.loft(OK.circle(10), [[-0.07, 0.018, 0.02], [0.07, 0.018, 0.02]], true)
	kit.use(_iron())
	kit.loft(OK.squircle(10, 3.0), [[head - 0.035, 0.0, 0.0], [head - 0.034, 0.024, 0.022], [head + 0.035, 0.024, 0.022],
			[head + 0.036, 0.0, 0.0]])
	kit.transform = Transform3D(Basis(Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)), Vector3(0.02, head, 0.0))
	kit.loft(OK.squircle(12, 4.0), [
		[0.0, 0.032, 0.014], [0.035, 0.026, 0.009, -0.006], [0.075, 0.04, 0.006, -0.018],
		[0.105, 0.058, 0.0035, -0.026], [0.118, 0.062, 0.0012, -0.028], [0.12, 0.058, 0.0, -0.028],
	], true, true)
	kit.transform = Transform3D.IDENTITY
	kit.box(Vector3(0.03, 0.04, 0.03), Vector3(-0.03, head, 0.0))
	return kit.commit()


## Un cuchillo arrojadizo: hoja de doble filo en forma de hoja, mango envuelto en cuero y una anilla.
static func _knife_mesh() -> Mesh:
	var kit := OK.Kit.new()
	kit.use(_blade_steel())
	kit.loft(_lens(), [[0.0, 0.012, 0.004], [KNIFE_LENGTH * 0.45, 0.017, 0.0035], [KNIFE_LENGTH * 0.8, 0.011, 0.003],
			[KNIFE_LENGTH, 0.0, 0.0]], true, true)
	kit.use(_iron())
	kit.loft(OK.squircle(10, 3.0), [[-0.006, 0.0, 0.0], [-0.005, 0.02, 0.007], [0.004, 0.02, 0.007], [0.005, 0.0, 0.0]])
	kit.use(_grip())
	kit.loft(OK.squircle(8, 2.6), [[-0.1, 0.008, 0.005], [-0.005, 0.01, 0.006]])
	kit.use(_iron())
	kit.tube(PackedVector3Array([Vector3(0, -0.1, 0), Vector3(0.012, -0.11, 0), Vector3(0.016, -0.125, 0), Vector3(0, -0.138, 0),
			Vector3(-0.016, -0.125, 0), Vector3(-0.012, -0.11, 0), Vector3(0, -0.1, 0)]),
			PackedVector2Array([Vector2(0.003, 0.003), Vector2(0.003, 0.003), Vector2(0.003, 0.003), Vector2(0.003, 0.003),
			Vector2(0.003, 0.003), Vector2(0.003, 0.003), Vector2(0.003, 0.003)]), 6, Vector3.BACK)
	return kit.commit()


# ======================================================================= el arco
## Un arco largo de tejo, encordado: empuñadura, cuatro tramos de pala, dos mitades de cuerda y una flecha,
## en reposo (ver bend_bow). Hijos: 0 empuñadura, 1-2 palas interiores (con la exterior de hija), 3-4 cuerda,
## 5 flecha.
static func bow(length: float = BOW_LENGTH) -> Node3D:
	var root := Node3D.new()
	root.name = "Bow"
	var limb := length * 0.5 - BOW_GRIP
	root.set_meta("limb", limb)
	var riser := MeshInstance3D.new()
	riser.mesh = OK.shared("ranged/bow/grip", _bow_grip)
	root.add_child(riser)
	for i in 2:
		var inner := MeshInstance3D.new()
		inner.mesh = OK.shared("ranged/bow/inner/%.3f" % limb, func() -> Mesh: return _bow_limb(limb * 0.5, false))
		root.add_child(inner)
		var outer := MeshInstance3D.new()
		outer.mesh = OK.shared("ranged/bow/outer/%.3f" % limb, func() -> Mesh: return _bow_limb(limb * 0.5, true))
		inner.add_child(outer)
	for i in 2:
		var string := MeshInstance3D.new()
		string.mesh = OK.shared("ranged/bow/string", _bow_string)
		string.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(string)
	var arrow := _one("ranged/arrow", _arrow_mesh, "Arrow")
	root.add_child(arrow)
	bend_bow(root, 0.0, false)
	return root


## Tensa un arco de bow(): la cuerda vuelve `pull` m desde la empuñadura (nunca menos que en reposo) y las
## palas se doblan a la par. `nocked` muestra la flecha en la cuerda. No crea nada: vale para cada fotograma.
static func bend_bow(model: Node3D, pull: float, nocked: bool) -> void:
	if model.get_child_count() < 6:
		return
	var limb := (model.get_meta("limb", 0.57) as float) * 0.5
	var bend := clampf((pull - BOW_BRACE) / (BOW_FULL_DRAW - BOW_BRACE), 0.0, 1.0)
	var angles := _BRACED_BEND.lerp(_DRAWN_BEND, bend)
	var nock := Vector3(-maxf(pull, BOW_BRACE), ARROW_REST.y, 0.0)
	for i in 2:
		var flip := 1.0 if i == 0 else -1.0
		var inner: Node3D = model.get_child(1 + i)
		var outer: Node3D = inner.get_child(0)
		var mirror := Basis.from_scale(Vector3(1.0, flip, 1.0))
		inner.transform = Transform3D(mirror * Basis(Vector3.BACK, angles.x), Vector3(0.0, BOW_GRIP * flip, 0.0))
		outer.transform = Transform3D(Basis(Vector3.BACK, angles.y - angles.x), Vector3(0.0, limb, 0.0))
		var tip := inner.transform * (outer.transform * Vector3(0.0, limb, 0.0))
		if not nocked:
			nock.x = tip.x
		var string: Node3D = model.get_child(3 + i)
		var run := tip - Vector3(nock.x, ARROW_REST.y, 0.0)
		var along := OK.along(run)
		string.transform = Transform3D(Basis(along.x, along.y * run.length(), along.z), Vector3(nock.x, ARROW_REST.y, 0.0))
	var arrow: Node3D = model.get_child(5)
	arrow.visible = nocked
	# la flecha va a lo largo de +X con el culatín en la cuerda
	arrow.transform = Transform3D(Basis(Vector3.DOWN, Vector3.RIGHT, Vector3.BACK), Vector3(nock.x, ARROW_REST.y, ARROW_REST.z))


static func _bow_grip() -> Mesh:
	var kit := OK.Kit.new()
	var section := OK.squircle(10, 2.2)
	kit.use(OK.surface(YEW, 0.55, 0.0, "wood", 8.0))
	kit.loft(section, [[-BOW_GRIP - 0.002, 0.0, 0.0], [-BOW_GRIP, 0.017, 0.014], [BOW_GRIP, 0.017, 0.014], [BOW_GRIP + 0.002, 0.0, 0.0]])
	kit.use(_grip())
	kit.loft(section, [[-0.055, 0.02, 0.017], [0.05, 0.02, 0.017]], true)
	return kit.commit()


static func _bow_limb(length: float, outer: bool) -> Mesh:
	var kit := OK.Kit.new()
	var section := OK.squircle(8, 2.2)
	var start := 1.0 if not outer else 0.6
	var finish := 0.6 if not outer else 0.32
	kit.use(OK.surface(YEW, 0.55, 0.0, "wood", 8.0))
	kit.loft(section, [[-0.01, 0.017 * start, 0.016 * start], [length, 0.017 * finish, 0.016 * finish]], true)
	if outer:
		kit.use(OK.surface(Color(0.85, 0.8, 0.68), 0.45))
		kit.loft(OK.circle(8), [[length - 0.03, 0.006, 0.006], [length - 0.005, 0.008, 0.008], [length + 0.02, 0.0, 0.0]])
	return kit.commit()


static func _bow_string() -> Mesh:
	var kit := OK.Kit.new()
	kit.use(OK.surface(STRING, 0.8))
	kit.loft(OK.circle(4), [[0.0, 0.0018, 0.0018], [1.0, 0.0018, 0.0018]], true)
	return kit.commit()


## hero_model.gd w_mesh("arco"): el arco dentro del nodo del arma del héroe (escala 1/HERO_SCALE, vertical,
## la flecha hacia delante +Z del brazo).
static func dress_hero_bow(g: Node3D) -> Node3D:
	var b := bow()
	b.transform = Transform3D(Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)).scaled(Vector3.ONE / HERO_SCALE), Vector3.ZERO)
	g.add_child(b)
	return g
