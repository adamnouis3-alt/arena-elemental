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
## Build (user request, 2026-12-06): a heavy war horse rather than a lean riding horse: a broad deep barrel, a
## thick arched neck, a bigger head (HEAD_W), stout legs with feathered fetlocks and big hooves, a long mane
## falling in locks and a full tail of strands. Only the meshes changed: bones, SEAT and leg lengths are the
## Oathless ones, so the gait, the riders' seat and the shadow steed fit as before. Tack is widened by BARREL_W.
extends RefCounted

const OK := preload("res://scripts/game/oath_kit.gd")
const Footing := preload("res://scripts/game/horse_footing.gd")

## model size inside the mob node (wild horses are shown at 1x, tamed / mounted at 1.3x by main.gd)
const SCALE := 0.85
const COATS := ["bay", "chestnut", "grey", "black", "white"]
const COAT_NAMES := {"bay": "bayo", "chestnut": "alazán", "grey": "tordo", "black": "negro", "white": "blanco"}


enum { TRUNK, FORE, HIND, NECK1, NECK2, HEAD, EAR_L, EAR_R, TAIL1, TAIL2, TAIL3, MANE1, MANE2, LEG0 }
const FORELOCK := LEG0 + 20 # after the legs, so their indices stay put
const BONE_COUNT := LEG0 + 21
const BONE_NAMES: Array[String] = ["trunk", "fore", "hind", "neck1", "neck2", "head", "ear_l", "ear_r",
		"tail1", "tail2", "tail3", "mane1", "mane2"]

# Rigid bones: where each turns (its basis is the identity at rest).
const TRUNK_AT := Vector3(0.0, 1.2, 0.0)
## The back bends between FORE and HIND about these.
const FORE_AT := Vector3(0.0, 1.25, -0.1)
const HIND_AT := Vector3(0.0, 1.25, 0.2)
const NECK_BASE := Vector3(0.0, 1.3, -0.66)
const NECK_MID := Vector3(0.0, 1.68, -0.93) # war horse: neck set high and carried upright
## The poll, where the head turns on the neck. The head runs from it
## HEAD_TILT below the horizontal.
const POLL := Vector3(0.0, 2.12, -1.06)
const HEAD_TILT := deg_to_rad(60.0)
const HEAD_LENGTH := 0.635
## The right ear's root (the left mirrors it).
const EAR := Vector3(0.045, 2.16, -1.11)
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
## War-horse build: how much wider the head is than the Oathless one (bridle and chanfron follow), and the
## barrel (saddle cloth, girth, flaps, stirrups and caparison follow).
const HEAD_W := 1.12
const BARREL_W := 1.15
## The neck along its path (NECK_BASE side): half width, half depth at each point.
const NECK_PATH := [Vector3(0, 1.2, -0.6), Vector3(0, 1.41, -0.79), Vector3(0, 1.66, -0.92),
		Vector3(0, 1.89, -1.0), Vector3(0, 2.06, -1.045), Vector3(0, 2.14, -1.065)]
const NECK_RADII := [Vector2(0.235, 0.3), Vector2(0.205, 0.3), Vector2(0.165, 0.248),
		Vector2(0.128, 0.19), Vector2(0.104, 0.145), Vector2(0.066, 0.078)]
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
static func solve_leg(leg: int, frame: Transform3D, sole: Vector3, theta: float, fold: float, planted: bool = false) -> PackedVector3Array:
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
	var cannon := FRONT_CANNON if front else HIND_CANNON
	var knee := fetlock + up * cannon
	var top := pivot
	if front:
		top = pivot + basis * (Basis(Vector3.RIGHT, SCAPULA_GAIN * swing) * (mirror(SHOULDER, side) - top_rest))
	if planted:
		# Keep the real limb lengths. If the stylistic cannon twist would overextend the
		# double joint, move it just inside the reachable cone before the usual one-pass IK.
		var max_reach := (HUMERUS+FOREARM if front else FEMUR+GASKIN)-.004
		if knee.distance_squared_to(top)>max_reach*max_reach:
			var start_to_top:=top-fetlock
			var distance:=start_to_top.length()
			if distance>.001:
				var available:=acos(clampf((distance*distance+cannon*cannon-max_reach*max_reach)/(2.*distance*cannon),-1.,1.))
				var axis:=start_to_top/distance
				var angle:=up.angle_to(axis)
				if angle>.0001: up=axis.slerp(up,minf(1.,available/angle)).normalized()
				knee=fetlock+up*cannon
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
	rest[FORELOCK] = Transform3D(Basis.IDENTITY, POLL)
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
			var c := Color(0.32, 0.135, 0.06)
			return {"coat": c, "hair": Color(0.56, 0.39, 0.22), "points": null, "socks": [3], "face": "blaze",
					"muzzle": c.darkened(0.3)}
		"grey": # dappled grey: silver mane, darker legs and muzzle
			var c := Color(0.34, 0.34, 0.35)
			return {"coat": c, "hair": Color(0.86, 0.85, 0.82), "points": c.darkened(0.42), "socks": [], "face": "",
					"muzzle": c.darkened(0.6)}
		"black": # black, a star and two hind socks
			var c := Color(0.07, 0.06, 0.06)
			return {"coat": c, "hair": Color(0.03, 0.025, 0.02), "points": null, "socks": [2, 3], "face": "star",
					"muzzle": c.darkened(0.3)}
		"sombra": # the shadow riders' steeds (shadow_rider_visual.gd): black with a blue sheen, never wild
			var c := Color(0.06, 0.055, 0.07)
			return {"coat": c, "hair": Color(0.025, 0.022, 0.03), "points": Color(0.035, 0.03, 0.04), "socks": [], "face": "",
					"muzzle": Color(0.03, 0.025, 0.03)}
		"white":
			var c := Color(0.8, 0.78, 0.74)
			return {"coat": c, "hair": Color(0.95, 0.94, 0.9), "points": null, "socks": [], "face": "",
					"muzzle": Color(0.55, 0.45, 0.45)}
	# bay: black points, a star and one white sock
	var bay := Color(0.27, 0.126, 0.055)
	return {"coat": bay, "hair": Color(0.085, 0.065, 0.055), "points": Color(0.08, 0.06, 0.05), "socks": [2], "face": "star",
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
	g.valley_natural = bool(opt.get("valley_natural_fauna",false))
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
	# now and then a wild horse lies down for a long while (it scrambles up when it has to move)
	g.lying = not tame and sp < 0.3 and sin(t * 0.023 + wob * 4.1) > 0.45
	var grazing: bool = not tame and not g.lying and sp < 0.3 and sin(t * 0.21 + wob * 1.7) > -0.35
	# rears when it is tamed; neighs when it bolts, and now and then while it stands
	if tame and not bool(ex.get("was_tame", true)):
		g.act_rear()
	ex.was_tame = tame
	var last_sp := float(ex.get("last_sp", sp))
	if not tame and last_sp < 2.0 and sp > 6.0:
		g.act_neigh()
	ex.last_sp = sp
	var call_at := float(ex.get("call_at", t + 12.0 + 30.0 * fposmod(wob * 7.3, 1.0)))
	if t >= call_at:
		if sp < 0.3 and g.lie == 0.0:
			g.act_neigh()
		call_at = t + 25.0 + 30.0 * fposmod(t * 0.37 + wob, 1.0)
	ex.call_at = call_at
	g.pose(0.0 if g.rear > 0.0 else sp, dt, grazing, bool(o.get("air", false)))
	if g.valley_natural and g.coat != "sombra":
		g.horse4.step(g.root, g.body, g.tack, sp, dt, g.gait, o, g._footing.fore_grade if g._footing != null else 0.0, g._rear_t > .06)


## Gait parameters by name: duty (share of the cycle a hoof is down), `lift` (hoof clearance, front/hind, in the horse's
## own metres), `fold` (how far the cannon folds in the swing, front/hind) and `toe` (how far the hoof curls).
## `hz`: la cadencia máxima, la de un caballo de verdad (paso ~1, trote ~1,6, galope ~2,3 trancos por segundo;
## antes 1,8 / 2,7 / 3,2 y las patas iban demasiado deprisa, petición del usuario).
const GAITS := {
	"walk": {"duty": 0.64, "span": 1.0, "mid": [-0.2, -0.12], "hz": 1.1, "lift": [0.10, 0.08], "fold": [0.75, 0.25], "toe": [0.45, 0.35], "offs": [0.25, 0.75, 0.0, 0.5]},
	"trot": {"duty": 0.45, "span": 1.0, "mid": [-0.2, -0.12], "hz": 1.6, "lift": [0.17, 0.14], "fold": [1.05, 0.36], "toe": [0.5, 0.40], "offs": [0.0, 0.5, 0.5, 0.0]},
	"gallop": {"duty": 0.34, "span": 1.1, "mid": [-0.22, -0.1], "hz": 2.3, "lift": [0.2, 0.19], "fold": [1.35, 0.45], "toe": [0.55, 0.45], "offs": [0.7, 0.58, 0.0, 0.9]},
	# galope: pisan trasera, trasera, mano, mano y luego vuelo con las cuatro recogidas (antes era al revés, manos
	# primero, y las manos iban dobladas mientras pisaban las patas: «parece que salta»). La pata pisa cuando
	# (fase + offs) vuelve a 0: traseras en 0 y 0,1, manos en 0,3 y 0,42
}


## Cuánto más que `lift` sube la mano a media zancada (la caña doblada bajo el antebrazo).
const FRONT_RISE := {"walk": 1.3, "trot": 1.9, "gallop": 2.3}


## El menor apoyo de cada aire cuando el caballo corre más que su cadencia (ver pose).
const DUTY_MIN := {"walk": 0.55, "trot": 0.32, "gallop": 0.2}


## Where a hoof is `p` (0..1, already shifted by the leg's offset) through its cycle, relative to its home square:
## [offset (horse frame), theta, fold]. `span` is how far the hoof travels back while it is down (the ground's pace,
## so it stays put in the world); the swing lifts early, flexes the knee or hock most in the first half, then reaches forward and lands
## with the leg nearly straight, as a horse's does.
static func step_target(gait: String, front: bool, p: float, span: float, duty_now := -1.0) -> Array:
	var g: Dictionary = GAITS[gait]
	var duty: float = g.duty if duty_now <= 0.0 else duty_now
	var i := 0 if front else 1
	var mid: float = g.mid[i]
	if front:
		span *= 0.92 # the shoulder reaches less behind than the hip
	if p < duty:
		var s := p / duty
		return [Vector3(0, 0, mid + lerpf(-span * 0.5, span * 0.5, s)), (0.1 if front else 0.22) * smoothstep(0.7, 1.0, s), 0.0]
	var s := (p - duty) / (1.0 - duty)
	var flex := sin(PI * pow(s, 0.75)) # peaks about a third in, then the leg extends again to land
	var rise := sin(PI * pow(s, 0.85))
	var fwd := lerpf(s, smoothstep(0.0, 1.0, s), 0.55)
	if front:
		# la mano (petición del usuario: se veían raras, curvadas hacia atrás bajo la barriga): el casco despega
		# y se recoge un momento detrás, pero enseguida el antebrazo va adelante con la rodilla alta y la caña
		# colgando doblada bajo ella; en el último tercio la pata se estira hacia delante y se posa casi recta
		# (otra vez el usuario: «¿un caballo dobla así la pata?», se curvaba en C). Codo, rodilla y menudillo no se
		# doblan un poco a la vez: a media zancada el casco sube alto, casi al codo, con la rodilla muy doblada (la
		# pata forma una L), y al estirarse hacia delante la rodilla ya va recta
		# Y el tiempo (tercera vez: «estas tres», las dos manos dobladas mientras las patas pisan): la rodilla se
		# dobla del todo justo al despegar, con el casco aún atrás, y a mitad de vuelo la pata ya va estirada hacia
		# delante, lista para pisar mientras pisan las de atrás
		flex = sin(PI * clampf(s / 0.6, 0.0, 1.0))
		rise = sin(PI * pow(s, 0.65)) * FRONT_RISE.get(gait, 1.0)
		fwd = smoothstep(0.12, 0.7, s)
	var folded: float = g.fold[i] * flex
	return [Vector3(0, g.lift[i] * rise, mid + lerpf(span * 0.5, -span * 0.5, fwd)), -g.toe[i] * flex, (-folded if front else folded)]


## The horse's skeleton and its gait. pose(speed, dt, grazing) every frame.
class Gait:
	extends RefCounted
	const H := preload("res://scripts/game/oath_horse.gd")
	const HM := preload("res://scripts/game/horse_mesh.gd")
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
	## The AI-made hide (horse_mesh.gd) instead of the procedural one; set before build().
	var ai := true
	var valley_natural := false # only the natural fauna profile in Planta 1
	var horse4 := preload("res://scripts/game/horse4_runtime.gd").new()
	# Where the neck, head, ears and tail turn (the procedural horse's; horse_mesh.gd's for the AI hide).
	var neck_base := H.NECK_BASE
	var neck_mid := H.NECK_MID
	var poll := H.POLL
	var forelock := H.POLL # where the tuft of hair at the poll swings from
	var ear := H.EAR
	var dock := H.DOCK
	var tail_mid := H.TAIL_MID
	var tail_low := H.TAIL_LOW
	## How far the hooves reach fore and aft (the AI hide's fused hocks and tail tear past ~0.75).
	var reach := 1.0
	# natural motion: gait changes blend, hair on springs, a hind leg rested when standing a while
	var _last_gait := "stand"
	var _blend := 0.0 # 1 just after a gait change, eases to 0
	var _soles: Array[Vector3] = [] # last frame's hoof targets
	var _footing: Footing
	var _motion_finish := false
	var _last_grounded_motion := false
	var _cadence_exit := false
	var _cadence := Vector4.ZERO
	var _still := 0.0 # seconds standing
	var _rest_leg := 0.0 # 0..1 a hind hoof resting on its toe
	var _yaw := INF # last heading (world), for the turn rate
	var _turn_rate := 0.0
	var _bob_v := 0.0 # vertical speed of the back
	## Para el jinete (ride_motion.gd): cómo se mueve el lomo (bote, cabeceo, balanceo) y el cabeceo del cuello.
	var seat_xf := Transform3D()
	var nod_now := 0.0
	var _last_bob := 0.0
	# springs: [angle, velocity]
	## Rearing 0..1 (act_rear()), neighing 0..1 (act_neigh()), lying down 0..1 (set `lying`).
	var rear := 0.0
	var neigh := 0.0
	var lie := 0.0
	var lying := false
	var _rear_t := 0.0
	var _neigh_t := 0.0
	var _kick := 0.0
	var _paw := 0.0 # 0..1 un casco delantero rasca el suelo (de pie un rato)
	var _paw_t := 0.0
	var _shake := 0.0 # 0..1 sacude la cabeza al frenar de un trote o galope
	var _rising := false
	var _mane := Vector2.ZERO # sideways sway
	var _mane_up := Vector2.ZERO # bounce
	var _tail := Vector2.ZERO # sideways
	var _tail_up := Vector2.ZERO # lift (streaming)

	func build(parent: Node3D, coat_name: String) -> void:
		ai = ai and HM.available()
		if ai:
			var p := HM.pivots()
			neck_base = p.neck_base
			neck_mid = p.neck_mid
			poll = p.poll
			forelock = p.forelock
			ear = p.ear
			dock = p.dock
			tail_mid = p.tail_mid
			tail_low = p.tail_low
			reach = HM.REACH
		_motion_finish = valley_natural and Footing.enabled()
		if _motion_finish: _footing=Footing.new()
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
			if i == H.FORELOCK:
				nm = "forelock"
			skel.add_bone(nm)
			skel.set_bone_rest(i, rest[i])
			skel.set_bone_pose(i, rest[i])
		body = MeshInstance3D.new()
		body.name = "Body"
		if valley_natural: body.set_meta("no_toon",true)
		skel.add_child(body)
		body.skin = H.skin()
		body.skeleton = NodePath("..")
		tack = MeshInstance3D.new()
		tack.name = "Tack"
		if valley_natural: tack.set_meta("no_toon",true)
		tack.mesh = HM.tack_mesh() if ai else H.tack_mesh()
		tack.skin = H.skin()
		tack.skeleton = NodePath("..")
		tack.visible = false
		skel.add_child(tack)
		head_node = Node3D.new()
		head_node.name = "Head"
		head_node.position = poll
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
		body.mesh = HM.coat_mesh(coat_name,true,valley_natural) if ai else H.body_mesh(coat_name)
		for i in keep.size(): # the per-instance (flash) copies of the shared hide material stay
			if keep[i] != null and i < body.mesh.get_surface_count():
				body.set_surface_override_material(i, keep[i])

	func set_tack(on: bool) -> void:
		tack.visible = on

	## Poses the skeleton for a ground speed (m/s, world) over dt seconds. `grazing` lowers the head when
	## the horse stands; `air` folds the legs (jumping).
	## Rears up on the hind legs, pawing, and neighs (about 2 s).
	func act_rear() -> void:
		_rear_t = 2.0
		_neigh_t = maxf(_neigh_t, 1.6)

	## Neighs: head flung up, ears back, a shake of the head (about 1.3 s).
	func act_neigh() -> void:
		_neigh_t = maxf(_neigh_t, 1.3)

	func pose(speed: float, dt: float, grazing := false, air := false) -> void:
		_t += dt
		# en metros del propio caballo: con su escala en el mundo (montado va a 1,3; antes solo contaba la del
		# nodo y las patas corrían un 30 % de más)
		var sp := speed / maxf(0.01, root.global_transform.basis.get_scale().x if root and root.is_inside_tree() else (root.scale.x if root else 1.0))
		var freq := 0.0
		var offs: Array = GAITS["walk"].offs
		if sp < 0.25:
			gait = "stand"
		elif sp < (2.98 if _motion_finish and _last_gait=="trot" else 3.34 if _motion_finish and _last_gait=="walk" else 3.2):
			gait = "walk"
			freq = 0.55 + sp * 0.2
		elif sp < 7.5:
			gait = "trot"
			freq = 1.25 + sp * 0.06
		else:
			gait = "gallop"
			freq = minf(2.6, 1.6 + sp * 0.04)
		if gait != "stand":
			offs = GAITS[gait].offs
		# the hoof is down for `duty` of the cycle, so the body covers sp * duty / freq of ground meanwhile: that is how
		# far it travels back. Past the leg's reach (`span`) the legs step quicker, up to a horse's own cadence; beyond
		# it (a ridden horse runs far faster than a real one) the hooves slide rather than the legs blurring
		var stride := 0.0
		var duty_now := -1.0
		if freq > 0.0:
			var gp: Dictionary = GAITS[gait]
			freq = clampf(sp * float(gp.duty) / float(gp.span), freq, maxf(freq, float(gp.hz)))
			# más deprisa que la cadencia máxima: el casco pisa menos rato (como un caballo de verdad, que al galope
			# rápido apenas toca el suelo) en vez de resbalar; con un mínimo, más allá sí resbala un poco
			duty_now = clampf(float(gp.span) * freq / maxf(sp, 0.01), DUTY_MIN.get(gait, 0.3), float(gp.duty))
			stride = minf(sp * duty_now / freq, float(gp.span))
		phase = fmod(phase + dt * freq, 1.0)
		# rearing, neighing, lying down and getting up
		_rear_t = maxf(0.0, _rear_t - dt)
		_neigh_t = maxf(0.0, _neigh_t - dt)
		var rear_to := 1.0 if _rear_t > 0.6 and not air else 0.0
		rear = move_toward(rear, rear_to, dt * (2.4 if rear_to > rear else 1.6))
		var rs := rear * rear * (3.0 - 2.0 * rear)
		neigh = move_toward(neigh, 1.0 if _neigh_t > 0.35 else 0.0, dt * (5.0 if _neigh_t > 0.35 else 2.5))
		var lie_to := 1.0 if lying and gait == "stand" and rear == 0.0 else 0.0
		if lie_to != lie:
			_rising = lie_to < lie
		lie = move_toward(lie, lie_to, dt * (0.5 if lie_to > lie else (0.8 if gait == "stand" else 2.2)))
		# down: the front kneels first, then the hind; up: the front legs first, then the hind push up
		var lf := smoothstep(0.45, 1.0, lie) if _rising else smoothstep(0.0, 0.6, lie)
		var lh := smoothstep(0.0, 0.65, lie) if _rising else smoothstep(0.35, 1.0, lie)
		if gait != _last_gait:
			if _motion_finish: _footing.reset_contacts()
			if gait == "stand" and _last_gait in ["trot", "gallop"]:
				_shake = 1.0
			_blend = 1.0
			_last_gait = gait
		_blend = move_toward(_blend, 0.0, dt * 3.5)
		_shake = move_toward(_shake, 0.0, dt * 0.7)
		# de pie y aburrido, de vez en cuando rasca el suelo con un casco delantero
		_paw_t = _paw_t + dt if gait == "stand" and _still > 5.0 and graze < 0.5 and lie == 0.0 and rs == 0.0 else 0.0
		_paw = move_toward(_paw, 1.0 if _paw_t > 0.0 and fmod(_paw_t, 17.0) > 11.0 else 0.0, dt * 3.0)
		_still = _still + dt if gait == "stand" else 0.0
		_rest_leg = move_toward(_rest_leg, 1.0 if _still > 3.0 and graze < 0.5 else 0.0, dt * (0.8 if _still > 3.0 else 4.0))
		# heading change (world), for the hair to swing out on turns
		if root != null and root.is_inside_tree() and dt > 0.0:
			var fwd := root.global_transform.basis.z
			var yaw := atan2(fwd.x, fwd.z)
			if _yaw != INF:
				_turn_rate = lerpf(_turn_rate, wrapf(yaw - _yaw, -PI, PI) / dt, minf(1.0, dt * 8.0))
			_yaw = yaw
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
		var breathe := 0.007 * sin(_t * 1.7)
		var walk_trot := _motion_finish and gait in ["walk","trot"] and not air and rs<.01 and lie<.08
		var grounding:= walk_trot and root.is_inside_tree() and dt>0.
		if _motion_finish:
			if grounding: _footing.begin_frame(root.global_transform,dt)
			else: _footing.clear()
		var cycle := phase*TAU
		var new_nod:=.12*sin(cycle+1.6) if gait=="gallop" else 0.
		var blend_cadence:=false
		# The diagonal trot loads two beats, not four; walk carries the poll against the withers.
		if walk_trot:
			if gait=="walk":
				bob=.009*sin(cycle*2.-.42)-.006
				pitch=.020*sin(cycle*2.+.72)
				new_nod=.071*sin(cycle*2.+1.28)
			else:
				bob=-.013+.029*cos(cycle*2.-.29)
				pitch=.018*sin(cycle*2.+.13)
				new_nod=.021*sin(cycle*2.+.71)
			if grounding:
				# Small real slope compliance grants the legs reach without moving the actor or rider inputs.
				pitch+=_footing.fore_grade*.40
				bob-=.016+.030*absf(_footing.fore_grade)
		# the back rolls a little from side to side with each hind step, and drops on a resting hind leg
		var roll := 0.0
		if gait == "walk":
			roll = 0.022 * sin(phase * TAU)
		elif gait == "trot":
			roll = 0.012 * sin(phase * TAU)
		elif gait == "gallop":
			roll = 0.018 * sin(phase * TAU + 0.9)
		if _motion_finish:
			# Curve interpolation only when entering/leaving a grounded gait or changing gait.
			if walk_trot and gait=="walk": roll=.022*sin(cycle-.18)
			if walk_trot and gait=="trot": roll=.010*sin(cycle)
			var cadence_target:=Vector4(bob,pitch,roll,new_nod)
			if _last_grounded_motion and not walk_trot: _cadence_exit=true
			if _blend<=.002 or air or rs>.01 or lie>.08: _cadence_exit=false
			blend_cadence=(walk_trot or _cadence_exit) and _blend>.002
			if dt>0. and blend_cadence:
				_cadence=_cadence.lerp(cadence_target,1.-exp(-dt*13.))
			else:
				_cadence=cadence_target
			bob=_cadence.x
			pitch=_cadence.y
			roll=_cadence.z
			new_nod=_cadence.w
		_last_grounded_motion=walk_trot
		roll += 0.035 * _rest_leg * (1.0 - lie)
		bob += -0.012 * _rest_leg * (1.0 - lie)
		var front_drop := 0.66 * lf
		var hind_drop := 0.6 * lh
		pitch -= atan2(front_drop - hind_drop, 1.18)
		bob -= (front_drop + hind_drop) * 0.5
		roll += 0.1 * lie * lie # lying, it leans onto one side
		var trunk := Transform3D(Basis(Vector3.RIGHT, pitch) * Basis(Vector3.FORWARD, roll), Vector3(0, bob + breathe, 0))
		var reared := _turn(Vector3(0, 0, H.HIND_SOLE.z), Basis(Vector3.RIGHT, 0.95 * rs))
		trunk = reared * trunk
		seat_xf = trunk
		if dt > 0.0:
			_bob_v = lerpf(_bob_v, (bob - _last_bob) / dt, minf(1.0, dt * 20.0))
		_last_bob = bob
		var d := {} # bone -> delta transform (pose * rest^-1)
		for b in [H.TRUNK, H.FORE, H.HIND]:
			d[b] = trunk
		# neck and head: carried, nodding with the stride, lowered to graze
		var nod := 0.0
		if gait == "walk":
			nod = 0.065 * sin(phase * TAU * 2.0 + 0.8) # horses nod at the walk and canter, hardly at the trot
		elif gait == "trot":
			nod = 0.03 * sin(phase * TAU * 2.0)
		elif gait == "gallop":
			nod = 0.12 * sin(phase * TAU + 1.6)
		if walk_trot or blend_cadence: nod=new_nod
		nod_now = nod
		var low := graze * 1.15 # the higher-set neck reaches a little farther down to the grass
		var look := (sin(_t * 0.37) * 0.15 + sin(_t * 0.91 + 1.0) * 0.09) * (1.0 - graze) if gait == "stand" else 0.0
		# flung up to neigh; reared, the neck reaches forward so the head stays over the forelegs; lower lying
		var raise := 0.4 * neigh * (1.0 - rs) - 0.6 * rs - 0.1 * lie
		var toss := sin(_t * 15.0) * 0.07 * neigh + sin(_t * 19.0) * 0.14 * _shake * _shake
		var n1: Transform3D = trunk * _turn(neck_base, Basis(Vector3.RIGHT, -(low * 0.75 + nod) + raise * 0.7 + 0.012 * sin(_t * 1.7) + 0.05 * _shake * sin(_t * 9.0)) * Basis(Vector3.UP, look))
		var n2: Transform3D = n1 * _turn(neck_mid, Basis(Vector3.RIGHT, -(low * 0.35 + nod * 0.6) + raise * 0.3))
		var hd: Transform3D = n2 * _turn(poll, Basis(Vector3.RIGHT, low * 0.3 - nod * 0.4 + raise * 0.5) * Basis(Vector3.UP, toss))
		d[H.NECK1] = n1
		d[H.NECK2] = n2
		d[H.HEAD] = hd
		# the mane on springs: it lags the stride, swings out on turns, bounces as the back rises and falls
		# (a breeze sways it even standing; at speed it lifts and streams back, and flips over on every stride)
		var run := clampf(sp / 12.0, 0.0, 1.0)
		var swing := sin(_t * 1.9) * 0.1 + sin(_t * 3.7 + 1.0) * 0.05 + sin(phase * TAU) * (0.22 if gait == "gallop" else 0.1)
		swing += toss * 2.5
		_mane = _spring(_mane, swing + clampf(_turn_rate, -3.0, 3.0) * 0.15, 30.0, 0.22, dt)
		_mane_up = _spring(_mane_up, run * 0.35 + clampf(-_bob_v * 1.2, -0.4, 0.4) + 0.2 * neigh, 45.0, 0.2, dt)
		var ripple := sin(_t * 5.0 - 1.2) * 0.04 * (0.3 + run) # a wave running down the crest
		d[H.MANE1] = n1 * _turn(neck_base, Basis(Vector3.FORWARD, _mane.x * 0.8 + ripple) * Basis(Vector3.RIGHT, _mane_up.x * 0.6))
		d[H.MANE2] = n2 * _turn(neck_mid, Basis(Vector3.FORWARD, _mane.x * 1.5 - ripple) * Basis(Vector3.RIGHT, _mane_up.x))
		d[H.FORELOCK] = hd * _turn(forelock, Basis(Vector3.FORWARD, _mane.x * 2.2 + ripple * 2.0) * Basis(Vector3.RIGHT, _mane_up.x * 1.4))
		var flick := maxf(0.0, sin(_t * 0.9)) ** 8
		for e in [H.EAR_L, H.EAR_R]:
			var back := 0.7 * maxf(neigh, rs) # pinned back to neigh and rear
			var left: bool = e == H.EAR_L
			# cada oreja a lo suyo: se mueven solas, giran hacia donde mira y dan respingos distintos
			var twitch := maxf(0.0, sin(_t * (1.7 if left else 1.3) + (0.5 if left else 2.0))) ** 14
			var swivel := 0.22 * sin(_t * (0.53 if left else 0.41) + (0.0 if left else 2.0)) + 0.5 * look * (1.0 if left else 1.0)
			d[e] = hd * _turn(Vector3(ear.x * (-1.0 if left else 1.0), ear.y, ear.z), Basis(Vector3.RIGHT, back - 0.3 * flick * (1.0 if left else 0.4) - 0.25 * twitch) * Basis(Vector3.UP, swivel) * Basis(Vector3.FORWARD, (0.35 * twitch + 0.06 * sin(_t * 1.1)) * (1.0 if left else -1.0)))
		# tail: hangs, swishes, streams out at speed
		# heavier than the mane: slower springs, so it trails and settles after a stop
		var swat := maxf(0.0, sin(_t * 0.43 + 1.0)) ** 12 * 0.5 # now and then a sharp swish at the flies
		var swish_to := (sin(_t * 1.3) * 0.18 + swat * sin(_t * 9.0)) * (1.0 - clampf(sp / 12.0, 0.0, 1.0))
		_tail = _spring(_tail, swish_to - clampf(_turn_rate, -3.0, 3.0) * 0.12, 14.0, 0.35, dt)
		_tail_up = _spring(_tail_up, clampf(sp / 12.0, 0.0, 1.0) * 0.9 - clampf(_bob_v * 0.8, -0.2, 0.2) + 0.5 * maxf(neigh, rs), 10.0, 0.45, dt)
		var stream := _tail_up.x
		var swish := _tail.x + sin(_t * 7.0) * 0.05 * clampf(stream, 0.0, 1.0)
		var t1: Transform3D = trunk * _turn(dock, Basis(Vector3.RIGHT, -stream * 0.5) * Basis(Vector3.FORWARD, swish))
		var t2: Transform3D = t1 * _turn(tail_mid, Basis(Vector3.RIGHT, -stream * 0.4) * Basis(Vector3.FORWARD, swish * 1.3))
		var t3: Transform3D = t2 * _turn(tail_low, Basis(Vector3.RIGHT, -stream * 0.3) * Basis(Vector3.FORWARD, swish * 1.6))
		d[H.TAIL1] = t1
		d[H.TAIL2] = t2
		d[H.TAIL3] = t3
		for b in d:
			skel.set_bone_pose(b, d[b] * rest[b])
		# legs
		var reach_front:=Vector3.ZERO
		var reach_hind:=Vector3.ZERO
		if grounding:
			reach_front=H.step_target(gait,true,0.,stride,duty_now)[0]
			reach_hind=H.step_target(gait,false,0.,stride,duty_now)[0]
		for leg in 4:
			var home: Vector3 = H.home(leg)
			var sole := home
			var theta := 0.0
			var fold := 0.0
			var front := leg < 2
			var leg_phase:=0.
			if air:
				sole = home + Vector3(0, 0.35 if front else 0.28, 0.25 if front else -0.2)
				fold = -1.2 if front else 0.7
				theta = -0.6
			elif gait != "stand":
				leg_phase=fmod(phase + float(offs[leg]), 1.0)
				var st: Array = H.step_target(gait, front, leg_phase, stride, duty_now)
				sole = home + st[0]
				theta = st[1]
				fold = st[2]
			elif front and rs > 0.0: # reared: forelegs tucked up, pawing the air
				_kick += dt * 4.5 if leg == 0 else 0.0
				var paw := sin(_kick + leg * PI)
				var tucked := reared * (home + Vector3(0, 0.5 + 0.14 * paw, 0.12 + 0.1 * cos(_kick + leg * PI)))
				sole = home.lerp(tucked, rs)
				theta = -0.9 * rs
				fold = -1.5 * rs
			elif lie > 0.0: # lying down: the legs folded under the body
				var k := lf if front else lh
				var under := Vector3(0, 0.05, 0.34) if front else Vector3(-H.side_of(leg) * 0.06, 0.06, -0.32)
				sole = home + under * k
				theta = (-1.4 if front else -1.1) * k
				fold = (-2.3 if front else 1.7) * k
			elif leg == 1 and _paw > 0.0: # rasca: levanta el casco, lo lleva adelante y lo arrastra hacia atrás
				var ps := fmod(_t * 1.7, 1.0)
				var up := sin(ps * PI) * _paw
				sole = home + Vector3(0, 0.15 * up, lerpf(-0.24, 0.06, ps) * _paw)
				theta = -0.8 * up
				fold = -1.0 * up
			elif leg == 3 and _rest_leg > 0.0: # standing a while: the right hind rests on the toe of its hoof
				sole = home + Vector3(-0.03, 0.05, -0.08) * _rest_leg
				theta = -0.75 * _rest_leg
				fold = 0.35 * _rest_leg
			if _soles.size() < 4:
				_soles.resize(4)
				for k in 4:
					_soles[k] = H.home(k)
			if _blend > 0.0 and not air: # a new gait: the hooves move over to it instead of jumping
				sole = sole.lerp(_soles[leg], _blend * 0.85)
			_soles[leg] = sole
			var planted:=grounding and leg_phase<duty_now
			if grounding:
				var landing:=home+(reach_front if front else reach_hind)
				sole=_footing.adjust(leg,sole,landing,leg_phase,duty_now,freq)
				if planted: theta*=.36
			var frame: Transform3D = d[H.FORE if front else H.HIND]
			var joints: PackedVector3Array = H.solve_leg(leg, frame, sole, theta, fold, planted)
			if planted: _footing.record_support(leg,joints[-1])
			var first: int = H.LEG0 + 5 * leg
			var lateral := frame.basis.x
			if not front:
				skel.set_bone_pose(first, Transform3D(frame.basis, joints[0]))
				first += 1
			for k in joints.size() - 1:
				skel.set_bone_pose(first + k, H.segment(joints[k], joints[k + 1], lateral))
		head_node.transform = hd * Transform3D(Basis.IDENTITY, poll)

	## A damped spring [value, velocity] pulled toward `target` (stiffness k, damping ratio z < 1 overshoots).
	static func _spring(s: Vector2, target: float, k: float, z: float, dt: float) -> Vector2:
		if dt <= 0.0:
			return s
		var steps := int(ceil(dt / 0.02))
		var h := dt / steps
		for i in steps:
			var acc := k * (target - s.x) - 2.0 * z * sqrt(k) * s.y
			s.y += acc * h
			s.x += s.y * h
		return s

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
		# a war horse: broad round quarters, a deep girth and a wide chest
		[0.985, 0.04, 1.3, 1.16, 0.0], [0.95, 0.165, 1.4, 1.03, 0.0], [0.86, 0.27, 1.47, 0.95, 0.0],
		[0.72, 0.322, 1.51, 0.92, 0.0], [0.54, 0.34, 1.52, 0.925, 0.0], [0.35, 0.338, 1.485, 0.885, 0.0],
		[0.16, 0.348, 1.44, 0.83, 0.0], [-0.04, 0.352, 1.42, 0.8, 0.05], [-0.24, 0.348, 1.445, 0.795, 0.2],
		[-0.44, 0.325, 1.525, 0.805, 0.5], [-0.62, 0.3, 1.57, 0.84, 0.72], [-0.78, 0.27, 1.52, 0.89, 0.6],
		[-0.9, 0.21, 1.42, 0.95, 0.3], [-0.96, 0.125, 1.31, 1.01, 0.1], [-0.99, 0.0, 1.2, 1.09, 0.0],
	]
	var profile: Array = []
	for ring: Array in rings:
		var top: float = ring[2]
		var bottom: float = ring[3]
		profile.append([-float(ring[0]), ring[1], (top - bottom) * 0.5, 0.0, (top + bottom) * 0.5, ring[4]])
	kit.loft(_section(22, 0.12, 0.1), profile, true, false, _section(22, 0.55, 0.4))
	kit.transform = Transform3D.IDENTITY
	# A war horse's broad, muscled breast either side of the chest.
	for side: float in [-1.0, 1.0]:
		kit.ball(Vector3(0.12, 0.17, 0.11), Vector3(side * 0.1, 1.1, -0.84), 12, 7)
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
	var path := PackedVector3Array(NECK_PATH)
	var radii := PackedVector2Array(NECK_RADII)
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
	_mane_locks(kit, path, radii)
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
	for ring: Array in head: # the war horse's broader head (the bridle follows HEAD_W)
		ring[1] = float(ring[1]) * HEAD_W
		ring[2] = float(ring[2]) * HEAD_W
	var section := OK.circle(16)
	for i in section.size():
		var p := section[i]
		section[i] = Vector2(p.x * (1.0 - 0.28 * maxf(-p.y, 0.0)), p.y)
	kit.loft(section, head)
	# Deep jowls under the eyes.
	for side: float in [-1.0, 1.0]:
		kit.ball(Vector3(0.05, 0.085, 0.08), Vector3(side * 0.05, 0.13, -0.06), 10, 6)
	# Chin and lower lip.
	kit.ball(Vector3(0.047, 0.055, 0.04), Vector3(0.0, 0.54, -0.1), 10, 5)
	kit.paint()
	# Eyes, nostrils and the line of the mouth.
	kit.color = Color(0.05, 0.03, 0.02)
	for side: float in [-1.0, 1.0]:
		kit.ball(Vector3(0.02, 0.028, 0.024), Vector3(side * 0.093 * HEAD_W, 0.1, 0.03), 8, 4)
		kit.ball(Vector3(0.014, 0.027, 0.013), Vector3(side * 0.045 * HEAD_W, 0.585, 0.008), 6, 3)
		kit.tube(PackedVector3Array([Vector3(side * 0.05 * HEAD_W, 0.5, -0.075), Vector3(side * 0.055 * HEAD_W, 0.56, -0.08),
				Vector3(side * 0.045 * HEAD_W, 0.615, -0.065)]), PackedVector2Array([Vector2(0.004, 0.004),
				Vector2(0.005, 0.005), Vector2(0.004, 0.004)]), 4)
	kit.paint()
	# The forelock, over the forehead between the ears.
	kit.color = hair
	for k in 3: # a full forelock in three locks over the forehead
		var x := (k - 1) * 0.028
		kit.tube(PackedVector3Array([Vector3(x * 0.5, -0.03, 0.09), Vector3(x, 0.04, 0.118), Vector3(x * 1.3, 0.13, 0.12),
				Vector3(x * 1.5 + 0.01, 0.21, 0.108), Vector3(x * 1.6 + 0.015, 0.26 - absf(x), 0.095)]),
				PackedVector2Array([Vector2(0.03, 0.014), Vector2(0.034, 0.016), Vector2(0.03, 0.013), Vector2(0.02, 0.009),
				Vector2(0.004, 0.003)]), 6)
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
	# The dock and a full body of hair...
	kit.tube(PackedVector3Array([Vector3(0, 1.47, 0.86), Vector3(0, 1.44, 0.95), Vector3(0, 1.36, 1.03),
			Vector3(0, 1.21, 1.1), Vector3(0, 1.0, 1.14), Vector3(0, 0.78, 1.15), Vector3(0, 0.58, 1.13),
			Vector3(0, 0.44, 1.1)]),
			PackedVector2Array([Vector2(0.06, 0.058), Vector2(0.075, 0.066), Vector2(0.1, 0.075), Vector2(0.13, 0.085),
			Vector2(0.145, 0.088), Vector2(0.13, 0.078), Vector2(0.09, 0.055), Vector2(0.015, 0.012)]), 10)
	# ...that falls in locks, fanned a little and waved, nearly to the hocks' height below.
	for i in 9:
		var u := (i - 4) / 4.0 # -1..1 across the tail
		var path := PackedVector3Array()
		var radii := PackedVector2Array()
		var n := 7
		var end := 0.1 + 0.08 * absf(u) + 0.03 * sin(i * 2.3) # nearly to the ground
		for k in n:
			var t := k / float(n - 1)
			var y := lerpf(1.2, end, t)
			var z := 1.1 + 0.05 * sin(t * PI) + 0.03 * t - 0.03 * absf(u) * t
			var x := u * (0.04 + 0.1 * t) + 0.025 * sin(t * 7.0 + i * 1.7) * t
			path.append(Vector3(x, y, z))
			var r := lerpf(0.06, 0.01, t * t * t)
			radii.append(Vector2(r, r * 0.6))
		kit.tube(path, radii, 5)
	kit.paint()


## Locks of a long mane, falling down the right of the neck, each a thin waved tube
## hanging from the crest. Weighted like the mane so they swing with it.
static func _mane_locks(kit: OK.SkinKit, path: PackedVector3Array, radii: PackedVector2Array) -> void:
	var count := 18
	for i in count:
		var f := 1.0 + (path.size() - 2.2) * i / float(count - 1) # along the crest (point 1 .. near the poll)
		var k := int(f)
		var a := f - k
		var at := path[k].lerp(path[mini(k + 1, path.size() - 1)], a)
		var r: Vector2 = radii[k].lerp(radii[mini(k + 1, radii.size() - 1)], a)
		var ahead := (path[mini(k + 1, path.size() - 1)] - path[k]).normalized()
		var dorsal := -ahead.cross(Vector3.RIGHT).normalized()
		var side := 1.0 # all fall to the right, like the crest mane
		var root := at + dorsal * r.y * 0.9 + Vector3.RIGHT * side * r.x * 0.35
		var length := 0.36 + 0.2 * sin(PI * minf(1.0, i / float(count - 1) * 1.3)) # long, past the shoulder
		var lock := PackedVector3Array()
		var thick := PackedVector2Array()
		for j in 6:
			var t := j / 5.0
			var out := r.x * (0.55 + 0.6 * t) + 0.02 # over the side of the neck, then hanging
			var p := root + Vector3(side * out * smoothstep(0.0, 0.5, t), -length * t, 0.0)
			p += ahead * (0.03 * t + 0.02 * sin(t * 5.0 + i))
			lock.append(p)
			thick.append(Vector2(lerpf(0.045, 0.008, t), lerpf(0.016, 0.004, t)))
		kit.tube(lock, thick, 5, ahead)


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
	# a war horse's stout legs: heavier muscle above, thick flat bone below
	var thick: Array = [1.38, 1.36, 1.3, 1.22, 1.22] if front else [1.32, 1.34, 1.26, 1.22]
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
			r[1] = float(r[1]) * float(thick[k])
			r[2] = float(r[2]) * float(thick[k])
			r[3] = float(r[3]) + bulge
			rings.append(r)
		kit.loft(OK.circle(10 if k < 2 else 9), rings)
	kit.paint()
	# Feathers: long hair from the fetlock flaring down over the coronet.
	var sole := joints[joints.size() - 1]
	var fetlock := joints[joints.size() - 2]
	var feather: Color = WHITE_HAIR if sock else (Color(lower) if lower != null else coat).darkened(0.12)
	kit.color = feather
	kit.transform = segment(fetlock, sole, Vector3.RIGHT)
	var fl := fetlock.distance_to(sole)
	kit.loft(OK.circle(12), [[fl * 0.05, 0.0, 0.0], [fl * 0.1, 0.06, 0.07, 0.0, -0.01], [fl * 0.45, 0.075, 0.088, 0.0, -0.02],
			[fl * 0.8, 0.088, 0.1, 0.0, -0.025], [fl * 0.9, 0.09, 0.104, 0.0, -0.026], [fl * 0.93, 0.0, 0.0, 0.0, -0.026]])
	kit.paint()
	# The hoof: flat on the ground, the toe sloping back to the coronet.
	kit.transform = Transform3D(Basis.IDENTITY, sole)
	kit.color = Color(0.6, 0.54, 0.44) if sock else Color(0.13, 0.11, 0.1)
	kit.bones = first + 4
	var size := 1.22 if front else 1.16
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
		var drape_rings := [[-0.97, 0.12, 0.3, 0.0, 1.17], [-0.92, 0.25, 0.44, 0.0, 1.15], [-0.75, 0.315, 0.5, 0.0, 1.16],
				[-0.4, 0.33, 0.5, 0.0, 1.17], [0.0, 0.335, 0.47, 0.0, 1.16], [0.4, 0.33, 0.48, 0.0, 1.18],
				[0.7, 0.3, 0.46, 0.0, 1.19], [0.9, 0.23, 0.38, 0.0, 1.2], [0.98, 0.1, 0.25, 0.0, 1.22]]
		for ring: Array in drape_rings:
			ring[1] = float(ring[1]) * BARREL_W
			ring[2] = float(ring[2]) * 1.08
		kit.loft(drape, drape_rings, false)
	else:
		# A saddle cloth under the saddle.
		kit.loft(OK.arc(-8.0, 188.0, 16), [[-0.31, 0.312 * BARREL_W, 0.3, 0.0, 1.18], [-0.02, 0.322 * BARREL_W, 0.3, 0.0, 1.142],
				[0.36, 0.305 * BARREL_W, 0.31, 0.0, 1.182]], false)
	kit.paint()
	# The saddle: a seat dipping between the pommel and the cantle, flaps
	# down each side, the girth round the barrel behind the elbows.
	kit.use(hide_material())
	kit.color = LEATHER
	kit.loft(OK.squircle(16, 2.6), [[-0.27, 0.0, 0.0, 0.0, 1.5], [-0.265, 0.1, 0.03, 0.0, 1.5], [-0.22, 0.15, 0.065, 0.0, 1.5],
			[-0.12, 0.17, 0.042, 0.0, 1.462], [0.02, 0.17, 0.036, 0.0, 1.448], [0.16, 0.16, 0.042, 0.0, 1.47],
			[0.25, 0.12, 0.07, 0.0, 1.52], [0.3, 0.06, 0.045, 0.0, 1.53], [0.31, 0.0, 0.0, 0.0, 1.53]])
	kit.loft(_section(20, 0.0, 0.05), [[0.3, 0.297 * BARREL_W, 0.36, 0.0, 1.15], [0.37, 0.297 * BARREL_W, 0.36, 0.0, 1.15]])
	kit.transform = Transform3D.IDENTITY
	for side: float in [-1.0, 1.0]:
		kit.transform = Transform3D(Basis(Vector3.BACK, side * 0.2), Vector3(side * 0.322 * BARREL_W, 1.33, -0.03))
		kit.box(Vector3(0.02, 0.2, 0.27))
		kit.transform = Transform3D.IDENTITY
		# Stirrup leather.
		kit.tube(PackedVector3Array([Vector3(side * 0.31 * BARREL_W, 1.44, -0.08), Vector3(side * 0.355 * BARREL_W, 1.15, -0.1),
				Vector3(side * 0.37 * BARREL_W, 0.99, -0.11)]), PackedVector2Array([Vector2(0.02, 0.005), Vector2(0.02, 0.005),
				Vector2(0.02, 0.005)]), 4, Vector3.FORWARD)
	kit.paint()
	# Stirrup irons, where the rider's feet go.
	kit.use(metal_material())
	for side: float in [-1.0, 1.0]:
		var loop := PackedVector3Array()
		var thick := PackedVector2Array()
		for i in 9:
			var a := TAU * i / 8.0
			loop.append(Vector3(side * 0.37 * BARREL_W + 0.055 * sin(a), 0.925 + 0.065 * cos(a), -0.11))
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
	var hw := HEAD_W + 0.01 # bands sit just proud of the broader head
	kit.loft(OK.circle(14), [[-0.012, 0.085 * hw, 0.095 * hw, 0.0, -0.022], [0.008, 0.087 * hw, 0.097 * hw, 0.0, -0.022]])
	kit.loft(OK.arc(10.0, 170.0, 8), [[0.048, 0.106 * hw, 0.127 * hw, 0.0, -0.04], [0.064, 0.108 * hw, 0.13 * hw, 0.0, -0.043]], false)
	kit.loft(OK.circle(14), [[0.37, 0.071 * hw, 0.094 * hw, 0.0, -0.024], [0.395, 0.07 * hw, 0.092 * hw, 0.0, -0.023]])
	kit.transform = Transform3D.IDENTITY
	var bits: Array[Vector3] = []
	for side: float in [-1.0, 1.0]:
		var bit: Vector3 = head.call(side * 0.067 * hw, 0.5, -0.055)
		bits.append(bit)
		kit.tube(PackedVector3Array([head.call(side * 0.088 * hw, 0.0, -0.02), head.call(side * 0.1 * hw, 0.15, -0.03),
				head.call(side * 0.085 * hw, 0.3, -0.03), head.call(side * 0.072 * hw, 0.44, -0.045), bit]),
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
		var chanfron := [[0.0, 0.088, 0.1, 0.0, -0.015], [0.08, 0.108, 0.137, 0.0, -0.04],
				[0.2, 0.105, 0.15, 0.0, -0.055], [0.33, 0.08, 0.102, 0.0, -0.026], [0.46, 0.07, 0.09, 0.0, -0.02],
				[0.52, 0.0, 0.0, 0.0, 0.05]]
		for ring: Array in chanfron:
			ring[1] = float(ring[1]) * hw
			ring[2] = float(ring[2]) * hw
		kit.loft(OK.arc(-15.0, 195.0, 10), chanfron, false)
		kit.transform = Transform3D.IDENTITY
		kit.bones = _neck_weights.bind(false)
		# Along the neck: centre, half width, half depth.
		var crest := []
		for k in range(1, 5): # over the thicker neck (NECK_RADII)
			crest.append([NECK_PATH[k], NECK_RADII[k].x, NECK_RADII[k].y])
		for k in crest.size() - 1:
			var from: Vector3 = crest[k][0]
			var to: Vector3 = crest[k + 1][0]
			var ahead := (to - from).normalized()
			kit.transform = Transform3D(Basis(Vector3.RIGHT, ahead, Vector3.RIGHT.cross(ahead)), from)
			kit.loft(OK.arc(5.0, 175.0, 8), [[-0.02, float(crest[k][1]) + 0.03, float(crest[k][2]) + 0.035],
					[from.distance_to(to) + 0.03, float(crest[k + 1][1]) + 0.03, float(crest[k + 1][2]) + 0.035]], false)
		kit.transform = Transform3D.IDENTITY
	kit.paint()
