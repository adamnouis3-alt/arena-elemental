## Jinetes de la Sombra: aspecto (petición del usuario; reglas en scripts/sim/shadow_riders.gd). Poco detalle de
## modelo, el cuidado va en el movimiento:
##   - Corcel sombrío (build_steed / animate_steed): el caballo de oath_horse.gd (su esqueleto y su paso) dentro de
##     un nodo "Bulk" más ancho y alto (BULK), con pelaje casi negro, ojos rojos emisivos con halo, placas de
##     barda oscura sueltas y torcidas sobre cruz, cuello, flancos y grupa (BoneAttachment3D: botan con el
##     cuerpo), jirones de gualdrapa que ondean con la velocidad y bruma oscura que se queda atrás de los cascos
##     (CPUParticles3D en espacio de mundo). Paso pesado: trote / galope de oath_horse.gd con la zancada
##     compensada a la escala, y el encabritado (pose 6): el cuerpo gira sobre los cascos traseros y las patas
##     delanteras se recogen y patean. Nodo "Seat" en lo alto de la silla (shadow_riders.gd SEAT_Y).
##   - Jinete espectral y Heraldo (after_anim, desde creature_visual.gd): el cuerpo del caballero espectral
##     (look) con capa larga de jirones y placas rotas; el Heraldo, con yelmo alto de puntas, rostro vacío con
##     ojos rojos, capa más larga, la espada larga del caballero en la derecha y el mayal (flail_chain.gd) en la
##     izquierda; aura roja que se oscurece y crece en la fase 2. Montados van pegados a la silla del corcel
##     (piernas a horcajadas, inclinados al galope); poses de espada al pasar, del alarido, del mayal girando
##     sobre la cabeza y, a pie, barrido / golpe por encima / estocada, medidas desde que cambia o.pose (así se
##     ven igual en los clientes de co-op).
##   - fx_update (desde fx_root.gd): viñeta oscura del miedo, grieta y fuego oscuro del golpe del mayal, manchas
##     oscuras, onda del alarido. Nada aquí toca la simulación ni usa w.rnd.
extends RefCounted

const H := preload("res://scripts/game/oath_horse.gd")
const OK := preload("res://scripts/game/oath_kit.gd")
const MM := preload("res://scripts/game/mob_models.gd")
const HM := preload("res://scripts/game/horse_mesh.gd")
const SR := preload("res://scripts/sim/shadow_riders.gd")

const BULK := Vector3(1.22, 1.06, 1.06)
const EYE_RED := Color(1.0, 0.08, 0.04)
const IRON := Color(0.05, 0.048, 0.055)
const CLOTH := Color(0.035, 0.03, 0.035)
const LEATHER := Color(0.08, 0.05, 0.04)
const REAR_MAX := 0.95 # rad
const RIDER_KINDS := ["jinete_espectral", "heraldo_sombra"]


static func _mat(b, c: Color, rough := 0.85, metal := 0.0, two := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if two:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if b != null:
		b.append(m)
	return m


static func _glow_mat(c: Color, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(c.r * e, c.g * e, c.b * e)
	return m


static func _mi(mesh: Mesh, m: Material, pos: Vector3, parent: Node3D, rot := Vector3.ZERO, scl := Vector3.ONE, nm := "") -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.mesh = mesh
	o.material_override = m
	o.position = pos
	o.rotation = rot
	o.scale = scl
	if nm != "":
		o.name = nm
	parent.add_child(o)
	return o


static func _box(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b


static func _sph(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 8
	s.rings = 5
	return s


static func _cone(r: float, h: float, seg := 5) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = 0.0
	c.bottom_radius = r
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c


static func _cyl(rt: float, rb: float, h: float, seg := 8) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c


## Deterministic jitter in [-1, 1] (no RNG: the same horse looks the same everywhere).
static func _j(i: int, k: int) -> float:
	return float(absi(hash([i, k, 4721])) % 2001) / 1000.0 - 1.0


# ======================================================================= the steed
static func steed_body_mesh() -> ArrayMesh:
	return OK.shared("horse/body/sombra", func() -> ArrayMesh:
		var c := Color(0.028, 0.022, 0.026)
		var colours := {"coat": c, "hair": Color(0.012, 0.01, 0.012), "points": Color(0.016, 0.013, 0.015), "socks": [],
			"face": "", "muzzle": Color(0.02, 0.012, 0.014)}
		var kit := OK.SkinKit.new()
		kit.use(H.hide_material())
		H._body(kit, colours)
		H._neck_and_head(kit, colours)
		H._tail(kit, colours)
		for leg in 4:
			H._leg(kit, colours, leg)
		return kit.commit())


## A BoneAttachment3D on bone `bone` of the horse skeleton.
static func _att(skel: Skeleton3D, bone: int, nm: String) -> BoneAttachment3D:
	var a := BoneAttachment3D.new()
	a.name = nm
	skel.add_child(a)
	a.bone_idx = bone
	return a


## Places `n` (built in horse-frame coordinates) under attachment `a` of bone `bone`.
static func _on_bone(n: Node3D, bone: int, rest: Array, pos: Vector3, rot := Vector3.ZERO) -> void:
	var inv: Transform3D = (rest[bone] as Transform3D).affine_inverse()
	n.transform = inv * Transform3D(Basis.from_euler(rot), pos)


## Dark smoke puffs (world space, so they trail behind): `box` the emitting volume, drifting `dir`.
static func _smoke(nm: String, parent: Node3D, pos: Vector3, box: Vector3, dir: Vector3, amount: int, life: float, size: float, dark: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = nm
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = box
	p.position = pos
	p.direction = dir
	p.spread = 35.0
	p.gravity = Vector3(0, 0.35, 0)
	p.initial_velocity_min = 0.35 # they must drift apart: slowed puffs pile up into a solid black ball
	p.initial_velocity_max = 0.75
	p.damping_min = 0.05
	p.damping_max = 0.2
	p.angular_velocity_min = -60.0
	p.angular_velocity_max = 60.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.1
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.3))
	curve.add_point(Vector2(0.5, 1.0))
	curve.add_point(Vector2(1, 1.7))
	p.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(dark, dark, dark * 1.1, 0.0))
	grad.set_color(1, Color(dark * 0.8, dark * 0.8, dark * 0.9, 0.0))
	grad.add_point(0.25, Color(dark, dark, dark * 1.1, 0.2))
	grad.add_point(0.65, Color(dark * 0.9, dark * 0.9, dark, 0.1))
	p.color_ramp = grad
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mm.vertex_color_use_as_albedo = true
	mm.albedo_texture = MM.glow_tex()
	mm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	q.material = mm
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	return p


## mob_models.gd hook (kind corcel_sombrio): into builder `b` (b.root, b.mats, b.extra). After the user's
## reference picture (2026-12-06): the AI-made horse (horse_mesh.gd) in a black coat, burning red eyes, smoke
## snorted from the nostrils and smoking off the mane and tail, a thorned chanfron, a spiked breastplate whose
## points hang like torn wings, and a black war saddle on a mail pad.
static func build_steed(b, _opt: Dictionary) -> void:
	var bulk := Node3D.new()
	bulk.name = "Bulk"
	bulk.scale = BULK
	b.root.add_child(bulk)
	var g = H.Gait.new()
	g.build(bulk, "sombra")
	if g.ai:
		g.body.mesh = HM.coat_mesh("sombra", false) # its own burning eyes below
	else: # no baked hide: the procedural one
		g.body.mesh = steed_body_mesh()
	g.coat = "sombra"
	for mi in [g.body, g.tack]:
		var m: Mesh = (mi as MeshInstance3D).mesh
		for i in m.get_surface_count():
			var dup := m.surface_get_material(i).duplicate() as Material
			(mi as MeshInstance3D).set_surface_override_material(i, dup)
			b.mats.append(dup)
	var skel: Skeleton3D = g.skel
	var rest: Array = H.rest_pose()
	var iron := _mat(b.mats, Color(0.17, 0.17, 0.2), 0.35, 0.3, true) # dark steel, light enough to read on the black hide
	var edge := _mat(b.mats, Color(0.36, 0.35, 0.4), 0.3, 0.3, true) # worn steel on the points and rims
	var leather := _mat(b.mats, Color(0.13, 0.095, 0.08), 0.75, 0.0, true) # black war leather
	var mail := OK.surface(Color(0.2, 0.2, 0.22), 0.5, 0.7, "mail", 6.0, true)
	var trunk := _att(skel, H.TRUNK, "TrunkGear")
	var head := _att(skel, H.HEAD, "HeadGear")
	var t_inv: Transform3D = (rest[H.TRUNK] as Transform3D).affine_inverse()
	var h_inv: Transform3D = (rest[H.HEAD] as Transform3D).affine_inverse()
	var muzzle: Vector3 = HM.MUZZLE if g.ai else H.head_frame() * Vector3(0, H.HEAD_LENGTH, 0)
	var eye_at: Vector3 = HM.EYE if g.ai else H.head_frame() * Vector3(0.085, 0.13, 0.045)
	# --- the burning eyes, set in the sockets
	var eye := _glow_mat(EYE_RED, 3.2)
	var eyes: Array = []
	for side in [-1.0, 1.0]:
		var e := MeshInstance3D.new()
		e.name = "EyeL" if side < 0 else "EyeR"
		e.mesh = _sph(0.03)
		e.material_override = eye
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		head.add_child(e)
		e.transform = h_inv * Transform3D(Basis.from_scale(Vector3(0.75, 1.0, 1.2)), Vector3(eye_at.x * side, eye_at.y, eye_at.z))
		eyes.append(MM.glow_sprite(EYE_RED, 0.6, 0.2, Vector3.ZERO, e, "GlowEye"))
	if g.ai:
		# --- barding cut from the hide (horse_mesh.gd): chanfron, breastplate, mail pad, seat and thorns
		var plates: Dictionary = HM.barding()
		var looks := {"chanfron": iron, "breast": iron, "pad": mail, "seat": leather, "thorns": edge}
		for part in ["chanfron", "breast", "pad", "seat", "thorns"]:
			var pl := MeshInstance3D.new()
			pl.name = "Plate" + String(part).capitalize()
			pl.mesh = plates[part]
			pl.material_override = looks[part]
			pl.skin = H.skin()
			pl.skeleton = NodePath("..")
			skel.add_child(pl)
	# --- stirrups and girth (the seat, pommel and cantle are the "seat" plate)
	for side in [-1.0, 1.0]:
		var leather_strap := _mi(_box(0.012, 0.36, 0.035), leather, Vector3.ZERO, trunk)
		leather_strap.transform = t_inv * Transform3D(Basis(Vector3.FORWARD, side * 0.12), Vector3(side * 0.33, 1.1, -0.05))
		var iron_ring := _mi(_box(0.012, 0.09, 0.11), edge, Vector3.ZERO, trunk, Vector3.ZERO, Vector3.ONE, "Saddle")
		iron_ring.transform = t_inv * Transform3D(Basis(Vector3.FORWARD, side * 0.12), Vector3(side * 0.35, 0.9, -0.05))
	var girth := _mi(_box(0.66, 0.05, 0.07), leather, Vector3.ZERO, trunk)
	girth.transform = t_inv * Transform3D(Basis.IDENTITY, Vector3(0, 0.79, -0.12))
	var seat := Node3D.new()
	seat.name = "Seat"
	trunk.add_child(seat)
	_on_bone(seat, H.TRUNK, rest, H.SEAT)
	# --- smoke: snorted from the nostrils, curling off the mane and the tail
	var breath := _smoke("Breath", head, Vector3.ZERO, Vector3(0.05, 0.02, 0.03), Vector3(0, -0.2, -1), 26, 1.5, 0.3, 0.3)
	breath.transform = h_inv * Transform3D(Basis.IDENTITY, muzzle + Vector3(0, -0.02, -0.04))
	breath.initial_velocity_min = 0.6
	breath.initial_velocity_max = 1.1
	var mane_att := _att(skel, H.MANE2, "ManeSmoke")
	var mane_smoke := _smoke("ManeSmoke", mane_att, Vector3.ZERO, Vector3(0.12, 0.08, 0.2), Vector3(0, 1, 0.4), 18, 1.4, 0.3, 0.1)
	mane_smoke.transform = (rest[H.MANE2] as Transform3D).affine_inverse() * Transform3D(Basis.IDENTITY, g.neck_mid + Vector3(0, 0.12, 0.12))
	var tail_att := _att(skel, H.TAIL2, "TailSmoke")
	var tail_smoke := _smoke("TailSmoke", tail_att, Vector3.ZERO, Vector3(0.12, 0.3, 0.08), Vector3(0, 1, 0.5), 18, 1.3, 0.3, 0.1)
	tail_smoke.transform = (rest[H.TAIL2] as Transform3D).affine_inverse() * Transform3D(Basis.IDENTITY, g.tail_mid + Vector3(0, -0.2, 0.05))
	var rags: Array = []
	# dark mist trailing from the hooves (world-space particles left behind)
	var mist := CPUParticles3D.new()
	mist.name = "HoofMist"
	mist.amount = 36
	mist.lifetime = 1.3
	mist.preprocess = 1.3
	mist.local_coords = false
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	mist.emission_box_extents = Vector3(0.3, 0.05, 0.6)
	mist.position = Vector3(0, 0.12, 0)
	mist.direction = Vector3(0, 1, 0)
	mist.spread = 60.0
	mist.gravity = Vector3(0, 0.25, 0)
	mist.initial_velocity_min = 0.2 # drifting apart, or standing still they pile into a black ball
	mist.initial_velocity_max = 0.5
	mist.scale_amount_min = 0.6
	mist.scale_amount_max = 1.4
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(0.4, 1.0))
	curve.add_point(Vector2(1, 1.6))
	mist.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(0.06, 0.04, 0.07, 0.0))
	grad.set_color(1, Color(0.04, 0.03, 0.05, 0.0))
	grad.add_point(0.25, Color(0.07, 0.05, 0.08, 0.26))
	mist.color_ramp = grad
	var q := QuadMesh.new()
	q.size = Vector2(0.55, 0.55)
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mm.vertex_color_use_as_albedo = true
	mm.albedo_texture = MM.glow_tex()
	mm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	q.material = mm
	mist.mesh = q
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.root.add_child(mist)
	b.extra.horse = g
	b.extra.head = g.head_node
	b.extra.seat = seat
	b.extra.steed = {"g": g, "bulk": bulk, "rags": rags, "mist": mist, "eyes": eyes, "rear": 0.0, "kick": 0.0,
			"breath": breath, "smoke": [mane_smoke, tail_smoke]}


## creature_visual.gd hook (kind corcel_sombrio): heavy gait, rearing (o.pose 6), rags, mist, eye flicker.
static func animate_steed(v: Node3D, o: Dictionary, sp: float, t: float, dt: float) -> void:
	var ex: Dictionary = v.get_meta("mm_extra", {})
	var S = ex.get("steed")
	if S == null:
		return
	var g = S.g
	g.set_tack(false)
	var rear_on := int(o.get("pose", 0)) == SR.POSE_REAR
	S.rear = move_toward(float(S.rear), 1.0 if rear_on else 0.0, dt * (3.2 if rear_on else 2.2))
	var r: float = float(S.rear)
	var rs := r * r * (3.0 - 2.0 * r)
	# the horse's own gait, its stride matched to the bigger body (feet do not slide); heavy: no grazing
	var gs := sp / BULK.z * (1.0 - rs)
	g.pose(gs, dt, false, bool(o.get("air", false)))
	v.set_meta("steed_sp", sp)
	# rearing: pivot on the hind hooves, forelegs tucked and pawing
	var bulk: Node3D = S.bulk
	var pivot := Vector3(0, 0, -H.HIND_SOLE.z * H.SCALE * BULK.z)
	var ang := -REAR_MAX * rs
	bulk.transform = Transform3D(Basis.IDENTITY, pivot) * Transform3D(Basis(Vector3.RIGHT, ang), Vector3.ZERO) \
		* Transform3D(Basis.IDENTITY, -pivot) * Transform3D(Basis.from_scale(BULK), Vector3.ZERO)
	if rs > 0.02:
		S.kick = float(S.kick) + dt * 9.0
		for leg in 2:
			var home: Vector3 = H.home(leg)
			var paw := sin(float(S.kick) + leg * PI)
			var tucked := home + Vector3(0, 0.55 + 0.14 * paw, 0.16 + 0.12 * cos(float(S.kick) + leg * PI))
			var sole := home.lerp(tucked, rs)
			var joints: PackedVector3Array = H.solve_leg(leg, Transform3D.IDENTITY, sole, -0.8 * rs, -1.4 * rs)
			var first: int = H.LEG0 + 5 * leg
			for k in joints.size() - 1:
				g.skel.set_bone_pose(first + k, H.segment(joints[k], joints[k + 1], Vector3.RIGHT))
	# rags stream back with the speed and flap
	var stream := clampf(sp / 14.0, 0.0, 1.0)
	for R in S.rags:
		var piv: Node3D = R[0]
		var i: float = R[2]
		piv.rotation.x = -0.9 * stream - 0.25 * rs + sin(t * (3.0 + 9.0 * stream) + i * 1.7) * (0.06 + 0.18 * stream)
	var mist: CPUParticles3D = S.mist
	var shown := v.is_visible_in_tree()
	mist.emitting = shown
	mist.speed_scale = 0.8 + clampf(sp / 10.0, 0.0, 1.2)
	# it snorts smoke every few breaths (harder when galloping or rearing); the mane and tail always smoke
	if S.has("breath"):
		var snort := sin(t * (1.4 + clampf(sp / 12.0, 0.0, 1.0)) + float(o.get("wob", 0.0)) * 3.0)
		(S.breath as CPUParticles3D).emitting = shown and (snort > 0.35 or rs > 0.3)
		for p in S.smoke:
			(p as CPUParticles3D).emitting = shown
	var fl := 0.65 + 0.15 * sin(t * 11.0 + float(o.get("wob", 0.0))) + 0.25 * rs
	for e in S.eyes:
		var m := (e as MeshInstance3D).material_override as StandardMaterial3D
		m.albedo_color.a = clampf(fl, 0.0, 1.0)


# ======================================================================= the riders
## creature_visual.gd hook (o.kind jinete_espectral / heraldo_sombra), after its own animation.
static func after_anim(v: Node3D, o: Dictionary, dt: float) -> void:
	var ex: Dictionary = v.get_meta("mm_extra", {})
	if ex.is_empty():
		return
	var leader := String(o.get("kind", "")) == SR.LEADER
	if not v.has_meta("sr_dressed"):
		dress(v, ex, leader)
	var D: Dictionary = v.get_meta("sr_dressed")
	# time since the pose changed (the clients see the same pose: the same animation)
	var pose := int(o.get("pose", 0))
	if pose != int(D.pose):
		D.pose = pose
		D.pt = 0.0
	var rate := SR.PH2_RATE if leader and float(o.get("hp", 1.0)) < float(o.get("max", 1.0)) * SR.PH2_HP else 1.0
	D.pt = float(D.pt) + dt * rate
	var af := int(o.get("af", 0))
	if (af & 2) and not D.get("wnd", false):
		D.wnd = true
	elif not (af & 2) and D.get("wnd", false):
		D.wnd = false
		D.st = 0.0 # strike begins as the wind-up ends
	D.st = float(D.get("st", 9.0)) + dt
	var seated := String(o.get("srd", "")) != ""
	var gal := 0.0
	if seated:
		gal = _seat(v, o, dt)
	var aL: Node3D = ex.get("aL")
	var aR: Node3D = ex.get("aR")
	var torso: Node3D = ex.get("torso")
	var head: Node3D = ex.get("head")
	var k := minf(1.0, dt * 14.0)
	var pt: float = D.pt
	match pose:
		SR.POSE_SWORD: # from the saddle: raised back, then a falling cut out to the sword side
			if af & 2:
				_arm(aR, -2.6, 0.5, k)
			else:
				var s := clampf(float(D.st) / 0.3, 0.0, 1.0)
				_arm(aR, lerpf(-2.6, -0.5, s), lerpf(0.5, 1.1, s), minf(1.0, dt * 22.0))
		SR.POSE_FLAIL: # the flail whirls over the head
			var ph: float = pt * 13.0
			if aL:
				aL.rotation.x = lerpf(aL.rotation.x, -2.5 + cos(ph) * 0.45, k)
				aL.rotation.z = lerpf(aL.rotation.z, -0.9 + sin(ph) * 0.55, k)
		SR.POSE_SHRIEK: # head thrown back, arms flung wide
			if head:
				head.rotation.x = lerpf(head.rotation.x, -0.7, k)
			if torso:
				torso.rotation.x = lerpf(torso.rotation.x, -0.3, k)
			_arm(aL, -1.3, -1.0, k)
			_arm(aR, -1.3, 1.0, k)
		SR.POSE_SWEEP:
			_sweep_pose(aL, torso, pt, k)
		SR.POSE_SLAM:
			_slam_pose(aL, aR, torso, pt, k)
		SR.POSE_THRUST:
			var s2 := clampf(pt / SR.THRUST_HIT, 0.0, 1.0)
			var back := clampf((pt - SR.THRUST_HIT) / 0.2, 0.0, 1.0)
			_arm(aR, lerpf(-1.0, -1.6, s2) + 0.5 * back, -0.1, k)
			if torso:
				torso.rotation.x = lerpf(torso.rotation.x, 0.1 + 0.35 * s2 * (1.0 - back), k)
		_:
			if seated and aL and not leader: # reins
				aL.rotation.x = lerpf(aL.rotation.x, -0.8, minf(1.0, dt * 10.0))
			elif seated and aL: # the Heraldo carries the flail low, its head swinging
				aL.rotation.x = lerpf(aL.rotation.x, -0.5 - 0.2 * gal, minf(1.0, dt * 10.0))
	# cloak: streams back with the speed (sim speed, or the steed's) and ripples
	var spd := float(o.get("mv", 0.0))
	if seated:
		spd = gal * 14.0 + 3.0
	var stream := clampf(spd / 12.0, 0.0, 1.0)
	var t: float = Time.get_ticks_msec() / 1000.0
	for c in D.cloak:
		var piv: Node3D = c[0]
		var i: float = c[1]
		piv.rotation.x = -0.12 - 1.05 * stream + sin(t * (2.5 + 7.0 * stream) + i * 1.3) * (0.05 + 0.12 * stream)
	if leader:
		var hpk := clampf(float(o.get("hp", 1.0)) / maxf(1.0, float(o.get("max", 1.0))), 0.0, 1.0)
		var ph2 := hpk < SR.PH2_HP
		var aura: MeshInstance3D = D.aura
		var am := aura.material_override as StandardMaterial3D
		var pul := 0.5 + 0.5 * sin(t * (5.0 if ph2 else 2.0))
		am.albedo_color = Color(0.5, 0.02, 0.03, (0.5 if ph2 else 0.28) + 0.15 * pul)
		aura.scale = Vector3.ONE * ((1.5 if ph2 else 1.0) + 0.1 * pul)
		var dm := D.dark as StandardMaterial3D
		dm.emission_energy_multiplier = 0.25 + (0.6 if ph2 else 0.0) * pul


static func _arm(a, x: float, z: float, k: float) -> void:
	if a is Node3D:
		(a as Node3D).rotation.x = lerpf((a as Node3D).rotation.x, x, k)
		(a as Node3D).rotation.z = lerpf((a as Node3D).rotation.z, z, k)


## Flail sweep (pose 10): drawn back across the chest, then a wide horizontal swing out to the left.
static func _sweep_pose(aL, torso, pt: float, k: float) -> void:
	var w := clampf(pt / SR.SWEEP_HIT, 0.0, 1.0)
	var s := clampf((pt - SR.SWEEP_HIT + 0.12) / 0.25, 0.0, 1.0)
	var r := clampf((pt - SR.SWEEP_HIT - 0.2) / 0.3, 0.0, 1.0)
	var ez := s * s * (3.0 - 2.0 * s)
	_arm(aL, lerpf(-0.4, -1.45, w) * (1.0 - r) - 0.3 * r, (lerpf(0.0, 1.1, w) * (1.0 - ez) + -1.5 * ez) * (1.0 - r), maxf(k, 0.5) if s > 0 and s < 1 else k)
	if torso is Node3D:
		(torso as Node3D).rotation.y = lerpf((torso as Node3D).rotation.y, (0.55 * w * (1.0 - ez) - 0.6 * ez) * (1.0 - r), k)


## Overhead slam (pose 11): raised high behind the helm, then brought down in front into the ground.
static func _slam_pose(aL, aR, torso, pt: float, k: float) -> void:
	var w := clampf(pt / SR.SLAM_HIT, 0.0, 1.0)
	var s := clampf((pt - SR.SLAM_HIT + 0.08) / 0.14, 0.0, 1.0)
	var r := clampf((pt - SR.SLAM_HIT - 0.3) / 0.25, 0.0, 1.0)
	var x := lerpf(-0.4, -3.1, w * w * (3.0 - 2.0 * w))
	x = lerpf(x, -0.55, s)
	x = lerpf(x, -0.3, r)
	_arm(aL, x, -0.15, maxf(k, 0.6) if s > 0 and s < 1 else k)
	_arm(aR, lerpf(-0.3, -2.8, w) * (1.0 - s) - 0.6 * s * (1.0 - r), 0.3, k) # both hands at the top of the swing
	if torso is Node3D:
		(torso as Node3D).rotation.x = lerpf((torso as Node3D).rotation.x, -0.25 * w * (1.0 - s) + 0.5 * s * (1.0 - r), k)


## Seated on the steed's Seat node: legs astride, leaning into the gallop. Returns the gallop share 0..1.
static func _seat(v: Node3D, o: Dictionary, dt: float) -> float:
	var par := v.get_parent()
	var vis = par.get("visuals") if par != null else null
	var sv = (vis as Dictionary).get(String(o.srd)) if vis is Dictionary else null
	var sp := 0.0
	if sv is Node3D and (sv as Node3D).is_inside_tree() and v.is_inside_tree():
		var sex: Dictionary = (sv as Node3D).get_meta("mm_extra", {})
		var seat = sex.get("seat")
		if seat is Node3D:
			var ob: Basis = (seat as Node3D).global_transform.basis.orthonormalized()
			var sc := v.scale
			v.global_transform = Transform3D(ob * Basis.from_scale(sc), (seat as Node3D).global_position - ob.y * SR.RIDER_HIP * sc.y)
		sp = float((sv as Node3D).get_meta("steed_sp", 0.0))
	var gal := clampf((sp - 8.0) / 8.0, 0.0, 1.0)
	var legs = v.get("legs")
	if legs is Array:
		for i in (legs as Array).size():
			var lg: Node3D = legs[i]
			var s := -1.0 if i == 0 else 1.0
			lg.rotation = Vector3(-0.55, 0.0, s * 0.75)
	var ex: Dictionary = v.get_meta("mm_extra", {})
	var torso = ex.get("torso")
	if torso is Node3D and int(o.get("pose", 0)) != SR.POSE_SHRIEK:
		(torso as Node3D).rotation.x = lerpf((torso as Node3D).rotation.x, 0.1 + 0.35 * gal, minf(1.0, dt * 8.0))
	return gal


## The rags, plates (riders) or helm, long cloak, flail and aura (Heraldo) on the spectral knight's body.
static func dress(v: Node3D, ex: Dictionary, leader: bool) -> void:
	var kk := 1.18
	var mats = v.get("mats")
	var iron := _mat(mats, IRON, 0.45, 0.8)
	var rust := _mat(mats, Color(0.11, 0.06, 0.05), 0.6, 0.55)
	var rag := _mat(mats, Color(0.03, 0.026, 0.032), 0.95, 0.0, true)
	var dark := _mat(mats, Color(0.06, 0.02, 0.025), 0.5, 0.6)
	dark.emission_enabled = true
	dark.emission = Color(0.6, 0.04, 0.05)
	dark.emission_energy_multiplier = 0.25
	var D := {"pose": -1, "pt": 0.0, "st": 9.0, "cloak": [], "dark": dark}
	var T: Node3D = ex.get("torso")
	var root: Node3D = T.get_parent() if T != null else v
	if T != null:
		# ragged plates: a cracked breastplate, one big pauldron, loose tassets
		_mi(_box(0.42 * kk, 0.34 * kk, 0.06), dark if leader else iron, Vector3(0.02, 0.32 * kk, 0.2 * kk), T, Vector3(0.1, 0.06, -0.05), Vector3.ONE, "Breastplate")
		_mi(_box(0.2 * kk, 0.05, 0.24 * kk), rust, Vector3(-0.36 * kk, 0.66 * kk, 0.0), T, Vector3(0, 0, 0.5), Vector3.ONE, "Pauldron")
		for i in 3:
			var sx := (i - 1) * 0.16 * kk
			_mi(_box(0.13 * kk, 0.22 * kk, 0.03), iron if i != 1 else rust, Vector3(sx, -0.02, 0.24 * kk), T, Vector3(0.15 + 0.1 * _j(i, 9), 0, 0.15 * _j(i, 8)), Vector3.ONE, "Tasset%d" % i)
		# long cloak of rags down the back (pivots at the shoulders: they stream back at a gallop)
		var n := 7 if leader else 5
		for i in n:
			var x := (float(i) / (n - 1) - 0.5) * 0.5 * kk
			var ln := ((1.75 if leader else 1.35) + 0.25 * _j(i, 4)) * kk
			var piv := Node3D.new()
			piv.name = "Cloak%d" % i
			piv.position = Vector3(x, 0.62 * kk, -0.3 * kk)
			T.add_child(piv)
			_mi(_box(0.13 * kk, ln, 0.015), rag, Vector3(0, -ln * 0.5, 0), piv)
			D.cloak.append([piv, float(i)])
	if leader:
		_dress_leader(v, ex, D, iron, dark, root)
	v.set_meta("sr_dressed", D)


static func _dress_leader(_v: Node3D, ex: Dictionary, D: Dictionary, iron: Material, dark: Material, root: Node3D) -> void:
	var kk := 1.18
	var Hd: Node3D = ex.get("head")
	if Hd != null:
		for c in Hd.get_children(): # the hood goes: a tall helm instead
			(c as Node3D).visible = false
		var helm := Node3D.new()
		helm.name = "Helm"
		Hd.add_child(helm)
		_mi(_cyl(0.17 * kk, 0.2 * kk, 0.42 * kk, 9), iron, Vector3(0, 0.12 * kk, -0.01), helm, Vector3.ZERO, Vector3(1, 1, 1.1), "HelmBowl")
		_mi(_cyl(0.205 * kk, 0.215 * kk, 0.05, 9), dark, Vector3(0, -0.06 * kk, -0.01), helm, Vector3.ZERO, Vector3(1, 1, 1.1), "HelmRim")
		for i in 5: # a crown of tall points, the middle one tallest
			var a := (i - 2) * 0.55
			var h := (0.42 - absf(i - 2) * 0.08) * kk
			_mi(_cone(0.045 * kk, h, 4), dark, Vector3(sin(a) * 0.13 * kk, 0.33 * kk + h * 0.5, cos(a) * 0.1 * kk), helm, Vector3(-0.1 * cos(a), 0, -0.25 * sin(a)), Vector3.ONE, "Point%d" % i)
		for s in [-1.0, 1.0]: # cheek guards
			_mi(_box(0.03, 0.2 * kk, 0.16 * kk), iron, Vector3(s * 0.16 * kk, -0.1 * kk, 0.06 * kk), helm, Vector3(0, s * 0.25, 0))
		# the empty face: a black void in the opening, two red eyes floating in it
		_mi(_box(0.2 * kk, 0.17 * kk, 0.02), MM.basic_lin(Color(0, 0, 0)), Vector3(0, 0.02 * kk, 0.19 * kk), helm, Vector3.ZERO, Vector3.ONE, "Void")
		var eye := _glow_mat(EYE_RED, 3.0)
		for s in [-1.0, 1.0]:
			var e := _mi(_sph(0.022), eye, Vector3(s * 0.05 * kk, 0.04 * kk, 0.2 * kk), helm, Vector3.ZERO, Vector3.ONE, "EyeL" if s < 0 else "EyeR")
			e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		MM.glow_sprite(EYE_RED, 0.55, 0.4, Vector3(0, 0.04 * kk, 0.24 * kk), helm, "EyeGlow")
	# the flail in the left hand: haft forward like the sword, chain from its top
	var aL: Node3D = ex.get("aL")
	if aL != null:
		var hand: Node3D = aL.get_node_or_null("HandL")
		var par: Node3D = hand if hand != null else aL
		var W := Node3D.new()
		W.name = "Flail"
		W.rotation = Vector3(PI / 2, 0, 0)
		par.add_child(W)
		_mi(_cyl(0.028, 0.032, 0.55, 8), _mat(null, LEATHER, 0.8), Vector3(0, 0.12, 0), W, Vector3.ZERO, Vector3.ONE, "Haft")
		_mi(_cyl(0.045, 0.045, 0.06, 8), iron, Vector3(0, 0.4, 0), W)
		var ch = load("res://scripts/game/flail_chain.gd").build(W, Vector3(0, 0.43, 0), {"links": 5, "len": 0.17, "head": 0.15, "glow": Color(0.9, 0.06, 0.08)})
		D.chain = ch
		ex.flail = ch
	var aura := MM.glow_sprite(Color(0.5, 0.02, 0.03), 0.3, 3.2, Vector3(0, 1.2, 0), root, "DarkAura")
	D.aura = aura


# ======================================================================= scene effects
## fx_root.gd hook, every frame before world.events is cleared.
static func fx_update(fxr: Node3D, w, dt: float, events: Array) -> void:
	var n = fxr.get_node_or_null("ShadowFx")
	if n == null:
		n = ShadowFx.new()
		n.name = "ShadowFx"
		n.fxr = fxr
		fxr.add_child(n)
	n.update(w, dt, events)


class ShadowFx:
	extends Node3D
	const K := preload("res://scripts/game/fx_kit.gd")
	const SRs := preload("res://scripts/sim/shadow_riders.gd")
	const Terrain := preload("res://scripts/world/terrain.gd")
	const JS2 := preload("res://scripts/core/jsmath.gd")
	const VIGNETTE := """shader_type canvas_item;
uniform float amount = 0.0;
uniform float t = 0.0;
void fragment() {
	vec2 d = UV - vec2(0.5);
	float r = length(d * vec2(1.25, 1.0));
	float edge = smoothstep(0.18, 0.72, r + 0.03 * sin(t * 7.0 + atan(d.y, d.x) * 5.0));
	COLOR = vec4(0.03, 0.0, 0.02, clamp(edge * amount * 0.92, 0.0, 0.92));
}
"""
	const DARK_FIRE := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float life = 1.0;
uniform float seed = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec2 c = UV - vec2(0.5);
	float r = length(c) * 2.0;
	float t = TIME * 1.6 + seed;
	float n = n2(c * 6.0 + vec2(t, -t * 0.7)) * 0.6 + n2(c * 13.0 - vec2(t * 1.3, t)) * 0.4;
	float a = (1.0 - smoothstep(0.55, 1.0, r + (n - 0.5) * 0.35)) * life;
	vec3 core = vec3(0.02, 0.0, 0.02);
	vec3 rim = vec3(0.7, 0.04, 0.08);
	float e = smoothstep(0.45, 0.95, r + (n - 0.5) * 0.4);
	ALBEDO = mix(core, rim * (1.2 + n), e * step(0.5, n + 0.2));
	ALPHA = clamp(a * (0.75 + 0.25 * n), 0.0, 0.95);
}
"""
	var fxr = null
	var vign: ColorRect = null
	var _vk := 0.0
	var _fire_sh: Shader
	var patch_nodes: Array = []
	var trans: Array = [] # {node, t, dur, k}
	var rng := RandomNumberGenerator.new()
	var stats := {"slams": 0, "shrieks": 0, "sweeps": 0, "sounds": 0}
	var _sfx = null
	var _hoof := {} # steed id -> seconds to the next hoof beat
	var _lpose := {} # leader id -> last pose
	var _whirl := 0.0
	var _patk = null

	func _init() -> void:
		rng.seed = 0x5bad
		_fire_sh = Shader.new()
		_fire_sh.code = DARK_FIRE
		var cl := CanvasLayer.new()
		cl.layer = 5
		add_child(cl)
		vign = ColorRect.new()
		vign.name = "FearVignette"
		vign.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vign.set_anchors_preset(Control.PRESET_FULL_RECT)
		var sm := ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = VIGNETTE
		sm.shader = sh
		vign.material = sm
		vign.visible = false
		cl.add_child(vign)

	func vignette_amount() -> float:
		return _vk

	func update(w, dt: float, events: Array) -> void:
		for ev in events:
			match String(ev.get("k", "")):
				"sombra_slam":
					_slam(ev.p, float(ev.get("r", SRs.SLAM_R)))
					_snd(w, "boom", ev.p, {"pitch": 0.75})
					_snd(w, "fire_burst", ev.p, {"pitch": 0.6})
				"sombra_shriek":
					_shriek(ev.p)
					_snd(w, "spectral_wail", ev.p, {"pitch": 0.62, "db": 4.0})
					_snd(w, "neigh", ev.p, {"pitch": 0.7})
				"sombra_sweep":
					_sweep(ev.p, float(ev.get("f", 0.0)))
					_snd(w, "swing_heavy", ev.p, {"pitch": 0.75})
				"sombra_band":
					if ev.get("lead", false):
						_snd(w, "horn", w.P.pos + Vector3(0, 30, 0), {"pitch": 0.55})
		_sounds(w, dt)
		var want := SRs.fear_amount(w)
		_vk = move_toward(_vk, want, dt * (6.0 if want > _vk else 1.5))
		vign.visible = _vk > 0.01
		if vign.visible:
			var sm := vign.material as ShaderMaterial
			sm.set_shader_parameter("amount", _vk)
			sm.set_shader_parameter("t", Time.get_ticks_msec() / 1000.0)
		_patches(w, dt)
		_trans(dt)

	## Sounds through the sound agent's scripts/audio/sfx.gd (Sfx.play: a no-op when nothing listens).
	func _snd(w, name: String, pos, opts: Dictionary = {}) -> void:
		if _sfx == null:
			if not ResourceLoader.exists("res://scripts/audio/sfx.gd"):
				return
			_sfx = load("res://scripts/audio/sfx.gd")
		stats.sounds += 1
		_sfx.play(w, name, pos, opts)

	## Heavy hooves of the steeds, the flail's whirl and rattle, the player's flail chain.
	func _sounds(w, dt: float) -> void:
		var P = w.P
		var seen := {}
		for o in w.ents:
			if o.gone or JS2.hypot(o.pos.x - P.pos.x, o.pos.z - P.pos.z) > 70.0:
				continue
			var k := String(o.kind)
			if k == SRs.STEED and not o.get("ridden", false):
				seen[o.id] = true
				var sp := float(o.get("mv", 0.0))
				var tl := float(_hoof.get(o.id, 0.0)) - dt
				if sp > 0.8 and tl <= 0.0:
					var feet: Vector3 = o.pos + Vector3(0, 0.1, 0)
					if sp < 4.5:
						tl = 0.36
						_snd(w, "hoof", feet, {"pitch": 0.78, "db": 0.0})
					elif sp < 10.0:
						tl = 0.4
						_snd(w, "hoof", feet, {"pitch": 0.75, "db": 2.0})
					else: # heavy gallop
						tl = 0.46
						_snd(w, "hoof", feet, {"pitch": 0.7, "db": 4.0})
						_snd(w, "hoof", feet, {"pitch": 0.66, "db": 2.0})
				_hoof[o.id] = tl
			elif k == SRs.LEADER:
				var pose := int(o.get("pose", 0))
				if pose != int(_lpose.get(o.id, 0)) and pose in [SRs.POSE_SWEEP, SRs.POSE_SLAM, SRs.POSE_THRUST]:
					_snd(w, "clatter", o.pos + Vector3(0, 1.5, 0), {"pitch": 0.7})
				_lpose[o.id] = pose
				if pose == SRs.POSE_FLAIL:
					_whirl -= dt
					if _whirl <= 0.0:
						_whirl = 0.42
						_snd(w, "whoosh_air", o.pos + Vector3(0, 2.4, 0), {"pitch": 0.7})
		for id in _hoof.keys():
			if not seen.has(id):
				_hoof.erase(id)
		var A = P.atk
		if A != null and String(P.eq.get("arma", "")) == "mayal_sombrio":
			if _patk == null or not is_same(A, _patk):
				_snd(w, "clatter", P.pos + Vector3(0, 1.3, 0), {"pitch": 1.25})
		_patk = A

	func _parts():
		return fxr.parts if fxr != null and "parts" in fxr else null

	func _slam(p: Vector3, r: float) -> void:
		stats.slams += 1
		var crack := MeshInstance3D.new()
		crack.mesh = _crack_mesh()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0.9, 0.1, 0.12, 1.0)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		crack.material_override = m
		crack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(crack)
		crack.global_transform = Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(r, 1, r)), p + Vector3(0, 0.06, 0))
		trans.append({"node": crack, "t": 0.0, "dur": 4.0, "k": "crack", "m": m})
		var ring := MeshInstance3D.new()
		ring.mesh = K.ring_g()
		var rm := K.basic(Color(0.35, 0.02, 0.06), 0.9, false, true)
		ring.material_override = rm
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		ring.global_position = p + Vector3(0, 0.15, 0)
		trans.append({"node": ring, "t": 0.0, "dur": 0.5, "k": "ring", "m": rm, "r": r * 1.3})
		var P = _parts()
		if P != null:
			for i in 70: # dark fire bursting out of the crack
				var a := rng.randf() * TAU
				var d := rng.randf() * r * 0.8
				var c := Color(0.75, 0.05, 0.08) * 2.0 if rng.randf() < 0.35 else Color(0.08, 0.02, 0.08)
				P.emit(p + Vector3(sin(a) * d, 0.2, cos(a) * d), Vector3(sin(a) * 2.0, 2.5 + rng.randf() * 4.0, cos(a) * 2.0), 0.5 + rng.randf() * 0.6, c, 0.5 + rng.randf() * 0.6, -3.0)
			for i in 24: # chips of earth
				var a2 := rng.randf() * TAU
				P.emit(p + Vector3(0, 0.3, 0), Vector3(sin(a2) * 5.0, 4.0 + rng.randf() * 3.0, cos(a2) * 5.0), 0.7, Color(0.18, 0.14, 0.1), 0.18, 16.0)

	func _shriek(p: Vector3) -> void:
		stats.shrieks += 1
		var ring := MeshInstance3D.new()
		ring.mesh = K.ring_g()
		var rm := K.basic(Color(0.12, 0.0, 0.1), 0.7, false, true)
		ring.material_override = rm
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		ring.global_position = p
		trans.append({"node": ring, "t": 0.0, "dur": 0.9, "k": "ring", "m": rm, "r": SRs.FEAR_R, "billboard": true})
		var P = _parts()
		if P != null:
			for i in 30:
				var a := rng.randf() * TAU
				P.emit(p, Vector3(sin(a) * 6.0, rng.randf() * 2.0, cos(a) * 6.0), 0.6, Color(0.1, 0.02, 0.1), 0.6, 0.0)

	func _sweep(p: Vector3, f: float) -> void:
		stats.sweeps += 1
		var P = _parts()
		if P == null:
			return
		for i in 26:
			var a := f + (float(i) / 25.0 - 0.5) * SRs.SWEEP_ARC * 2.0
			var q := p + Vector3(sin(a), 0, cos(a)) * SRs.SWEEP_R * 0.85
			P.emit(q, Vector3(cos(a), 0.4, -sin(a)) * 2.0, 0.35, Color(0.8, 0.06, 0.08) * 1.8, 0.25, 0.0)

	func _crack_mesh() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var r2 := RandomNumberGenerator.new()
		r2.seed = 77
		for i in 11: # jagged cracks running out from the centre (unit radius)
			var a := TAU * i / 11.0 + r2.randf() * 0.3
			var p0 := Vector3.ZERO
			var segs := 4
			for s in segs:
				var l1 := float(s + 1) / segs * (0.7 + r2.randf() * 0.3)
				var aa := a + (r2.randf() - 0.5) * 0.35
				var p1 := Vector3(sin(aa) * l1, 0, cos(aa) * l1)
				var wdt := 0.05 * (1.0 - float(s) / segs) + 0.008
				var side := Vector3(cos(aa), 0, -sin(aa)) * wdt
				st.set_normal(Vector3.UP)
				st.add_vertex(p0 + side)
				st.add_vertex(p0 - side)
				st.add_vertex(p1)
				p0 = p1
		return st.commit()

	func _trans(dt: float) -> void:
		for tr in trans.duplicate():
			tr.t = float(tr.t) + dt
			var k := clampf(float(tr.t) / float(tr.dur), 0.0, 1.0)
			var n: Node3D = tr.node
			match String(tr.k):
				"crack":
					(tr.m as StandardMaterial3D).albedo_color = Color(lerpf(0.9, 0.05, minf(1.0, k * 3.0)), 0.05, 0.06, 1.0 - smoothstep(0.6, 1.0, k))
				"ring":
					var r: float = float(tr.r) * (0.15 + 0.85 * sqrt(k))
					if tr.get("billboard", false):
						n.scale = Vector3(r, 1, r)
					else:
						n.scale = Vector3(r, 1, r)
					var c := (tr.m as StandardMaterial3D).albedo_color
					(tr.m as StandardMaterial3D).albedo_color = Color(c.r, c.g, c.b, 0.9 * (1.0 - k))
			if k >= 1.0:
				trans.erase(tr)
				n.queue_free()

	func _patches(w, dt: float) -> void:
		var L: Array = SRs.patches(w)
		while patch_nodes.size() < L.size():
			var fi := MeshInstance3D.new()
			var pm := PlaneMesh.new()
			pm.size = Vector2(2, 2)
			fi.mesh = pm
			var mat := ShaderMaterial.new()
			mat.shader = _fire_sh
			mat.set_shader_parameter("seed", rng.randf() * 40.0)
			fi.material_override = mat
			fi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(fi)
			patch_nodes.append(fi)
		var P = _parts()
		for i in patch_nodes.size():
			var fi2: MeshInstance3D = patch_nodes[i]
			if i >= L.size():
				fi2.visible = false
				continue
			var p: Dictionary = L[i]
			var r: float = float(p.r)
			var life := clampf(float(p.t) / 1.2, 0.0, 1.0)
			fi2.visible = true
			fi2.global_transform = Transform3D(Basis.from_scale(Vector3(r, 1, r)), Vector3(float(p.x), float(p.y) + 0.1, float(p.z)))
			(fi2.material_override as ShaderMaterial).set_shader_parameter("life", life)
			if P != null and rng.randf() < dt * 24.0 * life: # dark flames licking up
				var a := rng.randf() * TAU
				var rr := sqrt(rng.randf()) * r * 0.8
				var c := Color(0.08, 0.01, 0.07) if rng.randf() < 0.6 else Color(0.7, 0.04, 0.08) * 1.6
				P.emit(Vector3(float(p.x) + sin(a) * rr, float(p.y) + 0.2, float(p.z) + cos(a) * rr), Vector3(0, 1.6 + rng.randf() * 1.6, 0), 0.6 + rng.randf() * 0.4, c, 0.5 + rng.randf() * 0.5, 0.8)
