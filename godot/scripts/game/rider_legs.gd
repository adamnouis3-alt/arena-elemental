## Pose del jinete sobre su montura (orco, esqueleto de orc.glb): piernas a horcajadas, riendas en la izquierda, la
## espada en alto y el tajo a la altura de las cabezas (carga atrás, barrido por la derecha y remate al otro lado).
## Se aplica después de la animación. Se apaga solo si nadie lo refresca (el jinete ha desmontado o ha muerto).
## Direcciones en el espacio del jinete: mira a +Z, +X es su izquierda.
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
		_aim(sk, a, b, to_sk * Vector3(s * thigh.x, thigh.y, thigh.z))
		_aim(sk, b, c, to_sk * Vector3(s * shin.x, shin.y, shin.z))
	if blade == Vector3.ZERO:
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
