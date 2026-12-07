## Equipo élfico visible (petición del usuario; reglas en scripts/sim/elf_gear.gd). Geometría barata y
## procedural con oath_kit.gd (mallas y materiales compartidos por todas las copias):
##   - dress_blade(g, id): la espada élfica para hero_model.gd w_mesh (convención de las armas: el origen en
##     el centro de la empuñadura, la hoja hacia +Y, filo hacia ±X, planos ±Z). Hoja en forma de hoja de
##     árbol, ligeramente curva, guarda de dos hojas que suben hacia la hoja y pomo en gota.
##   - swing_pose(p, sd, big): pose del héroe en un golpe del tipo "elfica" (hero_model.gd anim): arcos
##     rápidos que fluyen de un lado a otro (sd alterna con P.combo) con un remate que devuelve la hoja; la
##     potente es una estocada: recoge, zancada larga con el brazo extendido y la otra mano atrás.
##   - dress_hero(model, armadura): armadura de hojas de plata sobre el héroe (tres bandas de láminas,
##     hombreras en hoja, faldar de hojas). Se quita al cambiar de armadura.
##   - dress_civ(cv, kind): los elfos de la civilización (creature_visual.gd, glTF) cambian su espada por la
##     élfica (la misma posición en la mano) y llevan la armadura en los huesos Chest / UpperArm / Pelvis.
extends RefCounted

const OK := preload("res://scripts/game/oath_kit.gd")
const Gear := preload("res://scripts/sim/elf_gear.gd")

const SILVER := Color(0.66, 0.76, 0.74)
const TRIM := Color(0.8, 0.7, 0.42)
const SILK := Color(0.16, 0.34, 0.24)
const GRIP := Color(0.12, 0.26, 0.18)
const BLADE_L := 0.8 # de la guarda a la punta
const BLADE_BASE := 0.05
const GRIP_L := 0.2


# ======================================================================= espada
static func _steel(glow: Color) -> Material:
	if glow.a > 0:
		return OK.shared("elfg/glow/" + glow.to_html(), func() -> Material:
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.78, 0.9, 0.86).lerp(glow, 0.25)
			m.metallic = 0.9
			m.roughness = 0.2
			m.emission_enabled = true
			m.emission = glow
			m.emission_energy_multiplier = 0.7
			return m)
	return OK.surface(Color(0.86, 0.9, 0.9), 0.22, 0.9)


static func _lens() -> PackedVector2Array:
	return PackedVector2Array([Vector2(1, 0), Vector2(0.5, 0.6), Vector2(0, 1), Vector2(-0.5, 0.6), Vector2(-1, 0),
		Vector2(-0.5, -0.6), Vector2(0, -1), Vector2(0.5, -0.6)])


## Malla de la espada élfica (glow a = 0: plata sin brillo).
static func blade_mesh(glow := Color(0, 0, 0, 0)) -> Mesh:
	var key := "elfg/blade/" + (glow.to_html() if glow.a > 0 else "-")
	return OK.shared(key, func() -> Mesh:
		var kit := OK.Kit.new()
		# hoja: estrecha en la guarda, vientre de hoja de árbol a dos tercios y punta fina; curva hacia -X
		kit.use(_steel(glow))
		var rings: Array = []
		var n := 12
		for i in n + 1:
			var t := float(i) / n
			var w := lerpf(0.016, 0.032, sin(minf(t / 0.62, 1.0) * PI * 0.5))
			if t > 0.62:
				w = 0.032 * cos((t - 0.62) / 0.38 * PI * 0.5)
			var th := lerpf(0.0055, 0.003, t) if i < n else 0.0
			rings.append([BLADE_BASE + BLADE_L * t, maxf(w, 0.0), th, -0.07 * t * t + 0.01 * sin(t * PI), 0.0])
		kit.loft(_lens(), rings, true, true)
		# guarda: dos hojas que nacen del centro y suben abrazando la hoja
		kit.use(OK.surface(TRIM, 0.35, 0.85))
		for s: float in [-1.0, 1.0]:
			var path := PackedVector3Array([Vector3(0, 0.03, 0), Vector3(s * 0.05, 0.035, 0), Vector3(s * 0.085, 0.07, 0),
				Vector3(s * 0.07, 0.13, 0)])
			kit.tube(path, PackedVector2Array([Vector2(0.012, 0.009), Vector2(0.016, 0.008), Vector2(0.011, 0.006),
				Vector2(0.0, 0.0)]), 6)
		kit.ball(Vector3(0.022, 0.018, 0.016), Vector3(0, 0.035, 0), 8, 5)
		# empuñadura forrada de seda verde y pomo en gota
		kit.use(OK.surface(GRIP, 0.7, 0.0, "leather", 18.0))
		kit.loft(OK.circle(8), [[0.025, 0.0, 0.0], [0.024, 0.014, 0.012], [-GRIP_L * 0.5, 0.012, 0.011],
			[-GRIP_L, 0.014, 0.012], [-GRIP_L - 0.001, 0.0, 0.0]])
		kit.use(OK.surface(TRIM, 0.35, 0.85))
		kit.loft(OK.circle(8), [[-GRIP_L - 0.005, 0.0, 0.0], [-GRIP_L, 0.016, 0.016], [-GRIP_L - 0.03, 0.02, 0.02],
			[-GRIP_L - 0.065, 0.0, 0.0]])
		return kit.commit())


## La espada como hijo "Blade" de g (hero_model.gd w_mesh). Devuelve g.
static func dress_blade(g: Node3D, id: String) -> Node3D:
	var W: Dictionary = load("res://scripts/data/ref_data.gd").wpn(id)
	var glow := String(W.get("glow", ""))
	var mi := MeshInstance3D.new()
	mi.name = "Blade"
	mi.mesh = blade_mesh(Color(glow) if glow != "" else Color(0, 0, 0, 0))
	g.add_child(mi)
	g.set_meta("elven", true)
	return g


# ======================================================================= golpes
static func _seg(p: float, a: float, b: float) -> float:
	return clampf((p - a) / (b - a), 0.0, 1.0)


static func _E(a: float, b: float, x: float) -> float:
	return lerpf(a, b, x * x * (3.0 - 2.0 * x))


## Pose de un golpe "elfica" en el progreso p (0..1), lado sd (±1), big = estocada. Claves: aR, aRz, aL, aLz,
## tw (giro del torso), lean, lL, lR, bz (avance del cuerpo), hx (muñeca).
static func swing_pose(p: float, sd: float, big: bool) -> Dictionary:
	if big:
		# recoge (0-.32), zancada con el brazo extendido (.32-.55), aguanta y vuelve con calma (.7-1)
		var w := _seg(p, 0.0, 0.32)
		var s := _seg(p, 0.32, 0.55)
		var r := _seg(p, 0.7, 1.0)
		var coil := w * (1.0 - s)
		var out := s * (1.0 - r)
		var k := (w * 0.3 + s) * (1.0 - r)
		return {"aR": -0.9 + 0.35 * coil - 0.72 * out, "aRz": -0.1 + 0.15 * coil, "aL": -0.35 * coil + 0.55 * out,
			"aLz": 0.25 + 0.35 * out, "tw": 0.65 * coil - 0.3 * out, "lean": -0.08 * coil + 0.4 * out,
			"lL": -0.65 * k, "lR": 0.5 * k, "bz": -0.1 * coil + 0.36 * out, "hx": lerpf(2.2, PI, maxf(w, s) * (1.0 - r))}
	# arco fluido: la hoja sube al lado contrario (0-.22), barre en diagonal (.22-.6) y un giro de muñeca
	# la devuelve a la guardia (.6-1) sin parar el movimiento
	var w2 := _seg(p, 0.0, 0.22)
	var s2 := _seg(p, 0.22, 0.6)
	var r2 := _seg(p, 0.6, 1.0)
	var swing := sin(s2 * PI)
	var step := sin(p * PI)
	return {"aR": -1.2 + _E(0.0, -0.9, w2) + _E(0.0, 0.95, s2) - 0.15 * r2, "aRz": sd * (_E(0.0, -0.6, w2) + _E(0.0, 1.25, s2) - _E(0.0, 0.65, r2)),
		"aL": -0.45 - 0.45 * swing, "aLz": 0.3 + 0.35 * swing, "tw": sd * (_E(0.0, 0.9, w2) - _E(0.0, 2.3, s2) + _E(0.0, 1.4, r2)),
		"lean": 0.08 + 0.16 * s2 - 0.12 * r2, "lL": -0.3 * step, "lR": 0.24 * step, "bz": 0.05 * swing,
		"hx": 1.9 + 0.45 * swing}


# ======================================================================= armadura
static func _plate() -> Material:
	return OK.surface(SILVER, 0.3, 0.85)


static func _trim() -> Material:
	return OK.surface(TRIM, 0.35, 0.85)


static func _silk() -> Material:
	return OK.surface(SILK, 0.8, 0.0, "cloth", 6.0, true)


## Una hoja plana: nace en `at`, crece hacia `dir` `l` metros, `w` de ancho, mirando hacia `out`.
static func _leaf(kit: OK.Kit, at: Vector3, dir: Vector3, out: Vector3, l: float, w: float, th := 0.006) -> void:
	var y := dir.normalized()
	var z := (out - y * out.dot(y)).normalized()
	kit.transform = Transform3D(Basis(y.cross(z), y, z), at)
	kit.loft(_lens(), [[0.0, 0.0, 0.0], [l * 0.22, w * 0.8, th], [l * 0.55, w, th], [l * 0.85, w * 0.55, th * 0.8], [l, 0.0, 0.0]], true, true)
	kit.transform = Transform3D.IDENTITY


## Coraza de tres bandas de láminas (cada una se abre un poco abajo y monta sobre la siguiente), hoja dorada
## en el pecho y cuello de seda. Medidas del torso: arriba (y, radio) → abajo (y, radio), zs = fondo / ancho.
static func chest_mesh(key: String, top: float, bot: float, r_top: float, r_bot: float, zs: float, cz := 0.0) -> Mesh:
	return OK.shared("elfg/chest/" + key, func() -> Mesh:
		var kit := OK.Kit.new()
		kit.use(_plate())
		var bands := 3
		var h := (top - bot) / bands
		for b in bands:
			var y0 := top - b * h
			var y1 := y0 - h * 1.18
			var r0 := lerpf(r_top, r_bot, float(b) / bands) * 1.04
			var r1 := lerpf(r_top, r_bot, float(b + 1) / bands) * 1.12
			kit.loft(OK.circle(18), [[y1, r1, r1 * zs, 0.0, cz], [y0, r0, r0 * zs, 0.0, cz]], true, false)
		kit.use(_trim())
		for b in bands:
			var y1 := top - b * h - h * 1.18
			var r1 := lerpf(r_top, r_bot, float(b + 1) / bands) * 1.13
			kit.loft(OK.circle(18), [[y1 - 0.006, r1, r1 * zs, 0.0, cz], [y1 + 0.008, r1, r1 * zs, 0.0, cz]], true, false)
		# hoja dorada en el pecho
		var front := cz + r_top * zs * 1.08
		_leaf(kit, Vector3(0, top - h * 0.35, front), Vector3(0, -1, 0.12), Vector3(0, 0, 1), h * 1.7, r_top * 0.28, 0.008)
		kit.use(_silk())
		kit.loft(OK.circle(14), [[top - 0.01, r_top * 0.72, r_top * 0.72 * zs, 0.0, cz], [top + h * 0.35, r_top * 0.55, r_top * 0.55 * zs, 0.0, cz]], true, false)
		return kit.commit())


## Hombrera: dos hojas curvas superpuestas sobre el hombro (local del brazo: el hombro en el origen, -Y abajo,
## +X hacia fuera).
static func pauldron_mesh(key: String, size: float) -> Mesh:
	return OK.shared("elfg/paul/" + key, func() -> Mesh:
		var kit := OK.Kit.new()
		kit.use(_plate())
		kit.ball(Vector3(1.0, 0.55, 0.95) * size, Vector3(0.1 * size, 0.1 * size, 0), 12, 6)
		kit.ball(Vector3(0.85, 0.5, 0.82) * size, Vector3(0.18 * size, -0.35 * size, 0), 12, 6)
		kit.use(_trim())
		_leaf(kit, Vector3(0.6 * size, 0.2 * size, 0), Vector3(0.5, -1, 0), Vector3(1, 0.3, 0), size * 1.5, size * 0.35, 0.005)
		return kit.commit())


## Faldar: hojas que cuelgan alrededor de las caderas (centro en el origen, radio r, de y hacia abajo l).
static func skirt_mesh(key: String, r: float, l: float, zs: float, n := 11) -> Mesh:
	return OK.shared("elfg/skirt/" + key, func() -> Mesh:
		var kit := OK.Kit.new()
		kit.use(_silk())
		kit.loft(OK.circle(16), [[-l * 0.75, r * 1.12, r * 1.12 * zs], [0.0, r * 0.98, r * 0.98 * zs]], true, false)
		kit.use(_plate())
		for i in n:
			var a := -PI * 0.8 + PI * 1.6 * i / (n - 1) # delante y a los lados (atrás queda la seda)
			var out := Vector3(sin(a), 0.0, cos(a) * zs).normalized()
			var at := Vector3(sin(a) * r * 1.05, 0.0, cos(a) * r * 1.05 * zs)
			_leaf(kit, at, Vector3(out.x * 0.28, -1, out.z * 0.28), out, l, r * 0.2, 0.005)
		return kit.commit())


# ======================================================================= héroe
## Pone o quita la armadura élfica del héroe (hero_model.gd) según lo equipado. Barato si no cambia.
static func dress_hero(model, armadura) -> void:
	if model == null or model.g == null:
		return
	var want: bool = armadura != null and String(armadura) == Gear.ARMOR
	if bool(model.g.get_meta("elf_arm", false)) == want:
		return
	model.g.set_meta("elf_arm", want)
	for n in [model.body, model.arm_l, model.arm_r]:
		for c in n.get_children():
			if String(c.name).begins_with("ElfArmor"):
				n.remove_child(c)
				c.free()
	if not want:
		return
	# torso del héroe (hero_model.gd build): cilindro de radio .15 arriba (y .37) a .18 abajo (y -.05)
	var chest := MeshInstance3D.new()
	chest.name = "ElfArmorChest"
	chest.mesh = chest_mesh("hero", 0.36, 0.0, 0.17, 0.188, 1.0)
	model.body.add_child(chest)
	var skirt := MeshInstance3D.new()
	skirt.name = "ElfArmorSkirt"
	skirt.mesh = skirt_mesh("hero", 0.185, 0.14, 1.0)
	skirt.position = Vector3(0, -0.02, 0)
	model.body.add_child(skirt)
	for a in [model.arm_l, model.arm_r]:
		var p := MeshInstance3D.new()
		p.name = "ElfArmorPauldron"
		p.mesh = pauldron_mesh("hero", 0.075)
		if a == model.arm_l: # sin escala negativa (daría la vuelta a las caras): media vuelta
			p.rotation.y = PI
		a.add_child(p)


# ======================================================================= elfos de la civilización
## Espada y armadura élficas sobre un elfo glTF (creature_visual.gd), según elf_gear.gd NPC_GEAR.
static func dress_civ(cv: Node3D, kind: String, armor := true) -> void: # armor=false: el cuerpo de IA ya la lleva
	var gear: Array = Gear.npc_gear(kind)
	var skel: Skeleton3D = cv.get("skel_ref")
	if gear.is_empty() or skel == null:
		return
	var old: Node3D = cv.get("sword")
	if old is MeshInstance3D and old.visible and old.get_parent() != null:
		var blade := MeshInstance3D.new()
		blade.name = "ElfBlade"
		var W: Dictionary = load("res://scripts/data/ref_data.gd").wpn(String(gear[0]))
		var glow := String(W.get("glow", ""))
		blade.mesh = blade_mesh(Color(glow) if glow != "" else Color(0, 0, 0, 0))
		blade.transform = fit_to(old as MeshInstance3D)
		old.get_parent().add_child(blade)
		old.visible = false
		cv.set("sword", blade)
		cv.set_meta("elf_blade", String(gear[0]))
	if armor and gear.size() > 1 and String(gear[1]) == Gear.ARMOR:
		_civ_armor(cv, skel)
		cv.set_meta("elf_armor", String(gear[1]))


## Transformación (en el espacio del padre de `old`) que pone la espada élfica donde estaba la espada del
## modelo: la empuñadura en la mano, la punta hacia la punta vieja, la curva hacia el mismo lado.
static func fit_to(old: MeshInstance3D) -> Transform3D:
	var xf := old.transform
	var hand := xf.affine_inverse() * Vector3.ZERO # el hueso de la mano, en el espacio de la malla
	var verts: PackedVector3Array = old.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for si in range(1, old.mesh.get_surface_count()):
		verts.append_array(old.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX])
	var tip := hand
	for v in verts:
		if v.distance_squared_to(hand) > tip.distance_squared_to(hand):
			tip = v
	var y := (tip - hand).normalized()
	var ln := hand.distance_to(tip)
	# lado de la curva: media de los vértices a media hoja, fuera del eje
	var mid := Vector3.ZERO
	var nm := 0
	for v in verts:
		var t := (v - hand).dot(y) / maxf(ln, 0.001)
		if t > 0.4 and t < 0.6:
			mid += v
			nm += 1
	var x := Vector3.RIGHT
	if nm > 0:
		mid /= nm
		var off := mid - (hand + y * (mid - hand).dot(y))
		if off.length() > 0.002:
			x = -off.normalized() # la élfica se curva hacia -X
	x = (x - y * x.dot(y)).normalized()
	if x.length() < 0.5:
		x = OK.along(y).x
	var z := x.cross(y)
	var s := ln / (BLADE_BASE + BLADE_L)
	return xf * Transform3D(Basis(x, y, z).scaled_local(Vector3.ONE * s), hand)


## Coraza, hombreras y faldar en los huesos del elfo (medidas del glTF: pecho a 1,16-1,45 m, hombros a
## ±,16 a 1,48 m, cadera a ,98 m).
static func _civ_armor(cv: Node3D, skel: Skeleton3D) -> void:
	var CV = load("res://scripts/game/creature_visual.gd")
	var parts := [
		["Chest", "ElfArmorChest", chest_mesh("elf", 1.43, 1.08, 0.13, 0.135, 0.82, 0.03), Transform3D.IDENTITY],
		["Pelvis", "ElfArmorSkirt", skirt_mesh("elf", 0.15, 0.24, 0.85), Transform3D(Basis(), Vector3(0, 1.03, 0.02))],
		["UpperArm.L", "ElfArmorPauldronL", pauldron_mesh("elf", 0.07), Transform3D(Basis(), Vector3(0.175, 1.5, 0.02))],
		["UpperArm.R", "ElfArmorPauldronR", pauldron_mesh("elf", 0.07), Transform3D(Basis(Vector3.UP, PI), Vector3(-0.175, 1.5, 0.02))],
	]
	for pt in parts:
		var bi := skel.find_bone(pt[0])
		if bi < 0:
			continue
		var rest := skel.get_bone_global_rest(bi)
		var mi := MeshInstance3D.new()
		mi.name = pt[1]
		mi.mesh = pt[2]
		mi.transform = rest.affine_inverse() * (pt[3] as Transform3D)
		CV._bone_attachment(skel, pt[0]).add_child(mi)
