## Péndulo con muelle para lo que cuelga (borlas y cordones de las armas, weapon_look.gd): el nodo gira sobre su
## origen para que su dirección de reposo (rest_dir, en el espacio del padre) siga a la gravedad aparente:
## gravedad menos la aceleración del punto de enganche. Al correr se va hacia atrás, al dar un tajo sale
## despedida y se queda oscilando hasta pararse. Solo visual (no toca la simulación).
extends Node3D

const G := 9.8
const STIFF := 38.0 # rigidez del muelle hacia la gravedad aparente (1/s²)
const DAMP := 4.5 # amortiguación (1/s)
const INERTIA := 0.85 # cuánto empuja la aceleración del arma (0: nada, 1: toda)
const MAX_ANG := 2.3 # rad: no da la vuelta sobre el arma
const ACC_MAX := 160.0 # recorta picos (teletransportes, cambios de arma)

var rest_dir := Vector3.DOWN # dirección de reposo, en el espacio del padre
var dir := Vector3.ZERO # dirección actual, en el mundo
var vel := Vector3.ZERO # velocidad de la punta (mundo, por unidad de longitud)
var _p0 := Vector3.INF
var _v0 := Vector3.ZERO


func _ready() -> void:
	set_process(true)


func _process(dt: float) -> void:
	step(dt)


## Un paso del péndulo (también lo llaman las pruebas sin árbol de escena: usa transformaciones globales).
func step(dt: float) -> void:
	if dt <= 0.0 or not is_inside_tree():
		return
	var par := get_parent() as Node3D
	if par == null:
		return
	var pb := par.global_transform.basis.orthonormalized()
	var p := global_position
	var acc := Vector3.ZERO
	if _p0 != Vector3.INF:
		var v := (p - _p0) / dt
		acc = (v - _v0) / dt
		_v0 = v
		if acc.length() > ACC_MAX:
			acc = acc.normalized() * ACC_MAX
	_p0 = p
	var rest_w := (pb * rest_dir).normalized()
	if dir == Vector3.ZERO:
		dir = rest_w
	var target := Vector3.DOWN * G - acc * INERTIA
	target = target.normalized() if target.length() > 0.01 else rest_w
	vel += (target - dir) * STIFF * dt
	vel *= exp(-DAMP * dt)
	dir = (dir + vel * dt).normalized()
	vel -= dir * vel.dot(dir) # sin estirarse: solo gira
	# límite: no más de MAX_ANG lejos del reposo (pegado al arma)
	var ang := rest_w.angle_to(dir)
	if ang > MAX_ANG:
		var axis := rest_w.cross(dir)
		if axis.length() > 1e-5:
			dir = rest_w.rotated(axis.normalized(), MAX_ANG)
			vel *= 0.5
	var local := (pb.inverse() * dir).normalized()
	var q := Quaternion(rest_dir.normalized(), local) if rest_dir.normalized().dot(local) > -0.999 else Quaternion(Vector3.RIGHT, PI)
	quaternion = q


## Envuelve en un pivote estas mallas que cuelgan de `top` (espacio del padre `holder`).
## Devuelve el pivote (con este script) o null si no hay nada que colgar.
static func hang(holder: Node3D, parts: Array, top: Vector3, name_: String = "Borla_pivote") -> Node3D:
	if parts.is_empty():
		return null
	var piv := Node3D.new()
	piv.name = name_
	piv.set_script(load("res://scripts/game/spring_chain.gd"))
	piv.position = top
	holder.add_child(piv)
	for n in parts:
		var nd := n as Node3D
		var xf := nd.transform
		nd.get_parent().remove_child(nd)
		piv.add_child(nd)
		nd.transform = Transform3D(xf.basis, xf.origin - top)
	return piv
