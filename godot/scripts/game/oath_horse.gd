## The horse, ported from the user's own game Oathless (scripts/presentation/horse_model.gd): one skinned mesh
## (lofted hide, mane, tail, hooves in one vertex-coloured material, oath_kit.gd SkinKit) on a 33-bone
## Skeleton3D, and the same leg solver for its gait. Tack (saddle cloth, saddle, girth, stirrups, bridle and
## reins) is a second skinned mesh on the same skeleton, shown only on a tamed horse.
##
## Units: metres in the horse's own frame, ground at y = 0, -Z ahead (Oathless); build_into() turns it to
## face +Z like every mob_models.gd model and scales it by SCALE (main.gd shows mounts at 1.3x).
## Coats: COATS (bay, chestnut, grey, black, white), picked per horse by coat_for(id) (deterministic hash).
## Gait (Gait.pose): walk (4-beat), trot (diagonal pairs) and gallop (rotary), chosen by speed; hooves
## follow stance / swing paths solved by solve_leg(); the head nods with the stride and drops to graze
## when the horse stands; mane and tail swing.
extends RefCounted

const OK := preload("res://scripts/game/oath_kit.gd")

## model size inside the mob node (wild horses are shown at 1x, tamed / mounted at 1.3x by main.gd)
const SCALE := 0.85
const COATS := ["bay", "chestnut", "grey", "black", "white"]
const COAT_NAMES := {"bay": "bayo", "chestnut": "alazán", "grey": "tordo", "black": "negro", "white": "blanco"}


enum { TRUNK, FORE, HIND, NECK1, NECK2, HEAD, EAR_L, EAR_R, TAIL1, TAIL2, TAIL3, MANE1, MANE2, LEG0 }
const BONE_COUNT := LEG0 + 20
const BONE_NAMES: Array[String] = ["trunk", "fore", "hind", "neck1", "neck2", "head", "ear_l", "ear_r",
		"tail1", "tail2", "tail3", "mane1", "mane2"]

# Rigid bones: where each turns (its basis is the identity at rest).
const TRUNK_AT := Vector3(0.0, 1.2, 0.0)
## The back bends between FORE and HIND about these.
const FORE_AT := Vector3(0.0, 1.25, -0.1)
const HIND_AT := Vector3(0.0, 1.25, 0.2)
const NECK_BASE := Vector3(0.0, 1.3, -0.66)
const NECK_MID := Vector3(0.0, 1.62, -0.96)
## The poll, where the head turns on the neck. The head runs from it
## HEAD_TILT below the horizontal.
const POLL := Vector3(0.0, 2.0, -1.12)
const HEAD_TILT := deg_to_rad(55.0)
const HEAD_LENGTH := 0.635
## The right ear's root (the left mirrors it).
const EAR := Vector3(0.045, 2.04, -1.17)
const DOCK := Vector3(0.0, 1.43, 0.9)
const TAIL_MID := Vector3(0.0, 1.28, 1.05)
const TAIL_LOW := Vector3(0.0, 0.95, 1.11)
## The top of the seat, where the rider sits.
const SEAT := Vector3(0.0, 1.48, 0.0)
## Where the reins are held, either side of the withers.
const HANDS := Vector3(0.11, 1.7, -0.4)

# Legs (right side; the left mirrors x). Front: the shoulder blade swings
# about its top; hind: the thigh about the hip joint.
const SCAPULA_TOP := Vector3(0.12, 1.47, -0.56)
const SHOULDER := Vector3(0.17, 1.12, -0.74)
const HIP := Vector3(0.17, 1.2, 0.5)
## Where each hoof stands, square.
const FRONT_SOLE := Vector3(0.16, 0.0, -0.62)
const HIND_SOLE := Vector3(0.15, 0.0, 0.56)
## Fetlock to the middle of the sole, standing.
const FRONT_FOOT := Vector3(0.0, -0.205, -0.07)
const HIND_FOOT := Vector3(0.0, -0.205, -0.06)
## Fetlock up to knee or hock, standing.
const FRONT_UP := Vector3(0.0, 1.0, 0.0)
const HIND_UP := Vector3(0.0, 0.9968, 0.0801)
const HUMERUS := 0.3
const FOREARM := 0.38
const FRONT_CANNON := 0.295
const FEMUR := 0.32
const GASKIN := 0.5
const HIND_CANNON := 0.36
## How much of the leg's swing the shoulder blade takes, and the cannon.
const SCAPULA_GAIN := 0.6
const FRONT_GAIN := 1.0
const HIND_GAIN := 0.9

const LEATHER := Color(0.27, 0.15, 0.08)
const WHITE_HAIR := Color(0.9, 0.88, 0.84)
const BLACK := Color(0.04, 0.03, 0.03)


static func side_of(leg: int) -> float:
	return -1.0 if leg % 2 == 0 else 1.0


static func mirror(at: Vector3, side: float) -> Vector3:
	return Vector3(at.x * side, at.y, at.z)


## Where `leg`'s hoof stands, square.
static func home(leg: int) -> Vector3:
	return mirror(FRONT_SOLE if leg < 2 else HIND_SOLE, side_of(leg))


## The ear root of the ear bone `bone`.
static func ear_root(bone: int) -> Vector3:
	return mirror(EAR, -1.0 if bone == EAR_L else 1.0)


## The head's own frame: +Y down the face to the muzzle, +Z out of the
## forehead, origin at the poll.
static func head_frame() -> Transform3D:
	var down := Vector3(0.0, -sin(HEAD_TILT), -cos(HEAD_TILT))
	return Transform3D(Basis(Vector3.RIGHT, down, Vector3.RIGHT.cross(down)), POLL)


## A limb bone from `from` towards `to`: +Y along it, +X as near `lateral`
## as it can be (the legs swing about it, so it never lines up with them).
static func segment(from: Vector3, to: Vector3, lateral: Vector3) -> Transform3D:
	var y := to - from
	y = y.normalized() if y.length() > 1e-5 else Vector3.DOWN
	var x := lateral - y * lateral.dot(y)
	if x.length() < 1e-4:
		x = y.cross(Vector3.BACK)
	x = x.normalized()
	return Transform3D(Basis(x, y, x.cross(y)), from)


## The joints of `leg` with its hoof at `sole` (horse frame): front
## [shoulder-blade top, point of shoulder, elbow, knee, fetlock, sole],
## hind [hip, stifle, hock, fetlock, sole]. `frame` places the body half it
## hangs from (rest frame to horse frame); `theta` turns the pastern and
## hoof about the leg's axis from flat on the ground (+ the fetlock sinks,
## - the hoof curls back); `fold` turns the cannon on top of the swing the
## leg takes from its hoof being ahead or behind (- the knee or + the hock
## folds). Out of reach, the hoof is drawn in short of `sole`.
static func solve_leg(leg: int, frame: Transform3D, sole: Vector3, theta: float, fold: float) -> PackedVector3Array:
	var front := leg < 2
	var side := side_of(leg)
	var basis := frame.basis.orthonormalized()
	var lateral := basis.x
	var ahead := -basis.z
	var down := -basis.y
	var top_rest := mirror(SCAPULA_TOP if front else HIP, side)
	var pivot := frame * top_rest
	var to := sole - pivot
	var rest_to := mirror(FRONT_SOLE if front else HIND_SOLE, side) - top_rest
	var swing := atan2(to.dot(ahead), to.dot(down)) - atan2(-rest_to.z, -rest_to.y)
	var foot := Basis(lateral, theta) * (FRONT_FOOT if front else HIND_FOOT)
	var fetlock := sole - foot
	var gain := FRONT_GAIN if front else HIND_GAIN
	var up := Basis(lateral, gain * swing + fold) * (basis * (FRONT_UP if front else HIND_UP))
	var knee := fetlock + up * (FRONT_CANNON if front else HIND_CANNON)
	var top := pivot
	if front:
		top = pivot + basis * (Basis(Vector3.RIGHT, SCAPULA_GAIN * swing) * (mirror(SHOULDER, side) - top_rest))
	# The elbow points back, the stifle forwards, both a little out.
	var pole := (basis.z if front else -basis.z) + lateral * side * 0.25
	var solved: Array = two_bone(top, knee, HUMERUS if front else FEMUR, FOREARM if front else GASKIN, pole)
	var middle: Vector3 = solved[0]
	var reached: Vector3 = solved[1]
	var short := reached - knee
	fetlock += short
	sole += short
	if front:
		return PackedVector3Array([pivot, top, middle, reached, fetlock, sole])
	return PackedVector3Array([pivot, middle, reached, fetlock, sole])


## Every bone's rest transform, in skeleton space.
static func rest_pose() -> Array[Transform3D]:
	var rest: Array[Transform3D] = []
	rest.resize(BONE_COUNT)
	rest[TRUNK] = Transform3D(Basis.IDENTITY, TRUNK_AT)
	rest[FORE] = Transform3D(Basis.IDENTITY, FORE_AT)
	rest[HIND] = Transform3D(Basis.IDENTITY, HIND_AT)
	rest[NECK1] = Transform3D(Basis.IDENTITY, NECK_BASE)
	rest[NECK2] = Transform3D(Basis.IDENTITY, NECK_MID)
	rest[HEAD] = Transform3D(Basis.IDENTITY, POLL)
	rest[EAR_L] = Transform3D(Basis.IDENTITY, ear_root(EAR_L))
	rest[EAR_R] = Transform3D(Basis.IDENTITY, ear_root(EAR_R))
	rest[TAIL1] = Transform3D(Basis.IDENTITY, DOCK)
	rest[TAIL2] = Transform3D(Basis.IDENTITY, TAIL_MID)
	rest[TAIL3] = Transform3D(Basis.IDENTITY, TAIL_LOW)
	rest[MANE1] = Transform3D(Basis.IDENTITY, NECK_BASE)
	rest[MANE2] = Transform3D(Basis.IDENTITY, NECK_MID)
	for leg in 4:
		var joints := solve_leg(leg, Transform3D.IDENTITY, home(leg), 0.0, 0.0)
		var first := LEG0 + 5 * leg
		if leg >= 2:
			rest[first] = Transform3D(Basis.IDENTITY, joints[0])
			first += 1
		for k in joints.size() - 1:
			rest[first + k] = segment(joints[k], joints[k + 1], Vector3.RIGHT)
	return rest


## How a point on the trunk follows its three bones.
static func body_weights(at: Vector3) -> Array:
	var z := at.z
	if z < -0.5:
		return [[FORE, 1.0]]
	if z < -0.15:
		var t := smoothstep(-0.5, -0.15, z)
		return [[FORE, 1.0 - t], [TRUNK, t]]
	if z < 0.2:
		return [[TRUNK, 1.0]]
	if z < 0.5:
		var t := smoothstep(0.2, 0.5, z)
		return [[TRUNK, 1.0 - t], [HIND, t]]
	return [[HIND, 1.0]]


static func _neck_weights(at: Vector3, mane: bool) -> Array:
	return OK.SkinKit.chain_weights(at, PackedVector3Array([NECK_BASE, NECK_MID, POLL]),
			PackedInt32Array([FORE, MANE1 if mane else NECK1, MANE2 if mane else NECK2, HEAD]),
			PackedFloat32Array([0.16, 0.2, 0.08]))


static func _tail_weights(at: Vector3) -> Array:
	return OK.SkinKit.chain_weights(at, PackedVector3Array([DOCK, TAIL_MID, TAIL_LOW]),
			PackedInt32Array([HIND, TAIL1, TAIL2, TAIL3]), PackedFloat32Array([0.04, 0.14, 0.18]))


## Colours and markings of a breed: coat, mane and tail, the lower legs

## Where the middle joint (elbow, stifle) goes for a two-bone limb reaching from `root` towards `target`
## (Oathless rig.gd two_bone): [middle joint, end point], the end pulled in if out of reach.
static func two_bone(root: Vector3, target: Vector3, upper: float, lower: float, pole: Vector3) -> Array:
	var to_target := target - root
	var distance := clampf(to_target.length(), 0.001, upper + lower - 0.002)
	var direction := to_target.normalized() if to_target.length() > 0.001 else Vector3.DOWN
	var along := (upper * upper - lower * lower + distance * distance) / (2.0 * distance)
	var out := sqrt(maxf(upper * upper - along * along, 0.0))
	var bend := pole - direction * pole.dot(direction)
	if bend.length() < 0.0001:
		bend = direction.cross(Vector3.RIGHT)
	bend = bend.normalized()
	return [root + direction * along + bend * out, root + direction * distance]


## Coat of a horse from its id: one of COATS, the same on every peer and every load.
static func coat_for(id) -> String:
	if id == null:
		return COATS[0]
	return COATS[absi(hash(str(id))) % COATS.size()]


## Colours and markings of a coat: coat, mane and tail, the lower legs (null for the coat), the legs with
## white socks, the face marking.
static func scheme(coat_name: String) -> Dictionary:
	match coat_name:
		"chestnut": # chestnut: flaxen-ish mane, a blaze and a hind sock
			var c := Color(0.4, 0.17, 0.06)
			return {"coat": c, "hair": Color(0.62, 0.38, 0.18), "points": null, "socks": [3], "face": "blaze",
					"muzzle": c.darkened(0.3)}
		"grey": # dappled grey: silver mane, darker legs and muzzle
			var c := Color(0.34, 0.34, 0.35)
			return {"coat": c, "hair": Color(0.86, 0.85, 0.82), "points": c.darkened(0.42), "socks": [], "face": "",
					"muzzle": c.darkened(0.6)}
		"black": # black, a star and two hind socks
			var c := Color(0.07, 0.06, 0.06)
			return {"coat": c, "hair": Color(0.03, 0.025, 0.02), "points": null, "socks": [2, 3], "face": "star",
					"muzzle": c.darkened(0.3)}
		"white":
			var c := Color(0.8, 0.78, 0.74)
			return {"coat": c, "hair": Color(0.95, 0.94, 0.9), "points": null, "socks": [], "face": "",
					"muzzle": Color(0.55, 0.45, 0.45)}
	# bay: black points, a star and one white sock
	var bay := Color(0.34, 0.17, 0.07)
	return {"coat": bay, "hair": Color(0.07, 0.05, 0.04), "points": Color(0.08, 0.06, 0.05), "socks": [2], "face": "star",
			"muzzle": bay.darkened(0.35)}


## The horse's hide (body, neck and head, mane, tail, legs) as one skinned mesh. Shared per coat.
static func body_mesh(coat_name: String) -> ArrayMesh:
	return OK.shared("horse/body/" + coat_name, func() -> ArrayMesh:
		var colours := scheme(coat_name)
		var kit := OK.SkinKit.new()
		kit.use(hide_material())
		_body(kit, colours)
		_neck_and_head(kit, colours)
		_tail(kit, colours)
		for leg in 4:
			_leg(kit, colours, leg)
		return kit.commit())


## Saddle, bridle and reins as a second skinned mesh on the same bones (cloth in the hill's green).
static func tack_mesh() -> ArrayMesh:
	return OK.shared("horse/tack", func() -> ArrayMesh:
		var kit := OK.SkinKit.new()
		_tack(kit, Color(0.2, 0.38, 0.19), false)
		return kit.commit())


## Skin binding every bone's rest pose (shared).
static func skin() -> Skin:
	return OK.shared("horse/skin", func() -> Skin:
		var s := Skin.new()
		var rest := rest_pose()
		for i in BONE_COUNT:
			s.add_bind(i, rest[i].affine_inverse())
		return s)


## Builds the horse into a mob_models.gd builder `b`: Horse (turned to face +Z, SCALE) > Skeleton3D > Body /
## Tack meshes; extra.horse = the Gait animator, extra.head (a Node3D following the head, for tools);
## no legs in meta "legs" (creature_visual.gd drives the gait through extra.horse instead).
static func build_into(b, opt: Dictionary) -> void:
	var g := Gait.new()
	g.build(b.root, String(opt.get("coat", COATS[0])))
	b.extra.horse = g
	b.extra.head = g.head_node
	for mi in [g.body, g.tack]:
		var m: Mesh = (mi as MeshInstance3D).mesh
		for i in m.get_surface_count():
			var dup := m.surface_get_material(i).duplicate() as Material
			(mi as MeshInstance3D).set_surface_override_material(i, dup)
			b.mats.append(dup)


## creature_visual.gd hook (kind caballo): coat from the entity id, tack when tamed (or ridden: main.gd passes
## {"id", "tame": true, "air"} for the mount), grazing now and then while a wild horse stands, gait by speed.
static func animate(v: Node3D, o: Dictionary, sp: float, t: float, dt: float) -> void:
	var ex: Dictionary = v.get_meta("mm_extra", {})
	var g = ex.get("horse")
	if g == null:
		return
	if o.has("id"):
		g.set_coat(coat_for(o.id))
	var tame := bool(o.get("tame", false))
	g.set_tack(tame)
	var wob := float(o.get("wob", 0.0))
	var grazing := not tame and sp < 0.3 and sin(t * 0.21 + wob * 1.7) > -0.35
	g.pose(sp, dt, grazing, bool(o.get("air", false)))


## The horse's skeleton and its gait. pose(speed, dt, grazing) every frame.
class Gait:
	extends RefCounted
	const H := preload("res://scripts/game/oath_horse.gd")
	var root: Node3D
	var skel: Skeleton3D
	var body: MeshInstance3D
	var tack: MeshInstance3D
	var head_node: Node3D
	var coat := ""
	var phase := 0.0
	var graze := 0.0 # 0..1 head lowered to the grass
	var gait := "stand"
	var rest: Array[Transform3D]
	var _t := 0.0

	func build(parent: Node3D, coat_name: String) -> void:
		root = Node3D.new()
		root.name = "Horse"
		root.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * H.SCALE), Vector3.ZERO)
		parent.add_child(root)
		skel = Skeleton3D.new()
		skel.name = "Skeleton"
		root.add_child(skel)
		rest = H.rest_pose()
		for i in H.BONE_COUNT:
			var nm: String = H.BONE_NAMES[i] if i < H.BONE_NAMES.size() else "leg%d_%d" % [(i - H.LEG0) / 5, (i - H.LEG0) % 5]
			skel.add_bone(nm)
			skel.set_bone_rest(i, rest[i])
			skel.set_bone_pose(i, rest[i])
		body = MeshInstance3D.new()
		body.name = "Body"
		skel.add_child(body)
		body.skin = H.skin()
		body.skeleton = NodePath("..")
		tack = MeshInstance3D.new()
		tack.name = "Tack"
		tack.mesh = H.tack_mesh()
		tack.skin = H.skin()
		tack.skeleton = NodePath("..")
		tack.visible = false
		skel.add_child(tack)
		head_node = Node3D.new()
		head_node.name = "Head"
		head_node.position = H.POLL
		root.add_child(head_node)
		set_coat(coat_name)
		pose(0.0, 0.0)

	func set_coat(coat_name: String) -> void:
		if coat_name == coat:
			return
		coat = coat_name
		var keep: Array = []
		if body.mesh != null:
			for i in body.mesh.get_surface_count():
				keep.append(body.get_surface_override_material(i))
		body.mesh = H.body_mesh(coat_name)
		for i in keep.size(): # the per-instance (flash) copies of the shared hide material stay
			if keep[i] != null and i < body.mesh.get_surface_count():
				body.set_surface_override_material(i, keep[i])

	func set_tack(on: bool) -> void:
		tack.visible = on

	## Poses the skeleton for a ground speed (m/s, world) over dt seconds. `grazing` lowers the head when
	## the horse stands; `air` folds the legs (jumping).
	func pose(speed: float, dt: float, grazing := false, air := false) -> void:
		_t += dt
		var sp := speed / maxf(0.01, root.scale.x if root else 1.0)
		var duty := 0.65
		var freq := 0.0
		var lift := 0.12
		var offs := [0.25, 0.75, 0.0, 0.5] # walk: LH, LF, RH, RF (legs FL, FR, HL, HR)
		if sp < 0.25:
			gait = "stand"
		elif sp < 3.2:
			gait = "walk"
			freq = 0.55 + sp * 0.2
		elif sp < 7.5:
			gait = "trot"
			freq = 1.25 + sp * 0.06
			duty = 0.45
			lift = 0.2
			offs = [0.0, 0.5, 0.5, 0.0]
		else:
			gait = "gallop"
			freq = minf(2.6, 1.6 + sp * 0.04)
			duty = 0.34
			lift = 0.26
			offs = [0.42, 0.52, 0.0, 0.1]
		phase = fmod(phase + dt * freq, 1.0)
		var stride := clampf(sp / maxf(freq, 0.01), 0.0, 2.2) if freq > 0.0 else 0.0
		graze = move_toward(graze, 1.0 if grazing and gait == "stand" else 0.0, dt * 0.8)
		# body: bob, and the gallop's rocking
		var bob := 0.0
		var pitch := 0.0
		if gait == "trot":
			bob = -0.025 * absf(cos(phase * TAU * 2.0))
		elif gait == "gallop":
			bob = 0.05 * sin(phase * TAU)
			pitch = 0.07 * sin(phase * TAU + 0.6)
		elif gait == "walk":
			bob = 0.012 * sin(phase * TAU * 2.0)
		var breathe := 0.004 * sin(_t * 1.7)
		var trunk := Transform3D(Basis(Vector3.RIGHT, pitch), Vector3(0, bob + breathe, 0))
		var d := {} # bone -> delta transform (pose * rest^-1)
		for b in [H.TRUNK, H.FORE, H.HIND]:
			d[b] = trunk
		# neck and head: carried, nodding with the stride, lowered to graze
		var nod := 0.0
		if gait == "walk":
			nod = 0.05 * sin(phase * TAU * 2.0 + 0.8)
		elif gait == "trot":
			nod = 0.03 * sin(phase * TAU * 2.0)
		elif gait == "gallop":
			nod = 0.12 * sin(phase * TAU + 1.6)
		var low := graze * 1.05
		var look := sin(_t * 0.37) * 0.15 * (1.0 - graze) if gait == "stand" else 0.0
		var n1: Transform3D = trunk * _turn(H.NECK_BASE, Basis(Vector3.RIGHT, -(low * 0.75 + nod)) * Basis(Vector3.UP, look))
		var n2: Transform3D = n1 * _turn(H.NECK_MID, Basis(Vector3.RIGHT, -(low * 0.35 + nod * 0.6)))
		var hd: Transform3D = n2 * _turn(H.POLL, Basis(Vector3.RIGHT, low * 0.3 - nod * 0.4))
		d[H.NECK1] = n1
		d[H.NECK2] = n2
		d[H.HEAD] = hd
		var swing := sin(_t * 2.3) * 0.04 + sin(phase * TAU) * (0.08 if gait == "gallop" else 0.03)
		d[H.MANE1] = n1 * _turn(H.NECK_BASE, Basis(Vector3.FORWARD, swing))
		d[H.MANE2] = n2 * _turn(H.NECK_MID, Basis(Vector3.FORWARD, swing * 1.4))
		var flick := maxf(0.0, sin(_t * 0.9)) ** 8
		for e in [H.EAR_L, H.EAR_R]:
			d[e] = hd * _turn(H.ear_root(e), Basis(Vector3.RIGHT, -0.3 * flick * (1.0 if e == H.EAR_L else 0.4)))
		# tail: hangs, swishes, streams out at speed
		var stream := clampf(sp / 12.0, 0.0, 1.0) * 0.9
		var swish := sin(_t * 1.3) * 0.18 * (1.0 - stream) + sin(_t * 7.0) * 0.05 * stream
		var t1: Transform3D = trunk * _turn(H.DOCK, Basis(Vector3.RIGHT, stream * 0.5) * Basis(Vector3.FORWARD, swish))
		var t2: Transform3D = t1 * _turn(H.TAIL_MID, Basis(Vector3.RIGHT, stream * 0.4) * Basis(Vector3.FORWARD, swish * 1.3))
		var t3: Transform3D = t2 * _turn(H.TAIL_LOW, Basis(Vector3.RIGHT, stream * 0.3) * Basis(Vector3.FORWARD, swish * 1.6))
		d[H.TAIL1] = t1
		d[H.TAIL2] = t2
		d[H.TAIL3] = t3
		for b in d:
			skel.set_bone_pose(b, d[b] * rest[b])
		# legs
		for leg in 4:
			var home: Vector3 = H.home(leg)
			var sole := home
			var theta := 0.0
			var fold := 0.0
			var front := leg < 2
			if air:
				sole = home + Vector3(0, 0.35 if front else 0.28, 0.25 if front else -0.2)
				fold = -1.2 if front else 0.7
				theta = -0.6
			elif gait != "stand":
				var p := fmod(phase + float(offs[leg]), 1.0)
				if p < duty: # stance: from ahead (-Z) to behind
					var s := p / duty
					sole = home + Vector3(0, 0, lerpf(-stride * 0.5, stride * 0.5, s))
					theta = 0.25 * smoothstep(0.6, 1.0, s)
				else: # swing: lifted and brought forward
					var s := (p - duty) / (1.0 - duty)
					var up := sin(s * PI)
					sole = home + Vector3(0, lift * up * (1.4 if front else 1.0), lerpf(stride * 0.5, -stride * 0.5, s))
					theta = -0.9 * up
					fold = (-1.1 if front else 0.6) * up
			var frame: Transform3D = d[H.FORE if front else H.HIND]
			var joints: PackedVector3Array = H.solve_leg(leg, frame, sole, theta, fold)
			var first: int = H.LEG0 + 5 * leg
			var lateral := frame.basis.x
			if not front:
				skel.set_bone_pose(first, Transform3D(frame.basis, joints[0]))
				first += 1
			for k in joints.size() - 1:
				skel.set_bone_pose(first + k, H.segment(joints[k], joints[k + 1], lateral))
		head_node.transform = hd * Transform3D(Basis.IDENTITY, H.POLL)

	## A rotation `b` about the point `at` (horse frame).
	static func _turn(at: Vector3, b: Basis) -> Transform3D:
		return Transform3D(Basis.IDENTITY, at) * Transform3D(b, Vector3.ZERO) * Transform3D(Basis.IDENTITY, -at)


## the vertices.
static func hide_material() -> Material:
	return OK.shared("horse/hide", func() -> Material:
		var result := StandardMaterial3D.new()
		result.vertex_color_use_as_albedo = true
		result.vertex_color_is_srgb = true
		result.roughness = 0.72
		return result)


static func metal_material() -> Material:
	return OK.surface(Color(0.62, 0.63, 0.66), 0.35, 0.85)


# --- The shapes -------------------------------------------------------------

static func _body(kit: OK.SkinKit, colours: Dictionary) -> void:
	var coat: Color = colours["coat"]
	kit.color = func(at: Vector3) -> Color:
		# A shade lighter under the belly, a shade darker along the top.
		return coat.lightened(0.1 * clampf((1.05 - at.y) / 0.2, 0.0, 1.0)).darkened(0.08 * clampf((at.y - 1.4) / 0.15, 0.0, 1.0))
	kit.bones = body_weights
	# The trunk lies along Z: the loft runs nose-wards (-Z), ring depth is
	# height and depth offset is how high the ring sits. Rings: z, half
	# width, top, bottom, how narrow at the top (withers) and keel.
	kit.transform = Transform3D(Basis.from_euler(Vector3(-PI * 0.5, 0.0, 0.0)), Vector3.ZERO)
	var rings := [
		[0.975, 0.03, 1.3, 1.17, 0.0], [0.94, 0.13, 1.38, 1.05, 0.0], [0.85, 0.215, 1.45, 0.99, 0.0],
		[0.71, 0.26, 1.49, 0.97, 0.0], [0.53, 0.28, 1.505, 0.99, 0.0], [0.35, 0.29, 1.475, 0.95, 0.0],
		[0.16, 0.3, 1.435, 0.89, 0.0], [-0.04, 0.305, 1.415, 0.86, 0.05], [-0.24, 0.3, 1.44, 0.85, 0.2],
		[-0.44, 0.275, 1.52, 0.85, 0.5], [-0.62, 0.25, 1.565, 0.88, 0.75], [-0.78, 0.22, 1.51, 0.93, 0.65],
		[-0.88, 0.17, 1.41, 0.98, 0.35], [-0.94, 0.1, 1.3, 1.03, 0.1], [-0.97, 0.0, 1.2, 1.1, 0.0],
	]
	var profile: Array = []
	for ring: Array in rings:
		var top: float = ring[2]
		var bottom: float = ring[3]
		profile.append([-float(ring[0]), ring[1], (top - bottom) * 0.5, 0.0, (top + bottom) * 0.5, ring[4]])
	kit.loft(_section(22, 0.12, 0.1), profile, true, false, _section(22, 0.55, 0.4))
	kit.transform = Transform3D.IDENTITY
	kit.paint()


## A cross-section for a loft whose depth is up: a rounded box narrowed at
## the top by `top` and at the bottom by `bottom`.
static func _section(sides: int, top: float, bottom: float) -> PackedVector2Array:
	var points := OK.squircle(sides, 2.3)
	for i in points.size():
		var p := points[i]
		var narrow := 1.0 - top * pow(maxf(p.y, 0.0), 1.6) - bottom * pow(maxf(-p.y, 0.0), 1.6)
		points[i] = Vector2(p.x * narrow, p.y)
	return points


static func _neck_and_head(kit: OK.SkinKit, colours: Dictionary) -> void:
	var coat: Color = colours["coat"]
	var hair: Color = colours["hair"]
	# The neck: deep where it leaves the chest, arched along the crest.
	var path := PackedVector3Array([Vector3(0, 1.2, -0.6), Vector3(0, 1.38, -0.81), Vector3(0, 1.6, -0.96),
			Vector3(0, 1.8, -1.06), Vector3(0, 1.95, -1.11), Vector3(0, 2.02, -1.13)])
	var radii := PackedVector2Array([Vector2(0.2, 0.27), Vector2(0.17, 0.26), Vector2(0.135, 0.205),
			Vector2(0.105, 0.16), Vector2(0.09, 0.125), Vector2(0.06, 0.07)])
	kit.color = coat
	kit.bones = _neck_weights.bind(false)
	kit.tube(path, radii, 14)
	kit.paint()
	# The mane, falling to the right from the crest.
	var crest := PackedVector3Array()
	var mane_radii := PackedVector2Array()
	var thickness := [0.5, 0.85, 1.0, 1.0, 0.8, 0.5]
	for k in range(1, path.size()):
		var ahead := (path[mini(k + 1, path.size() - 1)] - path[k - 1]).normalized()
		var dorsal := -ahead.cross(Vector3.RIGHT).normalized()
		crest.append(path[k] + dorsal * radii[k].y * 0.82 + Vector3.RIGHT * radii[k].x * 0.5)
		mane_radii.append(Vector2(0.085, 0.024) * thickness[k])
	crest.append(path[path.size() - 1] + Vector3(0.02, 0.07, 0.0))
	mane_radii.append(Vector2(0.02, 0.01))
	kit.color = hair
	kit.bones = _neck_weights.bind(true)
	kit.tube(crest, mane_radii, 8, Vector3(0.6, -0.72, -0.35))
	kit.paint()

	# The head: forehead, deep jowls, a long face, the muzzle.
	var frame := head_frame()
	var muzzle: Color = colours["muzzle"]
	var face: String = colours["face"]
	kit.color = func(at: Vector3) -> Color:
		var local := frame.affine_inverse() * at
		var c := coat.lerp(muzzle, smoothstep(0.46, 0.6, local.y))
		var white := 0.0
		var stripe := 1.0 - smoothstep(0.018, 0.05, absf(local.x))
		if face == "star":
			white = stripe * (1.0 - smoothstep(0.03, 0.06, absf(local.y - 0.1)))
		elif face == "blaze":
			white = stripe * smoothstep(0.02, 0.06, local.y) * (1.0 - smoothstep(0.54, 0.6, local.y))
		return c.lerp(WHITE_HAIR, white * smoothstep(0.0, 0.03, local.z))
	kit.bones = HEAD
	kit.transform = frame
	var head := [
		[-0.05, 0.0, 0.0, 0.0, 0.0], [-0.035, 0.055, 0.06, 0.0, 0.0], [0.0, 0.08, 0.09, 0.0, -0.02],
		[0.07, 0.1, 0.13, 0.0, -0.045], [0.15, 0.1, 0.15, 0.0, -0.065], [0.23, 0.088, 0.125, 0.0, -0.05],
		[0.33, 0.072, 0.095, 0.0, -0.028], [0.44, 0.062, 0.082, 0.0, -0.02], [0.52, 0.066, 0.085, 0.0, -0.022],
		[0.58, 0.064, 0.075, 0.0, -0.025], [0.615, 0.05, 0.055, 0.0, -0.028], [HEAD_LENGTH, 0.0, 0.0, 0.0, -0.03],
	]
	var section := OK.circle(16)
	for i in section.size():
		var p := section[i]
		section[i] = Vector2(p.x * (1.0 - 0.28 * maxf(-p.y, 0.0)), p.y)
	kit.loft(section, head)
	# Chin and lower lip.
	kit.ball(Vector3(0.042, 0.05, 0.035), Vector3(0.0, 0.54, -0.095), 10, 5)
	kit.paint()
	# Eyes, nostrils and the line of the mouth.
	kit.color = Color(0.05, 0.03, 0.02)
	for side: float in [-1.0, 1.0]:
		kit.ball(Vector3(0.018, 0.026, 0.022), Vector3(side * 0.093, 0.1, 0.03), 8, 4)
		kit.ball(Vector3(0.012, 0.024, 0.012), Vector3(side * 0.045, 0.585, 0.006), 6, 3)
		kit.tube(PackedVector3Array([Vector3(side * 0.05, 0.5, -0.07), Vector3(side * 0.055, 0.56, -0.075),
				Vector3(side * 0.045, 0.615, -0.06)]), PackedVector2Array([Vector2(0.004, 0.004),
				Vector2(0.005, 0.005), Vector2(0.004, 0.004)]), 4)
	kit.paint()
	# The forelock, over the forehead between the ears.
	kit.color = hair
	kit.tube(PackedVector3Array([Vector3(0, -0.02, 0.08), Vector3(0, 0.04, 0.1), Vector3(0, 0.11, 0.1), Vector3(0, 0.16, 0.088)]),
			PackedVector2Array([Vector2(0.035, 0.015), Vector2(0.04, 0.018), Vector2(0.03, 0.013), Vector2(0.008, 0.005)]), 6)
	kit.paint()
	kit.transform = Transform3D.IDENTITY
	# Ears: up, a little forward and out, cupped and pointed.
	for bone: int in [EAR_L, EAR_R]:
		var root := ear_root(bone)
		var side := signf(root.x)
		kit.transform = segment(root, root + Vector3(side * 0.25, 1.0, -0.12), Vector3.RIGHT)
		kit.color = func(at: Vector3) -> Color:
			return coat.lerp(hair, smoothstep(0.1, 0.14, at.distance_to(root)))
		kit.bones = bone
		kit.loft(OK.circle(8), [[-0.01, 0.0, 0.0], [0.0, 0.03, 0.02], [0.045, 0.036, 0.024, 0.0, 0.004],
				[0.095, 0.028, 0.017, 0.0, 0.006], [0.13, 0.011, 0.008, 0.0, 0.004], [0.148, 0.0, 0.0]])
		kit.paint()
	kit.transform = Transform3D.IDENTITY


static func _tail(kit: OK.SkinKit, colours: Dictionary) -> void:
	kit.color = colours["hair"]
	kit.bones = _tail_weights
	kit.tube(PackedVector3Array([Vector3(0, 1.46, 0.85), Vector3(0, 1.43, 0.94), Vector3(0, 1.36, 1.01),
			Vector3(0, 1.22, 1.08), Vector3(0, 1.02, 1.12), Vector3(0, 0.82, 1.13), Vector3(0, 0.64, 1.11),
			Vector3(0, 0.52, 1.08)]),
			PackedVector2Array([Vector2(0.045, 0.045), Vector2(0.055, 0.05), Vector2(0.07, 0.055), Vector2(0.095, 0.065),
			Vector2(0.11, 0.07), Vector2(0.1, 0.062), Vector2(0.07, 0.045), Vector2(0.012, 0.01)]), 10)
	kit.paint()


## One leg, shaped along its bones in the rest pose: the muscled shoulder
## or thigh, forearm or gaskin, the flat knee or the point of the hock,
## the cannon with its tendons behind, fetlock, pastern and hoof.
static func _leg(kit: OK.SkinKit, colours: Dictionary, leg: int) -> void:
	var front := leg < 2
	var side := side_of(leg)
	var joints := solve_leg(leg, Transform3D.IDENTITY, home(leg), 0.0, 0.0)
	var first := LEG0 + 5 * leg
	var chain := PackedInt32Array([FORE if front else HIND])
	var bones := 5 if front else 4
	for k in bones:
		chain.append(first + (5 - bones) + k)
	var radii := PackedFloat32Array([0.13, 0.08, 0.07, 0.045, 0.035] if front else [0.15, 0.09, 0.05, 0.035])
	var reach := PackedVector3Array()
	for k in joints.size() - 1:
		reach.append(joints[k])
	kit.bones = func(at: Vector3) -> Array:
		return OK.SkinKit.chain_weights(at, reach, chain, radii)
	var coat: Color = colours["coat"]
	var lower: Variant = colours["points"]
	var sock: bool = (colours["socks"] as Array).has(leg)
	var knee_height := joints[3].y if front else joints[2].y
	kit.color = func(at: Vector3) -> Color:
		var c := coat
		if lower != null:
			c = c.lerp(lower, 1.0 - smoothstep(knee_height - 0.05, knee_height + 0.12, at.y))
		if sock:
			c = c.lerp(WHITE_HAIR, 1.0 - smoothstep(0.24, 0.33, at.y))
		return c
	var shapes: Array
	if front:
		shapes = [
			# Shoulder blade, under the skin of the shoulder.
			[[-0.04, 0.0, 0.0], [0.0, 0.04, 0.09], [0.12, 0.055, 0.13], [0.26, 0.068, 0.13], [0.38, 0.075, 0.1], [0.45, 0.0, 0.0]],
			# Upper arm, to the point of the elbow.
			[[-0.07, 0.0, 0.0], [-0.03, 0.075, 0.1], [0.1, 0.088, 0.125], [0.22, 0.085, 0.11, 0.0, -0.01],
					[0.3, 0.075, 0.085, 0.0, -0.025], [0.36, 0.0, 0.0, 0.0, -0.03]],
			# Forearm, the flat knee.
			[[-0.06, 0.0, 0.0, 0.0, -0.02], [-0.03, 0.07, 0.085, 0.0, -0.015], [0.04, 0.083, 0.1, 0.0, 0.005],
					[0.16, 0.07, 0.078, 0.0, 0.004], [0.29, 0.05, 0.052], [0.35, 0.052, 0.05, 0.0, 0.004],
					[0.4, 0.052, 0.05, 0.0, 0.002], [0.43, 0.0, 0.0]],
			# Cannon, tendons behind, the fetlock.
			[[-0.02, 0.0, 0.0], [0.0, 0.048, 0.046], [0.06, 0.037, 0.04, 0.0, -0.004], [0.2, 0.034, 0.043, 0.0, -0.009],
					[0.27, 0.043, 0.05, 0.0, -0.012], [0.31, 0.046, 0.056, 0.0, -0.017], [0.34, 0.0, 0.0, 0.0, -0.017]],
		]
	else:
		shapes = [
			# Thigh and haunch, round behind to the point of the buttock.
			[[-0.13, 0.0, 0.0], [-0.09, 0.085, 0.15, 0.0, -0.05], [0.02, 0.112, 0.19, 0.0, -0.06], [0.14, 0.11, 0.17, 0.0, -0.035],
					[0.26, 0.09, 0.125], [0.34, 0.078, 0.09], [0.39, 0.0, 0.0]],
			# Gaskin, to the point of the hock.
			[[-0.06, 0.0, 0.0], [-0.03, 0.085, 0.11], [0.08, 0.08, 0.12, 0.0, -0.02], [0.22, 0.062, 0.09, 0.0, -0.025],
					[0.38, 0.044, 0.058, 0.0, -0.01], [0.47, 0.048, 0.064, 0.0, -0.02], [0.52, 0.043, 0.058, 0.0, -0.04],
					[0.55, 0.0, 0.0, 0.0, -0.045]],
			# Cannon, the fetlock.
			[[-0.03, 0.0, 0.0], [0.0, 0.048, 0.06, 0.0, -0.012], [0.07, 0.039, 0.046], [0.25, 0.035, 0.046, 0.0, -0.008],
					[0.32, 0.043, 0.052, 0.0, -0.012], [0.36, 0.046, 0.056, 0.0, -0.017], [0.39, 0.0, 0.0, 0.0, -0.017]],
		]
	# Pastern, down into the hoof.
	shapes.append([[0.0, 0.042, 0.05, 0.0, -0.012], [0.05, 0.034, 0.038], [0.12, 0.036, 0.038], [0.15, 0.041, 0.043],
			[0.18, 0.0, 0.0]])
	for k in shapes.size():
		var from := joints[k]
		var to := joints[k + 1]
		kit.transform = segment(from, to, Vector3.RIGHT)
		var bulge := 0.0  # shoulders and thighs stand out a little
		var rings: Array = []
		for ring: Array in shapes[k]:
			var r := ring.duplicate()
			while r.size() < 5:
				r.append(0.0)
			r[3] = float(r[3]) + bulge
			rings.append(r)
		kit.loft(OK.circle(10 if k < 2 else 9), rings)
	kit.paint()
	# The hoof: flat on the ground, the toe sloping back to the coronet.
	var sole := joints[joints.size() - 1]
	kit.transform = Transform3D(Basis.IDENTITY, sole)
	kit.color = Color(0.6, 0.54, 0.44) if sock else Color(0.13, 0.11, 0.1)
	kit.bones = first + 4
	var size := 1.0 if front else 0.94
	kit.loft(OK.circle(10), [[0.0, 0.0, 0.0], [0.0, 0.058 * size, 0.064 * size], [0.04, 0.056 * size, 0.06 * size, 0.0, 0.006],
			[0.085, 0.05 * size, 0.05 * size, 0.0, 0.022], [0.11, 0.045 * size, 0.043 * size, 0.0, 0.032], [0.116, 0.0, 0.0, 0.0, 0.032]])
	kit.transform = Transform3D.IDENTITY
	kit.paint()


## Saddle cloth, saddle, girth, stirrups, bridle and reins; for a barded
## horse a caparison, a steel chanfron and a crinet of plates on the neck.
static func _tack(kit: OK.SkinKit, cloth: Color, barded: bool) -> void:
	var along := Transform3D(Basis.from_euler(Vector3(-PI * 0.5, 0.0, 0.0)), Vector3.ZERO)
	var cloth_material := OK.surface(cloth.darkened(0.08), 0.95, 0.0, "cloth", 10.0, true)
	kit.bones = body_weights
	kit.color = Color.WHITE
	kit.use(cloth_material)
	kit.transform = along
	if barded:
		# A caparison in the rider's colours, from the chest to the rump,
		# hanging to above the knees.
		var drape := PackedVector2Array()
		for i in 15:
			var a := deg_to_rad(lerpf(-48.0, 228.0, i / 14.0))
			var r := Vector2(cos(a), sin(a))
			if r.y < -0.2:
				r = Vector2(r.x * 0.96, r.y)
			drape.append(r)
		kit.loft(drape, [[-0.97, 0.12, 0.3, 0.0, 1.17], [-0.92, 0.25, 0.44, 0.0, 1.15], [-0.75, 0.315, 0.5, 0.0, 1.16],
				[-0.4, 0.33, 0.5, 0.0, 1.17], [0.0, 0.335, 0.47, 0.0, 1.16], [0.4, 0.33, 0.48, 0.0, 1.18],
				[0.7, 0.3, 0.46, 0.0, 1.19], [0.9, 0.23, 0.38, 0.0, 1.2], [0.98, 0.1, 0.25, 0.0, 1.22]], false)
	else:
		# A saddle cloth under the saddle.
		kit.loft(OK.arc(-8.0, 188.0, 16), [[-0.31, 0.312, 0.3, 0.0, 1.18], [-0.02, 0.322, 0.285, 0.0, 1.142],
				[0.36, 0.305, 0.3, 0.0, 1.182]], false)
	kit.paint()
	# The saddle: a seat dipping between the pommel and the cantle, flaps
	# down each side, the girth round the barrel behind the elbows.
	kit.use(hide_material())
	kit.color = LEATHER
	kit.loft(OK.squircle(16, 2.6), [[-0.27, 0.0, 0.0, 0.0, 1.5], [-0.265, 0.1, 0.03, 0.0, 1.5], [-0.22, 0.15, 0.065, 0.0, 1.5],
			[-0.12, 0.17, 0.042, 0.0, 1.462], [0.02, 0.17, 0.036, 0.0, 1.448], [0.16, 0.16, 0.042, 0.0, 1.47],
			[0.25, 0.12, 0.07, 0.0, 1.52], [0.3, 0.06, 0.045, 0.0, 1.53], [0.31, 0.0, 0.0, 0.0, 1.53]])
	kit.loft(_section(20, 0.0, 0.05), [[0.3, 0.297, 0.31, 0.0, 1.15], [0.37, 0.297, 0.31, 0.0, 1.15]])
	kit.transform = Transform3D.IDENTITY
	for side: float in [-1.0, 1.0]:
		kit.transform = Transform3D(Basis(Vector3.BACK, side * 0.2), Vector3(side * 0.322, 1.33, -0.03))
		kit.box(Vector3(0.02, 0.2, 0.27))
		kit.transform = Transform3D.IDENTITY
		# Stirrup leather.
		kit.tube(PackedVector3Array([Vector3(side * 0.31, 1.44, -0.08), Vector3(side * 0.355, 1.15, -0.1),
				Vector3(side * 0.37, 0.99, -0.11)]), PackedVector2Array([Vector2(0.02, 0.005), Vector2(0.02, 0.005),
				Vector2(0.02, 0.005)]), 4, Vector3.FORWARD)
	kit.paint()
	# Stirrup irons, where the rider's feet go.
	kit.use(metal_material())
	for side: float in [-1.0, 1.0]:
		var loop := PackedVector3Array()
		var thick := PackedVector2Array()
		for i in 9:
			var a := TAU * i / 8.0
			loop.append(Vector3(side * 0.37 + 0.055 * sin(a), 0.925 + 0.065 * cos(a), -0.11))
			thick.append(Vector2(0.009, 0.014 if cos(a) < -0.7 else 0.009))
		kit.tube(loop, thick, 5, Vector3.FORWARD)
	kit.paint()
	_bridle(kit, barded)


static func _bridle(kit: OK.SkinKit, barded: bool) -> void:
	var frame := head_frame()
	var head := func(x: float, t: float, o: float) -> Vector3:
		return frame * Vector3(x, t, o)
	kit.use(hide_material())
	kit.color = LEATHER.darkened(0.15)
	kit.bones = HEAD
	# Bands round the head: the crownpiece behind the ears, the browband,
	# the noseband; cheekpieces down to the bit.
	kit.transform = frame
	kit.loft(OK.circle(14), [[-0.012, 0.085, 0.095, 0.0, -0.022], [0.008, 0.087, 0.097, 0.0, -0.022]])
	kit.loft(OK.arc(10.0, 170.0, 8), [[0.048, 0.106, 0.127, 0.0, -0.04], [0.064, 0.108, 0.13, 0.0, -0.043]], false)
	kit.loft(OK.circle(14), [[0.37, 0.071, 0.094, 0.0, -0.024], [0.395, 0.07, 0.092, 0.0, -0.023]])
	kit.transform = Transform3D.IDENTITY
	var bits: Array[Vector3] = []
	for side: float in [-1.0, 1.0]:
		var bit: Vector3 = head.call(side * 0.067, 0.5, -0.055)
		bits.append(bit)
		kit.tube(PackedVector3Array([head.call(side * 0.088, 0.0, -0.02), head.call(side * 0.1, 0.15, -0.03),
				head.call(side * 0.085, 0.3, -0.03), head.call(side * 0.072, 0.44, -0.045), bit]),
				PackedVector2Array([Vector2(0.006, 0.012), Vector2(0.006, 0.012), Vector2(0.006, 0.012),
				Vector2(0.006, 0.011), Vector2(0.006, 0.01)]), 4, head.call(side, 0.0, 0.0) - POLL)
	kit.paint()
	# Reins from the bit, either side of the neck, to the rider's hands.
	var bit_z := bits[0].z
	kit.bones = func(at: Vector3) -> Array:
		var t := clampf((at.z - bit_z) / (HANDS.z - bit_z), 0.0, 1.0)
		var u := smoothstep(0.0, 0.45, t)
		var v := smoothstep(0.45, 1.0, t)
		return [[HEAD, 1.0 - u], [NECK2, u - v], [TRUNK, v]]
	kit.color = LEATHER.darkened(0.25)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var bit := bits[i]
		var hand := mirror(HANDS, side)
		var path := PackedVector3Array()
		var thick := PackedVector2Array()
		for k in 7:
			var t := k / 6.0
			var at := bit.lerp(hand, t)
			at.x = lerpf(bit.x, hand.x, t) + side * 0.09 * sin(t * PI) * (1.0 - t * 0.4)
			at.y -= 0.05 * sin(t * PI)
			path.append(at)
			thick.append(Vector2(0.011, 0.004))
		kit.tube(path, thick, 4, Vector3(side, 0.0, 0.0))
	kit.paint()
	kit.use(metal_material())
	kit.bones = HEAD
	for bit: Vector3 in bits:
		var ring := PackedVector3Array()
		var thick := PackedVector2Array()
		for k in 7:
			var a := TAU * k / 6.0
			ring.append(bit + frame.basis * Vector3(0.0, 0.022 * cos(a), 0.022 * sin(a)))
			thick.append(Vector2(0.005, 0.005))
		kit.tube(ring, thick, 4)
	if barded:
		# A steel chanfron down the face, and plates over the crest.
		kit.transform = frame
		kit.loft(OK.arc(-15.0, 195.0, 10), [[0.0, 0.088, 0.1, 0.0, -0.015], [0.08, 0.108, 0.137, 0.0, -0.04],
				[0.2, 0.105, 0.15, 0.0, -0.055], [0.33, 0.08, 0.102, 0.0, -0.026], [0.46, 0.07, 0.09, 0.0, -0.02],
				[0.52, 0.0, 0.0, 0.0, 0.05]], false)
		kit.transform = Transform3D.IDENTITY
		kit.bones = _neck_weights.bind(false)
		# Along the neck: centre, half width, half depth.
		var crest := [[Vector3(0, 1.38, -0.81), 0.17, 0.26], [Vector3(0, 1.6, -0.96), 0.135, 0.205],
				[Vector3(0, 1.8, -1.06), 0.105, 0.16], [Vector3(0, 1.95, -1.11), 0.09, 0.125]]
		for k in crest.size() - 1:
			var from: Vector3 = crest[k][0]
			var to: Vector3 = crest[k + 1][0]
			var ahead := (to - from).normalized()
			kit.transform = Transform3D(Basis(Vector3.RIGHT, ahead, Vector3.RIGHT.cross(ahead)), from)
			kit.loft(OK.arc(5.0, 175.0, 8), [[-0.02, float(crest[k][1]) + 0.03, float(crest[k][2]) + 0.035],
					[from.distance_to(to) + 0.03, float(crest[k + 1][1]) + 0.03, float(crest[k + 1][2]) + 0.035]], false)
		kit.transform = Transform3D.IDENTITY
	kit.paint()
