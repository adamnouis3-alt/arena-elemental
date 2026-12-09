## Pose del jinete sobre su montura (orco, esqueleto de orc.glb): piernas a horcajadas, riendas en la izquierda, la
## espada en alto y el tajo a la altura de las cabezas (carga atrás, barrido por la derecha y remate al otro lado).
## Se aplica después de la animación. Se apaga solo si nadie lo refresca (el jinete ha desmontado o ha muerto).
## Direcciones en el espacio del jinete: mira a +Z, +X es su izquierda.
## También lo lleva el jugador elfo a caballo (elf_skin.gd, sin `blade`): con `motion` (ride_motion.gd) el cuerpo va
## con el paso del caballo: se mece al paso, sube y baja al trote, va medio de pie e inclinado al galope, la cabeza
## firme y las manos en las riendas siguiendo el cabeceo del cuello.
extends SkeletonModifier3D

const KEEP_MS := 250
const RAISE_T := 0.2 # s en echar la espada atrás
const CUT_T := 0.46 # s del barrido y la vuelta
## [brazo, antebrazo, hoja] de la derecha y [giro, inclinación, ladeo] del tronco en cada postura del tajo
const CARRY := [Vector3(-0.55, -0.8, 0.1), Vector3(-0.2, -0.1, 0.97), Vector3(-0.25, 0.9, 0.35), Vector3(0.0, 0.0, 0.0)]
const WOUND := [Vector3(-0.85, 0.3, -0.45), Vector3(-0.3, 0.8, -0.5), Vector3(-0.45, 0.15, -0.88), Vector3(-0.75, 0.0, 0.1)]
const HIT := [Vector3(-0.92, -0.2, 0.33), Vector3(-0.8, -0.2, 0.56), Vector3(-0.9, -0.2, 0.4), Vector3(0.0, 0.2, 0.38)]
const THROUGH := [Vector3(-0.1, -0.3, 0.95), Vector3(0.65, -0.15, 0.75), Vector3(0.98, 0.1, -0.15), Vector3(0.8, 0.15, -0.1)]

var stamp := 0
## direcciones del muslo y la caña; x hacia fuera
var thigh := Vector3(0.78, -0.42, 0.47)
var shin := Vector3(0.1, -0.95, -0.28)
var body: Node3D
var blade := Vector3.ZERO # eje de la hoja en el hueso de la mano derecha
var speed := 0.0 # m/s de la montura
var winding := false
var cut := -1.0 # s desde que soltó el tajo (-1 = no está cortando)
var _wind := 0.0
var _clock := 0.0
## paso de la montura (ride_motion.gd horse): gait, ph, pitch, roll, nod. Vacío = el vaivén propio de siempre
var motion := {}
## riendas sin `blade`: 0 ninguna mano, 1 la izquierda (la derecha lleva el arma), 2 las dos
var reins := 2
## La espada en el puño (elfo): el hueso "Sword" no cuelga de la mano, así que tras mover el brazo se le vuelve
## a poner en la mano (mano * sword_rel). Vacío = no se toca.
var sword_rel := Transform3D()
var sword_follow := false
## Eje de la hoja y dirección de los nudillos en el hueso de la mano derecha (elf_skin.gd GRIP_AXIS / GRIP_KNUCKLE):
## con ellos, al alzar la espada, se gira el puño para que la hoja apunte arriba y algo atrás.
var grip_axis := Vector3.ZERO
var grip_knuckle := Vector3.ZERO
## Dedos de la mano izquierda cerrados (hueso -> rotación): agarra la perilla de la silla (elf_skin.gd).
var grip_l := {}
## piernas al galope: medio de pie en los estribos, rodilla más cerrada y adelante
var thigh_g := Vector3(0.6, -0.3, 0.74)
var shin_g := Vector3(0.1, -0.97, -0.12)
const LEAN := {"stand": 0.04, "walk": 0.07, "trot": 0.13, "gallop": 0.42}
var _gal := 0.0 # 0..1 cuánto va de galope (suave)
var _lean := 0.04


## wolf_rider_visual.gd, cada fotograma.
func drive(wind: bool, release: bool, sp: float, dt: float) -> void:
	speed = lerpf(speed, sp, minf(1.0, dt * 6.0))
	_clock += dt
	if release:
		cut = 0.0
	elif cut >= 0.0:
		cut += dt
		if cut > CUT_T:
			cut = -1.0
	winding = wind
	_wind = move_toward(_wind, 1.0 if wind else 0.0, dt / RAISE_T)
	var gait := String(motion.get("gait", ""))
	_gal = move_toward(_gal, 1.0 if gait == "gallop" else 0.0, dt * 2.5)
	_lean = lerpf(_lean, float(LEAN.get(gait, 0.04)), minf(1.0, dt * 3.0))
	stamp = Time.get_ticks_msec()


## La postura actual: [brazo, antebrazo, hoja, tronco].
func pose() -> Array:
	if cut >= 0.0:
		var k := cut / CUT_T
		if k < 0.22:
			return _mix(WOUND, HIT, k / 0.22)
		if k < 0.48:
			return _mix(HIT, THROUGH, (k - 0.22) / 0.26)
		return _mix(THROUGH, CARRY, smoothstep(0.0, 1.0, (k - 0.48) / 0.52))
	return _mix(CARRY, WOUND, smoothstep(0.0, 1.0, _wind))


static func _mix(a: Array, b: Array, k: float) -> Array:
	var out: Array = []
	for i in 3:
		out.append((a[i] as Vector3).normalized().slerp((b[i] as Vector3).normalized(), clampf(k, 0.0, 1.0)))
	out.append((a[3] as Vector3).lerp(b[3], clampf(k, 0.0, 1.0)))
	return out


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or body == null or Time.get_ticks_msec() - stamp > KEEP_MS or not sk.is_inside_tree():
		return
	var to_sk := sk.global_transform.basis.orthonormalized().inverse() * body.global_transform.basis.orthonormalized()
	for side in ["L", "R"]:
		var a := sk.find_bone("Thigh." + side)
		var b := sk.find_bone("Shin." + side)
		var c := sk.find_bone("Foot." + side)
		if a < 0 or b < 0 or c < 0:
			continue
		# el lado de cada pierna sale de su posición de reposo, no del nombre
		var s := signf((to_sk.inverse() * sk.get_bone_global_rest(a).origin).x)
		var th := thigh.normalized().slerp(thigh_g.normalized(), _gal)
		var sh := shin.normalized().slerp(shin_g.normalized(), _gal)
		if not motion.is_empty(): # la pantorrilla roza el costado con cada tranco (una pierna y luego la otra)
			var ph := float(motion.get("ph", 0.0)) * TAU + (0.0 if s > 0.0 else PI)
			sh = (sh + Vector3(0, 0, 0.06 * sin(ph)) * (1.0 - _gal)).normalized()
		_aim(sk, a, b, to_sk * Vector3(s * th.x, th.y, th.z))
		_aim(sk, b, c, to_sk * Vector3(s * sh.x, sh.y, sh.z))
	if blade == Vector3.ZERO:
		_seat_body(sk, to_sk)
		return
	var p := pose()
	var t: Vector3 = p[3] # giro (+ a su izquierda), inclinación (+ adelante), ladeo (+ a su derecha)
	# a la carrera se echa hacia delante y bota un poco con cada tranco
	var run := clampf(speed / 7.0, 0.0, 1.0)
	var lean := t.y + 0.28 * run + 0.05 * run * sin(_clock * 13.0)
	for part in [["Spine", 0.45], ["Chest", 0.55]]:
		var bi := sk.find_bone(part[0])
		if bi >= 0:
			_turn(sk, bi, to_sk, Basis(Vector3.UP, t.x * part[1]) * Basis(Vector3.RIGHT, lean * part[1]) * Basis(Vector3.BACK, t.z * part[1]))
	var head := sk.find_bone("Head")
	if head >= 0: # la mirada sigue al frente (un poco hacia el golpe)
		_turn(sk, head, to_sk, Basis(Vector3.UP, -t.x * 0.55) * Basis(Vector3.RIGHT, -lean * 0.7))
	_arm(sk, "R", to_sk * (p[0] as Vector3), to_sk * (p[1] as Vector3))
	var hand := sk.find_bone("Hand.R")
	if hand >= 0:
		var g := sk.get_bone_global_pose(hand)
		var cur := (g.basis.orthonormalized() * blade).normalized()
		_set_global(sk, hand, Basis(Quaternion(cur, (to_sk * (p[2] as Vector3)).normalized())) * g.basis.orthonormalized())
	# la izquierda, en las riendas
	_arm(sk, "L", to_sk * Vector3(0.3, -0.72, 0.62), to_sk * Vector3(-0.35, -0.2 + 0.05 * run * sin(_clock * 13.0), 0.9))


func _arm(sk: Skeleton3D, side: String, upper: Vector3, fore: Vector3) -> void:
	var a := sk.find_bone("UpperArm." + side)
	var b := sk.find_bone("Forearm." + side)
	var c := sk.find_bone("Hand." + side)
	if a < 0 or b < 0 or c < 0:
		return
	_aim(sk, a, b, upper)
	_aim(sk, b, c, fore)


## Jinete sin el tajo de rider_legs (elfo a caballo): tronco inclinado según el aire, el vaivén del lomo en la
## cadera (no en la cabeza: la mirada queda al frente) y las manos en las riendas, que van y vienen con el cuello.
func _seat_body(sk: Skeleton3D, to_sk: Basis) -> void:
	var gait := String(motion.get("gait", "stand"))
	var ph := float(motion.get("ph", 0.0)) * TAU
	var pitch := float(motion.get("pitch", 0.0))
	var roll := float(motion.get("roll", 0.0))
	# al paso la cadera sigue al lomo (adelante y atrás, de lado a lado); al galope el tronco se mece con él
	var sway := 0.0
	if gait == "walk":
		sway = 0.05 * sin(ph * 2.0)
	elif gait == "trot":
		sway = 0.03 * sin(ph * 2.0 + 1.2)
	elif gait == "gallop":
		sway = 0.09 * sin(ph + 0.6)
	var lean := _lean + sway - pitch * 0.6
	var side := -roll * 1.2
	# el caballo se encabrita (R): el jinete se queda casi derecho, algo hacia delante sobre la cruz
	var rear := float(motion.get("rear", 0.0))
	lean = lerpf(lean, 0.12, rear)
	side *= 1.0 - rear
	# si la perilla queda más lejos que el brazo, el tronco se inclina lo justo para llegar a ella
	var pommel = motion.get("pommel")
	if pommel is Vector3 and reins > 0:
		var ua := sk.find_bone("UpperArm.L")
		var fa := sk.find_bone("Forearm.L")
		var hd := sk.find_bone("Hand.L")
		if ua >= 0 and fa >= 0 and hd >= 0:
			var pa := sk.get_bone_global_pose(ua).origin
			var reach := pa.distance_to(sk.get_bone_global_pose(fa).origin) + sk.get_bone_global_pose(fa).origin.distance_to(sk.get_bone_global_pose(hd).origin)
			var gap := pa.distance_to(sk.global_transform.affine_inverse() * (pommel as Vector3)) - reach * 0.93
			lean += clampf(gap / (reach * 0.8), 0.0, 0.5)
	for part in [["Spine", 0.4], ["Chest", 0.6]]:
		var bi := sk.find_bone(part[0])
		if bi >= 0:
			_turn(sk, bi, to_sk, Basis(Vector3.RIGHT, lean * part[1]) * Basis(Vector3.BACK, side * part[1]))
	var neck := sk.find_bone("Neck")
	var head := sk.find_bone("Head")
	if neck >= 0: # la cabeza no bota: deshace la inclinación y el ladeo
		_turn(sk, neck, to_sk, Basis(Vector3.RIGHT, -lean * 0.5) * Basis(Vector3.BACK, -side * 0.5))
	if head >= 0:
		_turn(sk, head, to_sk, Basis(Vector3.RIGHT, -lean * 0.45) * Basis(Vector3.BACK, -side * 0.5))
	if reins == 0 and rear == 0.0 and not sword_follow:
		return
	# las manos, juntas delante de la cruz y algo bajas; con el cuello del caballo van adelante y atrás
	var give := float(motion.get("nod", 0.0)) * 0.9
	var low := 0.1 + 0.08 * _gal
	var to_local := sk.global_transform.affine_inverse()
	for s in (["L", "R"] if reins == 2 else ["L"]):
		var sg := 1.0 if s == "L" else -1.0
		if pommel is Vector3: # la mano agarra las riendas sobre la perilla de la silla y va y viene con el cuello
			var at: Vector3 = to_local * (pommel as Vector3) + to_sk * Vector3(sg * (0.07 if reins == 2 else 0.02), 0.02, 0.04 + give * 0.15)
			_reach(sk, s, at, to_sk * Vector3(sg * 0.5, -0.4, -1.0))
			if s == "L":
				for fb in grip_l:
					sk.set_bone_pose_rotation(fb, grip_l[fb])
			continue
		# brazo pegado al cuerpo y algo adelante; antebrazo hacia la cruz, codo doblado (más estirado al galope)
		var up := Vector3(sg * 0.12, -0.93 + 0.3 * _gal, 0.3 + 0.35 * _gal)
		var fore := Vector3(-sg * 0.35, -0.45 - low - give * 0.5, 0.8 + give)
		if rear > 0.0: # la mano de las riendas, más alta y adelante (la cabeza del caballo sube)
			up = up.lerp(Vector3(sg * 0.1, -0.6, 0.7), rear)
			fore = fore.lerp(Vector3(-sg * 0.2, 0.1, 1.0), rear)
		_arm(sk, s, to_sk * up, to_sk * fore)
	if rear > 0.0 and reins == 1: # la otra mano levanta la espada bien alta
		var r := smoothstep(0.0, 0.7, rear)
		_arm(sk, "R", to_sk * Vector3(-0.12, -0.93, 0.3).lerp(Vector3(-0.3, 0.95, 0.05), r),
			to_sk * Vector3(0.35, -0.55, 0.8).lerp(Vector3(-0.05, 1.0, 0.1), r))
		var hr := sk.find_bone("Hand.R")
		if hr >= 0 and grip_axis != Vector3.ZERO:
			# el puño: hoja hacia arriba y algo atrás, nudillos hacia fuera (como en la foto de referencia)
			var d := (to_sk * Vector3(-0.1, 0.92, -0.38)).normalized()
			var k := to_sk * Vector3(-1.0, 0.0, 0.35)
			k = (k - d * k.dot(d)).normalized()
			var bl := grip_axis.normalized()
			var kn := (grip_knuckle - bl * grip_knuckle.dot(bl)).normalized()
			var want := Basis(k, d.cross(k), d) * Basis(kn, bl.cross(kn), bl).inverse()
			var cur := sk.get_bone_global_pose(hr).basis.orthonormalized()
			_set_global(sk, hr, cur.slerp(want.orthonormalized(), r))
	if sword_follow:
		var sw := sk.find_bone("Sword")
		var hr := sk.find_bone("Hand.R")
		if sw >= 0 and hr >= 0:
			var want := sk.get_bone_global_pose(hr) * sword_rel
			var par := sk.get_bone_parent(sw)
			var local := want if par < 0 else sk.get_bone_global_pose(par).affine_inverse() * want
			sk.set_bone_pose_position(sw, local.origin)
			sk.set_bone_pose_rotation(sw, local.basis.get_rotation_quaternion())


## Brazo `side` con dos huesos hasta la mano en `at` (espacio del esqueleto), el codo hacia `pole` (dirección).
func _reach(sk: Skeleton3D, side: String, at: Vector3, pole: Vector3) -> void:
	var a := sk.find_bone("UpperArm." + side)
	var b := sk.find_bone("Forearm." + side)
	var c := sk.find_bone("Hand." + side)
	if a < 0 or b < 0 or c < 0:
		return
	var pa := sk.get_bone_global_pose(a).origin
	var l1 := pa.distance_to(sk.get_bone_global_pose(b).origin)
	var l2 := sk.get_bone_global_pose(b).origin.distance_to(sk.get_bone_global_pose(c).origin)
	var to := at - pa
	var d := clampf(to.length(), 0.05, (l1 + l2) * 0.999)
	var dir := to.normalized()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var side_dir := pole - dir * pole.dot(dir)
	side_dir = side_dir.normalized() if side_dir.length() > 1e-4 else dir.cross(Vector3.UP).normalized()
	var elbow := pa + dir * l1 * cos_a + side_dir * l1 * sqrt(1.0 - cos_a * cos_a)
	_aim(sk, a, b, elbow - pa)
	_aim(sk, b, c, pa + dir * d - sk.get_bone_global_pose(b).origin)


## Gira `bone` (con lo que cuelga de él) `rot`, dado en el espacio del jinete.
func _turn(sk: Skeleton3D, bone: int, to_sk: Basis, rot: Basis) -> void:
	_set_global(sk, bone, to_sk * rot * to_sk.inverse() * sk.get_bone_global_pose(bone).basis.orthonormalized())


## Gira `bone` para que su hijo quede en la dirección `dir` (espacio del esqueleto).
func _aim(sk: Skeleton3D, bone: int, child: int, dir: Vector3) -> void:
	var g := sk.get_bone_global_pose(bone)
	var cur := (sk.get_bone_global_pose(child).origin - g.origin).normalized()
	if cur.length() < 0.5:
		return
	_set_global(sk, bone, Basis(Quaternion(cur, dir.normalized())) * g.basis.orthonormalized())


func _set_global(sk: Skeleton3D, bone: int, nb: Basis) -> void:
	var p := sk.get_bone_parent(bone)
	var pb := sk.get_bone_global_pose(p).basis.orthonormalized() if p >= 0 else Basis.IDENTITY
	sk.set_bone_pose_rotation(bone, (pb.inverse() * nb.orthonormalized()).get_rotation_quaternion())
